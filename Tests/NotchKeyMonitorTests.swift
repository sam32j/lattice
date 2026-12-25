// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The island's production event monitor runs against plain doubles. No
/// window is shown, no native monitor is installed and no key is posted.
enum NotchKeyMonitorTests {
    struct NSEvent {
        struct ModifierFlags: OptionSet {
            let rawValue: Int
            static let command = Self(rawValue: 1)
            static let control = Self(rawValue: 2)
            static let option = Self(rawValue: 4)
            static let shift = Self(rawValue: 8)
        }
        enum EventType: UInt { case leftMouseDown = 1, rightMouseDown = 3, keyDown = 10, otherMouseDown = 25 }
        struct EventTypeMask: OptionSet {
            let rawValue: UInt64
            static let leftMouseDown = Self(rawValue: 1 << 1)
            static let rightMouseDown = Self(rawValue: 1 << 3)
            static let keyDown = Self(rawValue: 1 << 10)
            static let otherMouseDown = Self(rawValue: 1 << 25)
        }
        static let mouseLocation = CGPoint.zero
        static var handler: ((Self) -> Self?)?
        static var globalHandler: ((Self) -> Void)?
        var type = EventType.keyDown
        let window: Panel?
        let keyCode: UInt16
        var modifierFlags: ModifierFlags = []
        var charactersIgnoringModifiers: String?
        static func addGlobalMonitorForEvents(matching: EventTypeMask, handler: @escaping (Self) -> Void) -> Any? {
            globalHandler = handler
            return 2
        }
        static func addLocalMonitorForEvents(matching: EventTypeMask, handler: @escaping (Self) -> Self?) -> Any? {
            self.handler = handler
            return 1
        }
    }
    // Matches the production Quick Look shortcut contract in the generated
    // Island event-monitor fixture, where native AppKit helpers are stubbed.
    enum ScreenshotWindowLayering {
        static func isQuickLookShortcut(_ event: NSEvent) -> Bool {
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
            return flags == .command && (event.charactersIgnoringModifiers?.lowercased() == "y"
                                        || (event.charactersIgnoringModifiers == nil && event.keyCode == 16))
        }
    }
    final class Panel {
        var frame = CGRect.zero
        var firstResponder: AnyObject?
        var acceptsKeyFocus = false
        var isKeyWindow = false
        func makeKey() { isKeyWindow = true }
    }
    /// Quick Look as the island sees it: which window asked for it and where it is.
    final class ScreenshotQuickLookController {
        static let shared = ScreenshotQuickLookController()
        var owner: Panel?
        var presentationWindow: Panel?
        func isShowing(from window: Panel?) -> Bool { presentationWindow != nil && owner === window }
    }
    final class NSTextView {
        let isFieldEditor: Bool
        let delegate: AnyObject? = nil
        var composing = false
        init(isFieldEditor: Bool) { self.isFieldEditor = isFieldEditor }
        func hasMarkedText() -> Bool { composing }
    }
    final class MixerPercentNativeTextField {}
    enum PlainTextEditor { static func findBarHasKeyboard(in window: Panel?) -> Bool { false } }
    final class Host {
        func contains(_ point: CGPoint) -> Bool { false }
        func whenSettled(_ block: @escaping () -> Void) { block() }
    }
    final class AppDelegate { func isOverStatusItem(_ point: CGPoint) -> Bool { false } }
    final class Application {
        let delegate: AnyObject? = nil
        var activations = 0
        func activate(ignoringOtherApps: Bool) { activations += 1 }
    }
    static let NSApp = Application()
    enum AssistiveKeyboard { static func ownsCocoaPoint(_ point: CGPoint) -> Bool { false } }
    /// What each Escape did: the gallery toggled, Tools took it or the island closed.
    static var actions: [String] = []
    final class Launcher {
        var isEditing = false
        var editingOptionsItem: Int?
        var isVisible = false
        var notchControlsHeight: CGFloat = 0
        var visibleItems = [0, 1, 2]
        var flows: [QuickToolsSupport.GridFlow] = []
        func handlePanelKey(_ event: NSEvent, flow: QuickToolsSupport.GridFlow, isIsland: Bool = false, editingRequiresDone: Bool = false) -> NSEvent? {
            NotchKeyMonitorTests.actions.append("tools")
            flows.append(flow)
            return nil
        }
    }
    enum LatticeHubService { static let shared = Launcher() }

    class State {
        var islandConfirmationDepth = 0
        var defersHoverRevealForOutsideDismiss = false
        var eventMonitors: [Any] = []
        var clickedSinceOpening = false
        var openedByHover = false
        var hoverWork: DispatchWorkItem?
        var hoverExitMonitors = 1
        func removeHoverExitMonitors() { hoverExitMonitors = 0 }
        var showsKeyboardFocus = false
        var keepsWorkingSurface = false
        var keepsWorkingSurfaceOnOutsideClick = false
        var captureContent: Bool?
        var captureClose: (() -> Void)?
        let panel: Panel? = Panel()
        var windowHost: Host? = Host()
        var modules = NotchModule.allCases
        var selected = NotchModule.controls
        var pageLayers: [NotchModule: () -> Void] = [:]
        var detailHasPage = false
        var pinned = false
        var expanded = true
        var quickAccessEditingPopoverID: UUID?
        var peeking = false
        var showingSections = false
        var showingCommandBar = false
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                     safeAreaTop: 32, cameraWidth: 180)
        var fullWidthRow = false
        var expandedGeometry: NotchGeometry {
            var result = geometry
            result.requiresFullWidthHeader = fullWidthRow
            return result
        }
        func collapse() { NotchKeyMonitorTests.actions.append("collapse") }
        func clearCapture() { captureContent = nil; captureClose = nil }
        func openSettings() { NotchKeyMonitorTests.actions.append("settings") }
        func stepBack() { NotchKeyMonitorTests.actions.append("stepBack") }
        func toggleSections() { NotchKeyMonitorTests.actions.append("sections") }
        func select(_ module: NotchModule) { selected = module }
        func handleSectionKey(_ event: NSEvent) -> Bool { false }
        func handleScratchpadKey(_ event: NSEvent) -> Bool { false }
        func handleClipboardPasteKey(_ event: NSEvent) -> Bool { false }
        func ownsWindow(_ window: Panel?) -> Bool { window === panel }
        func pointerOverChildWindow(_ point: CGPoint) -> Bool { false }
        func hover(_ inside: Bool) {}
    }

    static func run(_ suite: TestSuite) {
        defer {
            NSEvent.handler = nil
            NSEvent.globalHandler = nil
            actions = []
            NSApp.activations = 0
        }
        NSApp.activations = 0
        let service = Service()
        service.installEventMonitors()
        let settings = NSEvent(window: service.panel, keyCode: 43,
                               modifierFlags: .command, charactersIgnoringModifiers: ",")
        suite.expect(NSEvent.handler?(settings) == nil && actions == ["settings"],
                     "Command-comma uses the Island Settings action instead of bypassing its dismissal")
        actions = []
        service.showsKeyboardFocus = false
        service.selected = .captures
        service.captureContent = true
        service.keepsWorkingSurface = true
        var closedCaptures = 0
        service.captureClose = { closedCaptures += 1 }
        let outside = NSEvent(type: .leftMouseDown, window: Panel(), keyCode: 0)
        _ = NSEvent.handler?(outside)
        suite.expect(actions == ["collapse"] && closedCaptures == 1 && service.captureContent == nil,
                     "clicking outside the Island dismisses and detaches its screenshot preview")
        actions = []
        service.captureContent = true
        service.captureClose = { closedCaptures += 1 }
        NSEvent.globalHandler?(outside)
        suite.expect(actions == ["collapse"] && closedCaptures == 2 && service.captureContent == nil,
                     "a click in another app also closes the Island capture without intercepting it")
        actions = []
        service.keepsWorkingSurfaceOnOutsideClick = true
        _ = NSEvent.handler?(outside)
        NSEvent.globalHandler?(outside)
        suite.expect(actions.isEmpty, "a dialog or menu still protects the Island from click-away dismissal")
        service.keepsWorkingSurface = false
        service.keepsWorkingSurfaceOnOutsideClick = false
        // Quick Look opened from the island: its own close button is a click in
        // a window that is not the island's.
        let quickLook = ScreenshotQuickLookController.shared
        service.openedByHover = true
        service.hoverWork = DispatchWorkItem {}
        quickLook.owner = service.windowForQuickLook()
        suite.expect(quickLook.owner === service.panel && !service.openedByHover && service.hoverWork == nil
                     && service.hoverExitMonitors == 0 && service.panel?.acceptsKeyFocus == true,
                     "an island opened by hover stays for Quick Look and can take the focus back from it")
        quickLook.presentationWindow = Panel()
        quickLook.presentationWindow?.frame = CGRect(x: -10, y: -10, width: 20, height: 20)
        _ = NSEvent.handler?(outside)
        NSEvent.globalHandler?(outside)
        suite.expect(actions.isEmpty && service.quickLookStandsBeside,
                     "clicking in Quick Look, its close button included, keeps the island it came from open")
        quickLook.presentationWindow?.frame = CGRect(x: 50, y: 50, width: 20, height: 20)
        NSEvent.globalHandler?(outside)
        suite.expect(actions == ["collapse"], "a click past both Quick Look and the island still closes the island")
        actions = []
        quickLook.presentationWindow?.frame = CGRect(x: -10, y: -10, width: 20, height: 20)
        quickLook.owner = Panel()
        _ = NSEvent.handler?(outside)
        suite.expect(actions == ["collapse"] && !service.quickLookStandsBeside,
                     "Quick Look opened from somewhere else is a click away like any other window")
        actions = []
        quickLook.owner = nil
        quickLook.presentationWindow = nil
        service.expanded = false
        suite.expect(service.windowForQuickLook() == nil, "a closed island does not own a preview opened elsewhere")
        service.expanded = true
        service.selected = .captures
        service.captureContent = true
        service.clickedSinceOpening = false
        let previewHeaderClick = NSEvent(type: .leftMouseDown, window: service.panel, keyCode: 0)
        _ = NSEvent.handler?(previewHeaderClick)
        suite.expect(actions.isEmpty && service.captureContent == true && service.clickedSinceOpening,
                     "camera-side capture navigation clicks remain inside the Island even when the native silhouette hit test lags")
        suite.expect(NSApp.activations == 1 && service.panel?.acceptsKeyFocus == true
                     && service.panel?.isKeyWindow == true,
                     "clicking a capture preview activates Lattice and allows it to receive keyboard input")
        // The Island must forward Quick Look keys to the screenshot preview
        // instead of collapsing the underlying Island first.
        actions = []
        let previewSpace = NSEvent(window: service.panel, keyCode: 49)
        let previewCommandY = NSEvent(window: service.panel, keyCode: 16,
                                    modifierFlags: .command, charactersIgnoringModifiers: "y")
        suite.expect(NSEvent.handler?(previewSpace) != nil && NSEvent.handler?(previewCommandY) != nil
                     && actions.isEmpty && service.captureContent != nil,
                     "Space and Command-Y reach the capture preview without collapsing the Island")
        service.selected = .controls
        let click = NSEvent(type: .leftMouseDown, window: service.panel, keyCode: 0)
        _ = NSEvent.handler?(click)
        suite.expect(NSApp.activations == 1,
                     "ordinary Island pages do not activate Lattice just from a pointer click")
        _ = NSEvent.handler?(NSEvent(window: Panel(), keyCode: 48))
        suite.expect(!service.showsKeyboardFocus,
                     "pointer input and keys in another window do not expose the island's automatic focus")
        let tab = NSEvent(window: service.panel, keyCode: 48)
        suite.expect(NSEvent.handler?(tab) != nil && service.showsKeyboardFocus,
                     "Tab restores visible focus and still reaches the controls for navigation")
        _ = NSEvent.handler?(click)
        suite.expect(service.showsKeyboardFocus,
                     "pointer input after keyboard navigation keeps the focused control visible")
        service.showsKeyboardFocus = false
        let backTab = NSEvent(window: service.panel, keyCode: 48, modifierFlags: .shift)
        suite.expect(NSEvent.handler?(backTab) != nil && service.showsKeyboardFocus,
                     "reverse keyboard navigation restores visible focus without consuming Shift-Tab")
        let escape = NSEvent(window: service.panel, keyCode: 53)
        // Each Escape branch, reached from a field that can hold a composing
        // input method: the gallery search, a field in a Tools utility, and
        // the Scratchpad editor.
        let destinations: [(name: String, module: NotchModule, sections: Bool,
                            field: NSTextView, action: String)] = [
            ("a Tools utility", .hub, false, NSTextView(isFieldEditor: true), "tools"),
            ("the Scratchpad editor", .scratchpad, false, NSTextView(isFieldEditor: false), "stepBack"),
        ]
        for destination in destinations {
            service.selected = destination.module
            service.showingSections = destination.sections
            service.panel?.firstResponder = destination.field
            destination.field.composing = true
            actions = []
            suite.expect(NSEvent.handler?(escape) != nil && actions.isEmpty,
                         "a composing input method keeps Esc in \(destination.name)")
            destination.field.composing = false
            actions = []
            suite.expect(NSEvent.handler?(escape) == nil && actions == ["collapse"],
                         "Esc reaches the island from \(destination.name) once composition ends")
        }
        // The Command Bar inside the island reads its own keys: Escape steps
        // back through its search, and Command-K is its actions, not the gallery.
        service.selected = .controls
        service.showingSections = false
        service.panel?.firstResponder = nil
        service.showingCommandBar = true
        actions = []
        let commandK = NSEvent(window: service.panel, keyCode: 40, modifierFlags: .command, charactersIgnoringModifiers: "k")
        suite.expect(NSEvent.handler?(escape) != nil && NSEvent.handler?(commandK) != nil && actions.isEmpty,
                     "the island hands Escape and its shortcuts to the Command Bar open inside it")
        service.showingCommandBar = false
        actions = []
        suite.expect(NSEvent.handler?(escape) == nil && actions == ["collapse"],
                     "without the bar, Escape steps back through the island again")
        service.selected = .hub
        LatticeHubService.shared.isEditing = true
        service.quickAccessEditingPopoverID = UUID()
        actions = []
        suite.expect(NSEvent.handler?(escape) == nil
                     && service.quickAccessEditingPopoverID == nil
                     && LatticeHubService.shared.isEditing
                     && actions.isEmpty,
                     "Escape closes an open Quick Access selection list before ending edit mode")
        actions = []
        suite.expect(NSEvent.handler?(escape) == nil
                     && !LatticeHubService.shared.isEditing
                     && actions.isEmpty,
                     "Escape ends Quick Access edit mode when no selection list is open without collapsing the Island")
        service.selected = .controls
        service.pageLayers[.controls] = { actions.append("layer") }
        actions = []
        suite.expect(NSEvent.handler?(escape) == nil && actions == ["layer"],
                     "Escape dismisses a nested page layer before collapsing the Island")
        service.pageLayers.removeAll()
        // With no settings button in the island, Command-Comma opens its page.
        actions = []
        let commandComma = NSEvent(window: service.panel, keyCode: 43, modifierFlags: .command,
                                   charactersIgnoringModifiers: ",")
        suite.expect(NSEvent.handler?(commandComma) == nil && actions == ["settings"],
                     "Command-Comma opens the island's settings from inside it")
        // Keep open, Settings and Collapse have no button in the row; besides
        // the secondary-click menu, VoiceOver reaches them as named actions.
        let islandSource = ((try? String(contentsOfFile: "Sources/Lattice/UI/Notch/NotchView.swift",
                                         encoding: .utf8)) ?? "")
            .filter { !$0.isWhitespace }
        suite.expect([".accessibilityAction(named:service.pinned?text.unpin:text.pin){service.pinned.toggle()}",
                      ".accessibilityAction(named:l10n.s.menuSettings){service.openSettings()}",
                      ".accessibilityAction(named:text.collapse){service.collapse()}"]
                        .allSatisfy(islandSource.contains),
                     "the open island names Keep open, Settings and Collapse as accessibility actions")
        shortcutContracts(suite, service)
        // Hub arrows follow the rail drawn by the expanded page.
        let launcher = LatticeHubService.shared
        let items = launcher.visibleItems
        defer { launcher.visibleItems = items; launcher.flows = [] }
        launcher.visibleItems = Array(0..<12)
        service.selected = .hub
        service.showingSections = false
        service.panel?.firstResponder = nil
        service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1710, height: 1112), safeAreaTop: 37.5,
                                         cameraWidth: 208, layout: .compact)
        service.fullWidthRow = true
        launcher.flows = []
        _ = NSEvent.handler?(NSEvent(window: service.panel, keyCode: 125))
        let drawn = service.expandedGeometry.toolFlow(count: 12)
        suite.expect(launcher.flows == [drawn],
                     "the Tools arrows follow the expanded page rail")
        launcher.notchControlsHeight = 66
        defer { launcher.notchControlsHeight = 0 }
        service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1710, height: 1112), safeAreaTop: 37.5,
                                         cameraWidth: 208, layout: .compact)
        launcher.flows = []
        _ = NSEvent.handler?(NSEvent(window: service.panel, keyCode: 125))
        suite.expect(launcher.flows == [.columns(rows: 2)],
                     "Hub arrows follow the two displayed rows for a large catalogue")
        launcher.visibleItems = Array(0..<8)
        launcher.flows = []
        _ = NSEvent.handler?(NSEvent(window: service.panel, keyCode: 125))
        suite.expect(launcher.flows == [.rows(columns: 4)], "eight apps navigate the two displayed rows")
        // Below eight, the rail still reserves the controls' height.
        launcher.visibleItems = Array(0..<7)
        launcher.flows = []
        _ = NSEvent.handler?(NSEvent(window: service.panel, keyCode: 125))
        suite.expect(launcher.flows == [.columns(rows: 1)],
                     "Hub arrows follow the single tile row left below two rows of controls")
    }

    /// A shortcut pressed in the open island closes it, except where text is
    /// being typed: there it moves the caret, deletes a word or types an accent.
    private static func shortcutContracts(_ suite: TestSuite, _ service: Service) {
        func press(_ key: UInt16, _ modifiers: NSEvent.ModifierFlags, _ characters: String? = nil) -> Bool {
            actions = []
            let event = NSEvent(window: service.panel, keyCode: key, modifierFlags: modifiers,
                                charactersIgnoringModifiers: characters)
            _ = NSEvent.handler?(event)
            return actions.contains("collapse")
        }
        // Left arrow, Delete, B, E and Space.
        let typing: [(UInt16, NSEvent.ModifierFlags)] = [
            (123, .command), (123, .option), (51, .option), (51, .command), (11, .command), (14, .option),
            (14, .control), (49, .option), (49, .control),
        ]
        service.showingSections = false
        service.showingCommandBar = false
        service.panel?.firstResponder = nil
        service.selected = .controls
        suite.expect(typing.allSatisfy { press($0.0, $0.1) },
                     "a shortcut closes an island page nobody is typing on")
        for module in [NotchModule.controls, .hub, .clipboard, .videoDownloader] {
            for fieldEditor in [true, false] {
                service.selected = module
                service.panel?.firstResponder = NSTextView(isFieldEditor: fieldEditor)
                suite.expect(!typing.contains { press($0.0, $0.1) },
                             "no shortcut closes \(module.rawValue) while its text has the keyboard")
            }
        }
        service.panel?.firstResponder = nil
        for module in [NotchModule.scratchpad, .snippets] {
            service.selected = module
            suite.expect(!typing.contains { press($0.0, $0.1) },
                         "no shortcut closes \(module.rawValue), whatever has the keyboard")
            actions = []
            NSEvent.globalHandler?(NSEvent(window: nil, keyCode: 8, modifierFlags: .command, charactersIgnoringModifiers: "c"))
            suite.expect(actions.isEmpty, "copying in another app leaves \(module.rawValue) open")
        }
        suite.expect(press(13, .command, "w"), "Command-W still closes the island from a page for writing")
        service.showingSections = true
        suite.expect(press(123, .command), "the sections over a page for writing close like anywhere else")
        service.showingSections = false
        service.selected = .controls
        actions = []
        NSEvent.globalHandler?(NSEvent(window: nil, keyCode: 8, modifierFlags: .command, charactersIgnoringModifiers: "c"))
        suite.expect(actions == ["collapse"], "a shortcut in another app closes any other page")
        actions = []
    }
}
