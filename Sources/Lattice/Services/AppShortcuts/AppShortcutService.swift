// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit

/// Opens an app from its own global shortcut, and hides it when it is already
/// in front. It works whether or not the Command Bar is on; the bar only shows
/// the same shortcuts on its app rows.
final class AppShortcutService: ObservableObject {
    static let shared = AppShortcutService()

    /// Apps whose combination another app already holds, so it never fires.
    @Published private(set) var refusedKeys: Set<String> = []
    private var hotkeys: [String: QuickToolHotkey] = [:]

    private init() {}

    /// Nothing is registered until an app has a shortcut. While one is being
    /// recorded every key stays silent; the end of the recording syncs again.
    func syncWithPreferences() {
        guard !ShortcutCapture.isCapturing else { return }
        for hotkey in hotkeys.values { hotkey.unregister() }
        hotkeys = [:]
        var index: UInt32 = 0
        var refused: Set<String> = []
        let saved = CommandBarRowShortcuts.decode(
            UserDefaults.standard.string(forKey: DefaultsKey.commandBarRowShortcuts))
        for (key, shortcut) in saved.sorted(by: { $0.key < $1.key })
        where CommandBarRowShortcuts.app(forKey: key) != nil && CommandBarRowShortcuts.isUsable(shortcut) {
            // Past the Command Bar's own rows, which start at 200.
            let hotkey = QuickToolHotkey(id: 300 + index)
            hotkey.onPress = { [weak self] in self?.run(key) }
            if !hotkey.sync(enabled: true, shortcut: shortcut,
                            storageKey: CommandBarRowShortcuts.takeOverKey(for: key)) {
                refused.insert(key)
            }
            hotkeys[key] = hotkey
            index += 1
        }
        if refused != refusedKeys { refusedKeys = refused }
    }

    func suspend() {
        for hotkey in hotkeys.values { hotkey.unregister() }
        hotkeys = [:]
    }

    /// An app already in front hides on its own combination, so one key
    /// brings it forward and puts it away. With the Command Bar open, the key
    /// opens the app instead: the panel never takes focus, so the app
    /// underneath is still active. The result of hide() is not a verdict:
    /// macOS can return false while the app goes on to hide, and opening
    /// it on that answer would bring it straight back. Launcher-style apps
    /// can misreport isActive, so the workspace's frontmost app is the
    /// tiebreaker, as for the Dock.
    private func run(_ key: String) {
        guard let app = CommandBarRowShortcuts.app(forKey: key) else { return }
        let running = Self.runningApplication(app)
        if AppFeature.commandBar.isAvailable, CommandBarService.shared.isVisible {
            CommandBarService.shared.hide()
        } else if let running,
                  CommandBarRowShortcuts.hidesAppInFront(
                      isFrontmost: Self.isInFront(running),
                      isHidden: running.isHidden,
                      ownsFrontWindow: WindowServerSupport.frontWindowOwner(
                          in: WindowServerSupport.onScreenWindowInfo()) == running.processIdentifier) {
            running.hide()
            return
        }
        guard let url = running?.bundleURL ?? InstalledApps.url(of: app) else {
            NSSound.beep()
            return
        }
        InstalledApps.open(url)
    }

    private static func isInFront(_ app: NSRunningApplication) -> Bool {
        app.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
    }

    /// With two copies running, the one in front is the one meant.
    private static func runningApplication(_ app: CommandBarRowShortcuts.App) -> NSRunningApplication? {
        let matches = NSWorkspace.shared.runningApplications.filter {
            guard $0.activationPolicy == .regular, !$0.isTerminated else { return false }
            switch app {
            case .bundle(let id): return $0.bundleIdentifier == id
            case .path(let path):
                return $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path
                    == URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
            }
        }
        return matches.first(where: isInFront) ?? matches.first
    }
}
