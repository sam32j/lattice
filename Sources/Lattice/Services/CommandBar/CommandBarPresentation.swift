// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// How the Command Bar comes out of the island.
enum NotchCommandBarStyle: String, CaseIterable, Identifiable {
    /// A drop falls from the island's lower edge and opens into the bar.
    case droplet
    /// The bar opens inside the open island.
    case island

    var id: String { rawValue }
}

/// Where the Command Bar shows when it opens.
enum CommandBarPresentation: Equatable {
    /// Its own window, as it always has.
    case window
    /// A window below the island, reached by a falling drop.
    case droplet
    /// Inside the open island.
    case island

    /// How the Command Bar comes out of the island, or nil when it opens in
    /// its own window as it always has.
    static func style(in defaults: UserDefaults = .standard) -> NotchCommandBarStyle? {
        guard NotchSupport.isEnabled(in: defaults), AppFeature.commandBar.isAvailable(in: defaults),
              defaults.bool(forKey: DefaultsKey.notchCommandBar) else { return nil }
        return NotchCommandBarStyle(rawValue: defaults.string(forKey: DefaultsKey.notchCommandBarStyle) ?? "") ?? .droplet
    }
}
