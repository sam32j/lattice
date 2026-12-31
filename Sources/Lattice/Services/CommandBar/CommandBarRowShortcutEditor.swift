// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Saves the shortcut of one row, an app or a command, with the same checks
/// whether it was recorded in Settings or in the Command Bar.
enum CommandBarRowShortcutEditor {
    static var shortcuts: [String: GlobalShortcut] {
        CommandBarRowShortcuts.decode(
            UserDefaults.standard.string(forKey: DefaultsKey.commandBarRowShortcuts))
    }

    /// What to call the row a combination belongs to.
    static func title(forKey key: String) -> String {
        if let app = CommandBarRowShortcuts.app(forKey: key) { return InstalledApps.name(of: app) }
        let text = FeatureStrings.commandBar(L10n.shared.language)
        // Switched off, the bar has no rows to name: say whose shortcut it is.
        guard AppFeature.commandBar.isAvailable else { return text.pageTitle }
        return CommandBarService.shared.entryTitle(forStableKey: key) ?? text.namedTitle
    }

    /// The row a live combination belongs to. A command's shortcut only works
    /// while the Command Bar is on; an app's always does.
    static func ownerTitle(of shortcut: GlobalShortcut) -> String? {
        guard let key = CommandBarRowShortcuts.key(for: shortcut, in: shortcuts),
              AppFeature.commandBar.isAvailable || CommandBarRowShortcuts.app(forKey: key) != nil
        else { return nil }
        return title(forKey: key)
    }

    /// Saves, or with nil clears, one row's shortcut and returns why it was
    /// refused. A combination macOS answers is refused unless the person
    /// agreed to take it over.
    @discardableResult
    static func set(_ shortcut: GlobalShortcut?, for key: String, takingOver: Bool = false) -> String? {
        let takeOverKey = CommandBarRowShortcuts.takeOverKey(for: key)
        guard let shortcut else {
            SystemShortcutTakeover.setTakeOver(takeOverKey, false)
            store(nil, for: key)
            return nil
        }
        if let reason = issue(with: shortcut, for: key) { return reason }
        if takingOver {
            SystemShortcutTakeover.setTakeOver(takeOverKey, true)
        } else {
            switch takeOverDecision(shortcut, for: key) {
            case .offer:
                return String(format: L10n.shared.s.shortcutConflictFormat, "macOS")
            case .save(let clearTakeOver):
                if clearTakeOver { SystemShortcutTakeover.setTakeOver(takeOverKey, false) }
            }
        }
        store(shortcut, for: key)
        return nil
    }

    /// Whether Settings should offer to take this combination over from macOS
    /// instead of saving it: true only when nothing but macOS stands in its
    /// way, the same point every other shortcut field makes the offer.
    static func offersTakeOver(_ shortcut: GlobalShortcut, for key: String) -> Bool {
        issue(with: shortcut, for: key) == nil && takeOverDecision(shortcut, for: key) == .offer
    }

    private static func takeOverDecision(_ shortcut: GlobalShortcut, for key: String) -> RecorderTakeOverDecision {
        CommandBarRowShortcuts.takeOverDecision(
            shortcut, for: key, in: shortcuts,
            conflictsWithMacOS: SystemShortcutTakeover.conflictsWithMacOS(shortcut),
            isTakenOver: SystemShortcutTakeover.isTakenOver)
    }

    /// Every Lattice-side reason to refuse a combination. Whether macOS
    /// answers it is asked afterwards, so a row can offer to take it over.
    private static func issue(with shortcut: GlobalShortcut, for key: String) -> String? {
        let strings = L10n.shared.s
        func taken(by owner: String) -> String { String(format: strings.shortcutConflictFormat, owner) }
        switch CommandBarRowShortcuts.assignmentIssue(shortcut, for: key, in: shortcuts) {
        case .invalid: return strings.shortcutInvalid
        case .occupied(let owner): return taken(by: title(forKey: owner))
        case .full:
            return String(format: FeatureStrings.commandBar(L10n.shared.language).rowShortcutsLimitFormat,
                          CommandBarRowShortcuts.limit)
        case nil: break
        }
        if let role = GlobalShortcutRole.conflict(for: shortcut, excluding: nil) {
            return taken(by: role.title(strings))
        }
        if AppFeature.windowLayout.isAvailable,
           let title = WindowLayoutService.shared.shortcutConflictTitle(shortcut) {
            return taken(by: title)
        }
        return nil
    }

    private static func store(_ shortcut: GlobalShortcut?, for key: String) {
        UserDefaults.standard.set(
            CommandBarRowShortcuts.encode(CommandBarRowShortcuts.setting(shortcut, for: key, in: shortcuts)),
            forKey: DefaultsKey.commandBarRowShortcuts)
        AppShortcutService.shared.syncWithPreferences()
        if AppFeature.commandBar.isAvailable { CommandBarService.shared.rowShortcutsDidChange() }
    }
}
