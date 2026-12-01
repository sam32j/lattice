// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Display settings: Display brightness, XDR extra brightness,
/// wallpaper management and Bluetooth behavior. Stay Awake has a page of
/// its own.
struct DisplaySettings: View {
    var focus: SettingsSectionAnchor?
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @AppStorage(DefaultsKey.brightnessControlEnabled) private var brightnessControlEnabled = false
    @AppStorage(DefaultsKey.bluetoothSleepEnabled) private var bluetoothSleepEnabled = false
    @AppStorage(DefaultsKey.bluetoothSleepRestoreOnWake) private var bluetoothSleepRestoreOnWake = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Display & Energy: displays, wallpaper, then Bluetooth, all on
                // one page; a Bluetooth search result scrolls to its card here.
                if focus == nil || focus == .brightness || focus == .extraBrightness
                    || focus == .wallpaper || focus == .bluetoothSleep {
                    EnergyDisplaySettings()
                        .settingsSearchable(FeatureStrings.brightness(l10n.language).pageTitle,
                                            anchor: .brightness, feature: .brightness)
                    wallpaperCard
                        .settingsSectionAnchor(.wallpaper, cornerRadius: 16)
                        .settingsSearchable(FeatureStrings.wallpaper(l10n.language).pageTitle,
                                            anchor: .wallpaper, feature: .wallpaper)
                    bluetoothCard
                        .settingsSectionAnchor(.bluetoothSleep, cornerRadius: 16)
                        .settingsSearchable(FeatureStrings.bluetoothSleep(l10n.language).enable,
                                            anchor: .bluetoothSleep, feature: .bluetoothSleep)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
            .settingsSearchAliases(["brightness"])
        }
        // Shared subviews draw plain toggles; outside a Form those would be
        // checkboxes, so the whole page asks for switches.
        .toggleStyle(.switch)
        .onAppear {
            refreshVisibleServices()
        }
        .onChange(of: focus) { _, _ in refreshVisibleServices() }
        // The cards' revealed rows and the cards below them move in one
        // transaction, so nothing under them jumps ahead of the expansion.
        .settingsExpansionAnimation(value: [brightnessControlEnabled, bluetoothSleepEnabled,
                                             wallpaperInstalled])
    }

    private func refreshVisibleServices() {
        if (focus == nil || focus == .brightness || focus == .wallpaper || focus == .bluetoothSleep) {
            // Displays may have changed since launch (docked, clamshell).
            BrightnessService.shared.refresh()
        }
    }

    // MARK: - Wallpaper

    private var wallpaperInstalled: Bool {
        AppFeature.wallpaper.isAvailable
    }

    private var wallpaperCard: some View {
        let strings = FeatureStrings.wallpaper(l10n.language)
        return SettingsCard(symbol: "photo.tv", title: strings.enableManagement, headerAccessory: {
            Toggle(strings.enableManagement, isOn: Binding(
                get: { wallpaperInstalled },
                set: { enabled in
                    FeatureRuntime.shared.setAvailable([.wallpaper], enabled)
                    if enabled { WallpaperService.shared.reloadSources() }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.regular)
            .help(strings.enableManagement)
            .accessibilityLabel(strings.enableManagement)
        }) {
            if wallpaperInstalled {
                WallpaperFolderSettings()
                    .padding(.leading, settingsRowTextInset)
                    .transition(.settingsReveal)
            }
        }
    }

    // MARK: - Bluetooth on sleep

    private var bluetoothCard: some View {
        let strings = FeatureStrings.bluetoothSleep(l10n.language)
        return SettingsCard {
            if BluetoothSleepService.isSupported {
                SettingsRow(symbol: "dot.radiowaves.left.and.right", title: strings.enable,
                            caption: strings.enableCaption) {
                    Toggle(strings.enable, isOn: $bluetoothSleepEnabled)
                        .labelsHidden()
                        .onChange(of: bluetoothSleepEnabled) { _, _ in
                            BluetoothSleepService.shared.syncWithPreferences()
                            settingsFinishAvailabilityChange()
                        }
                }
                if bluetoothSleepEnabled {
                    SettingsRow(symbol: "arrow.counterclockwise", title: strings.restoreToggle,
                                caption: strings.restoreCaption) {
                        Toggle(strings.restoreToggle, isOn: $bluetoothSleepRestoreOnWake).labelsHidden()
                            .onChange(of: bluetoothSleepRestoreOnWake) { _, _ in
                                BluetoothSleepService.shared.syncWithPreferences()
                                settingsFinishAvailabilityChange()
                            }
                    }
                    .transition(.settingsReveal)
                }
            } else {
                SettingsRow(symbol: "dot.radiowaves.left.and.right", title: strings.pageTitle,
                            caption: strings.unsupported) {
                    EmptyView()
                }
            }
        }
    }
}
