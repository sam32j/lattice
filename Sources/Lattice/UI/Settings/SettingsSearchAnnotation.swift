// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// Marks a mounted Settings section, card, tab, or key control as discoverable
/// in Settings Search. `Tools/generate_settings_search.py` scans these
/// annotations at build time so search results always stay in sync with the
/// actual Settings UI without indexing every low-level row.
///
/// When neither `anchor` nor `page` is supplied, the modifier automatically
/// registers a scroll-and-highlight anchor for this view so clicking the search
/// result scrolls to and highlights the exact row or card.
extension View {
    @ViewBuilder
    func settingsSearchable(
        _ title: String,
        page: SettingsPage? = nil,
        anchor: SettingsSectionAnchor? = nil,
        feature: AppFeature? = nil,
        shownWhen: String? = nil,
        shownIf: SettingsSearchCondition? = nil,
        aliases: [String] = [],
        highlightCornerRadius: CGFloat = 12
    ) -> some View {
        if anchor == nil && page == nil {
            self.settingsSearchHighlightAnchor(title, cornerRadius: highlightCornerRadius)
        } else {
            self
        }
    }

    /// Declares page-level synonyms that match the containing Settings page in
    /// search without creating separate child suggestion rows.
    func settingsSearchAliases(_ aliases: [String]) -> some View {
        self
    }
}
