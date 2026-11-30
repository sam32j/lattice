// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Carbon.HIToolbox

extension LatticeHubService {
    func handlePanelKey(_ event: NSEvent,
                        flow: QuickToolsSupport.GridFlow = .rows(columns: LatticeHubService.columns),
                        isIsland: Bool = false,
                        editingRequiresDone: Bool = false) -> NSEvent? {
        if editingRequiresDone && isEditing,
           event.keyCode == UInt16(kVK_Escape) { return nil }
        if event.keyCode == UInt16(kVK_Escape) {
            if (event.window?.firstResponder as? NSTextView)?.hasMarkedText() == true { return event }
            if stayAwakeOptionsPresented {
                stayAwakeOptionsPresented = false
            } else if activeUtility == .deviceControls,
                      DeviceControlsNavigationState.shared.currentSubpage == .appVolumes {
                DeviceControlsNavigationState.shared.currentSubpage = .main
            } else if activeUtility == .system,
                      SystemNavigationState.shared.selectedMetric != nil {
                // Exiting a running speed test must cancel its network work;
                // the user should return to the Network detail, not Home.
                if SystemNavigationState.shared.selectedMetric == .network && SpeedTest.shared.isRunning {
                    SpeedTest.shared.cancel()
                } else {
                    SystemNavigationState.shared.reset()
                }
            } else if activeUtility != nil {
                if activeUtility == .deviceControls {
                    DeviceControlsNavigationState.shared.resetSubpage()
                }
                if activeUtility == .system {
                    SystemNavigationState.shared.reset()
                }
                closeUtility()
            } else if editingOptionsItem != nil {
                editingOptionsItem = nil
            } else if isEditing {
                isEditing = false
            } else {
                hide()
            }
            return nil
        }
        if event.modifierFlags.contains(.command), Int(event.keyCode) == kVK_ANSI_W {
            hide()
            return nil
        }
        if event.modifierFlags.contains(.command), Int(event.keyCode) == kVK_ANSI_Comma {
            hide()
            openSettings()
            return nil
        }
        let shortcutModifiers = event.modifierFlags.intersection([.command, .control, .option])
        if !shortcutModifiers.isEmpty {
            let key = Int(event.keyCode)
            let isTextEditing = key == kVK_ANSI_C || key == kVK_ANSI_V || key == kVK_ANSI_X
                || key == kVK_ANSI_A || key == kVK_ANSI_Z
            let isInsideTextField = (event.window?.firstResponder as? NSTextView) != nil
            if event.keyCode == UInt16(kVK_Space) || (!isInsideTextField && !isTextEditing && key != kVK_ANSI_Comma && key != kVK_ANSI_W) {
                if !effectivelyPinned { hide() }
                return event
            }
        }
        if stayAwakeOptionsPresented { return event }
        guard !isEditing, activeUtility == nil else { return event }

        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])

        // Tab and Shift-Tab navigate sequentially through available tools
        if Int(event.keyCode) == kVK_Tab, modifiers.isEmpty || modifiers == .shift {
            advanceSelection(backwards: modifiers == .shift)
            return nil
        }

        guard modifiers.isEmpty else { return event }
        switch Int(event.keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space:
            activateSelection()
            return nil
        case kVK_LeftArrow:
            moveSelection(.left, flow: flow, isIsland: isIsland)
            return nil
        case kVK_RightArrow:
            moveSelection(.right, flow: flow, isIsland: isIsland)
            return nil
        case kVK_UpArrow:
            moveSelection(.up, flow: flow, isIsland: isIsland)
            return nil
        case kVK_DownArrow:
            moveSelection(.down, flow: flow, isIsland: isIsland)
            return nil
        case kVK_Delete:
            clearTypeahead()
            return nil
        default:
            if let chars = event.characters, !chars.isEmpty,
               chars.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) {
                if handleTypeahead(chars) {
                    return nil
                }
            }
            return event
        }
    }

    func installMonitors(for panel: NSPanel) {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible else { return event }

            let shortcutModifiers = event.modifierFlags.intersection([.command, .control, .option])
            if !shortcutModifiers.isEmpty {
                let key = Int(event.keyCode)
                let isTextEditing = key == kVK_ANSI_C || key == kVK_ANSI_V || key == kVK_ANSI_X
                    || key == kVK_ANSI_A || key == kVK_ANSI_Z
                let isInsideTextField = (event.window?.firstResponder as? NSTextView) != nil
                if event.keyCode == UInt16(kVK_Space) || (!isInsideTextField && !isTextEditing && key != kVK_ANSI_Comma && key != kVK_ANSI_W) {
                    if !self.effectivelyPinned { self.hide() }
                    return event
                }
            }

            guard event.window === panel, panel.isKeyWindow else { return event }
            return self.handlePanelKey(event)
        }
        let mouseEvents: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseEvents) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible, !self.effectivelyPinned else { return event }
            if event.window !== panel, !Self.mouseIsInside(panel) {
                self.hide()
            }
            return event
        }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseEvents) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible, !self.effectivelyPinned else { return }
            if event.windowNumber != panel.windowNumber,
               !Self.mouseIsInside(panel),
               !AssistiveKeyboard.ownsCocoaPoint(NSEvent.mouseLocation) {
                self.hide()
            }
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.effectivelyPinned else { return }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option])
            guard !modifiers.isEmpty else { return }
            if self.panel?.isVisible == true {
                self.hide()
            }
        }
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, !self.effectivelyPinned, !self.inRestoreGrace, self.panel?.isVisible == true else { return }
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == AssistiveKeyboard.bundleID { return }
            self.hide()
        }
        otherKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self, weak panel] notification in
            guard let self, let panel, !self.effectivelyPinned, !self.inRestoreGrace, panel.isVisible else { return }
            if self.stayAwakeOptionsPresented { return }
            if let window = notification.object as? NSWindow,
               window !== panel,
               Self.shouldDismissWhenOtherWindowBecomesKey(window, relativeTo: panel) {
                self.hide()
            }
        }
        // A dragged HUD may cross to a shorter display without reopening.
        // Update only on a display transition, never on each resize frame.
        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeScreenNotification,
            object: panel,
            queue: .main
        ) { [weak self, weak panel] _ in
            guard let self, let panel, panel.isVisible else { return }
            let visible = panel.screen?.visibleFrame ?? NSScreen.pointerVisibleFrame
            self.setFloatingPanelHeightBudget(max(100, visible.height - 32))
            panel.contentViewController?.view.layoutSubtreeIfNeeded()
            let fitted = panel.contentViewController?.view.fittingSize ?? panel.frame.size
            self.updatePanelSize(fitted)
        }
        spaceChangeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, !self.effectivelyPinned, self.panel?.isVisible == true else { return }
            self.hide()
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != ProcessInfo.processInfo.processIdentifier
            else { return }
            self.previousApp = app
            if !self.effectivelyPinned, !self.inRestoreGrace, self.panel?.isVisible == true {
                self.hide()
            }
        }
        let screen = panel.screen?.frame ?? NSScreen.main?.frame ?? .zero
        let mcTimer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, !self.effectivelyPinned, self.panel?.isVisible == true else { return }
            if NotchFrameProbe.overviewIsVisible(on: screen) {
                self.hide()
            }
        }
        RunLoop.main.add(mcTimer, forMode: .common)
        self.missionControlTimer = mcTimer
    }

    func removeMonitors() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor); self.localClickMonitor = nil }
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor); self.outsideClickMonitor = nil }
        if let globalKeyMonitor { NSEvent.removeMonitor(globalKeyMonitor); self.globalKeyMonitor = nil }
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
            self.activationObserver = nil
        }
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
        if let otherKeyObserver {
            NotificationCenter.default.removeObserver(otherKeyObserver)
            self.otherKeyObserver = nil
        }
        if let spaceChangeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceChangeObserver)
            self.spaceChangeObserver = nil
        }
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
            self.screenChangeObserver = nil
        }
        missionControlTimer?.invalidate()
        missionControlTimer = nil
    }

    /// Child sheets/popups and AppKit text-input/IME helper windows should not
    /// dismiss an active floating Hub when a search field inside it takes focus.
    static func shouldDismissWhenOtherWindowBecomesKey(_ window: NSWindow, relativeTo panel: NSPanel) -> Bool {
        guard window !== panel, window.isVisible else { return false }
        if window.parent === panel || panel.attachedSheet === window { return false }
        if panel.childWindows?.contains(where: { $0 === window }) == true { return false }
        let name = window.className
        for token in ["StatusBar", "Popup", "Menu", "Tooltip", "Cursor", "Candidate", "IMK", "TUINS", "Keyboard"] {
            if name.contains(token) { return false }
        }
        return true
    }

    static func mouseIsInside(_ panel: NSPanel) -> Bool {
        panel.frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation)
    }

    static func digitIndex(for keyCode: UInt16) -> Int? {
        switch Int(keyCode) {
        case kVK_ANSI_1, kVK_ANSI_Keypad1: return 0
        case kVK_ANSI_2, kVK_ANSI_Keypad2: return 1
        case kVK_ANSI_3, kVK_ANSI_Keypad3: return 2
        case kVK_ANSI_4, kVK_ANSI_Keypad4: return 3
        case kVK_ANSI_5, kVK_ANSI_Keypad5: return 4
        case kVK_ANSI_6, kVK_ANSI_Keypad6: return 5
        case kVK_ANSI_7, kVK_ANSI_Keypad7: return 6
        case kVK_ANSI_8, kVK_ANSI_Keypad8: return 7
        case kVK_ANSI_9, kVK_ANSI_Keypad9: return 8
        default: return nil
        }
    }
}
