// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Runtime hardware or compound preference condition for conditional Settings sections.
enum SettingsSearchCondition: Hashable {
    case keyboardLightSupported
    case hasInternalBattery
    case captureEnabled
    case captureSharingVisible
    case islandEnabled
    case fileCacheFloats
    case agentsEnabled
    case menuBarIconVisible
    case menuBarReadingsAvailable

    /// Shared visibility predicate for the Capture Sharing card so the view
    /// and search catalog cannot drift apart.
    static func isCaptureSharingVisible(screenshotEnabled: Bool,
                                        recorderEnabled: Bool,
                                        activeCreatedLinksCount: Int) -> Bool {
        screenshotEnabled || recorderEnabled || activeCreatedLinksCount > 0
    }
}

/// One destination-aware Settings search result. Its identity is structural,
/// never derived from localized text or result ordering.
struct SettingsSearchItem: Identifiable {
    enum ID: Hashable {
        case page(SettingsPage)
        case feature(AppFeature)
        case setting(SettingsSectionAnchor)
    }

    let id: ID
    let destination: FeatureSettingsDestination
    let title: String
    let icon: String
    var keywords: [String] = []
    /// Optional feature owner for each keyword. This is parallel to
    /// `keywords`; absent entries are page-level settings.
    var keywordFeatures: [AppFeature?] = []
    /// Parallel to `keywords`: the Boolean preference that must be on for
    /// the row to be on screen. `nil` rows are shown whenever the page is.
    var keywordRequirements: [String?] = []
    /// Parallel to `keywords`: a runtime hardware or compound condition that
    /// must hold for the section to be on screen.
    var keywordConditions: [SettingsSearchCondition?] = []
    /// Parallel to `keywords`: a section that overrides the keyword
    /// feature's usual destination. `nil` keeps the feature's destination.
    var keywordAnchors: [SettingsSectionAnchor?] = []
    /// Parallel to `keywords`: an explicit destination (including subpages
    /// like Quick Status or Menu Bar) generated from view annotations.
    var keywordDestinations: [FeatureSettingsDestination?] = []
    /// Parallel to `keywords`: optional synonyms that match this specific
    /// keyword row without appearing as separate rows.
    var keywordAliases: [[String]] = []
    /// The hub feature this result represents, when it corresponds to exactly
    /// one `AppFeature` — including a dedicated page result such as Homebrew,
    /// whose `id` stays `.page(...)` for identity stability. `nil` for a
    /// purely generic page (Features itself, General, ...).
    var feature: AppFeature?
    /// Search aliases that match the containing page, but do not produce separate child suggestion rows.
    var aliases: [String] = []

    /// Whether the keyword at `index` names a row currently on screen.
    func keywordIsShown(at index: Int,
                        isSettingOn: (String) -> Bool,
                        isConditionMet: (SettingsSearchCondition) -> Bool = { _ in true }) -> Bool {
        if keywordRequirements.indices.contains(index),
           let requirement = keywordRequirements[index],
           !isSettingOn(requirement) {
            return false
        }
        if keywordConditions.indices.contains(index),
           let condition = keywordConditions[index],
           !isConditionMet(condition) {
            return false
        }
        return true
    }

    func shownKeywords(isSettingOn: (String) -> Bool,
                       isConditionMet: (SettingsSearchCondition) -> Bool = { _ in true }) -> [String] {
        keywords.indices.filter {
            keywordIsShown(at: $0, isSettingOn: isSettingOn, isConditionMet: isConditionMet)
        }.map { keywords[$0] }
    }

    func shownKeywordAliases(isSettingOn: (String) -> Bool,
                             isConditionMet: (SettingsSearchCondition) -> Bool = { _ in true }) -> [String] {
        keywords.indices.filter {
            keywordIsShown(at: $0, isSettingOn: isSettingOn, isConditionMet: isConditionMet)
        }.flatMap { index in
            keywordAliases.indices.contains(index) ? keywordAliases[index] : []
        }
    }

    func shownSearchTerms(isSettingOn: (String) -> Bool,
                          isConditionMet: (SettingsSearchCondition) -> Bool = { _ in true }) -> [String] {
        shownKeywords(isSettingOn: isSettingOn, isConditionMet: isConditionMet)
            + shownKeywordAliases(isSettingOn: isSettingOn, isConditionMet: isConditionMet)
            + aliases
    }
}

/// One selectable row inside a grouped Settings search result. A page-level
/// keyword routes to its containing page, while a feature-owned keyword keeps
/// the same exact section destination and unavailable-feature fallback as the
/// feature row itself.
struct SettingsSearchSuggestion: Identifiable {
    enum ID: Hashable {
        case page(SettingsPage)
        case item(SettingsPage, SettingsSearchItem.ID)
        case keyword(SettingsSearchItem.ID, Int)
    }

    let id: ID
    let title: String
    let icon: String
    let item: SettingsSearchItem
    /// Features-page keyword rows use this to reveal the exact utility rather
    /// than opening the hub at an unrelated scroll position.
    var featureHubTarget: AppFeature? = nil
}

/// macOS Settings-style search group: the main page is shown once, followed
/// by every matching utility or setting that lives inside it.
struct SettingsSearchGroup: Identifiable {
    let pageItem: SettingsSearchItem
    let parentMatches: Bool
    let suggestions: [SettingsSearchSuggestion]

    /// The page the group opens. A feature with its own sidebar row (see
    /// `SettingsSearchSupport.standaloneSearchGroupFeatures`) heads a group of
    /// its own on that same page, so views key rows by `pageItem.id`.
    var id: SettingsPage { pageItem.destination.page }

    var parentSuggestion: SettingsSearchSuggestion {
        let suggestionID: SettingsSearchSuggestion.ID
        if case .page(let page) = pageItem.id {
            suggestionID = .page(page)
        } else {
            suggestionID = .item(pageItem.destination.page, pageItem.id)
        }
        return SettingsSearchSuggestion(id: suggestionID, title: pageItem.title,
                                        icon: pageItem.icon, item: pageItem)
    }
}
