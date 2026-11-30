// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

enum HubControlAction: String, CaseIterable, Identifiable, PanelOrderItem {
    case micMute, keepAwake, darkMode, keyboardLight, hiddenFiles, desktopIcons
    case emptyTrash, ejectDisks, lockScreen, displayOff, screenSaver, cleaningMode
    case cameraPreview

    var id: String { rawValue }

    var isAvailable: Bool {
        switch self {
        case .micMute: return AppFeature.micMute.isAvailable
        case .keepAwake: return AppFeature.keepAwake.isAvailable
        case .cameraPreview: return AppFeature.cameraPreview.isAvailable
        case .keyboardLight:
            return BrightnessService.keyboardLightIsSupported && BrightnessService.shared.keyboardLightEnabled != nil
        case .cleaningMode, .darkMode, .displayOff, .screenSaver, .lockScreen:
            return true
        case .hiddenFiles, .desktopIcons, .emptyTrash, .ejectDisks:
            return true
        }
    }

    func title(l10n: L10n, colorScheme: ColorScheme) -> String {
        let strings = FeatureStrings.quickToggles(l10n.language)
        switch self {
        case .micMute: return MicMuteService.shared.isMuted ? l10n.s.micUnmuteName : l10n.s.micMuteName
        case .keepAwake: return l10n.s.keepAwakeTitle
        case .cameraPreview: return FeatureStrings.cameraPreview(l10n.language).pageTitle
        case .darkMode:
            let dark = QuickTogglesService.shared.systemAppearanceIsDark ?? (colorScheme == .dark)
            return dark ? strings.darkModeToLight : strings.darkModeToDark
        case .keyboardLight: return FeatureStrings.brightness(l10n.language).keyboardLight
        case .hiddenFiles: return QuickTogglesService.shared.hiddenFilesShown ? strings.hiddenFilesHide : strings.hiddenFilesShow
        case .desktopIcons: return QuickTogglesService.shared.desktopIconsShown ? strings.desktopIconsHide : strings.desktopIconsShow
        case .emptyTrash: return strings.emptyTrashTitle
        case .ejectDisks: return strings.ejectTitle
        case .lockScreen: return strings.lockScreenTitle
        case .displayOff: return strings.displayOffTitle
        case .screenSaver: return strings.screenSaverTitle
        case .cleaningMode: return l10n.s.cleaningMenuItem
        }
    }

    func icon(colorScheme: ColorScheme) -> String {
        switch self {
        case .micMute: return MicMuteService.shared.controlSymbol
        case .keepAwake: return KeepAwakeManager.shared.isActive ? "bolt.fill" : "bolt"
        case .cameraPreview: return "person.crop.square.badge.camera"
        case .darkMode: return "circle.lefthalf.filled"
        case .keyboardLight: return (BrightnessService.shared.keyboardLightEnabled ?? false) ? "keyboard.fill" : "keyboard"
        case .hiddenFiles: return QuickTogglesService.shared.hiddenFilesShown ? "eye.fill" : "eye.slash.fill"
        case .desktopIcons: return QuickTogglesService.shared.desktopIconsShown ? "macwindow" : "rectangle.slash"
        case .emptyTrash: return "trash"
        case .ejectDisks: return "eject.fill"
        case .lockScreen: return "lock.display"
        case .displayOff: return "power.circle"
        case .screenSaver: return "sparkles.tv"
        case .cleaningMode: return "bubbles.and.sparkles"
        }
    }

    func isActive(colorScheme: ColorScheme) -> Bool {
        switch self {
        case .micMute: return MicMuteService.shared.isMuted || MicMuteService.shared.warning != nil
        case .keepAwake: return KeepAwakeManager.shared.isActive
        case .cameraPreview: return CameraPreviewService.shared.isVisible || CameraPreviewService.shared.isEmbeddedPresented
        case .darkMode: return QuickTogglesService.shared.systemAppearanceIsDark ?? (colorScheme == .dark)
        case .keyboardLight: return BrightnessService.shared.keyboardLightEnabled ?? false
        case .hiddenFiles: return QuickTogglesService.shared.hiddenFilesShown
        case .desktopIcons: return QuickTogglesService.shared.desktopIconsShown
        case .emptyTrash, .ejectDisks, .lockScreen, .displayOff, .screenSaver: return false
        case .cleaningMode: return CleaningModeManager.shared.isActive
        }
    }

    var tint: Color {
        switch self {
        case .micMute: return MicMuteService.shared.warning != nil ? .orange : .red
        case .keepAwake: return KeepAwakeAppearance.indicatorColor
        case .cameraPreview: return .blue
        case .darkMode: return .indigo
        case .keyboardLight: return .yellow
        case .hiddenFiles: return .blue
        case .desktopIcons: return .teal
        case .emptyTrash: return .gray
        case .ejectDisks: return .brown
        case .lockScreen, .displayOff, .screenSaver: return .secondary
        case .cleaningMode: return .teal
        }
    }

    func run(onDismiss: @escaping () -> Void, fromNotch: Bool = false) {
        let toggles = QuickTogglesService.shared
        if let action = QuickToggleAction(rawValue: rawValue),
           toggles.state(for: action) == .needsPermission {
            toggles.openAutomationSettings(for: action)
            return
        }
        switch self {
        case .micMute: MicMuteService.shared.toggle()
        case .keepAwake: KeepAwakeManager.shared.toggleFromHub()
        case .cameraPreview:
            let camera = CameraPreviewService.shared
            if camera.isVisible || camera.isEmbeddedPresented {
                camera.hide()
            } else {
                let embedded = (fromNotch || LauncherShortcutTarget.selected() != .floatingWindow) && camera.showInNotchIfEnabled()
                onDismiss()
                if !embedded {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { camera.show() }
                }
            }
        case .darkMode: toggles.toggleDarkMode()
        case .keyboardLight:
            let brightness = BrightnessService.shared
            brightness.setKeyboardLightEnabled(!(brightness.keyboardLightEnabled ?? false))
        case .hiddenFiles: toggles.toggleHiddenFiles()
        case .desktopIcons: toggles.toggleDesktopIcons()
        case .emptyTrash: toggles.emptyTrash(fromNotch: fromNotch)
        case .ejectDisks: toggles.ejectAllDisks()
        case .lockScreen: onDismiss(); toggles.lockScreen()
        case .displayOff: onDismiss(); toggles.turnDisplayOff()
        case .screenSaver: onDismiss(); toggles.startScreenSaver()
        case .cleaningMode:
            onDismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                CleaningModeManager.shared.activate()
            }
        }
    }

    /// Keep operational controls in a stable secondary row, even when some
    /// features are unavailable or hidden. Primary toggles retain saved order.
    static func rows(_ controls: [Self]) -> (first: [Self], second: [Self]) {
        let secondary: [Self] = [.cameraPreview, .cleaningMode, .ejectDisks, .emptyTrash,
                                 .lockScreen, .displayOff, .screenSaver]
        return (controls.filter { !secondary.contains($0) },
                secondary.filter { controls.contains($0) })
    }

}

struct HubControlButton: View {
    @ObservedObject private var l10n = L10n.shared
    let icon: String
    let title: String
    let isActive: Bool
    var tint: Color = .accentColor
    var height: CGFloat = 32
    var iconSize: CGFloat = 13
    var isNotch: Bool = false
    var isEditing: Bool = false
    var actionRawValue: String? = nil
    var darkModeIsDark = false
    var micWarning = false
    var warningMessage: String? = nil
    var onHide: (() -> Void)? = nil
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    /// Microphone slash animates its stroke and Finder visibility toggles
    /// replace symbols. Dark Mode changes orientation without animating.
    @ViewBuilder private var controlSymbol: some View {
        if actionRawValue == HubControlAction.micMute.rawValue {
            AnimatedMicMuteSymbol(muted: isActive, warning: micWarning, fontSize: iconSize)
        } else if actionRawValue == HubControlAction.darkMode.rawValue {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .semibold))
                .rotationEffect(.degrees(darkModeIsDark ? 180 : 0))
                // Suppress both this view's and an ancestor's implicit
                // animation; the icon snaps to the new system appearance.
                .transaction { $0.disablesAnimations = true }
        } else if actionRawValue == HubControlAction.hiddenFiles.rawValue
                    || actionRawValue == HubControlAction.desktopIcons.rawValue {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .semibold))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: icon)
        } else {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .semibold))
        }
    }

    var body: some View {
        Button(action: {
            if isEditing {
                onHide?()
            } else {
                action()
            }
        }) {
            controlSymbol
                .foregroundStyle(isActive ? (tint == .yellow ? Color.black.opacity(0.85) : .white) : Color.primary.opacity(0.85))
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background {
                    RoundedRectangle(cornerRadius: max(7, height * 0.28), style: .continuous)
                        .fill(isActive ? tint : (isHovered ? Color.primary.opacity(0.12) : Color.primary.opacity(0.06)))
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: isActive)
                .transaction {
                    if !reduceMotion, actionRawValue == HubControlAction.micMute.rawValue {
                        $0.disablesAnimations = false
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable().focusEffectDisabled()
        .contextMenu {
            NotchHubItemContextMenu(kind: .control, isNotch: isNotch, onHide: onHide) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    LatticeHubService.shared.isEditing = true
                }
            }
        }
        .help(isEditing ? FeatureStrings.hubCustomization(l10n.language).hideFromHub : (warningMessage ?? title))
        .accessibilityLabel(isEditing ? "\(FeatureStrings.hubCustomization(l10n.language).hideFromHub): \(title)" : title)
        .accessibilityValue(warningMessage ?? "")
        .onHover { isHovered = $0 }
    }
}

struct HubQuickControls: View {
    var notchSize: CGSize? = nil
    var isEditing: Bool = false
    @ObservedObject var dragSession: HubDragSession
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var launcher = LatticeHubService.shared
    @ObservedObject private var micMute = MicMuteService.shared
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    @ObservedObject private var toggles = QuickTogglesService.shared
    @ObservedObject private var brightness = BrightnessService.shared
    @ObservedObject private var cleaning = CleaningModeManager.shared
    @ObservedObject private var camera = CameraPreviewService.shared
    @Environment(\.colorScheme) private var colorScheme
    let onDismiss: () -> Void

    private var isNotch: Bool { notchSize != nil }

    private var row1: [HubControlAction] {
        HubControlAction.rows(launcher.visibleControls).first
    }

    private var row2: [HubControlAction] {
        HubControlAction.rows(launcher.visibleControls).second
    }

    var body: some View {
        if !launcher.visibleControls.isEmpty {
            VStack(spacing: isNotch ? 5 : 6) {
                if !row1.isEmpty { renderRow(row1) }
                if !row2.isEmpty {
                    renderRow(row2)
                }
            }
            .padding(.top, isNotch ? 0 : 4)
            .padding(.bottom, isNotch ? 0 : 4)
            .padding(.horizontal, isNotch ? 2 : 4)
            .background {
                if !isNotch {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.03))
                }
            }
            .padding(.horizontal, isNotch ? 0 : 2)
        }
    }

    @ViewBuilder
    private func renderRow(_ controls: [HubControlAction]) -> some View {
        HStack(spacing: isNotch ? 5 : 7) {
            ForEach(controls) { action in
                let state = QuickToggleAction(rawValue: action.rawValue).flatMap { toggles.state(for: $0) }
                let needsAttention = state == .failed || state == .needsPermission
                let title = action.title(l10n: l10n, colorScheme: colorScheme)
                let feedback = state == .needsPermission ? l10n.s.permissionOpenSettings
                    : FeatureStrings.quickToggles(l10n.language).actionFailed
                Group {
                if action == .keepAwake {
                    HubStayAwakeControl(height: isNotch ? 26 : 32, iconSize: isNotch ? 11 : 13,
                                        isNotch: isNotch, isEditing: isEditing) {
                        withAnimation(.easeInOut(duration: 0.22)) { launcher.setControlHidden(.keepAwake, true) }
                    }
                } else {
                    HubControlButton(icon: needsAttention ? "exclamationmark.triangle.fill"
                                        : (state == .running ? "hourglass" : action.icon(colorScheme: colorScheme)),
                                     title: needsAttention ? "\(title)\n\(feedback)" : title,
                                     isActive: needsAttention || action.isActive(colorScheme: colorScheme),
                                     tint: needsAttention ? .orange : action.tint,
                                     height: isNotch ? 26 : 32,
                                     iconSize: isNotch ? 11 : 13,
                                     isNotch: isNotch,
                                     isEditing: isEditing,
                                     actionRawValue: action.rawValue,
                                     darkModeIsDark: action == .darkMode
                                        && (toggles.systemAppearanceIsDark ?? (colorScheme == .dark)),
                                     micWarning: action == .micMute && micMute.warning != nil,
                                     warningMessage: action == .micMute ? micMute.warning?.message : nil,
                                     onHide: {
                                         withAnimation(.easeInOut(duration: 0.22)) {
                                             launcher.setControlHidden(action, true)
                                         }
                                     }) {
                        action.run(onDismiss: onDismiss, fromNotch: isNotch)
                    }
                    .disabled(!isEditing && state == .running)
                }
                }
                .modifier(HubDragModifier(item: .control(action), session: dragSession,
                    isEnabled: isEditing,
                    onClick: { launcher.setControlHidden(action, true) }))
            }
        }
    }
}
