// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Picks which wallpapers the gallery shows, and leads to the folder list in
/// Settings. The island holds it in its band; the HUD in the page's corner.
struct WallpaperSourceMenu: View {
    enum Surface { case island, hud }

    /// Text in the island's band; a contained pop-up in the HUD.
    let surface: Surface
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = WallpaperService.shared

    private var text: WallpaperFeatureStrings { FeatureStrings.wallpaper(l10n.language) }

    private static let order: [WallpaperSupport.Filter] = [.all, .apple, .own]

    private func title(_ filter: WallpaperSupport.Filter) -> String {
        switch filter {
        case .all: return text.filterAll
        case .apple: return text.filterApple
        case .own: return text.filterOwn
        }
    }

    /// The pop-up's rows: the three sources, then the way to Settings,
    /// which runs instead of becoming the selection.
    private static let manageTag = "manage"

    private var selection: Binding<String> {
        Binding(get: { service.filter.rawValue }, set: { newValue in
            if newValue == Self.manageTag {
                Self.openManagement()
                return
            }
            guard let filter = WallpaperSupport.Filter(rawValue: newValue),
                  filter != service.filter else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { service.setFilter(filter) }
        })
    }

    var body: some View {
        switch surface {
        case .island: islandMenu
        case .hud: hudPicker
        }
    }

    /// Text in the island's band, as its other band menus are.
    private var islandMenu: some View {
        Menu {
            Picker(text.sourceMenu, selection: selection) {
                ForEach(Self.order) { filter in
                    Text(title(filter)).tag(filter.rawValue)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button(text.manageWallpapers) { Self.openManagement() }
        } label: {
            // One text run, so the menu label keeps the chevron after the name.
            (Text(title(service.filter) + " ")
             + Text(Image(systemName: "chevron.down")).font(.system(size: 8, weight: .bold)))
            .foregroundStyle(Color.white.opacity(0.6))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .font(.system(size: 11, weight: .semibold))
        .modifier(NotchRowMenuBackdrop())
        .accessibilityLabel(text.sourceMenu)
        .accessibilityValue(title(service.filter))
    }

    /// In the HUD's header beside its pin and close buttons, the same
    /// container as Agents' period.
    private var hudPicker: some View {
        HubHeaderSelector(title: title(service.filter), items: Self.order.map { filter in
            NotchMenuItem(title: title(filter), checked: filter == service.filter) {
                selection.wrappedValue = filter.rawValue
            }
        } + [.separator, NotchMenuItem(title: text.manageWallpapers) { Self.openManagement() }],
        accessibilityTitle: text.sourceMenu)
    }

    /// Closes the island or HUD, pinned or not, and shows the folder list.
    static func openManagement() {
        let notch = NotchService.shared
        let hub = LatticeHubService.shared
        if notch.expanded, notch.selected == .hub {
            notch.collapse()
            hub.isPinned = false
        } else {
            hub.hide()
        }
        SettingsRouter.shared.request(FeatureSettingsDestination(.energy, sectionAnchor: .wallpaper))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}
