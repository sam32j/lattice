// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import Carbon.HIToolbox

/// The generated members are the real tile model, activation method and icon
/// methods. Only their environment is replaced: no windows, taps or capture.
enum LatticeHubContract {
    static var events: [String] = []
    static var lastWatcherOrigin: CapturePresentationRouting.Origin?
    static var cameraInNotch = false
    enum NSSound {
        static var beeps = 0
        static func beep() { beeps += 1 }
    }
    enum ReviewDefaults { static var current: UserDefaults! }
    enum LatticeHubService { static let columns = 3 }
    struct NSEvent {
        struct ModifierFlags: OptionSet {
            let rawValue: Int
            static let command = Self(rawValue: 1)
            static let control = Self(rawValue: 2)
            static let option = Self(rawValue: 4)
            static let shift = Self(rawValue: 8)
        }
        let keyCode: UInt16
        var modifierFlags: ModifierFlags = []
        var window: Window?
        var characters: String? = nil
    }
    final class Window { var firstResponder: AnyObject? }
    final class NSTextView {
        var composing = false
        func hasMarkedText() -> Bool { composing }
    }

    struct State {
        var isRecording = false
    }

    struct Deadline {
        let delay: Double
        static func now() -> Deadline { Deadline(delay: 0) }
        static func + (lhs: Deadline, rhs: Double) -> Deadline { Deadline(delay: lhs.delay + rhs) }
    }

    final class Queue {
        var jobs: [(Deadline, () -> Void)] = []
        func asyncAfter(deadline: Deadline, execute: @escaping () -> Void) {
            jobs.append((deadline, execute))
        }
        func drain() {
            let pending = jobs
            jobs.removeAll()
            pending.forEach { $0.1() }
        }
    }

    enum DispatchQueue { static let main = Queue() }
    struct Spy {
        let name: String
        func toggle() { events.append(name + ".toggle") }
        func capture() { events.append(name + ".capture") }
        func show() { events.append(name + ".show") }
        func show(origin: CapturePresentationRouting.Origin) { show() }
        func showInNotchIfEnabled() -> Bool {
            guard name == "camera", cameraInNotch else { return false }
            events.append("camera.notch")
            return true
        }
        func showHistoryWindow() { events.append(name + ".showHistoryWindow") }
        func summon(origin: CapturePresentationRouting.Origin) { events.append(name + ".summon") }
        func activate() { events.append(name + ".activate") }
        func open(_ module: NotchModule) { events.append(name + ".open" + module.rawValue.capitalized) }
        func perform(_ action: () -> Void) { action() }
        func captureForWatcher(fromShortcut: Bool = false,
                               origin: CapturePresentationRouting.Origin = .external) {
            LatticeHubContract.lastWatcherOrigin = origin
            events.append(name + ".captureForWatcher")
        }
    }
    enum NotchModule: String { case agents, watch, system }
    enum ScreenWatcherSupport {
        static var destinationOverride: CapturePresentationRouting.Destination = .dynamicIsland
        static func destination(origin: CapturePresentationRouting.Origin) -> CapturePresentationRouting.Destination {
            destinationOverride
        }
    }
    enum NotchService { static let shared = Spy(name: "notch") }
    enum ScreenCaptureService { static let shared = Spy(name: "capture") }
    enum StayAwakeManager { static let shared = Spy(name: "keepAwake") }
    enum MicMuteService { static let shared = Spy(name: "micMute") }
    enum ScreenshotService { static let shared = Spy(name: "screenshot") }
    enum ScreenRecorderService { static let shared = Spy(name: "recorder") }
    enum CameraPreviewService { static let shared = Spy(name: "camera") }
    enum ScratchpadService { static let shared = Spy(name: "scratchpad") }
    enum ClipboardHistoryService { static let shared = Spy(name: "clipboard") }
    enum FileCacheService { static let shared = Spy(name: "shelf") }
    enum SnippetLibraryService { static let shared = Spy(name: "snippets") }
    enum CleaningModeManager { static let shared = Spy(name: "cleaning") }

    static func run(_ suite: TestSuite) {
        let domain = "io.github.sam32j.lattice.tests.quick-launcher-presentation"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        ReviewDefaults.current = defaults
        defer {
            ReviewDefaults.current = nil
            defaults.removePersistentDomain(forName: domain)
        }
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        for key in [DefaultsKey.shelfEnabled, DefaultsKey.clipboardHistoryEnabled, DefaultsKey.urlCleanerEnabled, DefaultsKey.textSnippetsEnabled, DefaultsKey.videoDownloaderEnabled] { defaults.set(true, forKey: key) }
        defaults.set(true, forKey: DefaultsKey.microphoneLevelControlEnabled)
        defaults.set(false, forKey: DefaultsKey.cleaningModeShortcutEnabled)
        cameraInNotch = false
        let cases: [(LatticeHubItem, AppFeature, String?, Double?)] = [
            (.screenshot, .screenshot, "screenshot.capture", 0.15),
            (.screenRecorder, .screenRecorder, "recorder.toggle", 0.15),
            (.scratchpad, .scratchpad, "scratchpad.show", 0.15),
            (.clipboard, .clipboardHistory, "clipboard.showHistoryWindow", 0.1),
            (.windowLayout, .windowLayout, nil, nil),
            (.media, .mediaTools, nil, nil),
            (.urlCleaner, .urlCleaner, nil, nil),
            (.appManager, .diskImageInstaller, nil, nil),
            (.cleaner, .cleaner, nil, nil),
            (.shelf, .shelf, "shelf.summon", 0.15),
            (.textSnippets, .textSnippets, "snippets.show", 0.15),
            (.killProcess, .killProcess, nil, nil),
            (.wallpaper, .wallpaper, nil, nil),
            (.videoDownloader, .videoDownloader, nil, nil),
            (.recentCaptures, .screenshot, "recentCaptures.showHistoryWindow", nil),
            (.deviceControls, .mixer, nil, nil),
            (.aiUsage, .notchAgents, nil, nil),
            (.watch, .notchWatch, "notch.openWatch", 0.1),
            (.system, .monitorCPU, nil, nil),
        ]
        suite.expect(Set(cases.map { $0.0 }) == Set(LatticeHubItem.allCases),
                     "every launcher tile has an activation contract")
        for (item, feature, action, delay) in cases {
            events.removeAll()
            DispatchQueue.main.jobs.removeAll()
            let launcher = Launcher()
            launcher.isVisible = true
            launcher.run(item)
            suite.expect(item.feature == feature, "\(item) follows its own feature switch")
            if let delay, let action {
                suite.expect(events == ["hide"] && launcher.activeUtility == nil,
                             "\(item) dismisses the launcher before any external action")
                suite.expect(DispatchQueue.main.jobs.count == 1
                             && DispatchQueue.main.jobs.first?.0.delay == delay,
                             "\(item) schedules exactly one action after dismissal")
                DispatchQueue.main.drain()
                suite.expect(events == ["hide", action], "\(item) executes the intended action exactly once")
            } else if let action {
                suite.expect(events == [action] && DispatchQueue.main.jobs.isEmpty
                             && launcher.activeUtility == nil,
                             "\(item) toggles immediately without dismissing or opening a utility")
            } else {
                suite.expect(events.isEmpty && DispatchQueue.main.jobs.isEmpty
                             && launcher.activeUtility == item,
                             "\(item) opens its utility inside the launcher")
            }
            events.removeAll()
            launcher.isEditing = true
            launcher.activeUtility = nil
            launcher.run(item)
            DispatchQueue.main.drain()
            suite.expect(events.isEmpty && launcher.activeUtility == nil,
                         "editing \(item) never activates it")
        }
        for (item, action) in [(LatticeHubItem.scratchpad, "scratchpad.show"), (.clipboard, "clipboard.showHistoryWindow"),
                               (.textSnippets, "snippets.show"), (.watch, "notch.openWatch")] {
            events.removeAll()
            DispatchQueue.main.jobs.removeAll()
            Launcher().run(item)
            suite.expect(events == ["hide", action] && DispatchQueue.main.jobs.isEmpty,
                         "\(item) opens from the island at once, with no Hub window to wait for")
        }
        events.removeAll()
        DispatchQueue.main.jobs.removeAll()
        lastWatcherOrigin = nil
        ScreenWatcherSupport.destinationOverride = .floatingWindow
        let floatingWatchLauncher = Launcher()
        floatingWatchLauncher.isVisible = true
        floatingWatchLauncher.run(.watch)
        DispatchQueue.main.drain()
        suite.expect(events == ["hide", "capture.captureForWatcher"] && lastWatcherOrigin == .external,
                     "launching Watch from the floating Hub starts selection directly and routes via .external (Open Lattice in)")
        ScreenWatcherSupport.destinationOverride = .dynamicIsland
        events.removeAll()
        DispatchQueue.main.jobs.removeAll()
        suite.expect(!LatticeHubItem.allCases.contains { $0.rawValue == "cameraPreview" },
                     "Camera Preview belongs to quick controls rather than workflow tiles")
        var tile = Tile()
        suite.expect(tile.icon(for: .screenRecorder) == "record.circle",
                     "an idle recording tile offers recording")
        tile.recorder.isRecording = true
        suite.expect(tile.icon(for: .screenRecorder) == "stop.circle",
                     "an active recording tile offers stopping")
        suite.expect(LatticeHubItem.allCases.allSatisfy { !tile.icon(for: $0).isEmpty },
                     "every tile has an icon")
        presentationContracts(suite)
        compositionContracts(suite)
        shortcutContracts(suite)
        railContracts(suite)
        typeaheadContracts(suite)
    }

    private static func presentationContracts(_ suite: TestSuite) {
        let launcher = Launcher()
        let oldPresentation = launcher.presentationID
        launcher.isEditing = true
        launcher.editingOptionsItem = .clipboard
        launcher.prepareForPresentation()
        suite.expect(launcher.presentationID != oldPresentation && !launcher.isEditing
                     && launcher.editingOptionsItem == nil && launcher.selectedIndex == nil,
                     "a new presentation resets edit controls and clears initial tile selection")
        events.removeAll()
        let enter = NSEvent(keyCode: UInt16(kVK_Return))
        suite.expect(launcher.handlePanelKey(enter) == nil && events.isEmpty,
                     "Return does not activate anything when no tile is selected")
        let down = NSEvent(keyCode: UInt16(kVK_DownArrow))
        suite.expect(launcher.handlePanelKey(down) == nil && launcher.selectedIndex == 0,
                     "navigating with arrow keys selects the first tile")
        suite.expect(launcher.handlePanelKey(enter) == nil && events == ["hide"],
                     "Return activates the selected item")
        DispatchQueue.main.drain()
        suite.expect(events == ["hide", "screenshot.capture"], "the first item executes its action")
        events.removeAll()
        DispatchQueue.main.jobs.removeAll()
        launcher.prepareForPresentation()
        let tab = NSEvent(keyCode: UInt16(kVK_Tab))
        suite.expect(launcher.handlePanelKey(tab) == nil && launcher.selectedIndex == 0,
                     "Tab selects the first item when unselected")
        suite.expect(launcher.handlePanelKey(tab) == nil && launcher.selectedIndex == 1,
                     "Tab advances to the second item")
        let space = NSEvent(keyCode: UInt16(kVK_Space))
        suite.expect(launcher.handlePanelKey(space) == nil && events == ["hide"],
                     "Space activates the selected item")
        DispatchQueue.main.drain()
        events.removeAll()
        DispatchQueue.main.jobs.removeAll()
        suite.expect(launcher.handlePanelKey(NSEvent(keyCode: UInt16(kVK_ANSI_Keypad1))) != nil
                     && events.isEmpty,
                     "numeric keys no longer activate items directly")
        for item in [LatticeHubItem.urlCleaner, .appManager, .media] {
            launcher.activeUtility = item
            launcher.prepareForPresentation()
            suite.expect(launcher.activeUtility == item,
                         "reopening preserves the working utility while its feature remains installed")
            // The App Manager tile leaves only once every module behind it is off.
            let keys = item == .urlCleaner ? [DefaultsKey.urlCleanerEnabled]
                : item == .appManager ? ([.diskImageInstaller, .appUpdates, .uninstaller, .homebrew] as [AppFeature]).map(\.availabilityKey)
                : [item.feature.availabilityKey]
            for key in keys { ReviewDefaults.current.set(false, forKey: key) }
            launcher.editingOptionsItem = item
            launcher.refreshAvailability()
            suite.expect(launcher.activeUtility == nil && launcher.editingOptionsItem == nil,
                         "removing a feature clears both its hosted utility and its edit options")
            launcher.activeUtility = item
            launcher.prepareForPresentation()
            suite.expect(launcher.activeUtility == nil,
                         "a utility removed while the island was closed cannot return on reopening")
            events.removeAll()
            launcher.run(item)
            suite.expect(launcher.activeUtility == nil && events.isEmpty,
                         "a stale tile action cannot activate a removed feature")
            for key in keys { ReviewDefaults.current.set(true, forKey: key) }
        }
        launcher.candidates = []
        launcher.prepareForPresentation()
        events.removeAll()
        suite.expect(launcher.selectedIndex == nil && launcher.handlePanelKey(enter) == nil && events.isEmpty,
                     "an empty launcher has no imaginary initial action")
    }

    /// Each Esc step, reached while a utility's field holds an input method
    /// that is still composing: none may take the key from it.
    private static func compositionContracts(_ suite: TestSuite) {
        let field = NSTextView()
        let window = Window()
        window.firstResponder = field
        let escape = NSEvent(keyCode: UInt16(kVK_Escape), window: window)
        let steps: [(name: String, open: (Launcher) -> Void, closed: (Launcher) -> Bool)] = [
            ("the hosted utility", { $0.activeUtility = .appManager }, { $0.activeUtility == nil }),
            ("the options card", { $0.isEditing = true; $0.editingOptionsItem = .clipboard },
             { $0.editingOptionsItem == nil && $0.isEditing }),
            ("edit mode", { $0.isEditing = true }, { !$0.isEditing }),
            ("the launcher", { _ in }, { _ in events == ["hide"] }),
        ]
        for step in steps {
            let launcher = Launcher()
            step.open(launcher)
            events.removeAll()
            field.composing = true
            suite.expect(launcher.handlePanelKey(escape) != nil && !step.closed(launcher) && events.isEmpty,
                         "a composing input method keeps Esc from closing \(step.name)")
            field.composing = false
            suite.expect(launcher.handlePanelKey(escape) == nil && step.closed(launcher),
                         "Esc closes \(step.name) once composition ends")
        }
    }

    /// A shortcut closes the floating Hub, but never while text is typed in it.
    private static func shortcutContracts(_ suite: TestSuite) {
        let launcher = Launcher()
        launcher.prepareForPresentation()
        let window = Window()
        let keys: [NSEvent] = [
            NSEvent(keyCode: UInt16(kVK_LeftArrow), modifierFlags: .command, window: window),
            NSEvent(keyCode: UInt16(kVK_Delete), modifierFlags: .option, window: window),
            NSEvent(keyCode: UInt16(kVK_Space), modifierFlags: .option, window: window),
            NSEvent(keyCode: UInt16(kVK_ANSI_E), modifierFlags: .control, window: window),
        ]
        func closes(_ event: NSEvent) -> Bool {
            events.removeAll()
            return launcher.handlePanelKey(event) != nil && events == ["hide"]
        }
        suite.expect(keys.allSatisfy(closes), "a shortcut closes the Hub while nobody is typing in it")
        window.firstResponder = NSTextView()
        suite.expect(!keys.contains(where: closes), "no shortcut closes the Hub while its text has the keyboard")
        window.firstResponder = nil
        launcher.activeUtility = .textSnippets
        suite.expect(!keys.contains(where: closes), "no shortcut closes the Hub's snippets page")
        events.removeAll()
    }

    /// Hover and the arrows both select, but only the arrows move the
    /// island's rail: scrolling to a hovered tile slid the next one under the
    /// pointer, and the rail kept going.
    private static func railContracts(_ suite: TestSuite) {
        let launcher = Launcher()
        launcher.prepareForPresentation()
        suite.expect(launcher.keyboardIndex == nil, "a new presentation starts with no initial rail highlight until navigated")
        launcher.select(launcher.visibleItems[3])
        suite.expect(launcher.selectedIndex == 3 && launcher.keyboardIndex == nil,
                     "hovering a tile selects it without scrolling the rail")
        let right = NSEvent(keyCode: UInt16(kVK_RightArrow))
        suite.expect(launcher.handlePanelKey(right, flow: .columns(rows: 2)) == nil
                     && launcher.selectedIndex == 5 && launcher.keyboardIndex == 5,
                     "an arrow moves on from the hovered tile and scrolls the rail to the new one")
    }

    private static func typeaheadContracts(_ suite: TestSuite) {
        let launcher = Launcher()
        launcher.prepareForPresentation()
        NSSound.beeps = 0

        // Type "a" should match App Manager
        let managerIndex = launcher.visibleItems.firstIndex(of: .appManager)
        let cleanerIndex = launcher.visibleItems.firstIndex(of: .cleaner)
        suite.expect(managerIndex != nil && cleanerIndex != nil, "both App Manager and cleaner are visible")

        let typedA = launcher.handleTypeahead("a")
        suite.expect(typedA && launcher.selectedIndex == managerIndex && NSSound.beeps == 0,
                     "typing 'a' selects App Manager without beeping")

        // Typing more matching characters keeps selection on App Manager
        _ = launcher.handleTypeahead("p")
        _ = launcher.handleTypeahead("p")
        suite.expect(launcher.selectedIndex == managerIndex && launcher.typeaheadBuffer == "app",
                     "typing 'app' retains App Manager selection")

        // Typing 'c' now gives 'appc', which has no match:
        // Behavior must match macOS Finder: keep selection, beep, don't fall back to 'cleaner'
        let beepsBefore = NSSound.beeps
        let typedC = launcher.handleTypeahead("c")
        suite.expect(typedC && launcher.selectedIndex == managerIndex
                     && launcher.typeaheadBuffer == "appc"
                     && NSSound.beeps == beepsBefore + 1,
                     "typing mismatching 'c' beeps, stays on App Manager, and does not jump to cleaner")

        // Simulating the pause / cooldown expiration resets the buffer
        launcher.typeaheadTimestamp -= (Launcher.typeaheadCooldown + 0.1)
        let typedNewC = launcher.handleTypeahead("c")
        suite.expect(typedNewC && launcher.selectedIndex == cleanerIndex
                     && launcher.typeaheadBuffer == "c",
                     "typing 'c' after cooldown pause starts a fresh search and selects cleaner")
    }
}
