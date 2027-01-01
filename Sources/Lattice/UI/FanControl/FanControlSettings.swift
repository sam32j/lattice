// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// System Monitor's Fan Control subpage: what the fans are doing, and who
/// decides it. Its switch is with System Monitor's other modules.
struct FanControlSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = FanControlService.shared
    @ObservedObject private var window = SettingsWindowVisibility.shared
    @AppStorage(DefaultsKey.fanControlMode) private var modeRaw = FanControlMode.system.rawValue
    @AppStorage(DefaultsKey.fanControlCoolingLevel) private var savedLevel: Int?
    @AppStorage(DefaultsKey.fanControlCurves) private var curvesRaw = ""
    @AppStorage(DefaultsKey.fanControlResume) private var resume = false

    private var strings: FanControlFeatureStrings { FeatureStrings.fanControl(l10n.language) }

    var body: some View {
        // The saved choice is read through the state; these redraw on a change.
        _ = (modeRaw, savedLevel, curvesRaw)
        let state = FanControlModel.state
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !state.snapshot.fans.isEmpty { fansCard(state) }
                if state.canConfigure {
                    modeCard(state)
                    if state.mode == .curve {
                        curveCard(state)
                            .transition(.settingsReveal)
                    }
                } else if hasNextStep(state) {
                    SettingsCard { nextStep(state) }
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .settingsExpansionAnimation(value: [AnyHashable(state.mode), AnyHashable(state.canConfigure),
                                            AnyHashable(hasNextStep(state)),
                                            AnyHashable(state.snapshot.fans.count)])
        .fanControlLive(window.isVisible)
    }

    private func fansCard(_ state: FanControlCardState) -> some View {
        SettingsCard {
            ForEach(state.snapshot.fans) { fan in
                SettingsControlRow(title: state.snapshot.fans.count > 1
                                   ? String(format: strings.fanNameFormat, fan.index + 1) : strings.fanSpeed) {
                    HStack(spacing: 10) {
                        if fan.isManuallyControlled {
                            Text(String(format: strings.targetRPMFormat, Int(fan.targetRPM.rounded())))
                                .foregroundStyle(.tertiary)
                        }
                        Text(String(format: strings.rpmFormat, Int(fan.actualRPM.rounded())))
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                }
            }
        }
    }

    private func modeCard(_ state: FanControlCardState) -> some View {
        SettingsCard {
            SettingsControlRow(title: strings.mode) {
                HStack(spacing: 8) {
                    if state.isBusy { ProgressView().controlSize(.small) }
                    Picker(strings.mode, selection: Binding(get: { state.mode },
                                                            set: { FanControlModel.choose($0) })) {
                        ForEach([FanControlMode.system, .manual, .curve], id: \.self) { mode in
                            Text(FanControlModel.title(mode, strings)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .disabled(state.isBusy)
                }
            }
            if state.mode == .manual {
                SettingsControlRow(title: strings.fanSpeed) {
                    FanControlLevelSlider(level: state.level, label: strings.fanSpeed)
                        .disabled(state.isBusy)
                }
                .transition(.settingsReveal)
            }
            if state.mode != .system {
                SettingsToggleRow(title: strings.resumeAfterRestart, isOn: $resume)
                    .onChange(of: resume) { _, _ in service.resumePreferenceDidChange() }
                    .transition(.settingsReveal)
            }
            if state.mode != .curve, hasNextStep(state) {
                nextStep(state)
                    .transition(.settingsReveal)
            }
        }
    }

    private func curveCard(_ state: FanControlCardState) -> some View {
        SettingsCard {
            FanControlCurveEditor(strings: strings,
                                  curves: Binding(get: { state.curves }, set: { FanControlModel.setCurves($0) }),
                                  snapshot: state.snapshot,
                                  disabled: state.isBusy)
            if hasNextStep(state) {
                nextStep(state)
                    .transition(.settingsReveal)
            }
        }
    }

    private func hasNextStep(_ state: FanControlCardState) -> Bool { state.notice != nil || state.action != nil }

    /// What needs attention, and the one button that deals with it.
    private func nextStep(_ state: FanControlCardState) -> some View {
        HStack(spacing: 12) {
            if let notice = state.notice {
                Text(FanControlModel.text(notice, strings))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let action = state.action {
                Button(FanControlModel.title(action, mode: state.mode, strings)) { FanControlModel.perform(action) }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
            }
        }
    }
}

/// Follows the pointer and sets the speed on release, so a drag asks the fans
/// for one change instead of a stream of them.
private struct FanControlLevelSlider: View {
    let level: Int
    let label: String
    @State private var editing = false
    @State private var draft: Double?

    var body: some View {
        let shown = draft ?? Double(level)
        SettingsValueSlider(
            title: label,
            value: Binding(get: { shown }, set: { value in
                if editing { draft = value } else { FanControlModel.setLevel(Int(value.rounded())) }
            }),
            range: Double(FanControlPolicy.minimumCoolingLevel)...Double(FanControlPolicy.maximumCoolingLevel),
            step: Double(FanControlPolicy.coolingLevelStep),
            readout: "\(Int(shown.rounded()))%",
            usesSystemAppearance: true,
            onEditingChanged: { active in
                editing = active
                guard !active, let draft else { return }
                self.draft = nil
                FanControlModel.setLevel(Int(draft.rounded()))
            })
            .frame(width: 200)
    }
}
