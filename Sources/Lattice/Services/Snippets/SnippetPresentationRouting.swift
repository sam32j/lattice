// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Where the quick snippet menu opens, by the same rules as Capture previews
/// and Screen Watcher.
enum SnippetPresentationRouting {
    typealias Preference = CapturePresentationRouting.Preference

    static func preference(in defaults: UserDefaults = .standard) -> Preference {
        IslandPageRouting.snippets.preference(in: defaults)
    }

    static func setPreference(_ preference: Preference, in defaults: UserDefaults = .standard) {
        IslandPageRouting.snippets.setPreference(preference, in: defaults)
    }

    static func opensInIsland(origin: CapturePresentationRouting.Origin,
                              in defaults: UserDefaults = .standard) -> Bool {
        IslandPageRouting.snippets.opensInIsland(origin: origin, in: defaults)
    }
}
