// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

extension SettingsDirectory {
    static func utilityPages(_ s: Strings, language: AppLanguage) -> [SettingsDirectoryItem] {
        [
            SettingsDirectoryItem(page: .agents, title: FeatureStrings.notchAgents(language).title, icon: "sparkles"),
            SettingsDirectoryItem(page: .urlCleaner, title: s.urlCleanerName, icon: "link"),
            SettingsDirectoryItem(page: .clipboard, title: FeatureStrings.clipboard(language).title, icon: "doc.on.clipboard"),
            SettingsDirectoryItem(page: .textSnippets, title: FeatureStrings.snippets(language).pageTitle, icon: "text.append"),
            SettingsDirectoryItem(page: .videoDownloader, title: FeatureStrings.videoDownloader(language).pageTitle, icon: "lattice.video.downloader"),
            SettingsDirectoryItem(page: .scratchpad, title: FeatureStrings.scratchpad(language).pageTitle, icon: "note.text"),
            SettingsDirectoryItem(page: .media, title: s.mediaName, icon: "lattice.media"),
            SettingsDirectoryItem(page: .shelf, title: SettingsOwnershipStrings.text(.fileCache, language), icon: "tray.full"),
        ]
    }
}
