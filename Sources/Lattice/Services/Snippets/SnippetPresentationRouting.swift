// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Where the quick snippet menu opens, by the same rules as Capture previews
/// and Screen Watcher.
enum SnippetPresentationRouting {
    typealias Preference = CapturePresentationRouting.Preference

    /// With its page taken out of the island the menu can only float, so that
    /// is the choice in force. It is also how "Always open in floating window",
    /// which this preference replaces, was stored.
    static func preference(in defaults: UserDefaults = .standard) -> Preference {
        guard IslandDestination.textSnippets.isShown(in: defaults) else { return .floatingWindow }
        return Preference(rawValue: defaults.string(forKey: DefaultsKey.snippetPresentationDestination) ?? "")
            ?? .automatic
    }

    /// Any choice that can use the island puts the page back in it.
    static func setPreference(_ preference: Preference, in defaults: UserDefaults = .standard) {
        defaults.set(preference.rawValue, forKey: DefaultsKey.snippetPresentationDestination)
        if preference != .floatingWindow, !IslandDestination.textSnippets.isShown(in: defaults) {
            IslandDestination.textSnippets.setShown(true, in: defaults)
        }
    }

    static func opensInIsland(origin: CapturePresentationRouting.Origin,
                              in defaults: UserDefaults = .standard) -> Bool {
        CapturePresentationRouting.destination(
            origin: origin,
            preference: preference(in: defaults),
            islandAvailable: NotchSupport.routesSnippetsWindow(in: defaults),
            latticePreference: LauncherShortcutTarget.selected(in: defaults)) == .dynamicIsland
    }
}
