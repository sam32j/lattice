// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// Where a tool with a page in the Dynamic Island opens, the choice Capture and
/// Screen Watcher offer too.
struct IslandPagePicker: View {
    let title: String
    let routing: IslandPageRouting
    let changed: () -> Void
    @ObservedObject private var l10n = L10n.shared
    @AppStorage private var destination: String
    // The island's own page switch moves the choice as well.
    @AppStorage private var pageShown: Bool
    @AppStorage(DefaultsKey.notchHiddenModules) private var hiddenPages = ""

    init(title: String, routing: IslandPageRouting, changed: @escaping () -> Void) {
        self.title = title
        self.routing = routing
        self.changed = changed
        _destination = AppStorage(wrappedValue: "", routing.key)
        _pageShown = AppStorage(wrappedValue: true, routing.page.routeKey)
    }

    var body: some View {
        let copy = CaptureInterfaceStrings.localized(l10n.language)
        Picker(title, selection: selection) {
            Text(copy.automatic).tag(IslandPageRouting.Preference.automatic)
            Text(copy.dynamicIsland).tag(IslandPageRouting.Preference.dynamicIsland)
            Text(copy.floatingWindow).tag(IslandPageRouting.Preference.floatingWindow)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
    }

    private var selection: Binding<IslandPageRouting.Preference> {
        _ = (destination, pageShown, hiddenPages)
        return Binding(get: { routing.preference() }, set: { choice in
            routing.setPreference(choice)
            NotchService.shared.syncWithPreferences()
            changed()
        })
    }
}
