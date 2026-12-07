// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Settings window with named tools in the sidebar. The detail keeps each
/// tool's existing settings and section anchor.
struct SettingsView: View {
    @ObservedObject var l10n = L10n.shared
    @ObservedObject var router = SettingsRouter.shared
    @ObservedObject var features = FeatureRuntime.shared
    @AppStorage(DefaultsKey.superKeySource) var superKeySourceRaw =
        SuperKeySource.capsLock.rawValue
    @State var searchQuery = ""
    @State var activeSearchIndex: Int?
    @State var directoryCache = SettingsDirectoryCache()
    @State var navigationFromSidebar = false
    @State var detailIsScrolled = false
    /// The page on screen keeps a segmented control in the header, which
    /// draws the scrolled header itself.
    @State var detailHasHeaderBar = false
    /// The row just picked in the sidebar, until the router has taken it.
    @State var sidebarPick: SettingsSidebarItem.ID?
    @FocusState var sidebarSearchFocused: Bool

    struct SearchResultsSnapshot: Equatable {
        let query: String
        let groups: [SettingsSearchGroup]

        var isBlank: Bool {
            query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        var items: [SettingsSearchSuggestion] {
            groups.flatMap { group in
                (group.parentMatches ? [group.parentSuggestion] : []) + group.suggestions
            }
        }

        var ids: [SettingsSearchSuggestion.ID] { items.map(\.id) }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.query == rhs.query && lhs.ids == rhs.ids
        }
    }

    var sidebarSections: [SettingsSidebarSection] {
        directoryCache.navigation(
            strings: l10n.s, language: l10n.language,
            superKeySource: SuperKeySource.sanitized(superKeySourceRaw),
            featureRevision: features.revision,
            isAvailable: { features.isAvailable($0) })
    }

    var sidebarItems: [SettingsSidebarItem] {
        _ = sidebarSections
        return directoryCache.items
    }

    var sidebarSelection: Binding<SettingsSidebarItem.ID?> {
        Binding(
            get: {
                sidebarPick ?? SettingsSidebarSupport.selection(
                    for: router.destination, in: sidebarItems,
                    preferredID: router.sidebarFeature.map { .feature($0) })
            },
            // The list sets its selection during a view update, where the
            // router must not publish, so the pick is routed once it ends.
            set: { selectedID in
                guard let selectedID,
                      sidebarItems.contains(where: { $0.id == selectedID }) else { return }
                sidebarPick = selectedID
            }
        )
    }

    func routeSidebarPick(_ selectedID: SettingsSidebarItem.ID?) {
        guard let selectedID else { return }
        sidebarPick = nil
        guard let item = sidebarItems.first(where: { $0.id == selectedID }) else { return }
        let feature: AppFeature?
        if case .feature(let selectedFeature) = selectedID {
            feature = selectedFeature
        } else {
            feature = nil
        }
        navigationFromSidebar = true
        router.request(item.destination, sidebarFeature: feature, highlight: selectedID != .feature(.brightness))
    }

    var body: some View {
        let searchResults: SearchResultsSnapshot = {
            guard hasSearchQuery else { return SearchResultsSnapshot(query: searchQuery, groups: []) }
            return SearchResultsSnapshot(
                query: searchQuery,
                groups: SettingsSearchSupport.groupedMatchingItems(
                    query: searchQuery,
                    items: directoryCache.search(
                        strings: l10n.s, language: l10n.language,
                        superKeySource: SuperKeySource.sanitized(superKeySourceRaw),
                        featureRevision: features.revision),
                    isAvailable: { features.isAvailable($0) },
                    isConditionMet: SettingsSearchCondition.evaluateLive))
        }()

        NavigationSplitView(columnVisibility: .constant(.all)) {
            sidebar(searchResults: searchResults)
                .navigationSplitViewColumnWidth(min: SettingsSidebarConfiguration.width, ideal: SettingsSidebarConfiguration.width, max: SettingsSidebarConfiguration.width)
                .background { Color(nsColor: SettingsSidebarConfiguration.backgroundColor).ignoresSafeArea(.container, edges: .top) }
        } detail: {
            // List-heavy pages must receive a viewport, not an unconstrained
            // ideal height that can push their header outside the window.
            SettingsDetailViewport {
                scrollEdgeDetail
                    .settingsSectionFocus(for: router.page)
                    .environment(\.settingsDetailScrolled, detailIsScrolled)
                    .onPreferenceChange(SettingsHasHeaderBarKey.self) { detailHasHeaderBar = $0 }
            }
            .toolbar { settingsNavigationToolbar }
            .toolbarBackground(toolbarShowsScrolled ? .visible : .hidden, for: .windowToolbar)
            .background(SettingsToolbarBackdrop(isScrolled: toolbarShowsScrolled))
            .background { Color(nsColor: .textBackgroundColor).ignoresSafeArea(.container, edges: .top) }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .toolbar(removing: defaultTitleItem)
        .frame(minWidth: 772, maxWidth: 772, minHeight: 528, maxHeight: .infinity)
        .onAppear {
            ensureVisiblePage()
        }
        .onChange(of: features.revision) { _, _ in ensureVisiblePage() }
        .onChange(of: searchResults, initial: true) { previous, current in
            updateSearchSelection(previous: previous, current: current)
        }
        .onChange(of: router.requestID) { _, _ in
            ensureVisiblePage()
        }
        .onChange(of: router.page) { _, _ in
            if #available(macOS 15, *) { detailIsScrolled = false }
        }
    }

    @ToolbarContentBuilder
    var settingsNavigationToolbar: some ToolbarContent {
        // One standard group: macOS 26 draws both chevrons in one frosted
        // glass capsule, as System Settings does.
        ToolbarItemGroup(placement: .navigation) { settingsNavigationButtons }
        // Recreate only the native title item when its text changes. Reusing
        // the previous item can retain an obsolete width until a scroll redraw.
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            // Items side by side in one placement share one glass background;
            // the spacer keeps the title's hidden background from hiding the
            // back/forward capsule too.
            ToolbarSpacer(.fixed, placement: .navigation)
            ToolbarItem(id: "settings-title-\(detailTitle)", placement: .navigation) {
                toolbarTitle
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarSpacer(.flexible, placement: .primaryAction)
        } else {
            ToolbarItem(id: "settings-title-\(detailTitle)", placement: .navigation) {
                toolbarTitle
            }
        }
#else
        ToolbarItem(id: "settings-title-\(detailTitle)", placement: .navigation) {
            toolbarTitle
        }
#endif
    }

    @ViewBuilder
    var settingsNavigationButtons: some View {
        let strings = SettingsNavigationStrings.localized(l10n.language)
        Button {
            router.goBack(isPageVisible: isPageVisible)
        } label: {
            Label(strings.back, systemImage: "chevron.backward")
        }
        .disabled(!router.canGoBack(isPageVisible: isPageVisible))
        .help(strings.back)

        Button {
            router.goForward(isPageVisible: isPageVisible)
        } label: {
            Label(strings.forward, systemImage: "chevron.forward")
        }
        .disabled(!router.canGoForward(isPageVisible: isPageVisible))
        .help(strings.forward)
    }

    var defaultTitleItem: ToolbarDefaultItemKind? {
        if #available(macOS 15, *) { return .title }
        return nil
    }

    var toolbarTitle: some View {
        Text(detailTitle)
            .font(.system(size: 17, weight: .semibold))
            .padding(.leading, 10)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("settings-page-title")
            // A toolbar item takes the mouse-down, so the title bar could be
            // dragged everywhere but on its own title. The title has no
            // controls, so a drag view laid over it gives the window back.
            .overlay(SettingsTitleDragArea())
    }

    /// The window's own scrolled toolbar: not on a page whose header bar
    /// draws one surface for both.
    var toolbarShowsScrolled: Bool { detailIsScrolled && !detailHasHeaderBar }

    @ViewBuilder
    var scrollEdgeDetail: some View {
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            observedScrollDetail
                .scrollEdgeEffectStyle(detailHasHeaderBar ? .soft : .hard, for: .top)
        } else {
            observedScrollDetail
        }
#else
        observedScrollDetail
#endif
    }

    @ViewBuilder
    var observedScrollDetail: some View {
        if #available(macOS 15, *) {
            detail.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0.5
            } action: { _, isScrolled in
                detailIsScrolled = isScrolled
            }
        } else {
            detail.onAppear { detailIsScrolled = true }
        }
    }

    func handleSearchKey(_ keyCode: UInt16,
                                  searchResults: [SettingsSearchSuggestion]) -> Bool {
        switch keyCode {
        case 126: // Up
            guard !searchResults.isEmpty else { return false }
            activeSearchIndex = SettingsSearchSupport.moveSelection(
                index: activeSearchIndex, delta: -1, count: searchResults.count)
            return true
        case 125: // Down
            guard !searchResults.isEmpty else { return false }
            activeSearchIndex = SettingsSearchSupport.moveSelection(
                index: activeSearchIndex, delta: 1, count: searchResults.count)
            return true
        case 36, 76: // Return / Keypad Enter
            guard let index = activeSearchIndex,
                  searchResults.indices.contains(index) else { return false }
            requestSearchItem(searchResults[index])
            return true
        default:
            return false
        }
    }

    func updateSearchSelection(previous: SearchResultsSnapshot,
                                       current: SearchResultsSnapshot) {
        guard !current.isBlank, !current.items.isEmpty else {
            activeSearchIndex = nil
            return
        }
        if previous.query != current.query {
            activeSearchIndex = 0
        } else if previous.ids != current.ids {
            activeSearchIndex = SettingsSearchSupport.reconciledSelection(
                index: activeSearchIndex,
                previousIDs: previous.ids,
                resultIDs: current.ids)
        }
    }

    func requestSearchItem(_ suggestion: SettingsSearchSuggestion) {
        let routed = SettingsSearchSupport.route(for: suggestion)
        let highlightTitle: String? = {
            if case .keyword = suggestion.id, routed.destination.sectionAnchor == nil {
                return suggestion.title
            }
            return nil
        }()
        router.request(routed.destination, targetFeature: routed.targetFeature,
                       sidebarFeature: suggestion.item.feature,
                       highlightTitle: highlightTitle)
    }

    /// Legacy destinations fall back to General. Disabling a feature keeps
    /// its owning destination and navigation history reachable.
    func ensureVisiblePage() {
        if !isPageVisible(router.page) {
            router.page = .general
            return
        }
        if let fallback = SettingsSidebarSupport.fallbackDestination(
            for: router.destination, in: sidebarItems) {
            router.request(fallback, replacingVisit: true)
        }
    }

    func isPageVisible(_ page: SettingsPage) -> Bool {
        FeatureVisibilitySupport.isPageVisible(page, isAvailable: { $0.isAvailable })
    }


}
