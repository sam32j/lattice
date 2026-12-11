// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices

/// The system's own island on a display whose camera sits in a capsule. The
/// menu bar shows live activities there, such as Now Playing, and lists each
/// to accessibility as an element of subrole `AXLiveActivity`, compact or
/// expanded. Geometry only: no titles are read, and reads run off the main
/// thread with a short deadline.
final class NotchSystemIslandMonitor {
    static let liveActivitySubrole = "AXLiveActivity"
    static let menuBarAgent = "com.apple.MenuBarAgent"

    /// Where the system's island shows a live activity, in screen
    /// coordinates; nil while it shows none.
    private(set) var frame: CGRect?
    var onChange: ((CGRect?) -> Void)?

    private var timer: Timer?
    private var timerInterval: TimeInterval = 0
    private var reading = false
    private var pendingRead = false
    private var axObserver: AXObserver?
    private var observedPID: pid_t = 0
    private var observedChildCount = -1
    private var observedWindowCount = -1
    private var burstWork: [DispatchWorkItem] = []
    /// Reads in a row that found nothing. The island can drop its element
    /// for a moment as it changes shape, so it counts as idle only after
    /// two, rather than sending the island beside it back and forth.
    private var misses = 0
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.systemIsland", qos: .utility)

    var isRunning: Bool { timer != nil }

    private var desiredPollInterval: TimeInterval {
        if axObserver == nil || frame != nil { return 0.5 }
        return 1.5
    }

    deinit {
        timer?.invalidate()
        cancelBurst()
        teardownObserver()
    }

    func start() {
        guard timer == nil else { return }
        ensureObserver()
        scheduleTimer()
        read()
    }

    private func scheduleTimer() {
        let interval = desiredPollInterval
        guard timer == nil || timerInterval != interval else { return }
        timer?.invalidate()
        timerInterval = interval
        // Low-frequency fallback safety net alongside live AXObserver
        // notifications and `poke()` bursts from MenuBarAgent / playback.
        let created = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.ensureObserver()
            self?.read()
        }
        created.tolerance = interval * 0.2
        timer = created
        RunLoop.main.add(created, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        timerInterval = 0
        cancelBurst()
        teardownObserver()
        pendingRead = false
        misses = 0
        guard frame != nil else { return }
        frame = nil
        onChange?(nil)
    }

    /// Triggers an immediate check plus a short follow-up burst when a live
    /// activity event (such as Now Playing or an AX notification from
    /// `MenuBarAgent`) indicates the system's island is appearing or resizing.
    func poke() {
        guard timer != nil else { return }
        read(immediate: true)
        cancelBurst()
        for delay in [0.04, 0.12, 0.25, 0.45] {
            let work = DispatchWorkItem { [weak self] in self?.read(immediate: true) }
            burstWork.append(work)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    private func cancelBurst() {
        burstWork.forEach { $0.cancel() }
        burstWork.removeAll()
    }

    private static let observedNotifications: [String] = [
        kAXWindowCreatedNotification,
        kAXUIElementDestroyedNotification,
        kAXCreatedNotification,
        kAXMovedNotification,
        kAXResizedNotification,
        kAXLayoutChangedNotification,
        kAXApplicationShownNotification,
        "AXChildrenChanged"
    ]

    private func ensureObserver() {
        // Fast liveness check when already observing MenuBarAgent: avoids
        // LaunchServices IPC (`runningApplications(withBundleIdentifier:)`) on
        // every fallback tick.
        if axObserver != nil, observedPID > 0, kill(observedPID, 0) == 0 {
            return
        }
        guard AXIsProcessTrusted(),
              let agent = NSRunningApplication.runningApplications(withBundleIdentifier: Self.menuBarAgent).first else {
            teardownObserver()
            if timer != nil { scheduleTimer() }
            return
        }
        let pid = agent.processIdentifier
        guard pid != observedPID || axObserver == nil else { return }
        teardownObserver()
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let monitor = Unmanaged<NotchSystemIslandMonitor>.fromOpaque(refcon).takeUnretainedValue()
            DispatchQueue.main.async { monitor.poke() }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let observer = created else { return }
        let app = AXUIElementCreateApplication(pid)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in Self.observedNotifications {
            AXObserverAddNotification(observer, app, name as CFString, context)
        }
        attachWindowObservers(observer: observer, app: app, context: context)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        axObserver = observer
        observedPID = pid
        if timer != nil { scheduleTimer() }
    }

    private func attachWindowObservers(observer: AXObserver, app: AXUIElement, context: UnsafeMutableRawPointer) {
        let windows = Self.elements(app, kAXWindowsAttribute)
        var childCount = 0
        for window in windows {
            for name in Self.observedNotifications {
                AXObserverAddNotification(observer, window, name as CFString, context)
            }
            let children = Self.elements(window, kAXChildrenAttribute)
            childCount += children.count
            for child in children {
                for name in Self.observedNotifications {
                    AXObserverAddNotification(observer, child, name as CFString, context)
                }
            }
        }
        observedWindowCount = windows.count
        observedChildCount = childCount
    }

    private func refreshChildObserversIfNeeded(windowCount: Int, childCount: Int) {
        guard let observer = axObserver, observedPID > 0,
              windowCount != observedWindowCount || childCount != observedChildCount else { return }
        let app = AXUIElementCreateApplication(observedPID)
        let context = Unmanaged.passUnretained(self).toOpaque()
        attachWindowObservers(observer: observer, app: app, context: context)
    }

    private func teardownObserver() {
        if let observer = axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        axObserver = nil
        observedPID = 0
        observedWindowCount = -1
        observedChildCount = -1
    }

    private func read(immediate: Bool = false) {
        guard timer != nil else { return }
        if reading {
            if immediate { pendingRead = true }
            return
        }
        reading = true
        pendingRead = false
        let primaryFrame = NSScreen.screens.first?.frame ?? .zero
        let cachedPID = observedPID
        queue.async { [weak self] in
            let snapshot = Self.liveActivitySnapshot(primaryFrame: primaryFrame, pid: cachedPID)
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                guard self.timer != nil else {
                    self.pendingRead = false
                    return
                }
                self.refreshChildObserversIfNeeded(windowCount: snapshot.windowCount, childCount: snapshot.childCount)
                self.apply(snapshot.frame)
                self.scheduleTimer()
                if self.pendingRead {
                    self.pendingRead = false
                    self.read()
                }
            }
        }
    }

    /// Takes one reading, as `read` does once it arrives.
    func apply(_ found: CGRect?) {
        if let found {
            misses = 0
            guard frame != found else { return }
            frame = found
            onChange?(found)
        } else {
            misses += 1
            guard frame != nil, misses >= 2 else { return }
            frame = nil
            onChange?(nil)
        }
    }

    private struct LiveActivitySnapshot {
        let frame: CGRect?
        let windowCount: Int
        let childCount: Int
    }

    /// Every live activity and transient system island banner the menu bar
    /// lists, as one frame in screen coordinates, or nil when none is active.
    static func liveActivityFrame(primaryTop: CGFloat, pid cachedPID: pid_t = 0) -> CGRect? {
        let primaryFrame = CGRect(x: 0, y: 0, width: 0, height: primaryTop)
        return liveActivitySnapshot(primaryFrame: primaryFrame, pid: cachedPID).frame
    }

    private static func liveActivitySnapshot(primaryFrame: CGRect, pid cachedPID: pid_t = 0) -> LiveActivitySnapshot {
        guard AXIsProcessTrusted() else { return LiveActivitySnapshot(frame: nil, windowCount: 0, childCount: 0) }
        let pid: pid_t
        if cachedPID > 0, kill(cachedPID, 0) == 0 {
            pid = cachedPID
        } else if let agent = NSRunningApplication.runningApplications(withBundleIdentifier: menuBarAgent).first {
            pid = agent.processIdentifier
        } else {
            return LiveActivitySnapshot(frame: nil, windowCount: 0, childCount: 0)
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var frames: [CGRect] = []
        let windows = elements(app, kAXWindowsAttribute)
        var childCount = 0
        for window in windows {
            let windowSubrole = string(window, kAXSubroleAttribute)
            let children = elements(window, kAXChildrenAttribute)
            childCount += children.count
            for child in children {
                let subrole = string(child, kAXSubroleAttribute)
                if subrole == liveActivitySubrole {
                    if let frame = frame(child) { frames.append(frame) }
                } else if let frame = frame(child),
                          isIslandOverlayElement(frame: frame, windowSubrole: windowSubrole, primaryFrame: primaryFrame) {
                    frames.append(frame)
                }
            }
        }
        return LiveActivitySnapshot(frame: union(frames, primaryTop: primaryFrame.maxY),
                                    windowCount: windows.count, childCount: childCount)
    }

    /// Transient system island banners (such as Focus / Do Not Disturb toggles
    /// while Camera is already active) sit in `MenuBarAgent`'s non-dialog
    /// overlay window near the top centre, even when macOS does not tag them
    /// with `AXLiveActivity`. Right-side status items live in `AXDialog`
    /// windows and are excluded here.
    static func isIslandOverlayElement(frame: CGRect, windowSubrole: String?, primaryFrame: CGRect) -> Bool {
        guard windowSubrole != kAXDialogSubrole,
              primaryFrame.width > 0,
              frame.width > 0, frame.width < primaryFrame.width * 0.7,
              frame.height > 0, frame.height <= 360,
              frame.minY >= 0, frame.minY < 45 else { return false }
        return abs(frame.midX - primaryFrame.midX) < primaryFrame.width * 0.35
    }

    /// Accessibility frames run down from the top of the primary display.
    static func union(_ frames: [CGRect], primaryTop: CGFloat) -> CGRect? {
        let valid = frames.filter { $0.width > 0 && $0.height > 0 && $0.minX.isFinite && $0.minY.isFinite }
        guard let first = valid.first else { return nil }
        let box = valid.dropFirst().reduce(first) { $0.union($1) }
        return CGRect(x: box.minX, y: primaryTop - box.maxY, width: box.width, height: box.height)
    }

    private static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: point, size: extent)
    }
}
