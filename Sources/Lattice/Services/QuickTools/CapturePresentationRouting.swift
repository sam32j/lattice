// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Shared routing for capture previews, Recent Captures, and future media HUDs.
/// Source context is explicit: a UI click inherits its surface in Automatic,
/// while shortcuts/commands follow General > Open Lattice in.
enum CapturePresentationRouting {
    enum Preference: String, CaseIterable {
        case automatic, dynamicIsland, floatingWindow
    }

    enum Origin {
        case dynamicIsland
        case floatingWindow
        case external
    }

    enum Destination: Equatable {
        case dynamicIsland
        case floatingWindow
    }

    static func preference(in defaults: UserDefaults = .standard) -> Preference {
        Preference(rawValue: defaults.string(forKey: DefaultsKey.capturePresentationDestination) ?? "")
            ?? .automatic
    }

    static func destination(origin: Origin,
                            preference: Preference = CapturePresentationRouting.preference(),
                            islandAvailable: Bool = NotchSupport.routesCapturePreviews(),
                            latticePreference: LauncherShortcutTarget = LauncherShortcutTarget.selected()) -> Destination {
        guard islandAvailable else { return .floatingWindow }
        switch preference {
        case .automatic:
            // A click stays on the surface the person is using. External
            // triggers follow General > Open Lattice in instead of
            // assuming that the Dynamic Island is preferred.
            switch origin {
            case .dynamicIsland: return .dynamicIsland
            case .floatingWindow: return .floatingWindow
            case .external:
                return latticePreference == .floatingWindow ? .floatingWindow : .dynamicIsland
            }
        case .dynamicIsland: return .dynamicIsland
        case .floatingWindow: return .floatingWindow
        }
    }

    static func opensInIsland(origin: Origin) -> Bool {
        destination(origin: origin) == .dynamicIsland
    }
}

/// Where a tool with its own island page opens, by the same rules as capture
/// previews.
struct IslandPageRouting {
    typealias Preference = CapturePresentationRouting.Preference

    static let scratchpad = IslandPageRouting(page: .scratchpad,
                                              key: DefaultsKey.scratchpadPresentationDestination,
                                              islandAvailable: { NotchSupport.routesScratchpad(in: $0) })
    static let files = IslandPageRouting(page: .files,
                                         key: DefaultsKey.shelfPresentationDestination,
                                         islandAvailable: { NotchSupport.showsFiles(in: $0) })
    static let snippets = IslandPageRouting(page: .textSnippets,
                                            key: DefaultsKey.snippetPresentationDestination,
                                            islandAvailable: { NotchSupport.routesSnippetsWindow(in: $0) })

    let page: IslandDestination
    let key: String
    let islandAvailable: (UserDefaults) -> Bool

    /// With its page taken out of the island the tool can only float, so that
    /// is the choice in force. It is also how "Always open in floating window",
    /// which this preference replaces, was stored.
    func preference(in defaults: UserDefaults = .standard) -> Preference {
        guard page.isShown(in: defaults) else { return .floatingWindow }
        return Preference(rawValue: defaults.string(forKey: key) ?? "") ?? .automatic
    }

    /// Any choice that can use the island puts the page back in it.
    func setPreference(_ preference: Preference, in defaults: UserDefaults = .standard) {
        defaults.set(preference.rawValue, forKey: key)
        if preference != .floatingWindow, !page.isShown(in: defaults) {
            page.setShown(true, in: defaults)
        }
    }

    func opensInIsland(origin: CapturePresentationRouting.Origin, in defaults: UserDefaults = .standard) -> Bool {
        CapturePresentationRouting.destination(
            origin: origin,
            preference: preference(in: defaults),
            islandAvailable: islandAvailable(defaults),
            latticePreference: LauncherShortcutTarget.selected(in: defaults)) == .dynamicIsland
    }
}
