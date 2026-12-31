// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// What the fan controls offer in Settings and in the island.
enum FanControlCardStateTests {
    private static func fan(_ rpm: Double, index: Int = 0) -> FanControlFanReading {
        FanControlFanReading(index: index, actualRPM: rpm, minimumRPM: 2_000, maximumRPM: 8_000,
                             targetRPM: rpm, isManuallyControlled: false)
    }

    private static func state(_ mode: FanControlMode = .system,
                              access: FanControlCardState.Access = .enabled) -> FanControlCardState {
        var snapshot = FanControlSnapshot.empty
        snapshot.fans = [fan(4_000), fan(4_400, index: 1)]
        snapshot.temperatures = [FanControlTemperatureReading(source: .hottestSoC, celsius: 61)]
        return FanControlCardState(snapshot: snapshot, access: access, mode: mode, savedLevel: nil,
                                   curves: [FanControlConfiguration.defaultCurve])
    }

    private static func running(_ base: FanControlCardState) -> FanControlCardState {
        var state = base
        state.snapshot.isCooling = true
        state.snapshot.configuration = base.configuration
        return state
    }

    static func run(_ suite: TestSuite) {
        let asking = state(access: .notRegistered)
        suite.expect(!asking.canConfigure && asking.action == .allow && asking.notice == .approval,
                     "fan control asks for the helper before it offers any choice")
        let waiting = state(.manual, access: .requiresApproval)
        suite.expect(!waiting.canConfigure && !waiting.canApply && waiting.action == .openSystemSettings
                     && waiting.notice == .approval,
                     "a helper waiting for approval leads to System Settings and applies nothing")
        let unavailable = state(.manual, access: .unavailable)
        suite.expect(unavailable.action == nil && unavailable.notice == .unsupported && !unavailable.canApply,
                     "a build without a usable helper only says so")

        let idle = state()
        suite.expect(idle.canConfigure && idle.action == nil && idle.notice == nil && idle.configuration == nil,
                     "System control needs no button and no explanation")
        suite.expect(running(state(.manual)).action == nil,
                     "no Apply is offered for the speed the fans already follow")
        var returning = running(state(.manual))
        returning.mode = .system
        suite.expect(returning.action == .returnToSystem,
                     "fans still held while System is chosen can be handed back")

        // 4,400 rpm of 2,000–8,000 is 40%.
        suite.expect(state(.manual).level == 40, "the first manual speed starts from the faster fan")
        var between = state(.manual)
        between.snapshot.fans = [fan(4_460)]
        suite.expect(between.level == 45, "the first manual speed never slows the fans down")
        between.snapshot.fans = [fan(0)]
        suite.expect(between.level == 0, "resting fans start from the lowest speed")
        between.snapshot.fans = [fan(9_000)]
        suite.expect(between.level == 100, "a reading above the range stays within it")
        between.savedLevel = 65
        suite.expect(between.level == 65, "a chosen speed is kept")

        var edited = running(state(.curve))
        suite.expect(edited.action == nil, "a running curve needs no Apply")
        edited.curves[0].points[0].temperature = 45
        suite.expect(edited.action == .apply && edited.canApply, "an edited curve offers Apply")
        edited.curves[0].points[0].temperature = 90
        suite.expect(!edited.canApply && edited.action == nil, "a curve that goes backwards cannot be applied")

        var sensorless = state(.curve)
        sensorless.snapshot.temperatures = []
        suite.expect(!sensorless.canApply && sensorless.notice == .curveUnavailable,
                     "a curve without its sensor is explained and not applied")
        sensorless.snapshot.temperatures = nil
        suite.expect(sensorless.notice == nil, "sensors are not called missing before the first reading")

        var stopped = state(.manual)
        stopped.interruption = .stopped(.thermalPressure)
        suite.expect(stopped.notice == .safetyStopped && stopped.action == .apply,
                     "a safety stop is explained and the choice can be applied again")
        stopped.interruption = .stopped(.temperatureUnavailable)
        suite.expect(stopped.notice == .temperatureUnavailable, "a lost sensor is named as the cause")
        stopped.interruption = .dismissed(.thermalPressure)
        suite.expect(stopped.notice == nil && stopped.action == .apply, "an acknowledged stop stays quiet")

        var busy = state(.manual)
        busy.isWorking = true
        suite.expect(busy.isBusy && !busy.canApply && busy.action == nil, "nothing is sent while a change is under way")
        busy.isWorking = false
        busy.systemControlUnconfirmed = true
        suite.expect(!busy.canApply && busy.action == nil && busy.notice == .awaitingSystem,
                     "nothing is sent until macOS confirms it has the fans back")

        for error in [FanControlErrorCode.alreadyControlled, .unsupportedHardware, .noFans] {
            var refused = state(.manual)
            refused.error = error
            suite.expect(!refused.canConfigure && !refused.canApply && refused.action == nil && refused.notice != nil,
                         "fans Lattice may not touch offer no control: \(error)")
        }
        var failed = state(.manual)
        failed.error = .controlFailed
        suite.expect(failed.canConfigure && failed.action == .apply && failed.notice == .failed,
                     "a failed change can be tried again")
    }
}
