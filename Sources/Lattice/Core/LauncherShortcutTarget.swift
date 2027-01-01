// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

enum LauncherShortcutTarget: String, CaseIterable {
    case automatic = "automatic"
    case floatingWindow = "floatingWindow"

    static let island = LauncherShortcutTarget.automatic

    init?(rawValue: String) {
        switch rawValue {
        case "automatic", "island":
            self = .automatic
        case "floatingWindow":
            self = .floatingWindow
        default:
            return nil
        }
    }

    static func selected(in defaults: UserDefaults = .standard) -> LauncherShortcutTarget {
        guard let raw = defaults.string(forKey: DefaultsKey.launcherShortcutTarget),
              let target = LauncherShortcutTarget(rawValue: raw) else {
            return .automatic
        }
        return target
    }
}

extension GlobalShortcutRole {
    /// While Lattice opens in the Dynamic Island, its own shortcut already
    /// opens the island. The island's separate one then stands down, hidden
    /// and unregistered but kept for when Lattice opens in a window again.
    /// It stays in charge while the Lattice shortcut is off or another app
    /// owns its keys, so the island is never left without the shortcut the
    /// user set.
    func isReplacedByOpenLattice(in defaults: UserDefaults = .standard) -> Bool {
        guard self == .notch, Self.openLatticeHoldsKeys,
              LauncherShortcutTarget.selected(in: defaults) == .automatic else { return false }
        let openLattice = GlobalShortcutRole.quickLauncher
        return openLattice.requiredEnableKeys.allSatisfy { defaults.bool(forKey: $0) }
            && GlobalShortcut.saved(for: openLattice.storageKey, fallback: openLattice.defaultShortcut,
                                    in: defaults).isValid
    }

    /// Whether Open Lattice got its keys when it last asked for them.
    static var openLatticeHoldsKeys = true
}
