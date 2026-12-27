// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct CommandBarIslandSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchCommandBar) private var enabled = true
    @AppStorage(DefaultsKey.notchCommandBarStyle) private var style = NotchCommandBarStyle.droplet.rawValue

    var body: some View {
        let text = CommandBarIslandStrings.localized(l10n.language)
        Toggle(text.commandBar, isOn: $enabled)
            .settingsSearchable(CommandBarIslandStrings.localized(l10n.language).commandBar, page: .commandBar, feature: .commandBar)
        if enabled {
            Picker(text.opensAs, selection: $style) {
                Text(text.droplet).tag(NotchCommandBarStyle.droplet.rawValue)
                Text(text.openIsland).tag(NotchCommandBarStyle.island.rawValue)
            }
            .pickerStyle(.segmented)
        }
    }
}
