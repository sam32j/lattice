// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// What the fan controls offer and say, worked out from the helper's last
/// answer and the saved choice. Settings and the island read the same state,
/// so they never disagree about what the fans are doing.
struct FanControlCardState: Equatable {
    enum Access: Equatable { case notRegistered, requiresApproval, enabled, unavailable }

    enum Action: Equatable { case allow, openSystemSettings, apply, returnToSystem }

    enum Notice: Equatable {
        case noFans, unsupported, alreadyControlled, helperUnavailable, failed, approval
        case awaitingSystem, applyFailed, controlStopped, temperatureUnavailable, safetyStopped
        case curveUnavailable
    }

    var snapshot: FanControlSnapshot
    var access: Access
    var error: FanControlErrorCode?
    var isWorking = false
    var systemControlUnconfirmed = false
    var interruption: FanControlInterruption?
    var mode: FanControlMode
    /// Nil until a manual speed was first chosen.
    var savedLevel: Int?
    var curves: [FanControlCurve]

    /// The manual speed to offer. The first one starts from what the fans are
    /// doing, so choosing Manual never makes them jump.
    var level: Int {
        let step = FanControlPolicy.coolingLevelStep
        let wanted = savedLevel.map(Double.init) ?? snapshot.fans.map { fan in
            guard fan.maximumRPM > fan.minimumRPM else { return 0 }
            return (fan.actualRPM - fan.minimumRPM) / (fan.maximumRPM - fan.minimumRPM) * 100
        }.max() ?? Double(FanControlPolicy.defaultCoolingLevel)
        let stepped = Int((wanted / Double(step)).rounded(.up)) * step
        return min(FanControlPolicy.maximumCoolingLevel, max(FanControlPolicy.minimumCoolingLevel, stepped))
    }

    private var controlsCanAppear: Bool {
        !snapshot.fans.isEmpty && (error == nil || error == .controlFailed || snapshot.isCooling)
    }

    /// The mode and its settings appear once the helper is allowed.
    var canConfigure: Bool { controlsCanAppear && access == .enabled }

    var isBusy: Bool { isWorking || systemControlUnconfirmed }

    /// The sensors are unknown until the first reading.
    private var curveSensorsMissing: Bool {
        guard snapshot.temperatures != nil else { return false }
        return !curves.allSatisfy { snapshot.availableTemperatureSources.contains($0.sensor) }
    }

    /// What the saved choice asks for; nil for System.
    var configuration: FanControlConfiguration? {
        switch mode {
        case .system: return nil
        case .manual: return .manual(level: level)
        case .curve: return .curve(curves)
        }
    }

    var canApply: Bool {
        guard canConfigure, !isBusy, let configuration,
              FanControlPolicy.validConfiguration(configuration) else { return false }
        return mode != .curve || !curveSensorsMissing
    }

    private var isRunning: Bool { snapshot.isCooling && snapshot.configuration == configuration }

    /// The one next step, if there is any: allowing the helper, or applying a
    /// choice the fans are not following, such as an edited curve or one that
    /// a safety stop ended.
    var action: Action? {
        guard !snapshot.fans.isEmpty, !isBusy, error != .noFans, error != .unsupportedHardware,
              error != .alreadyControlled else { return nil }
        switch access {
        case .notRegistered: return .allow
        case .requiresApproval: return .openSystemSettings
        case .unavailable: return nil
        case .enabled:
            guard canConfigure else { return nil }
            if mode == .system { return snapshot.isCooling ? .returnToSystem : nil }
            return canApply && !isRunning ? .apply : nil
        }
    }

    var notice: Notice? {
        if error == .noFans { return .noFans }
        if access == .unavailable { return .unsupported }
        switch error {
        case .alreadyControlled: return .alreadyControlled
        case .unsupportedHardware: return .unsupported
        case .helperUnavailable: return .helperUnavailable
        case .controlFailed where !systemControlUnconfirmed: return .failed
        case .authorizationRequired: return .approval
        case .controlFailed, .noFans, .none: break
        }
        if access == .notRegistered || access == .requiresApproval {
            return snapshot.fans.isEmpty ? nil : .approval
        }
        if systemControlUnconfirmed { return .awaitingSystem }
        if canConfigure, mode == .curve, curveSensorsMissing { return .curveUnavailable }
        guard !snapshot.isCooling else { return nil }
        switch interruption {
        case .dismissed: return nil
        case .applyFailed: return .applyFailed
        case .resumeFailed: return .failed
        case .stopped(nil): return .controlStopped
        case .stopped(.temperatureUnavailable): return .temperatureUnavailable
        case .stopped: return .safetyStopped
        case nil: return snapshot.stopReason == nil || mode == .system ? nil : .controlStopped
        }
    }
}
