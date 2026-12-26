// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

extension FeatureVisibilitySupport {
    static func isPageVisible(_ page: SettingsPage, isAvailable: (AppFeature) -> Bool) -> Bool {
        SettingsSidebarSupport.items(page: page, title: "", icon: "", preferredFeatures: [],
                                     includePage: true, isAvailable: isAvailable,
                                     featureTitle: { $0.rawValue }).contains { $0.destination.page == page }
    }
}
