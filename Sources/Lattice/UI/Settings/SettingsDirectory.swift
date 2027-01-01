// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// One Settings page as the sidebar and the command bar present it.
struct SettingsDirectoryItem: Identifiable {
    let page: SettingsPage
    let title: String
    let icon: String
    var id: SettingsPage { page }

    init(page: SettingsPage, title: String, icon: String) {
        self.page = page
        self.title = title
        self.icon = icon
    }
}

/// The single map of the Settings window: sections, pages, icons and search
/// keywords. The sidebar draws its tool list from these pages; the command bar
/// searches them. One list, so a page added here is findable everywhere.
enum SettingsDirectory {
    /// Shared pages whose tools cover the page without a separate overview row.
    private static let toolOnlyPages: Set<SettingsPage> = [
        .energy, .dock, .clipboard,
    ]

    /// Keep the directory's destinations, but show the most useful groups
    /// first and separate everyday controls from the longer tool list.
    static func sidebarSections(_ s: Strings,
                                language: AppLanguage,
                                superKeySource: SuperKeySource = SuperKeyService.shared.source,
                                keyboardLightSupported: Bool = BrightnessService.keyboardLightIsSupported,
                                isAvailable: (AppFeature) -> Bool) -> [SettingsSidebarSection] {
        let hub = FeatureStrings.catalog(language)
        return sections(
            s, language: language, superKeySource: superKeySource
        ).enumerated().compactMap { index, section -> SettingsSidebarSection? in
            let items = section.items.flatMap { pageItem -> [SettingsSidebarItem] in
                let pageFeatures = FeatureVisibilitySupport.features(for: pageItem.page)
                var rows = SettingsSidebarSupport.items(
                    page: pageItem.page, title: pageItem.title, icon: pageItem.icon,
                    preferredFeatures: pageFeatures,
                    includePage: !toolOnlyPages.contains(pageItem.page),
                    isAvailable: isAvailable) { feature in
                        if feature == .clipboardHistory {
                            return FeatureStrings.clipboard(language).title
                        }
                        return feature.hubTitle(s, hub: hub, language: language)
                    }
                if pageItem.page == .energy, pageFeatures.contains(.brightness),
                   AppFeature.extraBrightness.isHardwareSupported,
                   !rows.contains(where: { $0.id == .feature(.brightness) }) {
                    rows.removeAll { $0.id == .page(.energy) }
                    rows.insert(SettingsSidebarItem(
                        id: .feature(.brightness),
                        destination: FeatureSettingsDestination(.energy, sectionAnchor: .brightness),
                        title: FeatureStrings.brightness(language).pageTitle, icon: "display.2"), at: 0)
                }
                if pageItem.page == .energy {
                    rows.removeAll { $0.id == .feature(.keepAwake) }
                }
                if pageItem.page == .monitor, AppFeature.keepAwake.isVisibleInSettings(isAvailable: isAvailable) {
                    rows.insert(SettingsSidebarItem(
                        id: .feature(.keepAwake), destination: AppFeature.keepAwake.settingsDestination,
                        title: s.stayAwakeTitle, icon: AppFeature.keepAwake.symbolName), at: 0)
                }
                return rows
            }
            guard !items.isEmpty else { return nil }
            var finalItems = items
            if section.title == SettingsOwnershipStrings.text(.utilities, language) {
                finalItems.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            }
            return SettingsSidebarSection(id: index, title: section.title, items: finalItems)
        }
    }

    static func sidebarItems(_ s: Strings,
                             language: AppLanguage,
                             superKeySource: SuperKeySource = SuperKeyService.shared.source,
                             isAvailable: (AppFeature) -> Bool) -> [SettingsSidebarItem] {
        sidebarSections(s, language: language, superKeySource: superKeySource,
                        isAvailable: isAvailable).flatMap(\.items)
    }

    /// Destination-aware rows for focused Settings and Command Bar search.
    /// Page rows come from the real Settings sections; searchable sub-items
    /// and aliases come exclusively from `SettingsSearchCatalog`, generated at
    /// build time from `.settingsSearchable(...)` annotations on the SwiftUI views.
    static func searchItems(_ s: Strings,
                            language: AppLanguage,
                            superKeySource: SuperKeySource = SuperKeyService.shared.source) -> [SettingsSearchItem] {
        var result: [SettingsSearchItem] = sections(s, language: language, superKeySource: superKeySource)
            .flatMap(\.items).map { item in
                let allEntries = SettingsSearchCatalog.entries(for: item.page, strings: s, language: language)
                let entries = item.page == .energy
                    ? allEntries.filter { $0.feature != .keepAwake }
                    : allEntries
                return SettingsSearchItem(
                    id: .page(item.page),
                    destination: FeatureSettingsDestination(item.page),
                    title: item.title,
                    icon: item.icon,
                    keywords: entries.map(\.title),
                    keywordFeatures: entries.map(\.feature),
                    keywordRequirements: entries.map(\.shownWhen),
                    keywordConditions: entries.map(\.shownIf),
                    keywordAnchors: entries.map(\.destination.sectionAnchor),
                    keywordDestinations: entries.map { Optional($0.destination) },
                    keywordAliases: entries.map(\.aliases),
                    aliases: SettingsSearchCatalog.aliases(for: item.page, strings: s, language: language)
                )
            }
        let keepAwakeEntries = SettingsSearchCatalog.entries(for: .energy, strings: s, language: language)
            .filter { $0.feature == .keepAwake }
        result.append(SettingsSearchItem(
            id: .feature(.keepAwake),
            destination: AppFeature.keepAwake.settingsDestination,
            title: s.stayAwakeTitle,
            icon: AppFeature.keepAwake.symbolName,
            keywords: keepAwakeEntries.map(\.title),
            keywordFeatures: keepAwakeEntries.map(\.feature),
            keywordRequirements: keepAwakeEntries.map(\.shownWhen),
            keywordConditions: keepAwakeEntries.map(\.shownIf),
            keywordAnchors: keepAwakeEntries.map(\.destination.sectionAnchor),
            keywordDestinations: keepAwakeEntries.map { Optional($0.destination) },
            keywordAliases: keepAwakeEntries.map(\.aliases),
            feature: .keepAwake,
            aliases: []
        ))
        return result
    }
}

extension SettingsSearchCondition {
    static func evaluateLive(_ condition: SettingsSearchCondition) -> Bool {
        switch condition {
        case .keyboardLightSupported:
            return BrightnessService.keyboardLightIsSupported
        case .hasInternalBattery:
            return PowerSampler.hasInternalBattery
        case .captureEnabled:
            return UserDefaults.standard.bool(forKey: DefaultsKey.screenshotEnabled)
                || UserDefaults.standard.bool(forKey: DefaultsKey.screenRecorderEnabled)
        case .captureSharingVisible:
            let screenshotEnabled = UserDefaults.standard.bool(forKey: DefaultsKey.screenshotEnabled)
            let recorderEnabled = UserDefaults.standard.bool(forKey: DefaultsKey.screenRecorderEnabled)
            if screenshotEnabled || recorderEnabled {
                return true
            }
            let countActiveLinks: @MainActor () -> Int = {
                let now = Date()
                return ScreenshotShareService.shared.records.filter { $0.expiresAt > now }.count
                    + RecordingShareService.shared.records.filter { $0.expiresAt > now }.count
            }
            let activeLinks = Thread.isMainThread
                ? MainActor.assumeIsolated(countActiveLinks)
                : DispatchQueue.main.sync { MainActor.assumeIsolated(countActiveLinks) }
            return isCaptureSharingVisible(
                screenshotEnabled: screenshotEnabled,
                recorderEnabled: recorderEnabled,
                activeCreatedLinksCount: activeLinks
            )
        case .islandEnabled:
            return UserDefaults.standard.bool(forKey: DefaultsKey.notchEnabled)
                && FeatureRuntime.shared.isAvailable(.notch)
        case .fileCacheFloats:
            return !NotchSupport.routesShelf()
                && UserDefaults.standard.bool(forKey: DefaultsKey.shelfDropZoneEnabled)
        case .agentsEnabled:
            return UserDefaults.standard.bool(forKey: DefaultsKey.notchAgentsEnabled)
                && FeatureRuntime.shared.isAvailable(.notchAgents)
        case .menuBarIconVisible:
            return !UserDefaults.standard.bool(forKey: DefaultsKey.notchHidesMenuBarIcon)
        case .menuBarReadingsAvailable:
            return MenuBarMetric.anyReadingAvailable
        }
    }
}
