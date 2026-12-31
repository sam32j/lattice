// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

extension SettingsDirectory {
    static func sections(_ s: Strings,
                         language: AppLanguage,
                         superKeySource: SuperKeySource = SuperKeyService.shared.source)
        -> [(title: String, items: [SettingsDirectoryItem])] {
        let categories = FeatureStrings.settingsCategories(language)
        let settingsPages = FeatureStrings.settingsPages(language)
        return [
            (categories.interface, [
                SettingsDirectoryItem(page: .general, title: s.tabGeneral, icon: "gearshape"),
                SettingsDirectoryItem(page: .notch, title: FeatureStrings.notch(language).title, icon: "macbook"),
                SettingsDirectoryItem(page: .music, title: FeatureStrings.musicPlayer(language).pageTitle, icon: "music.note"),
                SettingsDirectoryItem(page: .commandBar, title: FeatureStrings.commandBar(language).pageTitle, icon: AppFeature.commandBar.symbolName),
                SettingsDirectoryItem(page: .radialMenu, title: FeatureStrings.radialMenu(language).pageTitle, icon: "circle.grid.cross"),
                SettingsDirectoryItem(page: .shortcuts, title: s.shortcutsPageTitle, icon: "command"),
            ]),
            (categories.windowsDock, [
                SettingsDirectoryItem(page: .dock, title: settingsPages.dockTitle, icon: "dock.rectangle"),
                SettingsDirectoryItem(page: .windowLayout, title: FeatureStrings.windowLayout(language).title, icon: "rectangle.3.group"),
                SettingsDirectoryItem(page: .screenshot, title: CaptureSettings.title(for: language), icon: "camera.viewfinder"),
            ]),
            (categories.energyDisplay, [
                SettingsDirectoryItem(page: .audio, title: settingsPages.audioTitle, icon: "speaker.wave.2"),
                SettingsDirectoryItem(page: .keyboard, title: settingsPages.keyboardTitle, icon: "keyboard"),
                SettingsDirectoryItem(page: .mouse, title: s.tabMouse, icon: "computermouse"),
                SettingsDirectoryItem(page: .energy, title: FeatureStrings.brightness(language).pageTitle, icon: "display.2"),
            ]),
            (SettingsOwnershipStrings.text(.utilities, language), utilityPages(s, language: language) + [
                SettingsDirectoryItem(page: .monitor, title: s.tabMonitor, icon: "cpu"),
                SettingsDirectoryItem(page: .appManager, title: FeatureStrings.appManager(language).title, icon: "lattice.app.manager"),
                SettingsDirectoryItem(page: .cleaner, title: s.cleanerName, icon: "lattice.cleaner"),
                SettingsDirectoryItem(page: .killProcess, title: FeatureStrings.processManager(language).pageTitle, icon: "waveform.path.ecg"),
            ]),
            (categories.lattice, [
                SettingsDirectoryItem(page: .about, title: s.tabAbout, icon: "info.circle"),
                SettingsDirectoryItem(page: .dataPermissions, title: DataPermissionsStrings.localized(language).title, icon: "lock.shield"),
            ]),
        ]
    }
}
