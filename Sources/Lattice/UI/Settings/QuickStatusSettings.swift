// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// The Quick Status page, opened from General, where Quick Status is
/// switched on: it only shapes the menu bar icon and the panel.
struct QuickStatusSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.quickStatusMiddleSource) private var middleSourceRaw = QuickStatusMiddleSource.bluetoothDevice.rawValue
    @AppStorage(DefaultsKey.quickStatusPrioritizeNetworkErrors) private var prioritizeNetworkErrors = true
    @AppStorage(DefaultsKey.quickStatusVolumeStyle) private var volumeStyleRaw = QuickStatusVolumeStyle.arc.rawValue
    @AppStorage(DefaultsKey.quickStatusControlsLowPowerMode) private var controlsLowPowerMode = true
    @AppStorage(DefaultsKey.quickStatusShowsChargerInputPower) private var showsChargerInputPower = true

    private var strings: QuickStatusStrings { FeatureStrings.quickStatus(l10n.language) }

    private var middleSource: QuickStatusMiddleSource {
        QuickStatusMiddleSource(rawValue: middleSourceRaw) ?? .bluetoothDevice
    }

    private var volumeStyle: QuickStatusVolumeStyle {
        QuickStatusVolumeStyle(rawValue: volumeStyleRaw) ?? .arc
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                iconCard
                panelControlsCard
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .settingsExpansionAnimation(value: middleSourceRaw)
    }

    private var iconCard: some View {
        SettingsCard(title: strings.menuBarIconCardTitle) {
            previewStrip

            SettingsControlRow(
                title: strings.middleIconTitle,
                caption: strings.middleIconCaption
            ) {
                Picker(strings.middleIconTitle, selection: $middleSourceRaw) {
                    Text(strings.middleIconBluetooth).tag(QuickStatusMiddleSource.bluetoothDevice.rawValue)
                    Text(strings.middleIconWiFiOnly).tag(QuickStatusMiddleSource.network.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            if middleSource == .bluetoothDevice {
                SettingsToggleRow(
                    title: strings.prioritizeNetworkErrorsTitle,
                    caption: strings.prioritizeNetworkErrorsCaption,
                    isOn: $prioritizeNetworkErrors
                )
            }

            SettingsControlRow(
                title: strings.volumeIndicatorTitle,
                caption: strings.volumeIndicatorCaption
            ) {
                Picker(strings.volumeIndicatorTitle, selection: $volumeStyleRaw) {
                    Text(strings.volumeIndicatorArc).tag(QuickStatusVolumeStyle.arc.rawValue)
                    Text(strings.volumeIndicatorDots).tag(QuickStatusVolumeStyle.dots.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        .settingsSectionAnchor(.quickStatusIcon, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.quickStatus(l10n.language).menuBarIconCardTitle,
                            anchor: .quickStatusIcon,
                            shownWhen: DefaultsKey.quickStatusEnabled,
                            aliases: ["quick status", "middle icon", "volume indicator"])
    }

    private var previewStrip: some View {
        HStack(spacing: 10) {
            previewChip(label: strings.previewBTAudio, state: QuickStatusIconState(
                battery: QuickStatusBatteryState(percentage: 82),
                wifi: .connected(bars: 3, ssid: nil, rssi: -55, band: "5 GHz"),
                connection: .wifi,
                volume: QuickStatusVolumeState(scalar: 0.65, isMuted: false, isBluetoothAudioOutput: true, activeBluetoothSymbol: "airpods.pro")
            ))
            previewChip(label: strings.previewCharging, state: QuickStatusIconState(
                battery: QuickStatusBatteryState(percentage: 68, isCharging: true, isConnectedToPower: true),
                wifi: .connected(bars: 3, ssid: nil, rssi: -55, band: "5 GHz"),
                connection: .wifi,
                volume: QuickStatusVolumeState(scalar: 0.75, isMuted: false, isBluetoothAudioOutput: true, activeBluetoothSymbol: "airpods.pro")
            ))
            previewChip(label: String(format: strings.previewLowFormat, 18), state: QuickStatusIconState(
                battery: QuickStatusBatteryState(percentage: 18),
                wifi: .connected(bars: 3, ssid: nil, rssi: -60, band: "5 GHz"),
                connection: .wifi,
                volume: QuickStatusVolumeState(scalar: 0.50, isMuted: false)
            ))
            previewChip(label: String(format: strings.previewCriticalFormat, 10), state: QuickStatusIconState(
                battery: QuickStatusBatteryState(percentage: 10),
                wifi: .noInternet(),
                connection: .wifi,
                volume: QuickStatusVolumeState(scalar: 0.30, isMuted: false, isBluetoothAudioOutput: true, activeBluetoothSymbol: "airpods.pro")
            ))
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func previewChip(label: String, state: QuickStatusIconState) -> some View {
        VStack(spacing: 6) {
            QuickStatusIconView(
                state: state,
                middleSource: middleSource,
                prioritizeNetworkErrors: prioritizeNetworkErrors,
                volumeStyle: volumeStyle,
                size: 32
            )
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var panelControlsCard: some View {
        SettingsCard(title: strings.panelControlsCardTitle) {
            SettingsToggleRow(
                title: strings.lowPowerToggleTitle,
                caption: strings.lowPowerToggleCaption,
                isOn: $controlsLowPowerMode
            )
            SettingsToggleRow(
                title: strings.chargerPowerTitle,
                caption: strings.chargerPowerCaption,
                isOn: $showsChargerInputPower
            )
        }
        .settingsSectionAnchor(.quickStatusPanel, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.quickStatus(l10n.language).panelControlsCardTitle,
                            anchor: .quickStatusPanel,
                            shownWhen: DefaultsKey.quickStatusEnabled,
                            aliases: ["quick status", "low power mode", "charger power"])
    }
}
