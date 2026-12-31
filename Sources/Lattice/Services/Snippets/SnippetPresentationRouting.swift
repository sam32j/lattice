// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Where the quick snippet menu opens, by the same rules as Capture previews
/// and Screen Watcher.
enum SnippetPresentationRouting {
    static func opensInIsland(origin: CapturePresentationRouting.Origin,
                              in defaults: UserDefaults = .standard) -> Bool {
        IslandPageRouting.snippets.opensInIsland(origin: origin, in: defaults)
    }
}
