// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Foundation

/// One Carbon global hotkey with the register/unregister lifecycle the quick
/// tools share. A single process-wide event handler routes presses to the
/// owning instance by id, so each tool stays a few lines.
final class QuickToolHotkey {
    private static var instances: [UInt32: QuickToolHotkey] = [:]
    private static var sharedHandler: EventHandlerRef?
    private static weak var activeTrackingMenu: NSMenu?
    private static var menuObserversInstalled = false
    private static var menuKeyTap: CFMachPort?
    private static var menuKeyRunLoopSource: CFRunLoopSource?
    private static var menuLocalKeyMonitor: Any?
    private static var recentMenuTriggeredIDs: [UInt32: TimeInterval] = [:]

    private let hotKeyID: UInt32
    private var hotKeyRef: EventHotKeyRef?
    private var registeredShortcut: GlobalShortcut?
    /// The key the registered combination is stored under, so the take-over
    /// hears about this hotkey coming and going.
    private var claimedKey: String?
    var onPress: (() -> Void)?
    /// The key of the combination coming back up. Carbon reports it for every
    /// registered hotkey; owners that care about holds (the radial menu)
    /// listen, the rest leave it nil.
    var onRelease: (() -> Void)?
    var isRegistered: Bool { hotKeyRef != nil }

    init(id: UInt32) {
        hotKeyID = id
    }

    /// Applies the wanted state; returns false when macOS refused the
    /// registration (combination taken by another app). A key whose row
    /// never offers to take a macOS shortcut over (`takesOver: false`) makes
    /// no claim, so a stray opt-in saved under it suppresses nothing.
    @discardableResult
    func sync(enabled: Bool, shortcut: GlobalShortcut, storageKey: String, takesOver: Bool = true) -> Bool {
        guard enabled, shortcut.isValid, !InputEventTap.isBlocked else {
            unregister()
            return true
        }
        if hotKeyRef != nil, registeredShortcut == shortcut {
            return true
        }
        unregister()
        Self.installSharedHandlerIfNeeded()
        Self.instances[hotKeyID] = self
        let id = EventHotKeyID(signature: 0x5655_5154, id: hotKeyID) // 'VUQT'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.carbonKeyCode,
                                         shortcut.carbonModifiers,
                                         id, GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let ref else {
            registeredShortcut = nil
            return false
        }
        hotKeyRef = ref
        registeredShortcut = shortcut
        if takesOver {
            claimedKey = storageKey
            SystemShortcutTakeover.claim(storageKey, shortcut: shortcut)
        }
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let claimedKey {
            SystemShortcutTakeover.release(claimedKey)
        }
        claimedKey = nil
        hotKeyRef = nil
        registeredShortcut = nil
        Self.instances.removeValue(forKey: hotKeyID)
    }

    /// Releases every quick tool key at once, for the moment a shortcut field
    /// is listening and the combination being typed must reach it instead of
    /// firing a tool. Each owner registers again on its next `sync`.
    static func unregisterAll() {
        for instance in instances.values { instance.unregister() }
    }

    static func cancelActiveMenuTracking() {
        activeTrackingMenu?.cancelTrackingWithoutAnimation()
        activeTrackingMenu = nil
        stopMenuTrackingKeyMonitors()
    }

    private static func startMenuTrackingKeyMonitors() {
        stopMenuTrackingKeyMonitors()
        guard !InputEventTap.isBlocked else { return }
        // While an NSMenu tracks in NSEventTrackingRunLoopMode, Carbon's
        // RegisterEventHotKey handler is blocked by the menu's internal loop.
        // A temporary listen-only CGEventTap on `.commonModes` sees the key
        // press before Carbon swallows it so capture shortcuts still fire.
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        if let tap = InputEventTap.create(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, _ in
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = QuickToolHotkey.menuKeyTap {
                        InputEventTap.enable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }
                guard type == .keyDown,
                      event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else {
                    return Unmanaged.passUnretained(event)
                }
                let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                let modifiers = GlobalShortcutModifiers(cgFlags: event.flags)
                let timestamp = TimeInterval(event.timestamp) / 1_000_000_000.0
                QuickToolHotkey.dispatchMenuTrackingKey(keyCode: keyCode, modifiers: modifiers, eventTimestamp: timestamp)
                return Unmanaged.passUnretained(event)
            },
            userInfo: nil
        ) {
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            menuKeyTap = tap
            menuKeyRunLoopSource = source
            if let source {
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            }
            InputEventTap.enable(tap: tap, enable: true)
        }
        menuLocalKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard !event.isARepeat else { return event }
            let modifiers = GlobalShortcutModifiers(eventFlags: event.modifierFlags)
            if QuickToolHotkey.dispatchMenuTrackingKey(keyCode: Int64(event.keyCode), modifiers: modifiers, eventTimestamp: event.timestamp) {
                return nil
            }
            return event
        }
    }

    private static func stopMenuTrackingKeyMonitors() {
        if let source = menuKeyRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            menuKeyRunLoopSource = nil
        }
        if let tap = menuKeyTap {
            InputEventTap.enable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            menuKeyTap = nil
        }
        if let monitor = menuLocalKeyMonitor {
            NSEvent.removeMonitor(monitor)
            menuLocalKeyMonitor = nil
        }
    }

    @discardableResult
    private static func dispatchMenuTrackingKey(keyCode: Int64, modifiers: GlobalShortcutModifiers, eventTimestamp: TimeInterval) -> Bool {
        guard !InputEventTap.isBlocked else { return false }
        let pressed = GlobalShortcut(keyCode: keyCode, modifiers: modifiers)
        guard let (id, instance) = instances.first(where: { $0.value.registeredShortcut == pressed }) else {
            return false
        }
        // Both the listen-only CGEventTap and NSEvent local monitor observe
        // the exact same physical keypress with matching timestamps.
        if let last = recentMenuTriggeredIDs[id], abs(eventTimestamp - last) < 0.05 {
            return true
        }
        recentMenuTriggeredIDs[id] = eventTimestamp
        let runLoop = CFRunLoopGetMain()
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
            if !InputEventTap.isBlocked, QuickToolHotkey.instances[id] === instance {
                instance.onPress?()
            }
        }
        CFRunLoopWakeUp(runLoop)
        return true
    }

    private static func installMenuObserversIfNeeded() {
        guard !menuObserversInstalled else { return }
        menuObserversInstalled = true
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil
        ) { notification in
            if let menu = notification.object as? NSMenu {
                activeTrackingMenu = menu
                startMenuTrackingKeyMonitors()
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil
        ) { notification in
            if let menu = notification.object as? NSMenu, activeTrackingMenu === menu {
                activeTrackingMenu = nil
                stopMenuTrackingKeyMonitors()
            }
        }
    }

    private static func installSharedHandlerIfNeeded() {
        installMenuObserversIfNeeded()
        guard sharedHandler == nil else { return }
        var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                   eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                   eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ -> OSStatus in
            var id = EventHotKeyID()
            if let event {
                GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                  EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
            }
            guard let event, id.signature == 0x5655_5154,
                  let instance = QuickToolHotkey.instances[id.id]
            else { return OSStatus(eventNotHandledErr) }
            let released = GetEventKind(event) == UInt32(kEventHotKeyReleased)
            if !released, let last = QuickToolHotkey.recentMenuTriggeredIDs[id.id],
               ProcessInfo.processInfo.systemUptime - last < 0.5 {
                QuickToolHotkey.recentMenuTriggeredIDs.removeValue(forKey: id.id)
                return noErr
            }
            // Schedule on the main run loop in `.commonModes` so hotkeys still
            // fire while an NSMenu (e.g. menubar right-click context menu) or a
            // modal dialog is active in Lattice.
            let runLoop = CFRunLoopGetMain()
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { if !InputEventTap.isBlocked, QuickToolHotkey.instances[id.id] === instance { if released { instance.onRelease?() } else { instance.onPress?() } } }
            CFRunLoopWakeUp(runLoop)
            return noErr
        }, specs.count, &specs, nil, &sharedHandler)
    }
}
