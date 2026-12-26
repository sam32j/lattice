// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

struct LatticeHubHostedUtility: View {
    let item: LatticeHubItem
    let notchSize: CGSize?
    let onClose: () -> Void
    @ObservedObject private var launcher = LatticeHubService.shared
    @ObservedObject private var deviceControlsNav = DeviceControlsNavigationState.shared

    private var viewportHeight: CGFloat {
        // Floating panels can be moved upward; only content taller than the
        // available display needs its own scroll viewport.
        guard let notchSize else {
            // The App Manager's tabs add a row to the header above.
            let header: CGFloat = item == .appManager ? 92 + Self.appManagerTabsHeight : 92
            return min(fallbackHeight, max(100, launcher.floatingPanelHeightBudget - header))
        }
        return notchSize.height
    }

    /// The App Manager's tab row in the floating header: the 28pt control,
    /// 5pt below it, and the header stack's 6pt above it.
    static let appManagerTabsHeight: CGFloat = 28 + 5 + 6

    private var fallbackHeight: CGFloat {
        switch item {
        case .appManager:
            // The root Hub page's height, never less than the floating
            // subpage minimum. Its tabs sit in the header, so the page under
            // them gives up their row and the window keeps the root's height.
            return max(HubScrollEdge.floatingSubpageMinimum, launcher.floatingRootPageHeight)
                - Self.appManagerTabsHeight
        case .urlCleaner:
            return URLCleanerIslandLayout.height(for: URLCleanerService.shared)
        case .deviceControls:
            return DeviceControlsNavigationState.shared.contentHeight
        case .recentCaptures:
            // Same height as All Tools, so opening it never resizes the
            // panel, but always room for three 150pt previews.
            return max(HubScrollEdge.floatingSubpageMinimum, launcher.floatingRootPageHeight)
        default:
            return 470
        }
    }

    var body: some View {
        utilityContent
            .environment(\.hubFloatingPresentation, notchSize == nil)
            // In the Dynamic Island, extend the page clip to the island's own
            // insets so Liquid Glass cards' ambient shadows are not chopped
            // into sharp 90-degree corners at the content edge.
            .clipShape(HubPageClip(cornerRadius: 0,
                                   horizontalBleed: notchSize != nil
                                       ? max(NotchLayout.horizontalInset, item == .wallpaper ? WallpaperIslandLayout.edgeFade : 0)
                                       : 0,
                                   bottomBleed: notchSize != nil ? NotchLayout.bottomInset : 0))
    }

    @ViewBuilder
    private var utilityContent: some View {
        if item == .recentCaptures {
            // Floating HUD history owns the whole viewport, not the
            // compact menu-panel list height. Island history stays horizontal.
            RecentCapturesView(onClose: onClose, showHeader: false, notchSize: notchSize,
                               fillsAvailableSpace: notchSize == nil)
                .frame(height: viewportHeight, alignment: .top)
        } else if item == .deviceControls {
            DeviceControlsHubView(onClose: onClose, notchSize: notchSize, viewportHeight: viewportHeight)
                .frame(height: viewportHeight, alignment: .top)
        } else if item == .appManager {
            // Every App Manager tab fills the panel and owns its own scroll
            // view, so headers, search fields and actions stay put rather
            // than scrolling away.
            PanelAppManagerView(onClose: onClose, showsPicker: false)
                .frame(height: viewportHeight)
        } else if item == .killProcess {
            // Its list scrolls itself; inside another scroll view it would
            // collapse to no height.
            KillProcessView(surface: notchSize == nil ? .hud : .island)
                .frame(height: viewportHeight)
        } else if item == .system {
            LatticeHubSystemUtility(notchSize: notchSize)
        } else if item == .aiUsage {
            if let notchSize {
                // The island is sized to the cards (NotchService), so the
                // page fills it exactly.
                NotchAgentsView(size: notchSize)
                    .frame(height: notchSize.height, alignment: .top)
                    .environment(\.colorScheme, .dark)
            } else {
                HubAgentsUtility(budget: max(100, launcher.floatingPanelHeightBudget - 92))
            }
        } else if item == .videoDownloader {
            VideoDownloaderHubPage(notchSize: notchSize)
        } else if item == .urlCleaner {
            PanelURLCleanerView(showHeader: false, onClose: onClose)
                .frame(height: viewportHeight, alignment: .top)
        } else if item == .wallpaper, let notchSize {
            // The island is sized to the page (WallpaperIslandLayout), which
            // pages sideways itself; an outer scroll view would only steal
            // the wheel from it.
            WallpaperSection(collapsible: false, showHeader: false, onClose: onClose)
                .frame(height: notchSize.height, alignment: .top)
        } else if item == .windowLayout {
            if let notchSize {
                // Pin the page to its top so it never re-centres while the
                // island springs; the island's page clip bounds it.
                WindowSnappingHubUtility(layoutWidth: notchSize.width, horizontalInset: 12,
                                         verticalInset: 8, showsModeSwitcher: false,
                                         drivesIslandHeight: true)
                    .frame(height: notchSize.height, alignment: .top)
            } else {
                // Never scrolls: the grid and presets use the wheel, and the
                // HUD follows the page's animated height frame by frame.
                WindowSnappingHubUtility()
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    switch item {
                    case .media:
                        PanelMediaView(showHeader: false, onClose: onClose)
                    case .urlCleaner:
                        PanelURLCleanerView(showHeader: false, onClose: onClose)
                    case .cleaner:
                        PanelCleanerView(showHeader: false, onClose: onClose)
                    case .wallpaper:
                        WallpaperSection(collapsible: false, showHeader: false, onClose: onClose)
                    default:
                        EmptyView()
                    }
                }
            }
            // Content scrolls out under a soft edge rather than being cut by
            // a hard line against the header and the bottom; the margin keeps
            // it clear of the fade until it scrolls.
            .contentMargins(.vertical, HubScrollEdge.inset, for: .scrollContent)
            .frame(height: viewportHeight)
            .hubScrollEdgeFade()
        }
    }
}

/// The Video Downloader, exactly as tall as what it shows: the field alone
/// until there is a video. The island is sized to it (NotchService).
private struct VideoDownloaderHubPage: View {
    let notchSize: CGSize?
    @ObservedObject private var downloader = VideoDownloader.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var height: CGFloat { notchSize?.height ?? downloader.panelHeight }

    var body: some View {
        NotchVideoDownloaderView(size: CGSize(width: notchSize?.width ?? 388, height: height))
            .frame(height: height, alignment: .top)
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: height)
            .onChange(of: height) { _, _ in
                if notchSize == nil && !reduceMotion {
                    LatticeHubService.shared.followContentDrivenResize(for: 0.3)
                }
            }
    }
}

/// The floating HUD's agent dashboard: as tall as its cards, so it never
/// scrolls while the display has room, with the Hub's soft edges top and
/// bottom so no card meets the header with a hard cut. Pairs cards as the
/// island does.
private struct HubAgentsUtility: View {
    let budget: CGFloat
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var accounts = CodexProfileLimitsService.shared
    // Mirror every preference read by NotchAgentsView.contentHeight(width:) so
    // toggling cards or providers updates the HUD height immediately.
    @AppStorage(DefaultsKey.notchAgentsCardOrder) private var cardOrder = ""
    @AppStorage(DefaultsKey.notchAgentsHiddenCards) private var hiddenCards = ""
    @AppStorage(DefaultsKey.notchAgentsClaude) private var claude = true
    @AppStorage(DefaultsKey.notchAgentsCodex) private var codex = true
    @AppStorage(DefaultsKey.notchAgentsOpenCode) private var opencode = true
    @AppStorage(DefaultsKey.notchAgentsCopilot) private var copilot = true
    @AppStorage(DefaultsKey.notchAgentsCursor) private var cursor = true
    @AppStorage(DefaultsKey.notchAgentsAntigravity) private var antigravity = true
    @AppStorage(DefaultsKey.notchAgentsCodexProfiles) private var codexProfiles = ""
    @AppStorage(DefaultsKey.notchAgentsClaudeProfile) private var claudeProfile = ""
    private static let width: CGFloat = 388
    /// The page while the logs are first read, or with nothing to show.
    private static let placeholderHeight: CGFloat = 140

    var body: some View {
        let _ = (cardOrder, hiddenCards, claude, codex, opencode, copilot, cursor, antigravity, codexProfiles, claudeProfile)
        let cards = NotchAgentsView.contentHeight(width: Self.width) ?? 0
        let height = min(budget, (cards > 0 ? cards : Self.placeholderHeight) + 2 * HubScrollEdge.inset)
        NotchAgentsView(size: CGSize(width: Self.width, height: height - 2 * HubScrollEdge.inset))
            .padding(.vertical, HubScrollEdge.inset)
            .frame(height: height, alignment: .top)
            .hubScrollEdgeFade()
            // Follows the HUD's appearance; the island keeps its own dark one.
    }
}

/// The soft top and bottom edges of a Hub utility that scrolls.
enum HubScrollEdge {
    /// The fade's height, and the margin that keeps content out of it at rest.
    static let inset: CGFloat = 10
    static let cornerRadius: CGFloat = 12
    /// A floating subpage that takes the All Tools page's height is never
    /// shorter than this: three of Recent Captures' 150pt previews.
    static var floatingSubpageMinimum: CGFloat { RecentCapturesView.floatingMinimumHeight }
}

extension View {
    /// Fades the top and bottom `HubScrollEdge.inset` of a scrolling area and
    /// rounds its corners; the content keeps that much room at rest, and the
    /// surface is sized to include it.
    func hubScrollEdgeFade(_ isActive: Bool = true) -> some View {
        mask {
            if isActive {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: HubScrollEdge.inset)
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: HubScrollEdge.inset)
                }
                .clipShape(RoundedRectangle(cornerRadius: HubScrollEdge.cornerRadius, style: .continuous))
            } else {
                Rectangle()
            }
        }
    }
}

private struct WindowSnappingHubUtility: View {
    var layoutWidth: CGFloat = 376
    var horizontalInset: CGFloat = 14
    var verticalInset: CGFloat = 14
    var showsModeSwitcher = true
    var drivesIslandHeight = false

    @ObservedObject private var service = WindowLayoutService.shared

    var body: some View {
        WindowSnappingControlView(
            callbacks: WindowSnappingCallbacks(
                onPreview: { rect, _ in
                    service.showPreview(normalizedRect: rect)
                },
                onSnap: { rect, _ in
                    service.hidePreview(immediately: true)
                    service.apply(normalizedRect: rect)
                },
                onAction: { action in
                    service.hidePreview(immediately: true)
                    service.apply(action.layoutAction)
                    service.refreshSnappingSessionSoon()
                },
                onLayoutTransition: { duration in
                    LatticeHubService.shared.followContentDrivenResize(for: duration)
                }
            ),
            // Cached for the session: computing it here asked the window
            // server and the front app on every redraw of the island.
            canRestore: service.snappingRestoreAvailable,
            layoutWidth: layoutWidth,
            horizontalInset: horizontalInset,
            verticalInset: verticalInset,
            showsModeSwitcher: showsModeSwitcher,
            drivesIslandHeight: drivesIslandHeight
        )
        .frame(maxWidth: .infinity, alignment: .center)
        .onAppear {
            PanelInteractionState.shared.viewKeepsPopoverOpen = true
            service.beginSnappingSession()
        }
        .onDisappear {
            PanelInteractionState.shared.viewKeepsPopoverOpen = false
            service.endSnappingSession()
        }
    }
}

private struct LatticeHubSystemUtility: View {
    let notchSize: CGSize?
    @ObservedObject private var navigation = SystemNavigationState.shared
    @ObservedObject private var launcher = LatticeHubService.shared
    @ObservedObject private var deviceControlsNav = DeviceControlsNavigationState.shared
    @State private var floatingDetailNaturalHeight: CGFloat = 470

    var body: some View {
        if let notchSize, navigation.selectedMetric != .cpu {
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            // The island is sized to the page, so a page never scrolls at
            // rest: no soft edges and no room kept for them, like CPU's.
            .frame(height: notchSize.height)
        } else if notchSize == nil, navigation.selectedMetric != nil,
                  navigation.selectedMetric != .cpu {
            // A detail that fits takes its natural height with no viewport,
            // so a section opening inside it and the panel following it move
            // in the same frame. Only a detail taller than the panel scrolls.
            let limit = max(100, launcher.floatingPanelHeightBudget - 92)
            let measured = content
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    if height > 0, abs(floatingDetailNaturalHeight - height) > 0.5 {
                        floatingDetailNaturalHeight = height
                    }
                }
            if floatingDetailNaturalHeight > limit {
                ScrollView { measured }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: limit)
            } else {
                measured
            }
        } else {
            content
                .frame(height: notchSize?.height, alignment: .top)
        }
    }

    @ViewBuilder private var content: some View {
        if let metric = navigation.selectedMetric {
            MetricDetailView(kind: metric, presentation: notchSize == nil ? .hubPanel : .island)
                .id(metric)
                .padding(.horizontal, 4)
                .transition(.opacity)
        } else {
            NotchSystemView { kind in
                if notchSize != nil {
                    NotchService.shared.holdPageTransitionSnapshot()
                    navigation.selectMetric(kind)
                    NotchService.shared.refreshPresentation(transitionContent: .page)
                } else {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        navigation.selectMetric(kind)
                    }
                }
            }
            .transition(.opacity)
        }
    }
}
