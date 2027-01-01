// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Actions dispatched by the quick-toggle service; Hub controls share these IDs.
enum QuickToggleAction: String, CaseIterable {
    case darkMode, emptyTrash, ejectDisks, hiddenFiles, desktopIcons,
         lockScreen, displayOff, screenSaver

    var isAvailable: Bool {
        true
    }
}

/// One-click system actions, all on demand: nothing runs or polls while the
/// panel is closed, and only a change of the system's appearance is listened
/// for. Each action reports a short-lived state so the
/// row can show progress and the outcome.
final class QuickTogglesService: ObservableObject {
    static let shared = QuickTogglesService()

    enum RunState: Equatable {
        case running, failed
        /// The action needs an Automation consent the user declined; the row
        /// turns into a permission prompt until the grant shows up.
        case needsPermission
    }

    @Published private(set) var states: [QuickToggleAction: RunState] = [:]
    private let workQueue = DispatchQueue(label: "io.github.sam32j.lattice.quick-toggles", qos: .userInitiated)
    private var trashConfirmationPending = false
    private let darkModeHotkey = QuickToolHotkey(id: 26)
    private var appearanceObserver: NSObjectProtocol?
    /// The switch a control has asked for, while its icon turns over.
    private var appearanceSwitch: DispatchWorkItem?

    private init() {
        systemAppearanceIsDark = Self.appearanceTheme?.get()
        appearanceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            guard let self, self.appearanceSwitch == nil else { return }
            self.systemAppearanceIsDark = Self.appearanceTheme?.get()
        }
        syncWithPreferences()
        DesktopCurtainService.shared.syncWithPreferences()
    }

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: DefaultsKey.darkModeShortcutEnabled)
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.darkModeShortcut, fallback: .darkModeDefault)
        darkModeHotkey.onPress = { [weak self] in
            self?.toggleDarkMode()
        }
        darkModeHotkey.sync(enabled: enabled, shortcut: shortcut, storageKey: DefaultsKey.darkModeShortcut)
    }

    func state(for action: QuickToggleAction) -> RunState? {
        states[action]
    }

    func openAutomationSettings(for action: QuickToggleAction) {
        guard states[action] == .needsPermission else { return }
        states[action] = nil
        Permissions.shared.openAutomationSettings()
    }

    // MARK: - Current system state

    var hiddenFilesShown: Bool {
        finderFlag(QuickTogglesSupport.showAllFilesKey, default: false)
    }

    /// Current system appearance, from the same WindowServer switch the toggle
    /// flips, or the one it is about to take; nil when the symbol is unavailable. Kept rather than asked for:
    /// controls read it whenever they are drawn, and an answer from the window
    /// server can take several frames while the island is opening.
    @Published private(set) var systemAppearanceIsDark: Bool?

    var desktopIconsShown: Bool {
        if DesktopCurtainService.shared.isCurtainActive {
            return false
        }
        let finderShown = finderFlag(QuickTogglesSupport.createDesktopKey, default: true)
        if !finderShown { return false }
        if let wmVal = CFPreferencesCopyAppValue(QuickTogglesSupport.standardHideDesktopIconsKey as CFString,
                                                 QuickTogglesSupport.windowManagerDomain as CFString) {
            if QuickTogglesSupport.finderFlag(wmVal, default: false) {
                return false
            }
        }
        if let wmHide = CFPreferencesCopyAppValue(QuickTogglesSupport.hideDesktopKey as CFString,
                                                  QuickTogglesSupport.windowManagerDomain as CFString) {
            if QuickTogglesSupport.finderFlag(wmHide, default: false) {
                return false
            }
        }
        return true
    }

    // MARK: - Appearance (issue #205)

    /// Flips the system between light and dark mode through the WindowServer,
    /// the same switch System Settings flips: instant, system wide and with
    /// no Automation consent involved. The symbol is resolved lazily and
    /// guarded; without it the row reports the failure instead of crashing.
    ///
    /// The switch redraws every window on the system and holds up the main
    /// thread, so a control lets its icon turn over first. Pressed again before
    /// that, it turns back.
    func toggleDarkMode(afterIcon: Bool = false) {
        guard QuickToggleAction.darkMode.isAvailable else { return }
        guard let theme = Self.appearanceTheme else {
            finishRun(.darkMode, state: .failed)
            return
        }
        let pending = appearanceSwitch
        pending?.cancel()
        appearanceSwitch = nil
        let current = theme.get()
        let target = pending == nil ? !current : current
        states[.darkMode] = nil
        systemAppearanceIsDark = target
        guard target != current else { return }
        guard afterIcon, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return theme.set(target) }
        let work = DispatchWorkItem { [weak self] in
            self?.appearanceSwitch = nil
            theme.set(target)
        }
        appearanceSwitch = work
        DispatchQueue.main.asyncAfter(deadline: .now() + GlassIconMotion.changeDuration, execute: work)
    }

    // MARK: - Trash

    /// Asks first (emptying is permanent), then tells the Finder to empty
    /// the Trash; an already empty Trash does nothing. Apple Events go to the
    /// work queue; the confirmation runs on the main thread.
    func emptyTrash(fromNotch: Bool = false) {
        guard QuickToggleAction.emptyTrash.isAvailable,
              states[.emptyTrash] != .running, !trashConfirmationPending else { return }
        let strings = FeatureStrings.quickToggles(L10n.shared.language)
        let title = strings.emptyTrashConfirmTitle
        let message = strings.emptyTrashConfirmMessage
        let action = strings.emptyTrashConfirmButton
        let cancel = L10n.shared.s.uninstallerCancel

        let notch = NotchService.shared
        let hub = LatticeHubService.shared
        let owner: NSWindow?
        if fromNotch {
            guard let island = notch.presentationWindow, island.isVisible else { return }
            owner = island
            // Protect the Island before leaving the SwiftUI click handler.
            notch.beginIslandConfirmation()
        } else if let panel = hub.panel, panel.isVisible {
            owner = panel
            hub.removeMonitors()
        } else {
            owner = nil
        }

        // Recent Captures already does this: do NOT start NSAlert.runModal()
        // inside the source button's mouse event. The in-flight click can
        // interfere with AppKit's guarded red destructive button and focus.
        trashConfirmationPending = true
        // An empty Trash is a no-op: no confirmation, no failure mark. The
        // count is an Apple Event, so it leaves the main thread; a denied or
        // unreadable count falls through to the usual confirmation.
        workQueue.async { [weak self] in
            let empty = Permissions.automationStatus(for: .finder) != .denied
                && QuickTogglesSupport.trashIsEmpty(
                    countOutput: AppleScriptRunner.runDetailed(QuickTogglesSupport.trashItemCountSource).output) == true
            DispatchQueue.main.async {
                self?.presentTrashConfirmation(skip: empty, fromNotch: fromNotch, owner: owner,
                                               title: title, message: message, action: action, cancel: cancel)
            }
        }
    }

    private func presentTrashConfirmation(skip: Bool, fromNotch: Bool, owner: NSWindow?,
                                          title: String, message: String, action: String, cancel: String) {
        let notch = NotchService.shared
        let hub = LatticeHubService.shared
        defer {
            trashConfirmationPending = false
            if fromNotch {
                notch.endIslandConfirmation()
            } else if let panel = owner as? NSPanel, panel.isVisible {
                hub.installMonitors(for: panel)
                panel.makeKey()
            }
        }
        guard !skip, owner?.isVisible != false else { return }
        guard NotchIslandAlert.confirmDestructive(
            title: title, message: message, action: action,
            cancel: cancel, above: owner) else { return }
        emptyTrashConfirmed()
    }

    /// The variant for surfaces that already asked in their own words (the
    /// command bar confirms inline); emptying is still permanent.
    func emptyTrashConfirmed() {
        runAppleScript(.emptyTrash,
                       target: .finder,
                       source: QuickTogglesSupport.emptyTrashSource)
    }

    // MARK: - Finder flags

    /// Toggles hidden files visibility by updating AppleShowAllFiles in com.apple.finder
    /// and posting Command+Shift+Period directly to Finder while refreshing open windows,
    /// without killing Finder, stealing focus, or opening tabs/windows.
    func toggleHiddenFiles() {
        guard QuickToggleAction.hiddenFiles.isAvailable else { return }
        let targetShown = !hiddenFilesShown
        CFPreferencesSetAppValue(QuickTogglesSupport.showAllFilesKey as CFString,
                                 targetShown as CFBoolean,
                                 QuickTogglesSupport.finderDomain as CFString)
        CFPreferencesAppSynchronize(QuickTogglesSupport.finderDomain as CFString)
        objectWillChange.send()

        workQueue.async {
            if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: QuickTogglesSupport.finderDomain).first {
                let pid = finder.processIdentifier
                let src = CGEventSource(stateID: .hidSystemState)
                let kd = CGEvent(keyboardEventSource: src, virtualKey: 47, keyDown: true)
                kd?.flags = [.maskCommand, .maskShift]
                let ku = CGEvent(keyboardEventSource: src, virtualKey: 47, keyDown: false)
                ku?.flags = [.maskCommand, .maskShift]
                kd?.postToPid(pid)
                ku?.postToPid(pid)
            }

            let script = """
            tell application "Finder"
                repeat with w in (get every Finder window)
                    set v to current view of w
                    if v is list view then
                        set current view of w to icon view
                        set current view of w to list view
                    else
                        set current view of w to list view
                        set current view of w to icon view
                    end if
                end repeat
                update desktop
            end tell
            """
            _ = AppleScriptRunner.run(script)
        }
    }

    /// Toggles desktop icons visibility using an instant wallpaper backdrop curtain
    /// immediately above Finder's desktop icon layer. Zero Finder restart, zero Dock
    /// restart, zero open windows lost, and zero latency.
    func toggleDesktopIcons() {
        guard QuickToggleAction.desktopIcons.isAvailable else { return }
        let targetShown = !desktopIconsShown
        let hideIcons = !targetShown

        DesktopCurtainService.shared.setHidden(hideIcons)

        CFPreferencesSetAppValue(QuickTogglesSupport.createDesktopKey as CFString,
                                 targetShown as CFBoolean,
                                 QuickTogglesSupport.finderDomain as CFString)
        CFPreferencesAppSynchronize(QuickTogglesSupport.finderDomain as CFString)

        CFPreferencesSetAppValue(QuickTogglesSupport.standardHideDesktopIconsKey as CFString,
                                 hideIcons as CFBoolean,
                                 QuickTogglesSupport.windowManagerDomain as CFString)
        CFPreferencesSetAppValue(QuickTogglesSupport.hideDesktopKey as CFString,
                                 hideIcons as CFBoolean,
                                 QuickTogglesSupport.windowManagerDomain as CFString)
        CFPreferencesAppSynchronize(QuickTogglesSupport.windowManagerDomain as CFString)
        objectWillChange.send()
    }

    // MARK: - Disks

    /// Safely ejects every external volume, the on-demand cousin of the disk
    /// monitor's "Eject all". Enumerated fresh on each click, so the action
    /// never keeps a disk list alive.
    func ejectAllDisks() {
        guard QuickToggleAction.ejectDisks.isAvailable, beginRun(.ejectDisks) else { return }
        workQueue.async {
            let volumes = Self.ejectableVolumeURLs()
            guard !volumes.isEmpty else {
                self.finishRun(.ejectDisks, state: nil)
                return
            }
            var failures = 0
            for url in volumes {
                do {
                    try NSWorkspace.shared.unmountAndEjectDevice(at: url)
                } catch {
                    // A drive that carries more than one volume leaves whole on
                    // the first eject, so the ones still on the list are gone
                    // before their turn comes and refuse an eject of their own.
                    // Only a volume that is still mounted really failed.
                    if Self.isMounted(url) { failures += 1 }
                }
            }
            self.finishRun(.ejectDisks, state: failures == 0 ? nil : .failed)
        }
    }

    // MARK: - Screen

    /// The same immediate lock as the system's own shortcut. The symbol is
    /// resolved lazily and guarded; when it is unavailable the screen saver
    /// path stands in (with a password required, it locks too).
    func lockScreen() {
        guard QuickToggleAction.lockScreen.isAvailable else { return }
        if let lock = Self.lockScreenFunction {
            _ = lock()
        } else {
            startScreenSaver()
        }
    }

    func turnDisplayOff() {
        guard QuickToggleAction.displayOff.isAvailable, beginRun(.displayOff) else { return }
        workQueue.async {
            let result = Shell.run("/usr/bin/pmset", ["displaysleepnow"])
            self.finishRun(.displayOff, state: result.status == 0 ? nil : .failed)
        }
    }

    func startScreenSaver() {
        guard QuickToggleAction.screenSaver.isAvailable else { return }
        let url = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
        NSWorkspace.shared.openApplication(at: url,
                                           configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Internals

    private func runAppleScript(_ action: QuickToggleAction,
                                target: Permissions.AutomationTarget,
                                source: String) {
        guard action.isAvailable, beginRun(action) else { return }
        workQueue.async {
            // Denied consent never re-prompts by itself: surface the grant
            // button instead of a silent failure. Undetermined runs straight
            // into the script, which is what triggers the system prompt.
            if Permissions.automationStatus(for: target) == .denied {
                self.finishRun(action, state: .needsPermission, resets: false)
                return
            }
            let result = AppleScriptRunner.runDetailed(source)
            if result.ok {
                self.finishRun(action, state: nil)
            } else if QuickTogglesSupport.isPermissionError(result.errorNumber) {
                self.finishRun(action, state: .needsPermission, resets: false)
            } else {
                self.finishRun(action, state: .failed)
            }
        }
    }



    /// Marks the action as running; a second click while it runs is ignored.
    private func beginRun(_ action: QuickToggleAction) -> Bool {
        guard states[action] != .running else { return false }
        setState(action, .running)
        return true
    }

    /// Success clears the state right away (the row itself is the feedback,
    /// no caption flash); a failure shows briefly, a permission mark stays.
    private func finishRun(_ action: QuickToggleAction, state: RunState?, resets: Bool = true) {
        setState(action, state)
        guard state != nil, resets else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard let self, self.states[action] == state else { return }
            self.states[action] = nil
        }
    }

    /// Applies synchronously on the main thread so beginRun's double-click
    /// guard reads the value it just wrote.
    private func setState(_ action: QuickToggleAction, _ state: RunState?) {
        if Thread.isMainThread {
            states[action] = state
        } else {
            DispatchQueue.main.async {
                self.states[action] = state
            }
        }
    }

    private func finderFlag(_ key: String, default defaultValue: Bool) -> Bool {
        let value = CFPreferencesCopyAppValue(key as CFString,
                                              QuickTogglesSupport.finderDomain as CFString)
        return QuickTogglesSupport.finderFlag(value, default: defaultValue)
    }

    private static func ejectableVolumeURLs() -> [URL] {
        let keys: Set<URLResourceKey> = [
            .volumeIsInternalKey, .volumeIsRemovableKey,
            .volumeIsEjectableKey, .volumeIsLocalKey,
            .volumeIsRootFileSystemKey,
            .volumeNameKey,
            .volumeLocalizedNameKey,
            .volumeUUIDStringKey,
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys),
            options: [.skipHiddenVolumes]) else { return [] }
        let excludedList = UserDefaults.standard.stringArray(forKey: DefaultsKey.diskEjectExcludedVolumes) ?? []
        let excludedSet = Set(excludedList.map { $0.lowercased() })
        return urls.filter { url in
            guard let values = try? url.resourceValues(forKeys: keys) else { return false }
            // A volume with no bus of its own, a mounted image for one, states
            // no internal flag at all, so only a stated internal bus counts as
            // internal. The local flag stays strict: a volume that will not say
            // it is local is left alone. The volume the Mac started from falls
            // back to its mount point, so a missing flag cannot expose it.
            let name = values.volumeLocalizedName ?? values.volumeName ?? url.lastPathComponent
            return QuickTogglesSupport.shouldOfferEject(isInternal: values.volumeIsInternal ?? false,
                                                        isRemovable: values.volumeIsRemovable ?? false,
                                                        isEjectable: values.volumeIsEjectable ?? false,
                                                        isLocal: values.volumeIsLocal ?? false,
                                                        isRootFileSystem: values.volumeIsRootFileSystem
                                                            ?? (url.path == "/"),
                                                        volumeName: name,
                                                        volumeUUID: values.volumeUUIDString,
                                                        mountPath: url.path,
                                                        excludedVolumes: excludedSet)
        }
    }

    /// Whether a volume is still on the mount table, asked only after an eject
    /// reported a problem. A list we cannot read answers yes, so a real failure
    /// is never swallowed.
    private static func isMounted(_ url: URL) -> Bool {
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                                               options: []) else { return true }
        return urls.contains { $0.path == url.path }
    }

    /// SACLockScreenImmediate from the login framework, resolved once and
    /// guarded: a missing symbol just means the screen saver fallback.
    private static let lockScreenFunction: (@convention(c) () -> Int32)? = {
        let path = "/System/Library/PrivateFrameworks/login.framework/login"
        guard let handle = dlopen(path, RTLD_LAZY),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) () -> Int32).self)
    }()

    private typealias AppearanceGet = @convention(c) () -> Bool
    private typealias AppearanceSet = @convention(c) (Bool) -> Void

    /// The WindowServer's appearance switch (SkyLight), resolved once and
    /// guarded like the lock above. Stable across many macOS releases; if it
    /// ever leaves, toggleDarkMode degrades to a visible failure.
    private static let appearanceTheme: (get: AppearanceGet, set: AppearanceSet)? = {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let handle = dlopen(path, RTLD_LAZY),
              let getSymbol = dlsym(handle, "SLSGetAppearanceThemeLegacy"),
              let setSymbol = dlsym(handle, "SLSSetAppearanceThemeLegacy") else { return nil }
        return (unsafeBitCast(getSymbol, to: AppearanceGet.self),
                unsafeBitCast(setSymbol, to: AppearanceSet.self))
    }()
}
