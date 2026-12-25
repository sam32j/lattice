// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The actual macOS Activity Monitor application icon, shared by the
/// floating HUD and Dynamic Island headers. Resolve it once, not per redraw.
struct HubActivityMonitorIcon: View {
    @MainActor private static let appIcon: NSImage? = {
        let fallback = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor")
            ?? fallback
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }()

    var body: some View {
        Group {
            if let icon = Self.appIcon {
                Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: "waveform.path.ecg").resizable().scaledToFit()
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}

struct HubHeaderButtonStyle: ButtonStyle {
    var isSelected: Bool = false
    var overrideForeground: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(overrideForeground ?? (isSelected || configuration.isPressed ? Color.primary : Color.secondary))
            .opacity(configuration.isPressed ? 0.75 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeInOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A choice a HUD tool keeps in the header, as Agents' period and
/// Wallpaper's source: the current value in a small container with the
/// chevron after it, opening a native menu. Native pop-ups put their
/// arrows first and a borderless `Menu` moves images ahead of the title,
/// so the label is drawn here and the menu comes from `NotchMenuAnchor`.
struct HubHeaderSelector: View {
    let title: String
    let items: [NotchMenuItem]
    let accessibilityTitle: String
    @StateObject private var anchor = NotchMenuAnchor()
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button {
            anchor.popUp(items, appearance: NSAppearance(named: colorScheme == .light ? .aqua : .darkAqua))
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.88)
                    .allowsTightening(true)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .padding(.leading, 9)
            .padding(.trailing, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(anchor.isMenuOpen ? 0.12 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(HubHeaderButtonStyle(isSelected: anchor.isMenuOpen, overrideForeground: .primary))
        .background(NotchMenuAnchorView(anchor: anchor))
        .focusable(false)
        .help(title)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(title)
    }
}

struct HubToolsMenuButton: View {
    let customizationText: HubCustomizationStrings
    @ObservedObject var launcher: LatticeHubService
    let onOpenSettings: () -> Void
    var appearance: NSAppearance? = nil

    @StateObject private var anchor = NotchMenuAnchor()

    var body: some View {
        Button {
            anchor.popUp([
                NotchMenuItem(
                    title: NotchQuickActionsCopy.editToolsMenu(L10n.shared.language),
                    enabled: launcher.canManageTools,
                    action: {
                        withAnimation(.easeInOut(duration: 0.22)) { launcher.isEditing = true }
                    }
                ),
                NotchMenuItem(
                    title: customizationText.openSettings + "…",
                    action: onOpenSettings
                )
            ], appearance: appearance)
        } label: {
            Image(systemName: anchor.isMenuOpen ? "gearshape.fill" : "gearshape")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(HubHeaderButtonStyle(isSelected: anchor.isMenuOpen))
        .background(NotchMenuAnchorView(anchor: anchor))
        .focusable(false)
        .help(customizationText.tools)
        .accessibilityLabel(customizationText.toolsMenu)
    }
}

/// Single-pass layout for `[leading, title, trailing]` in the floating Hub
/// header. Centers the title when it fits within symmetric insets, shifts it
/// cleanly into the remaining span between leading and trailing otherwise, and
/// caps overly wide trailing selectors so title and controls never overlap.
private struct HubHeaderBarLayout: Layout {
    let hasUtilityTitle: Bool
    let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 356
        return CGSize(width: width, height: 30)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let leading = subviews[0]
        let title = subviews[1]
        let trailing = subviews[2]

        let leadingIdeal = leading.sizeThatFits(.unspecified).width
        let leadingWidth = min(leadingIdeal, bounds.width * 0.45)
        let titleIdeal = title.sizeThatFits(.unspecified).width
        let trailingIdeal = trailing.sizeThatFits(.unspecified).width

        // Guarantee room for the page title before letting a long localized
        // trailing selector consume the whole bar. Short titles (e.g. "Обои")
        // only reserve what they actually need so longer selectors stay full width.
        let minTitleRoom: CGFloat = hasUtilityTitle ? min(titleIdeal, 118) : titleIdeal
        let trailingBudget = max(64, bounds.width - leadingWidth - minTitleRoom - gap * 2)
        let trailingWidth = min(trailingIdeal, trailingBudget)

        leading.place(at: CGPoint(x: bounds.minX, y: bounds.midY),
                      anchor: .leading,
                      proposal: ProposedViewSize(width: leadingWidth, height: bounds.height))

        trailing.place(at: CGPoint(x: bounds.maxX, y: bounds.midY),
                       anchor: .trailing,
                       proposal: ProposedViewSize(width: trailingWidth, height: bounds.height))

        let symmetricInset = max(leadingWidth, trailingWidth) + gap
        let availableMiddle = max(0, bounds.width - leadingWidth - trailingWidth - gap * 2)
        if titleIdeal <= bounds.width - symmetricInset * 2 {
            title.place(at: CGPoint(x: bounds.midX, y: bounds.midY),
                        anchor: .center,
                        proposal: ProposedViewSize(width: titleIdeal, height: bounds.height))
        } else {
            let clampedWidth = min(titleIdeal, availableMiddle)
            let x = bounds.minX + leadingWidth + gap
            title.place(at: CGPoint(x: x, y: bounds.midY),
                        anchor: .leading,
                        proposal: ProposedViewSize(width: clampedWidth, height: bounds.height))
        }
    }
}

private struct HubMeasuredHeaderBar<Leading: View, Trailing: View>: View {
    let utilityTitle: String?
    let colorScheme: ColorScheme
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let utilityTitle, !utilityTitle.isEmpty {
                HubDragArea()
                    .frame(height: 30)
                    .help(utilityTitle)
            } else {
                HubDragArea()
                    .frame(height: 30)
            }
            HubHeaderBarLayout(hasUtilityTitle: utilityTitle != nil) {
                HStack(spacing: 0) { leading() }
                ZStack { titleView }
                    .allowsHitTesting(false)
                HStack(spacing: 0) { trailing() }
            }
        }
        .frame(height: 30)
    }

    @ViewBuilder
    private var titleView: some View {
        if let utilityTitle {
            Text(utilityTitle)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .minimumScaleFactor(0.88)
                .allowsTightening(true)
                .id(utilityTitle)
                .transition(.opacity)
                .contentTransition(.opacity)
                .animation(reduceMotion ? .easeInOut(duration: 0.14) : .easeInOut(duration: 0.22), value: utilityTitle)
                .accessibilityLabel(utilityTitle)
        } else {
            BrandMark(width: 52, tint: colorScheme == .light ? Color(white: 0.03) : .white)
                .accessibilityHidden(true)
        }
    }
}

extension LatticeHubView {
    var header: some View {
        VStack(spacing: 6) {
            HubMeasuredHeaderBar(
                utilityTitle: launcher.activeUtility.map { title(for: $0) },
                // The panel's upper glass is dark, so its header is white.
                colorScheme: .dark,
                leading: {
                    Group {
                        if launcher.activeUtility != nil {
                            backButton
                        } else if launcher.isEditing {
                            Text(NotchQuickActionsCopy.editingTools(l10n.language))
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        } else {
                            HStack(spacing: 6) {
                                toolsMenuButton
                                if updateOffered {
                                    updateButton
                                }
                            }
                        }
                    }
                },
                trailing: {
                    HStack(spacing: 6) {
                        if launcher.activeUtility != nil {
                            if launcher.activeUtility == .system {
                                activityMonitorButton
                            }
                            if launcher.activeUtility == .aiUsage {
                                NotchAgentPeriodMenu(surface: .hud)
                            }
                            if launcher.activeUtility == .wallpaper {
                                WallpaperSourceMenu(surface: .hud)
                            }
                            if launcher.activeUtility == .recentCaptures {
                                floatingClearCapturesButton
                            }
                            if launcher.activeUtility == .urlCleaner {
                                Button {
                                    openURLCleanerSettings()
                                } label: {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 12, weight: .medium))
                                        .frame(width: 24, height: 24)
                                }
                                .buttonStyle(HubHeaderButtonStyle())
                                .help(customizationText.openSettings)
                                .accessibilityLabel(customizationText.openSettings)
                            }
                            pinButton
                            closeButton
                        } else if launcher.isEditing {
                            doneEditingButton
                        } else {
                            pinButton
                            closeButton
                        }
                    }
                }
            )
            // The App Manager's tabs belong to the header, so scrolling the
            // page below never takes them away.
            if launcher.activeUtility == .appManager {
                AppManagerPanelPicker()
            }
        }
    }

    var updateButton: some View {
        Button {
            // The island's own action only runs while the island is open, so
            // the HUD steps aside and opens the same dialog as Settings itself.
            guard case .available = UpdateService.shared.state else { return }
            launcher.hide()
            appDelegate()?.showUpdatePreview()
        } label: {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.blue)
                .frame(width: 26, height: 26)
        }
        .buttonStyle(HubHeaderButtonStyle(overrideForeground: .blue))
        .focusable(false)
        .help(updateTooltip)
        .accessibilityLabel(updateTooltip)
    }

    var updateTooltip: String {
        switch updates.state {
        case let .available(version):
            return "\(l10n.s.updateBannerTitle): \(version)"
        default:
            return l10n.s.updateBannerTitle
        }
    }

    /// Hub's own floating toolbar, not the separate history palette.
    /// This matches the capture Trash control in the Island header.
    var floatingClearCapturesButton: some View {
        Button {
            // A SwiftUI confirmationDialog attached to a non-activating HUD
            // panel can dismiss its host before the dialog becomes visible.
            RecentCapturesView.confirmClearAboveFloatingHUD()
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(HubHeaderButtonStyle())
        .focusable(false)
        .disabled(captureHistory.entries.isEmpty)
        .help(CaptureInterfaceStrings.localized(l10n.language).deleteCaptures)
        .accessibilityLabel(CaptureInterfaceStrings.localized(l10n.language).deleteCaptures)
    }

    var pinButton: some View {
        Button {
            launcher.isPinned.toggle()
        } label: {
            Image(systemName: launcher.isPinned ? "pin.fill" : "pin")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(HubHeaderButtonStyle(isSelected: launcher.isPinned))
        .focusable(false)
        .help(launcher.isPinned ? FeatureStrings.notch(l10n.language).unpin : FeatureStrings.notch(l10n.language).pin)
        .accessibilityLabel(launcher.isPinned ? FeatureStrings.notch(l10n.language).unpin : FeatureStrings.notch(l10n.language).pin)
    }

    var doneEditingButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22)) { launcher.isEditing = false }
        } label: {
            Text(l10n.s.doneButton)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 15)
                .frame(height: 26)
                .modifier(NotchTintedGlass(shape: Capsule(), tint: .blue, tintOpacity: 0.85))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(l10n.s.doneButton)
        .accessibilityLabel(l10n.s.doneButton)
    }

    var closeButton: some View {
        Button { launcher.hide() } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(HubHeaderButtonStyle())
        .focusable(false)
        .help(l10n.s.menuClose)
        .accessibilityLabel(l10n.s.menuClose)
    }

    var backButton: some View {
        Button {
            if let custom = NotchService.shared.customBackAction, custom() { return }
            if launcher.activeUtility == .deviceControls,
               DeviceControlsNavigationState.shared.currentSubpage == .appVolumes {
                DeviceControlsNavigationState.shared.currentSubpage = .main
            } else if launcher.activeUtility == .system,
                      SystemNavigationState.shared.selectedMetric != nil {
                withAnimation(.easeInOut(duration: 0.22)) {
                    SystemNavigationState.shared.reset()
                }
            } else {
                launcher.closeUtility()
            }
        } label: {
            Image(systemName: "chevron.backward.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(HubHeaderButtonStyle())
        .focusable(false)
        .help(l10n.s.navigationBack)
        .accessibilityLabel(l10n.s.navigationBack)
    }

    var activityMonitorButton: some View {
        Button {
            let fallback = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
            let url = NSWorkspace.shared
                .urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") ?? fallback
            NSWorkspace.shared.open(url)
        } label: {
            HubActivityMonitorIcon()
                .frame(width: 26, height: 26)
        }
        .buttonStyle(HubHeaderButtonStyle())
        .focusable(false)
        .help(l10n.s.monitorOpenActivityMonitor)
        .accessibilityLabel(l10n.s.monitorOpenActivityMonitor)
    }

    var toolsMenuButton: some View {
        HubToolsMenuButton(
            customizationText: customizationText,
            launcher: launcher,
            onOpenSettings: openSettingsToTools,
            appearance: NSAppearance(named: colorScheme == .light ? .aqua : .darkAqua)
        )
    }

    var islandToolsMenuButton: some View {
        NotchMenuButton(
            title: customizationText.toolsMenu,
            items: [
                NotchMenuItem(
                    title: NotchQuickActionsCopy.editToolsMenu(L10n.shared.language),
                    enabled: launcher.canManageTools,
                    action: {
                        withAnimation(.easeInOut(duration: 0.22)) { launcher.isEditing = true }
                    }
                ),
                NotchMenuItem(
                    title: customizationText.openSettings + "…",
                    action: {
                        openSettingsToTools()
                    }
                )
            ],
            cornerRadius: 9,
            lifts: true
        ) {
            Image(systemName: "gearshape")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.55))
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .help(customizationText.tools)
        .accessibilityLabel(customizationText.toolsMenu)
    }

    func openSettingsToTools() {
        launcher.hide()
        SettingsRouter.shared.request(FeatureSettingsDestination(.general))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    func openURLCleanerSettings() {
        if notchSize == nil { launcher.hide() }
        SettingsRouter.shared.request(FeatureSettingsDestination(.urlCleaner))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    func openKillProcessSettings() {
        if notchSize == nil { launcher.hide() }
        SettingsRouter.shared.request(FeatureSettingsDestination(.killProcess))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    var emptyState: some View {
        let isStateA = launcher.canManageTools && (!launcher.hiddenItems.isEmpty || !launcher.hiddenControls.isEmpty)
        let headline = isStateA ? customizationText.allHidden : customizationText.noneAvailable
        let bodyText = isStateA ? customizationText.chooseTools : customizationText.enableTools
        let buttonText = isStateA ? customizationText.manageTools : customizationText.openSettings
        let iconName = isStateA ? "eye.slash.fill" : "square.dashed"

        return VStack(spacing: 8) {
            Image(systemName: iconName)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(headline)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
            Text(bodyText)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                if isStateA {
                    withAnimation(.easeInOut(duration: 0.22)) { launcher.isEditing = true }
                } else {
                    openSettingsToTools()
                }
            } label: {
                Text(buttonText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(buttonText)
            .opacity(launcher.isEditing ? 0 : 1)
            .disabled(launcher.isEditing)
            .accessibilityHidden(launcher.isEditing)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, minHeight: notchSize == nil ? 140 : nil, alignment: .center)
        .padding(.vertical, notchSize == nil ? 20 : 6)
        .frame(height: notchSize == nil ? nil : NotchLayout.hubEmptyHeight)
        .accessibilityIdentifier("hub-empty-state")
    }

    var footer: some View {
        HStack(spacing: 5) {
            if GlobalShortcutRole.quickLauncher.savedShortcut.isValid {
                Image(systemName: "keyboard")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.tertiary)
                Text(GlobalShortcutRole.quickLauncher.savedShortcut.displayString)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Text("Esc")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(.tertiary)
        }
    }

}

/// Moves the floating HUD by its header. A SwiftUI drag rather than an
/// AppKit view behind the header: SwiftUI's hit testing never handed that
/// view its mouse-down, so the window could not be dragged at all. The
/// header's buttons sit above this layer and keep their clicks.
private struct HubDragArea: View {
    @State private var start: (mouse: NSPoint, corner: NSPoint)?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { _ in
                        let launcher = LatticeHubService.shared
                        guard let panel = launcher.panel else { return }
                        // The screen position, not the gesture's translation:
                        // the window moves under the gesture's own frame.
                        let mouse = NSEvent.mouseLocation
                        if start == nil {
                            launcher.panelResizer.releaseTop()
                            start = (mouse, NSPoint(x: panel.frame.minX, y: panel.frame.maxY))
                        }
                        guard let start else { return }
                        // By its top corner: a page may still be changing the
                        // panel's height underneath.
                        panel.setFrameTopLeftPoint(NSPoint(x: start.corner.x + mouse.x - start.mouse.x,
                                                           y: start.corner.y + mouse.y - start.mouse.y))
                    }
                    .onEnded { _ in start = nil }
            )
            // Where the header is, for the presentation probe; takes no clicks.
            .background(HubHeaderMarker())
            .accessibilityHidden(true)
    }
}

private struct HubHeaderMarker: NSViewRepresentable {
    final class MarkerView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> MarkerView {
        let view = MarkerView()
        view.identifier = NSUserInterfaceItemIdentifier("hub-drag-handle")
        return view
    }
    func updateNSView(_ nsView: MarkerView, context: Context) {}
}

