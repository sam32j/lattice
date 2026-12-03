import Foundation

/// Pure filtering for the Settings sidebar search field, so the matching
/// rules (case, accents, word prefixes) are covered by the unit harness.
enum SettingsSearchSupport {
    enum MatchRank {
        case exactTitle
        case title
        case keyword
    }

    /// Every feature contributes a localized label and exact Settings
    /// destination. Clipboard History uses its section name so it stays
    /// distinguishable from the containing Clipboard page.
    static func featureItems(language: AppLanguage,
                             title: (AppFeature) -> String) -> [SettingsSearchItem] {
        AppFeature.allCases.filter {
            $0.isHardwareSupported && $0 != .screenOCR && $0 != .colorPicker && $0 != .quickLauncher
        }.map { feature in
            SettingsSearchItem(id: .feature(feature),
                               destination: feature.settingsDestination,
                               title: feature == .clipboardHistory
                                   ? FeatureStrings.commandBar(language).sourceClipboard
                                   : title(feature),
                               icon: feature.symbolName,
                               feature: feature)
        }
    }

    static func keyboardBrightnessShortcutItem(language: AppLanguage) -> SettingsSearchItem {
        let brightness = FeatureStrings.brightness(language)
        return SettingsSearchItem(
            id: .setting(.keyboardBrightnessShortcuts),
            destination: FeatureSettingsDestination(
                .keyboard, sectionAnchor: .keyboardBrightnessShortcuts),
            title: brightness.keyboardLight,
            icon: "keyboard",
            keywords: [brightness.keyboardBrightnessShortcuts, brightness.keyboardBrightnessDecrease,
                       brightness.keyboardBrightnessIncrease, "keyboard light", "keyboard backlight"],
            feature: .brightness)
    }

    /// A dedicated page row wins over a generated feature row only when their
    /// IDs, full destinations, and the page's one-to-one feature mapping all
    /// agree. The winning page keeps its stable identity and presentation while
    /// carrying the feature identity needed for unavailable-feature routing.
    static func combinedItems(pageItems: [SettingsSearchItem],
                               featureItems: [SettingsSearchItem]) -> [SettingsSearchItem] {
        let mergedPageItems = pageItems.map { pageItem -> SettingsSearchItem in
            guard let match = featureItems.first(where: {
                shouldMerge(pageItem: pageItem, featureItem: $0)
            }) else { return pageItem }
            var merged = pageItem
            merged.feature = match.feature
            return merged
        }
        let dedupedFeatureItems = featureItems.filter { featureItem in
            !pageItems.contains { pageItem in
                shouldMerge(pageItem: pageItem, featureItem: featureItem)
            }
        }
        return mergedPageItems + dedupedFeatureItems
    }

    static func shouldMerge(pageItem: SettingsSearchItem,
                                    featureItem: SettingsSearchItem) -> Bool {
        guard case .page(let page) = pageItem.id,
              page == pageItem.destination.page,
              case .feature(let feature) = featureItem.id,
              featureItem.feature == feature,
              pageItem.destination == featureItem.destination else { return false }
        // A feature landing on its own section of the page (the green button
        // override on Window Layout) keeps the page alive without owning it.
        return FeatureVisibilitySupport.features(for: page)
            .filter { $0.settingsDestination == FeatureSettingsDestination(page) } == [feature]
    }

    /// Opens each feature's activation owner. Old Features identities resolve
    /// to the named owner, or General when no feature was supplied.
    static func route(for item: SettingsSearchItem,
                       isAvailable: (AppFeature) -> Bool = { $0.isAvailable })
        -> (destination: FeatureSettingsDestination, targetFeature: AppFeature?) {
        if item.destination.page == .features {
            return (item.feature?.settingsDestination ?? FeatureSettingsDestination(.general), nil)
        }
        return (item.destination, nil)
    }

    /// Dedicated pages own their install controls even while the feature is off.
    static func hasSettingsControl(_ feature: AppFeature,
                                           isAvailable: (AppFeature) -> Bool) -> Bool {
        feature.isHardwareSupported && (feature.isManagedOnDedicatedPage
            || feature.isVisibleInSettings(isAvailable: isAvailable))
    }

    /// A page row carrying its page's own feature, like Window Layout, still
    /// leads to that page while another feature there keeps it in the
    /// sidebar, like the green button override with Window Layout removed.
    static func leadsToVisiblePage(_ item: SettingsSearchItem,
                                           isAvailable: (AppFeature) -> Bool) -> Bool {
        guard case .page(let page) = item.id, item.destination.page == page else { return false }
        return FeatureVisibilitySupport.isPageVisible(page, isAvailable: isAvailable)
    }

    static func route(for suggestion: SettingsSearchSuggestion,
                      isAvailable: (AppFeature) -> Bool = { $0.isAvailable })
        -> (destination: FeatureSettingsDestination, targetFeature: AppFeature?) {
        if let feature = suggestion.featureHubTarget {
            return (feature.settingsDestination, nil)
        }
        return route(for: suggestion.item, isAvailable: isAvailable)
    }

    /// Case-, diacritic- and width-insensitive containment: "métr" finds
    /// "Metrics", "moni" finds "Monitor". A blank query matches everything.
    /// Keywords let a page match by what lives inside it ("lid" finds
    /// Energy, "Launcher Grid" finds Quick tools), not just by its name.
    static func matches(query: String, title: String, keywords: [String] = [], aliases: [String] = []) -> Bool {
        let foldedQuery = fold(query)
        guard !foldedQuery.isEmpty else { return true }
        return matchRank(foldedQuery: foldedQuery, title: title, keywords: keywords, aliases: aliases) != nil
    }

    /// Filters and ranks one query in a single stable pass: exact normalized
    /// titles, then title containment, then keyword-only matches.
    static func matchingItems(query: String,
                               items: [SettingsSearchItem]) -> [SettingsSearchItem] {
        let foldedQuery = fold(query)
        guard !foldedQuery.isEmpty else { return items }

        var exactTitleMatches: [SettingsSearchItem] = []
        var titleMatches: [SettingsSearchItem] = []
        var keywordMatches: [SettingsSearchItem] = []
        for item in items {
            switch matchRank(foldedQuery: foldedQuery,
                             title: item.title,
                             keywords: item.keywords,
                             aliases: item.aliases,
                             keywordAliases: item.keywordAliases) {
            case .exactTitle: exactTitleMatches.append(item)
            case .title: titleMatches.append(item)
            case .keyword: keywordMatches.append(item)
            case nil: break
            }
        }
        return exactTitleMatches + titleMatches + keywordMatches
    }

    /// Groups ranked matches beneath their main Settings pages. Page keywords
    /// become visible setting rows instead of silently producing only a page
    /// result, and generated feature rows retain their anchored destinations.
    static func groupedMatchingItems(query: String,
                                     items: [SettingsSearchItem],
                                     isAvailable: (AppFeature) -> Bool = { $0.isAvailable },
                                     isSettingOn: (String) -> Bool = { UserDefaults.standard.bool(forKey: $0) },
                                     isConditionMet: (SettingsSearchCondition) -> Bool = { _ in true })
        -> [SettingsSearchGroup] {
        let foldedQuery = fold(query)
        guard !foldedQuery.isEmpty else { return [] }

        let navigableItems = items.compactMap { item -> SettingsSearchItem? in
            if let feature = item.feature, !hasSettingsControl(feature, isAvailable: isAvailable),
               !leadsToVisiblePage(item, isAvailable: isAvailable) {
                // The utility itself remains navigable through its Features
                // row, but settings that do not exist until installation must
                // not make that utility appear as a field-level match. A page
                // that stays visible keeps the keywords of the features that
                // are on; the loop below drops the others.
                var fallbackItem = item
                fallbackItem.keywords = []
                fallbackItem.keywordFeatures = []
                fallbackItem.keywordRequirements = []
                fallbackItem.keywordConditions = []
                fallbackItem.keywordAnchors = []
                fallbackItem.keywordDestinations = []
                fallbackItem.keywordAliases = []
                return fallbackItem
            }
            guard FeatureVisibilitySupport.isPageVisible(
                item.destination.page, isAvailable: isAvailable) else { return nil }
            return item
        }

        let pagePairs: [(SettingsPage, SettingsSearchItem)] = navigableItems.compactMap { item in
            guard case .page(let page) = item.id,
                  item.destination.page == page,
                  FeatureVisibilitySupport.isPageVisible(page, isAvailable: isAvailable)
            else { return nil }
            return (page, item)
        }
        let pageItems = Dictionary(uniqueKeysWithValues: pagePairs)
        // A feature with its own sidebar row heads its own group, so a
        // Bluetooth match never reads as part of Displays.
        let featureHeaders: [AppFeature: SettingsSearchItem] = Dictionary(
            navigableItems.compactMap { item -> (AppFeature, SettingsSearchItem)? in
                guard case .feature(let feature) = item.id,
                      standaloneSearchGroupFeatures.contains(feature) else { return nil }
                return (feature, item)
            },
            uniquingKeysWith: { first, _ in first })
        var builders: [SettingsSearchItem.ID: SearchGroupBuilder] = [:]
        var groupOrder: [SettingsSearchItem.ID] = []

        func groupKey(page: SettingsPage, feature: AppFeature?) -> SettingsSearchItem.ID? {
            let header: SettingsSearchItem
            if let feature, let featureHeader = featureHeaders[feature] {
                header = featureHeader
            } else if let pageItem = pageItems[page] {
                header = pageItem
            } else {
                return nil
            }
            if builders[header.id] == nil {
                builders[header.id] = SearchGroupBuilder(pageItem: header)
                groupOrder.append(header.id)
            }
            return header.id
        }

        for item in matchingItems(query: query, items: navigableItems) {
            let page = route(for: item, isAvailable: isAvailable).destination.page
            guard pageItems[page] != nil else { continue }

            let isStandaloneGroupHeader: Bool = {
                if case .feature(let feature) = item.id, standaloneSearchGroupFeatures.contains(feature) {
                    return true
                }
                return false
            }()
            let isPageGroupHeader: Bool = {
                if case .page(let itemPage) = item.id, itemPage == page {
                    return true
                }
                return false
            }()

            if isPageGroupHeader || isStandaloneGroupHeader {
                let headerFeature: AppFeature? = isStandaloneGroupHeader ? item.feature : nil
                if matchRank(foldedQuery: foldedQuery, title: item.title, keywords: [], aliases: item.aliases) != nil,
                   let key = groupKey(page: page, feature: headerFeature) {
                    builders[key]?.parentMatches = true
                }
                for (index, keyword) in item.keywords.enumerated()
                    where (fold(keyword).contains(foldedQuery)
                           || (item.keywordAliases.indices.contains(index)
                               && item.keywordAliases[index].contains { fold($0).contains(foldedQuery) }))
                        && item.keywordIsShown(at: index, isSettingOn: isSettingOn, isConditionMet: isConditionMet) {
                    let keywordFeature = item.keywordFeatures.indices.contains(index)
                        ? item.keywordFeatures[index] : headerFeature
                    if let keywordFeature, !hasSettingsControl(keywordFeature, isAvailable: isAvailable) { continue }
                    guard let key = groupKey(page: page, feature: keywordFeature),
                          var builder = builders[key] else { continue }
                    let foldedKeyword = fold(keyword)
                    if fold(builder.pageItem.title) == foldedKeyword {
                        builder.parentMatches = true
                        builders[key] = builder
                        continue
                    }
                    let keywordDestination = item.keywordDestinations.indices.contains(index)
                        ? item.keywordDestinations[index] : nil
                    let keywordAnchor = item.keywordAnchors.indices.contains(index)
                        ? item.keywordAnchors[index] : nil
                    let resolvedDestination = keywordDestination
                        ?? keywordAnchor.map { FeatureSettingsDestination($0.page, sectionAnchor: $0) }
                        ?? keywordFeature?.settingsDestination
                        ?? builder.pageItem.destination
                    let suggestionItem = SettingsSearchItem(
                        id: keywordFeature.map(SettingsSearchItem.ID.feature) ?? builder.pageItem.id,
                        destination: resolvedDestination,
                        title: keyword,
                        icon: keywordFeature?.symbolName ?? builder.pageItem.icon,
                        feature: keywordFeature ?? builder.pageItem.feature)
                    appendSuggestion(
                        SettingsSearchSuggestion(id: .keyword(page, index),
                                                 title: keyword,
                                                 icon: suggestionItem.icon,
                                                 item: suggestionItem,
                                                 featureHubTarget: page == .features
                                                    ? keywordFeature : nil),
                        to: &builder)
                    builders[key] = builder
                }
            } else {
                guard let key = groupKey(page: page, feature: item.feature),
                      var builder = builders[key] else { continue }
                if key == item.id {
                    builder.parentMatches = true
                } else {
                    appendSuggestion(
                        SettingsSearchSuggestion(id: .item(page, item.id),
                                                 title: item.title,
                                                 icon: item.icon,
                                                 item: item),
                        to: &builder)
                }
                builders[key] = builder
            }
        }

        return groupOrder.compactMap { key in
            guard let builder = builders[key],
                  builder.parentMatches || !builder.suggestions.isEmpty else { return nil }
            return SettingsSearchGroup(pageItem: builder.pageItem,
                                       parentMatches: builder.parentMatches,
                                       suggestions: builder.suggestions)
        }
    }

    /// Features that sit on a shared page but own a sidebar row of their own.
    /// Search heads their matches with that row instead of the page.
    static let standaloneSearchGroupFeatures: Set<AppFeature> = [.keepAwake]

    struct SearchGroupBuilder {
        let pageItem: SettingsSearchItem
        var parentMatches = false
        var suggestions: [SettingsSearchSuggestion] = []
    }

    static func appendSuggestion(_ suggestion: SettingsSearchSuggestion,
                                         to builder: inout SearchGroupBuilder) {
        if let existingIndex = builder.suggestions.firstIndex(where: {
            fold($0.title) == fold(suggestion.title)
        }) {
            let existingHasAnchor = builder.suggestions[existingIndex].item.destination.sectionAnchor != nil
            let newHasAnchor = suggestion.item.destination.sectionAnchor != nil
            if !existingHasAnchor && newHasAnchor {
                builder.suggestions[existingIndex] = suggestion
            }
            return
        }
        builder.suggestions.append(suggestion)
    }

    /// Every former screen-tool page remains discoverable after those settings
    /// move behind the single Screen capture destination.
}
