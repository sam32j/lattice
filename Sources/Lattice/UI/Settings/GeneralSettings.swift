// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import ServiceManagement

/// App-wide startup and appearance settings.
struct GeneralSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var appearance = AppAppearanceController.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @Environment(\.settingsPermissionAccess) private var access
    @AppStorage(DefaultsKey.notchHidesMenuBarIcon) private var hideMenuIcon = false
    @AppStorage(DefaultsKey.notchEnabled) private var islandEnabled = false
    @AppStorage(DefaultsKey.launcherShortcutTarget) private var preferredTarget = LauncherShortcutTarget.automatic.rawValue
    @AppStorage(AppFeature.cameraPreview.availabilityKey) private var cameraPreviewEnabled = false
    @AppStorage(DefaultsKey.quickStatusEnabled) private var quickStatusEnabled = false
    @State private var dialogWindow = PermissionDialogWindowReference()
    // Seeded from the stored choice so the switch does not flash off while
    // the status read is still on its way.
    @State private var loginRegistration: LaunchAtLoginSupport.Registration =
        UserDefaults.standard.bool(forKey: DefaultsKey.launchAtLoginWanted) ? .enabled : .off
    @State private var loginError: String?
    @State private var loginPending = false
    @State private var loginRefreshID = UUID()

    private var text: GeneralSettingsStrings { FeatureStrings.generalSettings(l10n.language) }
    private var appearanceStrings: AppearanceStrings { FeatureStrings.appearance(l10n.language) }
    private var cameraPreviewTitle: String { FeatureStrings.cameraPreview(l10n.language).pageTitle }
    /// Only worth saying while the icon goes against the choice above it.
    private var menuIconCaption: String? {
        guard !hideMenuIcon, LauncherShortcutTarget(rawValue: preferredTarget) != .floatingWindow else { return nil }
        return SettingsFollowupStrings.text(.menuIconOpensWindow, l10n.language)
    }
    private var cameraRequirements: [SettingsPermission] { [.camera] }
    private var cameraChildrenEnabled: Bool {
        _ = permissions.camera
        return cameraPreviewEnabled && cameraRequirements.allSatisfy(access.verify)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                basicsCard
                appearanceCard
                quickStatusCard
                cameraCard
                GeneralSoundSettings()
                connectionsCard
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .onAppear { refreshLaunchAtLogin() }
        .onReceive(NotificationCenter.default.publisher(
            for: LaunchAtLoginSupport.settingsRefreshRequested)) { _ in
            refreshLaunchAtLogin()
        }
        .background(PermissionDialogWindowReader(reference: dialogWindow))
        .settingsExpansionAnimation(value: loginRegistration)
        .settingsExpansionAnimation(value: loginError)
        .settingsExpansionAnimation(value: hideMenuIcon)
        .settingsExpansionAnimation(value: islandEnabled && features.isAvailable(.notch))
        .settingsExpansionAnimation(value: preferredTarget)
        .settingsExpansionAnimation(value: [cameraPreviewEnabled, cameraChildrenEnabled])
        .settingsExpansionAnimation(value: quickStatusEnabled)
        .settingsSearchAliases(["SF Symbols", "camera", "mirror", "webcam"])
    }

    private var basicsCard: some View {
        SettingsCard {
            SettingsRow(symbol: "laptopcomputer", title: l10n.s.launchAtLogin,
                        caption: text.launchAtLoginCaption) {
                HStack {
                    if loginPending { ProgressView().controlSize(.small) }
                    // Waiting on approval it is still registered, so it reads on and
                    // switching it off unregisters it, which also clears the note.
                    Toggle(l10n.s.launchAtLogin, isOn: Binding(
                        get: { loginRegistration != .off },
                        set: { setLaunchAtLogin($0) }
                    ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(loginPending)
                }
            }
            .settingsSectionAnchor(.generalLogin, cornerRadius: 12)
            .settingsSearchable(l10n.s.launchAtLogin, anchor: .generalLogin,
                                aliases: ["startup", "start at login", "auto start", "login"])
            if loginRegistration == .needsApproval {
                Text(l10n.s.launchAtLoginNeedsApproval)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(l10n.s.permissionOpenSettings) {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else if let loginError {
                Text(loginError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            SettingsRow(symbol: "globe", title: l10n.s.languageLabel) {
                Picker(l10n.s.languageLabel, selection: $l10n.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            .settingsSectionAnchor(.generalLanguage, cornerRadius: 12)
            .settingsSearchable(l10n.s.languageLabel, anchor: .generalLanguage,
                                aliases: ["locale", "translation"])
            Divider()
            VStack(alignment: .leading, spacing: SettingsCard<EmptyView>.headerSpacing) {
                SettingsRow(symbol: "menubar.rectangle", title: SettingsFollowupStrings.text(.showMenuIcon, l10n.language)) {
                    Toggle(SettingsFollowupStrings.text(.showMenuIcon, l10n.language),
                           isOn: Binding(
                               get: { !hideMenuIcon },
                               set: { show in
                                   if !show {
                                       let islandOn = islandEnabled && features.isAvailable(.notch)
                                       if !islandOn {
                                           guard LatticeInterfaceConfirmation.confirmHideLattice(over: dialogWindow.window) else { return }
                                       }
                                   }
                                   hideMenuIcon = !show
                               }
                           ))
                        .labelsHidden().toggleStyle(.switch)
                }
                .settingsSectionAnchor(.generalMenuBar, cornerRadius: 12)
                .settingsSearchable(SettingsFollowupStrings.text(.showMenuIcon, l10n.language),
                                    anchor: .generalMenuBar,
                                    aliases: ["menu bar", "menu bar icon", "status bar", "SF Symbols"])
                if !hideMenuIcon {
                    MenuBarIconPickerRow()
                        .padding(.leading, settingsRowTextInset)
                        .transition(.settingsReveal)
                }
            }

            Divider()
            // Where Lattice opens decides what its shortcut does, so it comes first.
            if islandEnabled && features.isAvailable(.notch) {
                VStack(alignment: .leading, spacing: 13) {
                    SettingsRow(symbol: "bookmark", title: SettingsFollowupStrings.text(.openLatticeIn, l10n.language),
                                caption: menuIconCaption) {
                        let selectionBinding = Binding(
                            get: { LauncherShortcutTarget(rawValue: preferredTarget)?.rawValue ?? LauncherShortcutTarget.automatic.rawValue },
                            set: {
                                preferredTarget = $0
                                // In Automatic, dragged files go where Lattice opens.
                                FileCacheService.shared.syncWithPreferences()
                            }
                        )
                        Picker(SettingsFollowupStrings.text(.openLatticeIn, l10n.language), selection: selectionBinding) {
                            Text(SettingsOwnershipStrings.text(.floatingWindow, l10n.language))
                                .tag(LauncherShortcutTarget.floatingWindow.rawValue)
                            Text(SettingsOwnershipStrings.text(.dynamicIsland, l10n.language))
                                .tag(LauncherShortcutTarget.automatic.rawValue)
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(width: 140, alignment: .trailing)
                    }
                    Divider()
                }
                .transition(.settingsReveal)
            }
            SettingsRow(symbol: "squareshape.split.2x2", title: SettingsFollowupStrings.text(.openLatticeShortcut, l10n.language)) {
                CompactShortcutRecorder(role: .quickLauncher,
                                        enabledKey: DefaultsKey.quickLauncherShortcutEnabled,
                                        onChange: {
                    FeatureRuntime.shared.sync([.quickLauncher])
                })
            }
            .settingsSectionAnchor(.generalShortcut, cornerRadius: 12)
            .settingsSearchable(SettingsFollowupStrings.text(.openLatticeShortcut, l10n.language),
                                anchor: .generalShortcut,
                                aliases: ["prefer opens at", "open lattice in", "floating window", "open lattice"])
        }
    }

    /// Quick Status is switched on here, at the root; its own page only
    /// shapes the icon and the panel.
    private var quickStatusCard: some View {
        let strings = FeatureStrings.quickStatus(l10n.language)
        return SettingsCard(title: strings.title) {
            SettingsRow(symbol: "circle.dashed.inset.filled", title: strings.showInMenuBar,
                        caption: strings.rootCaption) {
                Toggle(strings.showInMenuBar, isOn: $quickStatusEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .onChange(of: quickStatusEnabled) { _, _ in
                        QuickStatusController.shared.syncWithPreferences()
                    }
            }
            if quickStatusEnabled {
                // A child of the switch above: under its title, like the
                // camera's shortcut row, with no icon or caption of its own.
                SettingsSubpageRow(title: strings.optionsTitle) {
                    SettingsRouter.shared.request(FeatureSettingsDestination(.quickStatus))
                }
                .padding(.leading, settingsRowTextInset)
                .transition(.settingsReveal)
            }
        }
        .settingsSectionAnchor(.generalQuickStatus, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.quickStatus(l10n.language).title,
                            anchor: .generalQuickStatus,
                            aliases: ["battery", "bluetooth", "wifi", "wi-fi", "volume", "status", "menu bar"])
    }

    private var appearanceCard: some View {
        SettingsCard(title: appearanceStrings.label) {
            HStack(spacing: 10) {
                ForEach(AppAppearance.allCases) { option in
                    AppearanceChoice(option: option,
                                     title: option.title(appearanceStrings),
                                     selected: appearance.appearance == option) {
                        appearance.appearance = option
                    }
                }
            }
        }
        .settingsSectionAnchor(.generalAppearance, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.appearance(l10n.language).label,
                            anchor: .generalAppearance,
                            aliases: ["theme", "dark mode", "light mode", "system"])
    }

    private var cameraCard: some View {
        SettingsCard(title: FeatureStrings.cameraPreview(l10n.language).cameraMenuLabel) {
            VStack(alignment: .leading, spacing: SettingsCard<EmptyView>.headerSpacing) {
                SettingsRow(symbol: AppFeature.cameraPreview.symbolName,
                            title: SettingsOwnershipStrings.enable(cameraPreviewTitle, l10n.language)) {
                    PermissionGatedToggle(cameraPreviewTitle,
                        isOn: $cameraPreviewEnabled, requiring: cameraRequirements)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .onChange(of: cameraPreviewEnabled) { _, enabled in
                            settingsApplyFeatureSwitch(enabled: enabled) {
                                FeatureRuntime.shared.sync([.cameraPreview])
                                settingsFinishAvailabilityChange()
                            }
                        }
                }
                if cameraChildrenEnabled {
                    ShortcutPreferenceRow(role: .cameraPreview, label: FeatureStrings.cameraPreview(l10n.language).openWithShortcut) {
                        FeatureRuntime.shared.sync([.cameraPreview])
                    }
                    .padding(.leading, settingsRowTextInset)
                    .transition(.settingsReveal)
                }
            }
        }
        .settingsSectionAnchor(.cameraPreview, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.cameraPreview(l10n.language).cameraMenuLabel,
                            anchor: .cameraPreview, feature: .cameraPreview,
                            aliases: ["camera", "mirror", "webcam", "camera preview"])
    }

    /// What plugs into the Mac. Eject All Disks runs from the Hub, the Radial
    /// Menu and the Command Bar; the disks it leaves alone are kept here.
    private var connectionsCard: some View {
        SettingsCard(title: text.sectionConnections) {
            DiskExclusionsList()
        }
        .settingsSectionAnchor(.generalConnections, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.generalSettings(l10n.language).sectionConnections,
                            anchor: .generalConnections,
                            aliases: ["disks", "eject", "mounted", "disks to keep mounted", "external drive", "usb"])
    }

    // Reads come with every visit and activation, so they update the switch
    // quietly; only a change makes it wait. A read that replaces a change's
    // answer runs after that change, so it frees the switch too.
    private func refreshLaunchAtLogin() {
        let requestID = UUID()
        loginRefreshID = requestID
        LaunchAtLogin.refresh { registration in
            guard loginRefreshID == requestID else { return }
            loginRegistration = registration
            loginError = nil
            loginPending = false
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let requestID = UUID()
        loginRefreshID = requestID
        // Hold the switch where the user put it while the system answers,
        // instead of letting it spring back until the change lands.
        loginRegistration = enabled ? .enabled : .off
        loginError = nil
        loginPending = true
        LaunchAtLogin.setEnabled(enabled) { registration, error in
            guard loginRefreshID == requestID else { return }
            loginRegistration = registration
            // Approval guidance follows current system status, including on a
            // fresh page, instead of retaining an error from a previous attempt.
            loginError = registration == .needsApproval ? nil : error?.localizedDescription
            loginPending = false
        }
    }

}

/// Three little desktops with a window on each: the same picture System
/// Settings uses, so the choice needs no reading.
private struct AppearanceChoice: View {
    let option: AppAppearance
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                thumbnail
                    .frame(height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(selected ? Color.settingsPicked : Color.primary.opacity(0.12),
                                          lineWidth: selected ? 2 : 1)
                    }
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selected ? Color.settingsPicked : .primary)
            }
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(selected ? Color.settingsPicked.opacity(0.08) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var thumbnail: some View {
        switch option {
        case .light:
            DesktopThumbnail(dark: false)
        case .dark:
            DesktopThumbnail(dark: true)
        case .system:
            ZStack {
                DesktopThumbnail(dark: false)
                DesktopThumbnail(dark: true)
                    .mask(DiagonalHalf())
            }
        }
    }
}

/// A desktop gradient with a sidebar window on it, painted in the
/// appearance it stands for; the colors are the subject, so they stay fixed.
private struct DesktopThumbnail: View {
    let dark: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: dark
                               ? [Color(red: 0.20, green: 0.22, blue: 0.34), Color(red: 0.07, green: 0.07, blue: 0.13)]
                               : [Color(red: 0.80, green: 0.88, blue: 1.00), Color(red: 0.58, green: 0.72, blue: 0.95)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 0) {
                HStack(spacing: 3) {
                    Circle().fill(Color(red: 1.00, green: 0.37, blue: 0.34))
                    Circle().fill(Color(red: 1.00, green: 0.74, blue: 0.18))
                    Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25))
                    Spacer(minLength: 0)
                }
                .frame(height: 5)
                .padding(.horizontal, 6)
                .frame(height: 12)
                .background(Color(white: dark ? 0.22 : 0.93))
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        bar(width: 18)
                        bar(width: 22)
                        bar(width: 14)
                    }
                    .padding(6)
                    .frame(width: 34, alignment: .topLeading)
                    .background(Color(white: dark ? 0.16 : 0.90))
                    VStack(alignment: .leading, spacing: 5) {
                        bar(width: 46)
                        bar(width: 34)
                        bar(width: 40)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .background(Color(white: dark ? 0.19 : 0.99))
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .padding(.top, 12)
            .padding(.leading, 14)
        }
    }

    private func bar(width: CGFloat) -> some View {
        Capsule()
            .fill(Color(white: dark ? 0.40 : 0.76))
            .frame(width: width, height: 3)
    }
}

/// The lower-right half of a rectangle, cut corner to corner.
private struct DiagonalHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The idle menu bar glyph, tinted white for dark surfaces.
struct MenuBarGlyph: View {
    /// Observed so the previews follow a newly chosen symbol right away.
    @AppStorage(DefaultsKey.menuBarIconSymbol) private var symbolName = ""

    var body: some View {
        Group {
            if let image = BlackHoleGlyph.mark(symbolName: Defaults.sanitizedMenuBarIconSymbol(symbolName)) {
                Image(nsImage: image)
                    .renderingMode(AppInfo.isDeveloperBuild && symbolName.isEmpty ? .original : .template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "circle.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }
        }
        .foregroundStyle(.white)
    }
}
