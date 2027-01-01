// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The fan choices as every surface makes them: a mode or a manual speed
/// takes effect at once, and an edited curve once it is applied.
enum FanControlModel {
    static var curves: [FanControlCurve] {
        UserDefaults.standard.string(forKey: DefaultsKey.fanControlCurves)
            .flatMap(FanControlConfiguration.decodeCurves) ?? [FanControlConfiguration.defaultCurve]
    }

    static var state: FanControlCardState {
        let service = FanControlService.shared
        let defaults = UserDefaults.standard
        let access: FanControlCardState.Access
        switch service.accessState {
        case .notRegistered: access = .notRegistered
        case .requiresApproval: access = .requiresApproval
        case .enabled: access = .enabled
        case .unavailable: access = .unavailable
        }
        return FanControlCardState(
            snapshot: service.snapshot, access: access, error: service.error, isWorking: service.isWorking,
            systemControlUnconfirmed: service.awaitingSystemControl, interruption: service.interruption,
            mode: defaults.string(forKey: DefaultsKey.fanControlMode).flatMap(FanControlMode.init) ?? .system,
            savedLevel: defaults.object(forKey: DefaultsKey.fanControlCoolingLevel) as? Int,
            curves: curves)
    }

    static func choose(_ mode: FanControlMode) {
        let level = state.level
        UserDefaults.standard.set(mode.rawValue, forKey: DefaultsKey.fanControlMode)
        guard mode != .system else {
            let service = FanControlService.shared
            if service.snapshot.isCooling { service.returnToSystem() } else { service.forgetResume() }
            return
        }
        if mode == .manual { UserDefaults.standard.set(level, forKey: DefaultsKey.fanControlCoolingLevel) }
        applyChoice()
    }

    static func setLevel(_ level: Int) {
        UserDefaults.standard.set(level, forKey: DefaultsKey.fanControlCoolingLevel)
        applyChoice()
    }

    static func setCurves(_ curves: [FanControlCurve]) {
        guard let encoded = FanControlConfiguration.encodeCurves(curves) else { return }
        UserDefaults.standard.set(encoded, forKey: DefaultsKey.fanControlCurves)
    }

    static func perform(_ action: FanControlCardState.Action) {
        switch action {
        case .allow, .openSystemSettings: FanControlService.shared.authorize()
        case .apply: applyChoice()
        case .returnToSystem: FanControlService.shared.returnToSystem()
        }
    }

    private static func applyChoice() {
        let state = state
        guard state.canApply, let configuration = state.configuration else { return }
        FanControlService.shared.applyConfiguration(configuration)
    }

    // MARK: - Texts

    static func title(_ mode: FanControlMode, _ strings: FanControlFeatureStrings) -> String {
        switch mode {
        case .system: return strings.systemControl
        case .manual: return strings.manualControl
        case .curve: return strings.customCurve
        }
    }

    static func title(_ action: FanControlCardState.Action, mode: FanControlMode,
                      _ strings: FanControlFeatureStrings) -> String {
        switch action {
        case .allow: return strings.allowControl
        case .openSystemSettings: return strings.openSettings
        case .apply: return mode == .curve ? strings.applyCurve : strings.applyManual
        case .returnToSystem: return strings.returnToSystem
        }
    }

    static func text(_ notice: FanControlCardState.Notice, _ strings: FanControlFeatureStrings) -> String {
        switch notice {
        case .noFans: return strings.noFans
        case .unsupported: return strings.unsupported
        case .alreadyControlled: return strings.alreadyControlled
        case .helperUnavailable: return strings.helperUnavailable
        case .failed: return strings.failed
        case .approval: return strings.approvalCaption
        case .awaitingSystem: return strings.awaitingSystemControl
        case .applyFailed: return strings.applyFailed
        case .controlStopped: return strings.controlStopped
        case .temperatureUnavailable: return strings.temperatureUnavailable
        case .safetyStopped: return strings.safetyStopped
        case .curveUnavailable: return strings.curveUnavailable
        }
    }
}

/// Keeps the fan readings live while any fan controls are on screen. The
/// service knows one panel; the island and Settings can both be open.
private struct FanControlLive: ViewModifier {
    let active: Bool
    @MainActor private static var watchers = 0
    @State private var watching = false

    func body(content: Content) -> some View {
        content
            .onAppear { watch(active) }
            .onDisappear { watch(false) }
            .onChange(of: active) { _, active in watch(active) }
    }

    private func watch(_ wanted: Bool) {
        guard wanted != watching else { return }
        watching = wanted
        Self.watchers += wanted ? 1 : -1
        if wanted, Self.watchers == 1 { FanControlService.shared.panelDidAppear() }
        if !wanted, Self.watchers == 0 { FanControlService.shared.panelDidDisappear() }
    }
}

extension View {
    func fanControlLive(_ active: Bool = true) -> some View { modifier(FanControlLive(active: active)) }
}
