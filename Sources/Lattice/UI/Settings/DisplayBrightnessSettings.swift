// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct DisplayBrightnessSettings: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var brightness = BrightnessService.shared
    @AppStorage(DefaultsKey.brightnessControlEnabled) private var brightnessEnabled = false
    @AppStorage(DefaultsKey.brightnessKeysEnabled) private var brightnessKeysEnabled = false
    @AppStorage(DefaultsKey.brightnessKeyStep)
    private var brightnessKeyStep = BrightnessSupport.KeyStep.standard.rawValue
    @AppStorage(DefaultsKey.brightnessKeyStepPaused) private var brightnessKeyStepPaused = false
    /// The last displays seen while the feature was on. Turning it off stops
    /// the service, which empties its list; the folding rows keep showing
    /// these so the sliders leave with the card instead of vanishing first.
    @State private var lastDisplays: [BrightnessDisplay] = []

    /// Live while the service has them; otherwise the last ones it had, so
    /// the rows fold away, or unroll, with the values they last showed.
    private var shownDisplays: [BrightnessDisplay] {
        brightnessEnabled && !brightness.displays.isEmpty ? brightness.displays : lastDisplays
    }

    private var strings: BrightnessFeatureStrings {
        FeatureStrings.brightness(l10n.language)
    }

    // MARK: - Displays

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsCard(symbol: "display.2", title: strings.enable, headerAccessory: {
                Toggle(strings.enable, isOn: $brightnessEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.regular)
                    .help(strings.enable)
                    .accessibilityLabel(strings.enable)
                    .onChange(of: brightnessEnabled) { _, enabled in
                        settingsApplyFeatureSwitch(enabled: enabled) {
                            BrightnessService.shared.syncWithPreferences()
                            settingsFinishAvailabilityChange()
                        }
                    }
            }) {
                if brightnessEnabled {
                    displayControlsSection
                        .transition(.settingsReveal)
                }
            }
            .settingsSectionAnchor(.brightness, cornerRadius: 16)
        }
        .onChange(of: brightness.displays, initial: true) { _, displays in
            if !displays.isEmpty { lastDisplays = displays }
        }
        .settingsExpansionAnimation(value: [brightnessKeysEnabled,
            brightnessKeyStepBinding.wrappedValue != .standard, permissions.accessibility])
    }

    @ViewBuilder
    private var displayControlsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if shownDisplays.isEmpty {
                // The service lists displays off the main thread just after
                // the switch turns on. Name each screen meanwhile so the card
                // opens at its final size instead of growing a second time.
                ForEach(NSScreen.screens, id: \.self) { screen in
                    let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
                    let isBuiltIn = screenID.map { CGDisplayIsBuiltin($0) != 0 } ?? false
                    Text(DeviceControlsStrings.localizedDisplayName(screen.localizedName, isBuiltIn: isBuiltIn, language: l10n.language))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                }
            } else {
                ForEach(shownDisplays) { display in BrightnessDisplayRow(display: display) }
            }
            if brightnessEnabled, let failure = brightness.displayControlFailure {
                Text(displayControlFailureText(failure, strings: strings))
                    .font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.settingsReveal)
            }
            Divider()
            SettingsControlRow(title: strings.keyStep, caption: strings.keyStepCaption) {
                PermissionGatedPicker(title: strings.keyStep, selection: brightnessKeyStepBinding,
                                      requiring: { $0 == .standard ? [] : [.accessibility] }) {
                    Text(strings.keyStepStandard).tag(BrightnessSupport.KeyStep.standard)
                    Text(strings.keyStepHalf).tag(BrightnessSupport.KeyStep.half)
                    Text(strings.keyStepQuarter).tag(BrightnessSupport.KeyStep.quarter)
                }
                .pickerStyle(.menu).labelsHidden()
            }
            DisplayBrightnessShortcutControls(showsSettingsRow: false)
            Divider()
            SettingsControlRow(title: strings.keysToggle, caption: strings.keysCaption) {
                PermissionGatedToggle(strings.keysToggle, isOn: $brightnessKeysEnabled)
                    .labelsHidden()
                    .onChange(of: brightnessKeysEnabled) { _, isOn in
                        if isOn { Permissions.shared.requestAccessibility() }
                        BrightnessService.shared.syncWithPreferences()
                    }
            }
            if brightnessKeysEnabled
                || brightnessKeyStepBinding.wrappedValue != .standard,
               !permissions.accessibility {
                PermissionRow(kind: .accessibility)
            }
            DisplayExtraBrightnessSettings()
        }
        .padding(.leading, settingsRowTextInset)
    }

    /// A finer step answers the keys in place of the system, which takes the
    /// same permission as the other key options.
    private var brightnessKeyStepBinding: Binding<BrightnessSupport.KeyStep> {
        Binding {
            // Show the effective mode, retaining the saved tuning separately.
            brightnessKeyStepPaused ? .standard : BrightnessSupport.KeyStep.sanitized(brightnessKeyStep)
        } set: { step in
            brightnessKeyStep = step.rawValue
            brightnessKeyStepPaused = false
            BrightnessService.shared.syncWithPreferences()
        }
    }


}

/// One display's brightness row. A readable DDC monitor can offer two dimming
/// choices; when they do not fit beside the slider at the minimum Settings
/// width, they move to a second line instead of squeezing the name.
struct BrightnessDisplayRow: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var brightness = BrightnessService.shared
    let display: BrightnessDisplay

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                nameAndLevel
                SoftwareDimmingButton(display: display)
            }
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 12) { nameAndLevel }
                HStack(spacing: 10) { SoftwareDimmingButton(display: display) }
            }
        }
    }

    @ViewBuilder private var nameAndLevel: some View {
        let displayName = DeviceControlsStrings.localizedDisplayName(display.name, isBuiltIn: display.isBuiltIn, language: l10n.language)
        Text(displayName)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(minWidth: 80, alignment: .leading)
        if display.isActive, display.method != nil {
            Spacer(minLength: 12)
            SettingsValueSlider(title: displayName, value: Binding(get: { display.brightness },
                                              set: { BrightnessService.shared.setBrightness($0, for: display.id) }),
                                range: 0...1, step: 0.01,
                                readout: "\(Int((display.brightness * 100).rounded()))%",
                                usesSystemAppearance: true)
                .frame(width: 140)
                .disabled(brightness.isDisplayPending(display.id))
                .accessibilityLabel(displayName)
        } else {
            Spacer()
            if !display.isActive {
                Text(FeatureStrings.brightness(l10n.language).displayOff)
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }
}
