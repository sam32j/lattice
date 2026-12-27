// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

struct LatticeHubView: View {
    var notchSize: CGSize? = nil
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var l10n = L10n.shared
    @ObservedObject var launcher = LatticeHubService.shared
    @ObservedObject var captureHistory = RecentCaptureService.shared
    @ObservedObject var features = FeatureRuntime.shared
    @ObservedObject var recorder = ScreenRecorderService.shared
    @ObservedObject var appUpdates = AppUpdatesService.shared
    @ObservedObject var editing = LatticeHubService.shared.editingPresentation
    @ObservedObject var service = NotchService.shared
    @ObservedObject var updates = UpdateService.shared
    @ObservedObject var notifications = NotchNotificationService.shared
    @ObservedObject var dnd = DoNotDisturbState.shared
    @ObservedObject var systemNav = SystemNavigationState.shared
    @ObservedObject var deviceControlsNav = DeviceControlsNavigationState.shared
    /// Non-observing owner for `HubDragSession` so `LatticeHubView.body`
    /// never re-evaluates on per-frame drag target changes; only the specific
    /// leaf views that render drag feedback subscribe to the slices they need.
    private final class DragSessionOwner: ObservableObject {
        let session = HubDragSession()
    }
    @StateObject private var dragOwner = DragSessionOwner()
    var dragSession: HubDragSession { dragOwner.session }
    /// The page of tools in view, followed only by the strip's edges.
    @State var stripPage = HubVisiblePage()
    @AppStorage(DefaultsKey.notchSize) private var islandSize = NotchSize.spacious.rawValue

    // App Volumes takes Device Controls' place within one page, whose content
    // follows the subpage at once, so it fades in alone.
    @State private var subpageFadeProgress = 1.0
    @State private var subpageFadeGeneration = 0

    // The grid viewport gives up space to the editor from its BOTTOM if the
    // panel reaches the screen limit; the header, controls, and first grid
    // row never move.
    @State private var floatingAccordionHeight: CGFloat = 0
    @State private var floatingEditorNaturalHeight: CGFloat = 1

    private var floatingControlsHeight: CGFloat {
        let rows = HubControlAction.rows(launcher.visibleControls)
        let count = (rows.first.isEmpty ? 0 : 1) + (rows.second.isEmpty ? 0 : 1)
        return count == 0 ? 0 : CGFloat(count) * 32 + CGFloat(count - 1) * 6 + 8
    }

    // A stable presentation-time limit shared by the grid and Manage Tools.
    // Never derive this from the panel's animated frame.
    private var floatingHeightBudget: CGFloat {
        max(240, launcher.floatingPanelHeightBudget)
    }

    private var floatingEditorViewportLimit: CGFloat {
        // Reserve room for at least one visible tool row; the editor itself
        // scrolls if the available-tray content exceeds the screen budget.
        max(80, floatingHeightBudget - floatingControlsHeight - 94 - 80)
    }

    private var floatingGridViewportHeight: CGFloat {
        // Header, surrounding padding, vertical gaps and rounded corners.
        max(80, floatingHeightBudget - floatingControlsHeight - 94 - floatingAccordionHeight)
    }

    var customizationText: HubCustomizationStrings { FeatureStrings.hubCustomization(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if notchSize == nil {
                header
                    .transaction { $0.animation = nil }
                    .padding(.bottom, 12)
            }
            mainContent
            if launcher.activeUtility == nil || notchSize == nil {
                if notchSize != nil {
                    editingContent.padding(.top, 6)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(editing.isExpanded ? 1 : 0)
                        .allowsHitTesting(launcher.isEditing && editing.isExpanded)
                        .accessibilityHidden(!editing.isExpanded)
                } else {
                    // Kept, closed, behind a tool's page: building it again
                    // would hold up the way back to All Tools.
                    HubEditorReveal(isExpanded: editing.isExpanded && launcher.activeUtility == nil) {
                        ScrollView(.vertical) {
                            editingContent.padding(.top, 12)
                                .fixedSize(horizontal: false, vertical: true)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                    if height > 0, abs(floatingEditorNaturalHeight - height) > 0.5 {
                                        floatingEditorNaturalHeight = height
                                    }
                                }
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(height: min(floatingEditorNaturalHeight,
                                           floatingEditorViewportLimit))
                    }
                    .disabled(launcher.activeUtility != nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if abs(floatingAccordionHeight - height) > 0.5 {
                            floatingAccordionHeight = height
                        }
                    }
                }
            }
        }
        .padding(notchSize == nil ? 16 : 0)
        .frame(width: notchSize?.width ?? 420,
               height: notchSize?.height,
               alignment: .top)
        .fixedSize(horizontal: false, vertical: notchSize == nil)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            if notchSize == nil { launcher.updatePanelSize(size) }
        }
        // Native window bounds and the intrinsic HUD content are different
        // sizes for most of a grow/shrink animation. Never let the hosting view
        // center that oversized content inside the smaller window: align its
        // natural-height page at the TOP and clip only at the bottom edge.
        .modifier(HubTopPinnedViewport(enabled: notchSize == nil))
        .frame(maxHeight: .infinity, alignment: .top)
        .modifier(HubFloatingSurface(surface: launcher.panelResizer.surface, enabled: notchSize == nil))
        // In the island the page clip extends into the island's margins so
        // pressed tiles and Liquid Glass cards' shadows fade smoothly into the
        // island's own rounded outline rather than cutting off at 90 degrees.
        .clipShape(HubPageClip(cornerRadius: 0,
                               horizontalBleed: notchSize == nil ? 0 : max(24, NotchLayout.horizontalInset),
                               bottomBleed: notchSize != nil ? NotchLayout.bottomInset + service.pageClipOverflow : 0))
        // Dark like the island, so content reads over the dark upper glass.
        .environment(\.colorScheme, .dark)
        .transaction { if reduceMotion { $0.animation = nil } }
        .notchBand(leading: {
            if notchSize != nil {
                if let utility = launcher.activeUtility {
                    let backTitle: String = {
                        if utility == .system, systemNav.selectedMetric != nil {
                            return utility.title(language: l10n.language)
                        } else if utility == .deviceControls, DeviceControlsNavigationState.shared.currentSubpage == .appVolumes {
                            return LatticeHubItem.deviceControlsShortTitle(language: l10n.language)
                        } else {
                            return SettingsFollowupStrings.text(.allTools, l10n.language)
                        }
                    }()
                    NotchBandBackButton(title: backTitle, showsTitle: true, action: {
                        if let custom = NotchService.shared.customBackAction, custom() { return }
                        if utility == .deviceControls, DeviceControlsNavigationState.shared.currentSubpage == .appVolumes {
                            NotchService.shared.showDeviceControlsSubpage(.main)
                        } else if utility == .system, systemNav.selectedMetric != nil {
                            NotchService.shared.holdPageTransitionSnapshot()
                            systemNav.reset()
                            NotchService.shared.refreshPresentation(transitionContent: .page)
                            SystemMonitor.shared.scheduleCPUWarmUpIfNeeded()
                        } else {
                            // `closeUtility()` resets `SystemNavigationState`, and
                            // `activeUtility.didSet` resets `DeviceControlsNavigationState`
                            // once `activeUtility` is nil so its subpage publisher does
                            // not fire a second `.page` transition.
                            launcher.closeUtility()
                        }
                    })
                } else if launcher.isEditing {
                    Text(NotchQuickActionsCopy.editingTools(l10n.language))
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                } else {
                    HStack(spacing: rowSpacing) {
                        islandToolsMenuButton
                        if updateOffered {
                            islandUpdateButton
                        }
                    }
                }
            }
        }, trailing: {
            if notchSize != nil {
                if launcher.activeUtility != nil {
                    HStack(spacing: rowSpacing) {
                        if launcher.activeUtility == .recentCaptures {
                            NotchClearCapturesButton()
                        }
                        if launcher.activeUtility == .system {
                            islandActivityMonitorButton
                        }
                        if launcher.activeUtility == .aiUsage {
                            NotchAgentPeriodMenu(surface: .island)
                        }
                        if launcher.activeUtility == .killProcess {
                            // No search field in the island: the band holds the
                            // triage scope and a jump to the full Settings list.
                            ProcessManagerScopeMenu(surface: .island)
                                .font(.system(size: 11, weight: .semibold))
                            NotchIconButton(symbol: "arrow.up.forward.app",
                                            title: FeatureStrings.processManagerList(l10n.language).openFullList,
                                            hasBackdrop: false) {
                                openKillProcessSettings()
                            }
                        }
                        if launcher.activeUtility == .windowLayout {
                            // The band holds the snapping mode, freeing the
                            // page's full width for the grid and presets.
                            WindowSnappingModeMenu(compact: islandSize == NotchSize.compact.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        if launcher.activeUtility == .wallpaper {
                            WallpaperSourceMenu(surface: .island)
                        }
                        if launcher.activeUtility == .appManager {
                            AppManagerTabMenu()
                                .font(.system(size: 11, weight: .semibold))
                        }
                        if launcher.activeUtility == .urlCleaner {
                            NotchIconButton(symbol: "gearshape", title: customizationText.openSettings) {
                                openURLCleanerSettings()
                            }
                        }
                        islandPinButton
                    }
                } else {
                    HStack(spacing: rowSpacing) {
                        if !launcher.isEditing {
                            if service.modules.contains(.notifications) {
                                islandNotificationButton
                            }
                            if service.modules.contains(.downloads) {
                                islandDownloadButton
                            }
                            islandPinButton
                        } else {
                            doneEditingButton
                        }
                    }
                }
            }
        })
        .onAppear { dnd.refresh() }
        .onChange(of: launcher.canManageTools) { _, available in
            if !available {
                launcher.isEditing = false
            }
        }
        .onChange(of: features.revision, initial: true) { launcher.refreshAvailability() }
        .onChange(of: launcher.presentationID) { _, _ in
            dragSession.cancel()
            dnd.refresh()
        }
        .onChange(of: launcher.isEditing) { _, _ in dragSession.cancel() }
        .onChange(of: editing.isPresented) { _, _ in refreshIslandLayout() }
        .onChange(of: launcher.hiddenItemsRaw) { _, _ in refreshIslandLayout() }
        .onChange(of: launcher.visibleControls.count) { _, _ in refreshIslandLayout() }
        .onChange(of: launcher.hiddenControls.count) { _, _ in refreshIslandLayout() }
        .onChange(of: appUpdates.items.count) { _, _ in refreshIslandLayout() }
        .onChange(of: SystemNavigationState.shared.selectedMetric) { _, _ in refreshIslandLayout() }
        .onDisappear { dragSession.cancel() }
    }

    @ViewBuilder
    private var rootContent: some View {
        VStack(alignment: .leading, spacing: notchSize == nil ? 12 : 6) {
            HubQuickControls(notchSize: notchSize, isEditing: launcher.isEditing,
                             dragSession: dragSession) { launcher.hide() }
                .frame(height: notchSize == nil ? nil : launcher.notchControlsHeight, alignment: .top)
            if notchSize != nil {
                HubIslandWidgetSection(isEditing: launcher.isEditing)
            }
            if launcher.visibleCount == 0 {
                emptyState
            } else if notchSize == nil {
                // Only the tiles scroll when the root is too tall. The
                // common header and quick controls never move on return.
                // The scroll view clips a little outside the tiles, so a
                // pressed tile's swelling glass is not cut at the edges; the
                // tiles themselves keep their place.
                ScrollView(.vertical) {
                    grid
                        .frame(maxWidth: .infinity)
                }
                .contentMargins(Self.tileBleed, for: .scrollContent)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(HubToolLayout.hudHeight(count: launcher.visibleCount),
                                   floatingGridViewportHeight) + Self.tileBleed * 2)
                .padding(-Self.tileBleed)
            } else {
                grid
            }
        }
    }

    /// The common header stays outside the page switch. The page is pinned at
    /// its top while the panel or the island moves its bottom edge.
    private var mainContent: some View {
        HubPageCrossfade(page: hubPage, size: notchSize, animated: animatesPages,
                         presentation: launcher.presentationID,
                         keepsRoot: notchSize == nil) { page, size in
            if notchSize == nil {
                floatingHUDPage(for: page)
            } else {
                islandPage(for: page, size: size)
            }
        }
        .opacity(subpageFadeProgress)
        .fixedSize(horizontal: false, vertical: notchSize == nil)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onChange(of: deviceControlsNav.currentSubpage) { _, _ in
            if notchSize == nil, launcher.activeUtility == .deviceControls { fadeInSubpage() }
        }
        .onDisappear {
            subpageFadeGeneration += 1
            subpageFadeProgress = 1
        }
    }

    private var hubPage: HubPage {
        guard let utility = launcher.activeUtility, utility.isAvailable() else { return .root }
        return .utility(utility)
    }

    /// The hotkey prepares its page before the panel appears, and a closed
    /// Hub changes page unseen; neither may fade as it next opens.
    private var animatesPages: Bool {
        guard !reduceMotion else { return false }
        return notchSize == nil ? launcher.isVisible && !launcher.opensUtilityDirectly : service.expanded
    }

    @ViewBuilder
    private func islandPage(for page: HubPage, size: CGSize?) -> some View {
        switch page {
        case .root:
            islandRootPage
                .modifier(HubGlassGroup())
                .mask(alignment: .bottom) { islandEdgeFade }
        case .utility(let utility):
            LatticeHubHostedUtility(item: utility, notchSize: size) { launcher.closeUtility() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Fades the tools' neighboring pages at the island's edges. It covers the
    /// whole page: set on the scrolling tools alone, it halved the rate at which
    /// a swipe reached the screen.
    private var islandEdgeFade: some View {
        let width = notchSize?.width ?? 0
        let layout = HubToolLayout.island(count: launcher.visibleCount, width: width,
                                          columns: NotchService.shared.expandedGeometry.hubColumns)
        return VStack(spacing: 0) {
            // Clear of the glass's own shadows above and beside the page.
            Color.black.padding(EdgeInsets(top: -24, leading: -24, bottom: Self.tileBleed, trailing: -24))
            HubStripEdgeFade(visible: stripPage, layout: layout, viewportWidth: width)
                .frame(height: layout.size.height)
        }
    }

    @ViewBuilder
    private var islandRootPage: some View {
        VStack(alignment: .leading, spacing: 6) {
            HubQuickControls(notchSize: notchSize, isEditing: launcher.isEditing,
                             dragSession: dragSession) { launcher.hide() }
                .frame(height: launcher.notchControlsHeight, alignment: .top)
            HubIslandWidgetSection(isEditing: launcher.isEditing)
            if launcher.visibleCount == 0 {
                emptyState
            } else {
                grid
            }
        }
        .frame(height: islandMainHeight, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("hub-main-content")
    }

    @ViewBuilder
    private func floatingHUDPage(for page: HubPage) -> some View {
        switch page {
        case .root:
            rootContent
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    launcher.setFloatingRootPageHeight(height)
                }
        case .utility(let utility):
            LatticeHubHostedUtility(item: utility, notchSize: nil) { launcher.closeUtility() }
        }
    }

    private func fadeInSubpage() {
        subpageFadeGeneration += 1
        let generation = subpageFadeGeneration
        guard animatesPages else {
            subpageFadeProgress = 1
            return
        }
        // No animation transaction wraps the layout change. Only the incoming
        // page's opacity animates while the native panel resizes smoothly.
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { subpageFadeProgress = 0 }
        DispatchQueue.main.async {
            guard subpageFadeGeneration == generation else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                subpageFadeProgress = 1
            }
        }
    }

    private var editingContent: some View {
        hiddenTray
    }

    private func refreshIslandLayout() {
        if notchSize != nil { NotchService.shared.refreshPresentation() }
    }

    var updateOffered: Bool {
        if case .available = updates.state { return true }
        return false
    }

    private var notificationSymbol: String {
        if dnd.isActive {
            return "moon.fill"
        } else if notifications.items.contains(where: { !notifications.readIDs.contains($0.id) }) {
            // The dot stands for messages not yet read, not for any at all.
            return "bell.badge.fill"
        } else {
            return "bell"
        }
    }

    /// Round backdrops in a round island's row need air between them;
    /// bare glyphs sit closer.
    private var rowSpacing: CGFloat { service.expandedGeometry.roundsEnds ? 6 : 3 }

    private var islandNotificationButton: some View {
        NotchIconButton(
            symbol: notificationSymbol,
            title: NotchModule.notifications.title(l10n.language),
            selected: false,
            hasBackdrop: false,
            tint: dnd.isActive ? Color(red: 0.72, green: 0.56, blue: 1.0) : nil
        ) {
            service.select(.notifications)
        }
    }

    private var islandDownloadButton: some View {
        NotchIconButton(
            symbol: "arrow.down.circle",
            title: NotchModule.downloads.title(l10n.language),
            selected: false,
            hasBackdrop: false
        ) {
            service.select(.downloads)
        }
    }

    private var islandPinButton: some View {
        NotchIconButton(
            symbol: service.pinned ? "pin.fill" : "pin",
            title: service.pinned ? FeatureStrings.notch(l10n.language).unpin : FeatureStrings.notch(l10n.language).pin,
            selected: service.pinned,
            hasBackdrop: false
        ) {
            service.pinned.toggle()
            launcher.isPinned = service.pinned
        }
    }

    private var islandActivityMonitorButton: some View {
        Button {
            let fallback = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
            let url = NSWorkspace.shared
                .urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") ?? fallback
            NSWorkspace.shared.open(url)
        } label: {
            HubActivityMonitorIcon()
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .focusable(false)
        .help(l10n.s.monitorOpenActivityMonitor)
        .accessibilityLabel(l10n.s.monitorOpenActivityMonitor)
    }

    private var islandUpdateButton: some View {
        Button(action: service.showUpdate) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.blue)
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .focusable().focusEffectDisabled()
        .help(updateTooltip)
        .accessibilityLabel(updateTooltip)
    }

    // Chrome, editing tray, grid and metadata have dedicated view files.
}

// MARK: - Floating HUD hosting geometry

/// The hosting window owns the viewport height. The content owns its natural
/// height (measured above), but that height must not drive the rendered root
/// view outside the window while AppKit is animating the frame.
///
/// A normal fixed-size SwiftUI root can be CENTERED by NSHostingController when
/// it is taller than its window. This layout instead fills the current window
/// proposal and pins its potentially taller child to the top-left, so only the
/// BOTTOM of the page is revealed or covered when the panel resizes.
private struct HubTopPinnedViewport: ViewModifier {
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            HubTopPinnedLayout { content }
        } else {
            content
        }
    }
}

private struct HubTopPinnedLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let natural = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        // At fitting-size time the height is unspecified: report the true
        // intrinsic height. During a native resize it is finite: match the
        // window's viewport rather than forcing the hosting root to overflow.
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? natural.width
        let height = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? natural.height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        child.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// The floating hub's panel, glassed like the Dynamic Island: clear Liquid
/// Glass under a shade that is dark at the top and clears toward the bottom,
/// so the desktop's light and the glass's refraction show through below.
/// The panel is always drawn in dark appearance, as the island is, so its
/// content stays legible over the dark upper glass.
extension LatticeHubView {
    /// Room a pressed tile's glass may swell into beyond the grid.
    static let tileBleed: CGFloat = 8
}

/// The floating panel's glass and rounded clip, at the height the resizer is
/// moving it through. Nothing else follows that height.
private struct HubFloatingSurface: ViewModifier {
    @ObservedObject var surface: HubPanelSurface
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .background(alignment: .top) {
                    HubDynamicGlassBackdrop(cornerRadius: HubDynamicGlassBackdrop.panelCornerRadius)
                        .frame(height: surface.height)
                }
                .clipShape(HubPageClip(cornerRadius: HubDynamicGlassBackdrop.panelCornerRadius,
                                       horizontalBleed: 0, height: surface.height))
        } else {
            content
        }
    }
}

/// The Hub page's clip: its rounded panel when floating, its height alone
/// (with room at the sides) in the island.
struct HubPageClip: Shape {
    let cornerRadius: CGFloat
    let horizontalBleed: CGFloat
    var bottomBleed: CGFloat = 0
    var height: CGFloat?

    func path(in rect: CGRect) -> Path {
        let expanded = CGRect(x: rect.minX - horizontalBleed,
                              y: rect.minY,
                              width: rect.width + horizontalBleed * 2,
                              height: (height ?? rect.height) + bottomBleed)
        return Path(roundedRect: expanded, cornerRadius: cornerRadius, style: .continuous)
    }
}

struct HubDynamicGlassBackdrop: View {
    /// The floating hub panel's corner; the window's layer mask uses it too.
    static let panelCornerRadius: CGFloat = 30
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    static func shade(contrast: ColorSchemeContrast) -> [Gradient.Stop] {
        let top = contrast == .increased ? 0.94 : 0.90
        let bottom = contrast == .increased ? 0.76 : 0.56
        return (0...32).map { index in
            let t = Double(index) / 32
            // Holds its tint through the upper half, then gently lightens below
            // while preserving legible contrast for lower list rows and footers
            // over bright windows.
            return Gradient.Stop(color: .black.opacity(top - (top - bottom) * pow(t, 2.0)), location: t)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let gradient = LinearGradient(stops: Self.shade(contrast: contrast), startPoint: .top, endPoint: .bottom)
        Group {
#if compiler(>=6.2)
            if #available(macOS 26, *), !reduceTransparency {
                Color.clear
                    .glassEffect(.clear, in: shape)
                    .environment(\.appearsActive, true)
                    .materialActiveAppearance(.active)
                    .overlay { gradient.clipShape(shape) }
            } else {
                fallback(shape: shape, gradient: gradient)
            }
#else
            fallback(shape: shape, gradient: gradient)
#endif
        }
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func fallback(shape: RoundedRectangle, gradient: LinearGradient) -> some View {
        if reduceTransparency {
            shape.fill(Color(white: 0.1))
        } else {
            HUDBackdrop(cornerRadius: cornerRadius, contrast: .standard)
                .overlay { gradient.clipShape(shape) }
        }
    }
}
