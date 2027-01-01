// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import os

/// Resuming fan control after a restart or wake runs the production decisions
/// against doubles: nothing here can reach the helper or the fans.
enum FanControlResumeContract {
    enum Environment {
        static var available = true
    }
    enum ProcessInfo {
        static let processInfo = Thermal()
        final class Thermal { var thermalState = Foundation.ProcessInfo.ThermalState.nominal }
    }
    enum AppFeature {
        case fanControl
        var isAvailable: Bool { Environment.available }
    }
    enum UserDefaults {
        static let standard = Store()
        final class Store {
            var values: [String: Any] = [:]
            func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
            func string(forKey key: String) -> String? { values[key] as? String }
            func set(_ value: Any?, forKey key: String) { values[key] = value }
            func removeObject(forKey key: String) { values[key] = nil }
        }
    }
    final class Invalidating {
        var invalidated = false
        var onInvalidate: (() -> Void)?
        weak var client: Fixture?
        var tolerance: TimeInterval = 0
        private var tick: ((Invalidating) -> Void)?
        static func scheduledTimer(withTimeInterval: TimeInterval, repeats: Bool,
                                   block: @escaping (Invalidating) -> Void) -> Invalidating {
            let timer = Invalidating()
            timer.tick = block
            return timer
        }
        func fire() { if !invalidated { tick?(self) } }
        func invalidate() {
            guard !invalidated else { return }
            invalidated = true
            onInvalidate?()
        }
        func remoteObjectProxyWithErrorHandler(_ handler: @escaping (Error) -> Void) -> Any? {
            client.map(ExitProxy.init)
        }
    }
    typealias Timer = Invalidating
    typealias NSXPCConnection = Invalidating
    typealias FanControlXPCProtocol = ExitProxy
    struct ExitProxy {
        unowned let client: Fixture
        func restoreOwnedControl(_ reply: @escaping (Data) -> Void) {
            client.send({ proxy, complete in proxy.restoreOwnedControl(withReply: complete) }) { response in
                if let response { reply(FanControlIPC.encode(response)) }
            }
        }
    }
    final class StatusProxy {
        var statusReads = 0
        var heartbeats = 0
        var restores = 0
        var ownedRestores = 0
        var holdRestore = false
        var heldRestore: (() -> Void)?
        var holdNextStatus = false
        var heldStatus: (() -> Void)?
        var holdNextApply = false
        var heldApply: (() -> Void)?
        var onApply: ((FanControlConfiguration) -> Void)?
        var onHeartbeat: (() -> Void)?
        var onStatus: (() -> Void)?
        var onRestore: (() -> Void)?
        var onOwnedRestore: (() -> Void)?
        var onPrepareForUnregister: (() -> Void)?
        var heldPreparation: (() -> Void)?
        var holdPreparation = false
        var preparationCount = 0
        var writes: [FanControlConfiguration] = []
        func status(withReply reply: @escaping () -> Void) {
            statusReads += 1
            onStatus?()
            if holdNextStatus {
                holdNextStatus = false
                heldStatus = reply
            } else { reply() }
        }
        func heartbeat(withReply reply: () -> Void) { heartbeats += 1; onHeartbeat?(); reply() }
        func restoreAutomatic(withReply reply: @escaping () -> Void) {
            restores += 1
            onRestore?()
            if holdRestore { heldRestore = reply } else { reply() }
        }
        func restoreOwnedControl(withReply reply: @escaping () -> Void) {
            ownedRestores += 1
            onOwnedRestore?()
            if holdRestore { heldRestore = reply } else { reply() }
        }
        func prepareForUnregister(withReply reply: @escaping () -> Void) {
            preparationCount += 1
            onPrepareForUnregister?()
            if holdPreparation { heldPreparation = reply } else { reply() }
        }
        func applyConfiguration(_ data: Data, withReply reply: @escaping () -> Void) {
            if let configuration = FanControlIPC.decodeConfiguration(data) {
                writes.append(configuration)
                onApply?(configuration)
            }
            if holdNextApply {
                holdNextApply = false
                heldApply = reply
            } else { reply() }
        }
    }
    class Fixture {
        enum AccessState { case notRegistered, requiresApproval, enabled, unavailable }
        final class Registration {
            var unregisterCalls = 0
            var registerCalls = 0
            var unregisterAttempts = 0
            var registerAttempts = 0
            var fails = false
            var registerFails = false
            var status: AccessState?
            var onUnregister: (() -> Void)?
            var holdUnregister = false
            var heldUnregister: (() -> Void)?
            func unregister() throws {
                unregisterAttempts += 1
                if fails { throw FanControlErrorCode.helperUnavailable }
                unregisterCalls += 1
                status = .notRegistered
                onUnregister?()
            }
            func unregister(completionHandler reply: @escaping (Error?) -> Void) {
                let error: Error?
                do { try unregister(); error = nil }
                catch let failure { error = failure }
                if holdUnregister { heldUnregister = { reply(error) } }
                else { reply(error) }
            }
            func register() throws {
                registerAttempts += 1
                if registerFails { throw FanControlErrorCode.helperUnavailable }
                registerCalls += 1
                status = .enabled
            }
        }
        static let appService = Registration()
        static var shared = Service()
        static var helperVersion = "bundled"
        static var hasRegisteredHelperForRemoval: Bool {
            UserDefaults.standard.string(forKey: DefaultsKey.fanControlHelperVersion) != nil
        }
        static let log = Logger(subsystem: "io.github.sam32j.lattice.tests", category: "FanControlResume")
        var accessState = AccessState.enabled
        var snapshot = FanControlSnapshot.empty
        var error: FanControlErrorCode?
        var statusResponse: FanControlResponse?
        var controller: FanControlRecoveryContract.Controller?
        let proxy = StatusProxy()
        var tickCount = 0
        var activeConfiguration: FanControlConfiguration?
        var settingsRestore: UUID?
        static let removalLock = NSLock()
        static var isBeingRemoved = false
        var supportsOwnedRestore: Bool?
        var workspaceIsSleeping = false
        var recoveryPollInterval = 2
        var checkingUnregister = false
        var registrationAttemptedVersion: String?
        var reloadedHelper = false
        var requestGeneration = 0
        var requestInFlight: FanControlRequest?
        var panelIsVisible = false
        var timer: Invalidating?
        var connection: Invalidating? {
            didSet { connection?.client = self }
        }
        var observing = true
        var isWorking = false
        var resumeFailures = 0
        var scheduledResumes: [TimeInterval] = []
        var applied: [FanControlConfiguration] = []
        var onResume: ((FanControlConfiguration) -> Void)?
        var events: [String] = []
        func send(_ operation: (StatusProxy, @escaping () -> Void) -> Void,
                  completion: @escaping (FanControlResponse?) -> Void) {
            operation(proxy) { completion(self.controller?.statusResponse() ?? self.statusResponse) }
        }
        func refreshAccessState() {
            if let status = Self.appService.status { accessState = status }
        }
        func applyConfiguration(_ configuration: FanControlConfiguration, resuming: Bool) {
            applied.append(configuration)
            onResume?(configuration)
        }
        func scheduleResumeAttempt(after delay: TimeInterval) { scheduledResumes.append(delay) }
        func cancelResumeAttempt() { scheduledResumes.removeAll() }
        func authorize() { events.append("authorize") }
        func refreshLocalProbe() { events.append("probe") }
        func startObservingSystemState() { observing = true }
        func stopObservingSystemState() {
            guard observing else { return }
            observing = false
            workspaceIsSleeping = false
        }
    }

    static func run(_ suite: TestSuite) {
        var service: Service { Service.shared }
        let defaults = UserDefaults.standard
        let manual = FanControlConfiguration.manual(level: 100)
        func reset(resume: Bool = true, stored: FanControlConfiguration? = manual,
                   recovery: Bool = false) {
            Environment.available = true
            Service.appService.unregisterCalls = 0
            Service.appService.registerCalls = 0
            Service.appService.unregisterAttempts = 0
            Service.appService.registerAttempts = 0
            Service.appService.fails = false
            Service.appService.registerFails = false
            Service.appService.status = nil
            Service.appService.onUnregister = nil
            Service.appService.holdUnregister = false
            Service.appService.heldUnregister = nil
            defaults.values = [:]
            defaults.values[DefaultsKey.fanControlResume] = resume
            defaults.values[DefaultsKey.fanControlRecoveryNeeded] = recovery
            defaults.values[DefaultsKey.fanControlMode] = FanControlMode.manual.rawValue
            if let stored {
                defaults.values[DefaultsKey.fanControlResumeConfiguration] =
                    FanControlConfiguration.encodeResume(stored)
            }
            Service.shared = Service()
            service.connection = Invalidating()
            ProcessInfo.processInfo.thermalState = .nominal
        }
        var storedResume: String? { defaults.string(forKey: DefaultsKey.fanControlResumeConfiguration) }

        reset(resume: false, recovery: true)
        Service.recoverIfNeeded()
        suite.expect(service.applied.isEmpty && service.proxy.restores == 0 && service.proxy.ownedRestores == 0,
                     "launch without a known owner observes recovery without changing any session")
        reset(recovery: true)
        Service.recoverIfNeeded()
        suite.expect(service.applied.isEmpty && service.events.isEmpty && service.proxy.restores == 0,
                     "even valid prior consent cannot override an unfinished recovery")
        reset()
        defaults.values[DefaultsKey.fanControlResumeConfiguration] = #"{"curves":[],"manualLevel":100,"mode":"manual"}"#
        Service.recoverIfNeeded()
        service.workspaceDidWake()
        suite.expect(Service.resumableConfiguration == nil && service.applied.isEmpty && service.proxy.restores == 0,
                     "an older valid stored configuration without an owned-release acknowledgment never reapplies")
        reset()
        service.accessState = .requiresApproval
        Service.recoverIfNeeded()
        suite.expect(service.applied.isEmpty && service.events.isEmpty && service.proxy.restores == 0,
                     "a resume never asks for helper approval on its own")
        reset()
        Environment.available = false
        Service.recoverIfNeeded()
        suite.expect(service.applied.isEmpty, "a feature removed from the hub resumes nothing")
        reset(stored: nil)
        Environment.available = false
        defaults.values[DefaultsKey.fanControlHelperVersion] = Service.helperVersion
        var idleResponse = FanControlResponse.success(.empty)
        idleResponse.supportsUnregisterPreparation = true
        service.statusResponse = idleResponse
        Service.recoverIfNeeded()
        suite.expect(Service.appService.unregisterCalls == 1,
                     "an off feature removes an old helper registration even without an interrupted fan session")
        reset()
        defaults.values[DefaultsKey.fanControlResumeConfiguration] =
            #"{"curves":[],"manualLevel":100,"mode":"system"}"#
        Service.recoverIfNeeded()
        suite.expect(service.applied.isEmpty, "a damaged or System value is never re-applied")
        reset()
        defaults.values[DefaultsKey.fanControlMode] = FanControlMode.system.rawValue
        Service.recoverIfNeeded()
        service.workspaceDidWake()
        service.stopIdleWorkIfPossible()
        suite.expect(service.applied.isEmpty && !service.observing,
                     "picking System in the card, with the fans already back there, is never undone by a resume")
        reset()
        defaults.values[DefaultsKey.fanControlHelperVersion] = "registered before the update"
        Service.recoverIfNeeded()
        service.workspaceDidWake()
        suite.expect(service.applied.isEmpty,
                     "a helper replaced by an update is registered anew before any resume holds the fans")
        reset()
        defaults.values[DefaultsKey.fanControlHelperVersion] = Service.helperVersion
        Service.recoverIfNeeded()
        suite.expect(service.applied == [manual], "the registered helper resumes as before")

        reset(recovery: true)
        defaults.values[DefaultsKey.fanControlHelperVersion] = "previous"
        var legacy = FanControlSnapshot.empty
        legacy.isCooling = true
        service.statusResponse = .success(legacy)
        service.requestStatus()
        suite.expect(service.snapshot == legacy && Service.helperAwaitsRegistration,
                     "a status reply from the older helper during recovery leaves its registration pending")
        service.statusResponse = .success(.empty)
        service.requestStatus()
        suite.expect(!defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded) && Service.helperAwaitsRegistration,
                     "after recovery clears, the old helper still needs replacement")
        defaults.removeObject(forKey: DefaultsKey.fanControlHelperVersion)
        service.requestStatus()
        suite.expect(defaults.string(forKey: DefaultsKey.fanControlHelperVersion) == Service.helperVersion,
                     "a compatible status reply still initializes an unversioned registration")

        for available in [true, false] {
            reset(stored: nil)
            Environment.available = available
            func loseConnection() {
                service.connection = Invalidating()
                _ = service.beginRequest()
                service.connectionLost(service.connection!)
            }
            service.accessState = .requiresApproval
            loseConnection()
            suite.expect(Service.appService.registerAttempts == 0, "a helper without approval is never loaded by itself")
            service.accessState = .enabled
            loseConnection()
            loseConnection()
            suite.expect(Service.appService.registerAttempts == (available ? 1 : 0)
                            && service.error == .helperUnavailable,
                         "an allowed helper that never answers is loaded again once, and only while fan control is on")
            service.statusResponse = .success(.empty)
            service.requestStatus()
            loseConnection()
            suite.expect(Service.appService.registerAttempts == (available ? 2 : 0),
                         "an answer allows one more attempt")
            Environment.available = true
        }

        reset(recovery: true)
        defaults.values[DefaultsKey.fanControlHelperVersion] = Service.helperVersion
        var idle = FanControlSnapshot.empty
        idle.isCooling = true
        idle.fans = [.init(index: 0, actualRPM: 2_000, minimumRPM: 1_200, maximumRPM: 5_800,
                           targetRPM: 2_000, isManuallyControlled: true)]
        idle.temperatures = [.init(source: .hottestCPU, celsius: 45)]
        idle.gpuPoweredDown = true
        service.statusResponse = .success(idle)
        service.requestStatus()
        let obsolete = service.beginRequest()
        let current = service.beginRequest()
        suite.expect(!service.finishRequest(obsolete, response: nil) && service.snapshot == idle
                        && service.requestInFlight != nil && service.error == nil,
                     "a superseded IPC failure preserves the current sample and in-flight request")
        _ = service.finishRequest(current, response: .success(idle))
        service.statusResponse = nil
        service.requestStatus()
        suite.expect(service.snapshot.availableTemperatureSources.isEmpty
                        && service.snapshot.temperatures == nil && service.snapshot.gpuPoweredDown == nil
                        && service.snapshot.isCooling && service.snapshot.fans == idle.fans
                        && defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                        && service.error == .helperUnavailable,
                     "losing the helper clears live readings and GPU sleep while retaining control for recovery")
        var awake = idle
        awake.gpuPoweredDown = false
        awake.temperatures = [.init(source: .hottestGPU, celsius: 54)]
        service.statusResponse = .failure(.alreadyControlled, snapshot: awake)
        service.requestStatus()
        suite.expect(service.snapshot == awake && service.error == .alreadyControlled,
                     "a fresh snapshot from a refused request replaces the lost sample and keeps its error")

        reset(resume: false, stored: nil)
        service.rememberForResume(manual)
        suite.expect(storedResume == nil, "applied control is not kept while resume is off")
        reset(stored: nil)
        service.rememberForResume(.manual(level: 60))
        suite.expect(FanControlConfiguration.decodeResume(storedResume ?? "") == .manual(level: 60),
                     "applied control is kept while resume is on")

        reset(stored: nil)
        service.snapshot.isCooling = true
        service.snapshot.configuration = manual
        service.resumePreferenceDidChange()
        suite.expect(storedResume == nil,
                     "turning resume on cannot turn an active snapshot into permission to resume")
        defaults.values[DefaultsKey.fanControlResume] = false
        service.resumePreferenceDidChange()
        suite.expect(storedResume == nil, "turning resume off forgets the kept control")
        reset(stored: nil)
        service.resumePreferenceDidChange()
        suite.expect(storedResume == nil, "turning resume on with the fans on System keeps nothing")
        reset()
        service.resumePreferenceDidChange()
        suite.expect(storedResume == nil,
                     "turning resume on with the fans on System drops an older kept control, such as a restored one")

        reset()
        service.returnToSystem()
        suite.expect(storedResume == nil && service.proxy.restores == 1,
                     "returning to System forgets the kept control and restores the fans")

        reset()
        service.timer = Invalidating()
        service.stopIdleWorkIfPossible()
        suite.expect(service.timer == nil && service.connection == nil && service.observing,
                     "idle work stops while a pending resume keeps watching for the next wake")
        reset(resume: false)
        service.stopIdleWorkIfPossible()
        suite.expect(!service.observing, "without a pending resume the sleep observers stop too")

        reset()
        service.workspaceWillSleep()
        service.workspaceDidWake()
        suite.expect(service.applied == [manual] && service.events.isEmpty && service.proxy.restores == 0,
                     "waking re-applies the kept control")
        reset(resume: false, recovery: true)
        service.workspaceDidWake()
        suite.expect(service.applied.isEmpty && service.proxy.restores == 0,
                     "wake without an acknowledged owner leaves a possibly unrelated session alone")
        reset(resume: false)
        service.panelIsVisible = true
        service.workspaceWillSleep()
        service.workspaceDidWake()
        suite.expect(service.applied.isEmpty && service.proxy.statusReads == 1 && service.proxy.restores == 0,
                     "without resume, waking only refreshes a visible panel")


        let retryableRefusal = FanControlResponse.failure(.controlFailed, retryableApply: true)
        // A resume can fail for a moment right after a wake, before the fans and
        // sensors answer again. One refusal must not leave the fans on System
        // while the card still shows the curve as chosen.
        reset()
        service.workspaceWillSleep()
        service.workspaceDidWake()
        service.resumeDidFail(retryableRefusal)
        suite.expect(service.scheduledResumes == [FanControlResumePolicy.retryDelays[0]],
                     "a resume refused right after a wake is tried again shortly")
        service.retryResume()
        suite.expect(service.applied == [manual, manual],
                     "the retry re-applies the kept control")
        reset()
        for _ in FanControlResumePolicy.retryDelays { service.resumeDidFail(retryableRefusal) }
        suite.expect(service.scheduledResumes == FanControlResumePolicy.retryDelays && service.interruption == nil,
                     "failed resumes back off through every planned retry")
        service.resumeDidFail(retryableRefusal)
        suite.expect(service.scheduledResumes == FanControlResumePolicy.retryDelays && service.interruption == .resumeFailed,
                     "resuming gives up after the last retry and says so instead of looking active")
        service.workspaceWillSleep()
        service.workspaceDidWake()
        suite.expect(service.resumeFailures == 0 && service.interruption == nil
                        && service.applied == [manual],
                     "a later wake starts a fresh resume with the full retry budget")
        reset(resume: false, stored: nil)
        service.resumeDidFail(retryableRefusal)
        suite.expect(service.scheduledResumes.isEmpty && service.interruption == nil,
                     "without resume a failed apply is never retried")
        reset()
        service.resumeDidFail(retryableRefusal)
        service.returnToSystem()
        service.retryResume()
        suite.expect(service.scheduledResumes.isEmpty && service.applied.isEmpty,
                     "returning to System cancels a pending resume retry")
        reset()
        service.resumeDidFail(retryableRefusal)
        defaults.values[DefaultsKey.fanControlResume] = false
        service.resumePreferenceDidChange()
        suite.expect(service.scheduledResumes.isEmpty, "turning resume off cancels a pending retry")
        reset()
        service.resumeDidFail(retryableRefusal)
        service.workspaceWillSleep()
        suite.expect(service.scheduledResumes.isEmpty, "sleep cancels a pending retry; the wake resumes anew")
        reset()
        service.snapshot.isCooling = true
        service.retryResume()
        suite.expect(service.applied.isEmpty, "a retry does nothing once the control is running again")
        reset()
        ProcessInfo.processInfo.thermalState = .serious
        service.retryResume()
        suite.expect(service.applied.isEmpty
                        && service.scheduledResumes == [FanControlResumePolicy.retryDelays[0]],
                     "under thermal pressure a retry waits instead of fighting the system")
        reset()
        service.isWorking = true
        service.retryResume()
        suite.expect(service.applied.isEmpty && service.scheduledResumes.count == 1,
                     "a retry waits for a request already in flight")

        service.snapshot.isCooling = true
        service.retryResume()
        suite.expect(service.scheduledResumes.count == 2 && service.resumeFailures == 0,
                     "a stale active snapshot during restoration does not lose the retry")
        service.isWorking = false
        service.snapshot = .empty
        for _ in 0..<20 {
            ProcessInfo.processInfo.thermalState = .critical
            service.retryResume()
        }
        ProcessInfo.processInfo.thermalState = .fair
        service.retryResume()
        suite.expect(service.applied == [manual] && service.resumeFailures == 0,
                     "waiting for restoration and thermal pressure preserves the full retry budget")
        reset()
        ProcessInfo.processInfo.thermalState = .critical
        service.workspaceWillSleep()
        service.workspaceDidWake()
        suite.expect(service.applied.isEmpty && service.scheduledResumes.count == 1,
                     "a wake under thermal pressure defers even its initial application")
        ProcessInfo.processInfo.thermalState = .fair
        service.workspaceDidWake()
        suite.expect(service.applied.isEmpty && service.scheduledResumes.count == 1,
                     "a duplicate wake cannot skip the pending thermal delay")
        service.retryResume()
        suite.expect(service.applied == [manual], "the deferred retry can apply when thermal pressure has eased")
        reset()
        service.resumeDidFail(retryableRefusal)
        service.forgetResume()
        defaults.values[DefaultsKey.fanControlMode] = FanControlMode.manual.rawValue
        service.retryResume()
        suite.expect(storedResume == nil && service.applied.isEmpty,
                     "selecting System then Manual cannot bring back an unapplied curve")

        var active = FanControlSnapshot.empty
        active.isCooling = true
        active.configuration = manual
        for reason: FanControlStopReason? in [.hardwareChanged, .temperatureUnavailable, .thermalPressure,
                                               .recovery, .appDisconnected, .timeLimit, nil, .heartbeatLost] {
            reset()
            service.statusResponse = .success(active)
            service.applyConfiguration(manual)
            var stopped = FanControlSnapshot.empty
            stopped.stopReason = reason
            service.statusResponse = .success(stopped)
            service.poll()
            service.requestStatus()
            suite.expect(service.proxy.heartbeats == 1 && service.scheduledResumes.isEmpty
                            && service.snapshot.stopReason == reason && service.interruption == .stopped(nil)
                            && service.interruptedStop == "" && storedResume == nil,
                         "duplicate idle reports preserve the global reason without attributing it or scheduling a retry")
        }
        reset()
        service.resumeDidFail(.failure(.controlFailed, localStopReason: .hardwareChanged))
        suite.expect(service.interruption == .resumeFailed && service.scheduledResumes.isEmpty,
                     "a refused application that lost hardware ownership leaves control with the system")
        for keepControl in [false, true] {
            var idleReplies: [FanControlSnapshot] = []
            for restoreResults in [[true], [false, true]] {
                reset(resume: keepControl, stored: nil)
                let controller = FanControlRecoveryContract.Controller()
                controller.activeConfiguration = manual
                controller.hardware?.restoreResults = restoreResults
                service.controller = controller
                service.applyConfiguration(manual)
                controller.lastHeartbeatUptime -= FanControlPolicy.heartbeatLimit + 1
                for _ in restoreResults { controller.watchdogTick() }
                service.timer?.fire()
                idleReplies.append(service.snapshot)
                suite.expect(controller.hardware?.restores == restoreResults.count && !controller.isRecovering
                                && service.snapshot.stopReason == .heartbeatLost && service.interruptedStop == ""
                                && !service.awaitingSystemControl && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded),
                             "a completed watchdog restore needs no further confirmation, including after a failed attempt between reads")
                service.retryResume()
                service.workspaceWillSleep()
                service.workspaceDidWake()
                suite.expect(service.scheduledResumes.isEmpty && service.applied.isEmpty && service.interruption == .stopped(nil)
                                && storedResume == nil && defaults.bool(forKey: DefaultsKey.fanControlResume) == keepControl,
                             "an idle heartbeat requires a new Apply with either resume preference")
            }
            suite.expect(idleReplies[0] == idleReplies[1], "the same idle reply covers both single-client restore histories")
        }
        var stopped = FanControlSnapshot.empty
        stopped.stopReason = .heartbeatLost

        var customCurve = FanControlConfiguration.defaultCurve
        customCurve.sensor = .hottestGPU
        let selection = FanControlConfiguration.curve([customCurve])
        var running = active
        running.configuration = selection
        for panelOpen in [false, true] {
            reset(resume: !panelOpen, stored: nil)
            service.panelIsVisible = panelOpen
            defaults.values[DefaultsKey.fanControlMode] = FanControlMode.curve.rawValue
            service.statusResponse = .success(running)
            service.applyConfiguration(selection)
            service.statusResponse = .failure(.controlFailed, snapshot: stopped)
            service.poll()
            var readTicks: [Int] = []
            for tick in 1...32 {
                let reads = service.proxy.statusReads
                service.poll()
                if service.proxy.statusReads > reads { readTicks.append(tick) }
            }
            let gaps = zip(readTicks.dropFirst(), readTicks).map { $0.0 - $0.1 }
            suite.expect(readTicks.count >= 3 && readTicks.count < 10 && (gaps.last ?? 0) > (gaps.first ?? 0),
                         "repeated unconfirmed handoffs back off between status checks")
            suite.expect(service.proxy.writes == [selection] && service.proxy.heartbeats == 1 && storedResume == nil
                            && defaults.bool(forKey: DefaultsKey.fanControlResume) == !panelOpen
                            && service.isWorking && service.timer != nil && defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded),
                         "a failed heartbeat handoff keeps polling for automatic control through another failed read")
            if panelOpen {
                service.statusResponse = .success(active) // An unrelated active session during recovery.
                service.requestStatus()
                let exitingConnection = service.connection
                let exitingTimer = service.timer
                service.proxy.holdNextStatus = true
                service.requestStatus()
                Service.restoreBeforeTerminationIfNeeded()
                service.statusResponse = .success(.empty)
                let late = service.proxy.heldStatus
                service.proxy.heldStatus = nil
                late?()
                suite.expect(late != nil && service.requestInFlight == nil && exitingTimer?.invalidated == true && exitingConnection?.invalidated == true
                                && service.connection == nil && service.proxy.restores == 0
                                && defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded) && service.interruptedStop == "",
                             "quitting while another session is active only closes the client, and a late idle reply preserves the handoff markers")
                Service.shared = Service() // Preserve only the preferences across relaunch.
                service.panelIsVisible = true
                service.accessState = .requiresApproval
                Service.recoverIfNeeded()
                service.workspaceWillSleep()
                service.workspaceDidWake()
                service.applyConfiguration(manual)
                for _ in 0..<8 { service.poll() }
                suite.expect(service.proxy.statusReads == 0 && service.proxy.restores == 0,
                             "a relaunched client without approval waits without contacting the helper")
                service.accessState = .enabled
                service.proxy.holdNextStatus = true
                service.requestStatus()
                for _ in 0..<60 { service.poll() }
                suite.expect(service.proxy.statusReads == 1 && service.requestInFlight != nil, "polling leaves the in-flight status request alone")
                service.statusResponse = .success(active) // An unrelated session now controls the fans.
                let reply = service.proxy.heldStatus
                service.proxy.heldStatus = nil
                reply?()
                defaults.values[DefaultsKey.fanControlResume] = false
                service.resumePreferenceDidChange()
                defaults.values[DefaultsKey.fanControlResume] = true
                service.resumePreferenceDidChange()
                service.statusResponse = nil
                service.requestStatus()
                service.retryResume()
                suite.expect(service.proxy.writes.isEmpty && service.proxy.heartbeats == 0 && service.applied.isEmpty
                                && service.proxy.restores == 0 && !service.events.contains("authorize")
                                && storedResume == nil && defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded),
                             "relaunch, missing approval, sleep and an external session cannot interrupt the pending handoff")
            }
            let priorWrites = service.proxy.writes
            let readsBeforeConfirmation = service.proxy.statusReads
            service.statusResponse = .success(.empty)
            for _ in 0..<120 { service.poll() }
            if !panelOpen {
                suite.expect(service.proxy.statusReads == readsBeforeConfirmation + 1 && service.timer == nil,
                             "the first idle confirmation stops all closed-panel status polling")
            }
            service.requestStatus() // Duplicate idle telemetry.
            service.workspaceWillSleep()
            service.workspaceDidWake()
            service.retryResume()
            suite.expect(service.snapshot == .empty && service.interruption == .stopped(nil)
                            && !service.isWorking && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                            && service.proxy.writes == priorWrites && service.scheduledResumes.isEmpty && service.applied.isEmpty,
                         "confirmed automatic control ends the wait without reapplying the failed curve on a later wake")
            suite.expect(storedResume == nil && defaults.bool(forKey: DefaultsKey.fanControlResume)
                            && defaults.string(forKey: DefaultsKey.fanControlMode) == FanControlMode.curve.rawValue,
                         "loss of session consent preserves the user's selected mode and resume setting")
            service.statusResponse = .failure(.controlFailed)
            let readsBeforeRefusal = service.proxy.statusReads
            service.applyConfiguration(selection)
            suite.expect(service.proxy.restores == 0 && service.proxy.statusReads == readsBeforeRefusal + 1
                            && service.awaitingSystemControl && storedResume == nil
                            && service.interruptedStop == "" && service.interruption == .stopped(nil),
                         "a refused explicit application with no owner waits for an idle status without a global restore")
            service.statusResponse = .success(.empty)
            service.requestStatus()
            service.statusResponse = .success(running)
            service.applyConfiguration(selection)
            suite.expect(service.proxy.writes == priorWrites + [selection, selection] && service.snapshot.isCooling && service.interruptedStop == nil
                            && service.activeConfiguration == selection && storedResume == nil,
                         "a new explicit application works once the system handoff has been confirmed")
        }
        for restored in [true, false] {
            reset(stored: nil)
            service.statusResponse = .success(active, supportsOwnedRestore: true)
            service.applyConfiguration(manual)
            service.proxy.holdRestore = true
            service.workspaceWillSleep()
            service.workspaceWillSleep()
            let reply = service.proxy.heldRestore
            service.proxy.heldRestore = nil
            service.statusResponse = restored ? .success(.empty) : .failure(.controlFailed, snapshot: stopped)
            reply?()
            service.workspaceDidWake()
            suite.expect(reply != nil && service.proxy.restores == 0 && service.proxy.ownedRestores == 1
                            && service.isWorking == !restored && (storedResume != nil) == restored
                            && service.scheduledResumes.isEmpty && service.applied == (restored ? [manual] : []) && service.proxy.writes == [manual],
                         "duplicate sleep notifications preserve the first restore reply and only a successful handoff resumes on wake")
        }
        for restoring in [false, true] {
            reset(stored: nil)
            service.statusResponse = .success(active, supportsOwnedRestore: true)
            service.applyConfiguration(manual)
            if restoring { service.prepareForSettingsRestore() }
            service.statusResponse = .success(.empty)
            Service.restoreBeforeTerminationIfNeeded()
            suite.expect((storedResume == nil) == restoring && service.proxy.ownedRestores == 1
                            && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded),
                         "the fans go back to the system either way, and a relaunch into restored settings forgets what ran before")
        }
        // The relaunch can fail, and the app goes on with the restored settings.
        for (refused, kept) in [(false, FanControlConfiguration.manual(level: 60)), (true, nil)] {
            reset(stored: nil)
            service.statusResponse = .success(active, supportsOwnedRestore: true)
            service.applyConfiguration(manual)
            service.prepareForSettingsRestore()
            if refused { service.statusResponse = .failure(.alreadyControlled, snapshot: active) }
            service.applyConfiguration(.manual(level: 60))
            service.statusResponse = .success(.empty)
            Service.restoreBeforeTerminationIfNeeded()
            suite.expect(storedResume.flatMap(FanControlConfiguration.decodeResume) == kept,
                         "a choice applied after a failed relaunch is kept, and one that was refused brings nothing back")
        }
        for earlierRestore in [false, true] {
            reset(stored: nil)
            service.statusResponse = .success(active, supportsOwnedRestore: true)
            if earlierRestore { service.prepareForSettingsRestore() }
            service.proxy.holdNextApply = true
            service.applyConfiguration(manual)
            service.prepareForSettingsRestore()
            service.proxy.heldApply?()
            service.proxy.heldApply = nil
            let applied = service.snapshot.isCooling
            service.statusResponse = .success(.empty)
            Service.restoreBeforeTerminationIfNeeded()
            suite.expect(applied && storedResume == nil,
                         "a choice still being applied when settings are restored is forgotten with what ran before")
        }
        for confirmed in [false, true] {
            reset(stored: nil)
            service.statusResponse = .success(active, supportsOwnedRestore: true)
            service.applyConfiguration(manual)
            let ownedConnection = service.connection
            let exitingService = service
            let ownedTimer = service.timer
            ownedConnection?.onInvalidate = { [weak exitingService, weak ownedConnection] in
                if let ownedConnection { exitingService?.connectionLost(ownedConnection) }
            }
            service.proxy.holdNextStatus = true
            service.requestStatus()
            let lateReadAtExit = service.proxy.heldStatus
            service.proxy.heldStatus = nil
            service.statusResponse = confirmed ? .success(.empty) : .failure(.controlFailed, snapshot: stopped)
            Service.restoreBeforeTerminationIfNeeded()
            service.statusResponse = .success(stopped) // The late status must not change the exit decision.
            lateReadAtExit?()
            ownedTimer?.fire()
            suite.expect(lateReadAtExit != nil && service.proxy.restores == 0 && service.proxy.ownedRestores == 1
                            && ownedConnection?.invalidated == true && ownedTimer?.invalidated == true && service.requestInFlight == nil
                            && defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded) == !confirmed
                            && FanControlConfiguration.decodeResume(storedResume ?? "") == (confirmed ? manual : nil)
                            && service.scheduledResumes.isEmpty && service.proxy.heartbeats == 0 && service.proxy.writes == [manual],
                         "intentional termination restores once, ignores a late status, and retains consent only after a local handoff")
            Service.shared = Service()
            Service.recoverIfNeeded()
            suite.expect(service.applied == (confirmed ? [manual] : []) && service.interruption == (confirmed ? nil : .stopped(nil)),
                         "relaunch honors the stop evidence received during termination")
        }
        reset()
        Environment.available = false
        service.statusResponse = .success(.empty)
        service.statusResponse?.supportsUnregisterPreparation = true
        service.syncWithPreferences()
        suite.expect(storedResume == nil && service.proxy.statusReads == 1 && service.proxy.restores == 0
                        && service.proxy.preparationCount == 1 && Service.appService.unregisterCalls == 1,
                     "removing the feature confirms idle status without a global restore before unregistering the helper")
        for failureDuringRemoval in [false, true] {
            for reenable in [false, true] {
                reset(stored: nil)
                defaults.values[DefaultsKey.fanControlHelperVersion] = Service.helperVersion
                service.statusResponse = .success(active, supportsOwnedRestore: true)
                service.applyConfiguration(manual)
                service.statusResponse = .failure(.controlFailed, snapshot: stopped)
                if !failureDuringRemoval { service.heartbeat() }
                Environment.available = false
                service.syncWithPreferences()
                suite.expect(service.awaitingSystemControl && storedResume == nil && Service.appService.unregisterCalls == 0
                                && service.interruptedStop == "" && service.timer != nil && service.isWorking,
                             "removing the feature waits for confirmed automatic control even when its own restore first fails")
                if reenable {
                    Environment.available = true
                    service.syncWithPreferences()
                }
                service.statusResponse = .success(.empty)
                service.statusResponse?.supportsUnregisterPreparation = true
                service.requestStatus()
                service.requestStatus()
                suite.expect(!service.awaitingSystemControl && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                                && Service.appService.unregisterCalls == (reenable ? 0 : 1) && service.proxy.restores == 0
                                && service.proxy.ownedRestores == (failureDuringRemoval ? 1 : 0)
                                && defaults.string(forKey: DefaultsKey.fanControlHelperVersion) == (reenable ? Service.helperVersion : nil),
                             "duplicate status confirmations preserve the registration only when the feature was reenabled")
            }
        }
        for legacy in [false, true] {
            for telemetryError: FanControlRecoveryContract.FanControlHardwareError in [.noFans, .unsupported] {
                reset(stored: nil)
                let helper = idleHelper()
                helper.hardware?.snapshotError = telemetryError
                connect(service, to: helper, session: UUID(), legacy: legacy)
                Environment.available = false
                service.syncWithPreferences()
                suite.expect(Service.appService.unregisterCalls == (legacy ? 0 : 1)
                                && service.proxy.preparationCount == (legacy ? 0 : 1)
                                && service.connection == nil && service.timer == nil && !service.awaitingSystemControl
                                && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded) && helper.hardware?.restores == 0,
                             "disabling ends idle polling even without RPM data, reserving only a modern daemon")
                reset(stored: nil)
                checkReenabledWithOtherOwner(suite, telemetryError: telemetryError, legacy: legacy)
            }
            reset(stored: nil)
            checkDisableWithOtherOwner(suite, legacy: legacy)
            reset(stored: nil)
            checkDisableDuringRecovery(suite, legacy: legacy)
        }
        reset(stored: nil)
        Environment.available = false
        service.accessState = .requiresApproval
        service.syncWithPreferences()
        suite.expect(service.proxy.statusReads == 0 && service.connection == nil && service.timer == nil
                        && Service.appService.unregisterCalls == 0 && !defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending),
                     "without approval the client cannot reserve the daemon and leaves its registration without polling")
        reset(stored: nil)
        let unapprovedHelper = idleHelper()
        connect(service, to: unapprovedHelper, session: UUID(), legacy: true)
        service.applyConfiguration(manual)
        service.accessState = .requiresApproval
        Environment.available = false
        service.syncWithPreferences()
        suite.expect(service.connection == nil && service.proxy.restores == 0 && service.proxy.ownedRestores == 0
                        && unapprovedHelper.owner == nil && service.awaitingSystemControl && Service.appService.unregisterCalls == 0,
                     "disabling after approval is lost closes only the old helper's owning connection and preserves recovery")
        for reenable in [false, true] {
            reset(stored: nil)
            checkUnregisterReservation(suite, reenable: reenable)
        }
        for outcome in [UnregisterRetry.succeeds, .relaunched, .approvalRestored, .reenabled, .persistent] {
            reset(stored: nil)
            checkUnregisterRetry(suite, outcome: outcome)
        }
        reset(stored: nil)
        checkReenabledBeforeRelease(suite)
        for lost in [LostDisableRead.disconnected, .relaunched, .unregistered] {
            reset(stored: nil)
            checkLostDisableRead(suite, lost: lost)
        }
        for legacy in [false, true] {
            reset(stored: nil)
            checkSwapWithOwner(suite, legacy: legacy)
        }
        for event in [SwapInterleaving.takeover, .panelCloses, .connectionLost, .approvalLost] {
            reset(stored: nil)
            checkSwapInterleaving(suite, event: event)
        }
        for outcome in [SwapOutcome.success, .unregisterFailed, .registerFailed, .panelClosed, .featureDisabled, .reenabled] {
            reset(stored: nil)
            checkIdleSwap(suite, outcome: outcome)
        }
        for legacy in [false, true] {
            for exiting in [false, true] {
                for owner in [HandoffOwner.local, .otherActive, .otherReturnedToSystem] {
                    reset(stored: nil)
                    checkHandoff(suite, owner: owner, exiting: exiting, legacy: legacy)
                }
            }
        }
        for result in [ExitReply.lost, .late, .failed] {
            reset(stored: nil)
            checkUnconfirmedExit(suite, reply: result)
        }
        for choice in [SleepResumeChoice.keep, .forget, .removeAndReinstall] {
            reset(stored: nil)
            checkWakeBeforeReply(suite, choice: choice)
        }
        reset(stored: nil)
        checkContestedWake(suite)
        reset(stored: nil)
        checkSleepDuringResumeRetry(suite)
        for stop: FanControlStopReason in [.heartbeatLost, .temperatureUnavailable, .recovery] {
            reset(stored: nil)
            checkRefusedRelaunch(suite, earlierStop: stop)
        }
        reset(stored: nil)
        checkRefusedRelaunch(suite, earlierStop: .heartbeatLost, legacy: true)
        for event in [RepeatedFanEvent.wakeDuringLaunch, .duplicateWake, .hubSync] {
            for beforeReply in [false, true] {
                reset(stored: nil)
                checkRepeatedEvent(suite, event: event, beforeReply: beforeReply)
            }
        }
        reset()
    }

    private static func idleHelper() -> FanControlRecoveryContract.Controller {
        let helper = FanControlRecoveryContract.Controller()
        helper.isCooling = false
        helper.owner = nil
        helper.activeConfiguration = nil
        helper.ownership.marker = false
        helper.hardware?.isManual = false
        helper.connectionCount = 2
        return helper
    }

    private static func connect(_ client: Service, to helper: FanControlRecoveryContract.Controller,
                                session: UUID, legacy: Bool = false) {
        client.panelIsVisible = true
        let connection = Invalidating()
        client.connection = connection
        connection.onInvalidate = { [weak client, weak connection] in
            helper.connectionClosed(session)
            if let connection { client?.connectionLost(connection) }
        }
        client.proxy.onStatus = { [unowned client] in
            if legacy { client.statusResponse = helper.statusResponse() }
            else { helper.status { client.statusResponse = FanControlIPC.decode($0) } }
        }
        client.proxy.onPrepareForUnregister = { [unowned client] in
            helper.prepareForUnregister(session: session) { client.statusResponse = FanControlIPC.decode($0) }
        }
        client.proxy.onApply = { [unowned client] choice in
            let response = helper.applyConfiguration(session: session, configuration: choice, duration: nil)
            if legacy, let error = response.error {
                client.statusResponse = .failure(error, snapshot: response.snapshot)
            } else {
                client.statusResponse = legacy ? .success(response.snapshot) : response
            }
        }
        client.proxy.onHeartbeat = { [unowned client] in
            helper.heartbeat(session: session) { client.statusResponse = FanControlIPC.decode($0) }
        }
        client.proxy.onRestore = { [unowned client] in
            helper.restore { client.statusResponse = FanControlIPC.decode($0) }
        }
        client.proxy.onOwnedRestore = { [unowned client] in
            helper.restore(session: session) { client.statusResponse = FanControlIPC.decode($0) }
        }
        client.onResume = { [unowned client] in client.sendConfiguration($0, resuming: true) }
    }

    private static func deliverRegistrationCallbacks() {
        // SMAppService's completion returns to the service through the main queue.
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }

    private static func checkSwapWithOwner(_ suite: TestSuite, legacy: Bool) {
        let helper = idleHelper()
        let client = Service.shared
        let requester = UUID(), other = UUID()
        let registration = Service.appService
        let defaults = UserDefaults.standard
        defaults.set("previous", forKey: DefaultsKey.fanControlHelperVersion)
        connect(client, to: helper, session: requester, legacy: legacy)
        let manual = FanControlConfiguration.manual(level: 65)
        let started = helper.applyConfiguration(session: other, configuration: manual, duration: nil)
        var shutdowns = 0
        registration.onUnregister = {
            // Model unloading the daemon by delivering its termination and connection-close events.
            helper.shutdown { _ in shutdowns += 1 }
            helper.connectionClosed(other)
        }
        client.panelDidAppear()
        deliverRegistrationCallbacks()
        var heartbeat: FanControlResponse?
        helper.heartbeat(session: other) { heartbeat = FanControlIPC.decode($0) }
        let restored = helper.hardware?.restores ?? 0
        let writes = helper.hardware?.updates ?? []
        suite.expect(started.succeeded && helper.owner == other && heartbeat?.snapshot.configuration == manual
                        && heartbeat?.succeeded == true && registration.unregisterAttempts == 0
                        && shutdowns == 0 && restored == 0 && writes == [65]
                        && defaults.string(forKey: DefaultsKey.fanControlHelperVersion) == "previous",
                     "opening A's panel keeps B running: legacy=\(legacy), unregister=\(registration.unregisterCalls), shutdown=\(shutdowns), owns=\(helper.owner == other), writes=\(writes), restores=\(restored), stop=\(String(describing: helper.lastStopReason))")
        helper.restore { _ in } // B chooses System before A next refreshes.
        client.refresh()
        deliverRegistrationCallbacks()
        if legacy {
            suite.expect(registration.unregisterAttempts == 0 && client.proxy.preparationCount == 0
                            && !client.isWorking && !client.snapshot.isCooling
                            && defaults.string(forKey: DefaultsKey.fanControlHelperVersion) == "previous",
                         "an idle compatible legacy helper stays registered without claiming the bundled version")
            client.applyConfiguration(manual)
            suite.expect(helper.owner == requester && client.snapshot.isCooling && client.proxy.writes == [manual],
                         "A can still use explicit Apply with the compatible legacy registration")
        }
    }

    private enum SwapInterleaving { case takeover, panelCloses, connectionLost, approvalLost }

    private static func checkSwapInterleaving(_ suite: TestSuite, event: SwapInterleaving) {
        let helper = idleHelper()
        let client = Service.shared
        let requester = UUID(), other = UUID()
        let registration = Service.appService
        let key = DefaultsKey.fanControlHelperVersion
        UserDefaults.standard.set("previous", forKey: key)
        connect(client, to: helper, session: requester)
        client.panelIsVisible = false
        client.refresh()
        deliverRegistrationCallbacks()
        suite.expect(registration.unregisterAttempts == 0 && client.proxy.preparationCount == 0,
                     "a refresh outside the panel cannot start a registration swap")
        connect(client, to: helper, session: requester)
        client.proxy.holdNextStatus = event == .takeover
        client.proxy.holdPreparation = event != .takeover
        client.panelDidAppear()
        deliverRegistrationCallbacks()
        if event == .takeover {
            let held = client.proxy.heldStatus
            client.proxy.heldStatus = nil
            let accepted = helper.applyConfiguration(session: other, configuration: .manual(level: 45), duration: nil)
            held?()
            suite.expect(held != nil && accepted.succeeded && helper.owner == other && client.proxy.preparationCount == 1
                            && registration.unregisterAttempts == 0 && helper.hardware?.restores == 0,
                         "B taking over after A's idle status makes the daemon refuse the swap reservation")
            helper.restore { _ in }
            client.refresh()
            deliverRegistrationCallbacks()
            suite.expect(registration.unregisterCalls == 1 && registration.registerCalls == 1
                            && UserDefaults.standard.string(forKey: key) == Service.helperVersion,
                         "a later visible idle refresh can safely complete the previously contested swap")
        } else {
            let held = client.proxy.heldPreparation
            client.proxy.heldPreparation = nil
            suite.expect(held != nil && helper.unregisterSession == requester, "the idle reservation reply is in flight")
            if event == .approvalLost {
                client.accessState = .requiresApproval
                held?() // The callback must recheck authorization before unregistering.
            } else if event == .panelCloses {
                client.panelDidDisappear()
            } else {
                client.connection?.invalidate()
            }
            let accepted = helper.applyConfiguration(session: other, configuration: .manual(level: 45), duration: nil)
            if event != .approvalLost { held?() }
            suite.expect(accepted.succeeded && helper.owner == other && helper.unregisterSession == nil
                            && registration.unregisterAttempts == 0 && !client.awaitingSystemControl && !client.isWorking
                            && UserDefaults.standard.string(forKey: key) == "previous",
                         "a stale reservation reply after \(event) cannot remove B's helper or claim a swap")
        }
    }

    private enum SwapOutcome { case success, unregisterFailed, registerFailed, panelClosed, featureDisabled, reenabled }

    private static func checkIdleSwap(_ suite: TestSuite, outcome: SwapOutcome) {
        let helper = idleHelper()
        let client = Service.shared
        let requester = UUID(), other = UUID()
        let registration = Service.appService
        let key = DefaultsKey.fanControlHelperVersion
        UserDefaults.standard.set("previous", forKey: key)
        connect(client, to: helper, session: requester)
        registration.fails = outcome == .unregisterFailed
        registration.registerFails = outcome == .registerFailed
        registration.holdUnregister = true
        var reservedWhenUnregistered = false
        registration.onUnregister = {
            let denied = helper.applyConfiguration(session: other, configuration: .manual(level: 45), duration: nil)
            reservedWhenUnregistered = helper.unregisterSession == requester && denied.error == .alreadyControlled
            helper.shutdown { _ in }
        }
        client.panelDidAppear()
        if outcome == .panelClosed { client.panelDidDisappear() }
        if outcome == .featureDisabled || outcome == .reenabled {
            Environment.available = false
            client.syncWithPreferences()
            if outcome == .reenabled {
                Environment.available = true
                client.syncWithPreferences()
            }
        }
        suite.expect(registration.heldUnregister != nil && registration.registerAttempts == 0
                        && helper.unregisterSession == requester,
                     "registration waits for the OS to finish unregistering the reserved daemon (\(outcome))")
        registration.heldUnregister?()
        registration.heldUnregister = nil
        deliverRegistrationCallbacks()
        let shouldRegister = outcome != .unregisterFailed && outcome != .featureDisabled
        let registered = shouldRegister && outcome != .registerFailed
        suite.expect(client.proxy.preparationCount == 1 && registration.unregisterAttempts == 1
                        && registration.registerAttempts == (shouldRegister ? 1 : 0)
                        && registration.registerCalls == (registered ? 1 : 0)
                        && reservedWhenUnregistered == (outcome != .unregisterFailed) && helper.unregisterSession == nil
                        && helper.hardware?.updates.isEmpty == true && !client.isWorking,
                     "swap with \(outcome) keeps B out until unregister and releases the reservation afterwards")
        let recorded = UserDefaults.standard.string(forKey: key)
        suite.expect((recorded == Service.helperVersion) == registered
                        && (outcome != .unregisterFailed || recorded == "previous")
                        && client.accessState == (registered || outcome == .unregisterFailed ? .enabled : .notRegistered),
                     "the recorded version and access state reflect the actual registration outcome (\(outcome))")
    }

    private static func checkDisableWithOtherOwner(_ suite: TestSuite, legacy: Bool) {
        let client = Service.shared
        let helper = idleHelper()
        connect(client, to: helper, session: UUID(), legacy: legacy)
        client.proxy.holdNextStatus = true
        Environment.available = false
        client.syncWithPreferences()
        let other = UUID()
        let started = helper.applyConfiguration(session: other, configuration: .manual(level: 65), duration: nil)
        client.proxy.heldStatus?()
        client.proxy.heldStatus = nil
        suite.expect(started.succeeded && helper.owner == other && helper.hardware?.restores == 0
                        && Service.appService.unregisterCalls == 0,
                     "a client taking over after the idle read survives another client's removal request")
        guard !legacy else { return } // Legacy disable keeps the registration after the old idle reply.

        helper.hardware?.restoreResults = [false, true]
        _ = helper.performRestore(reason: .hardwareChanged)
        client.requestStatus()
        suite.expect(helper.isRecovering && helper.ownership.marker && client.checkingUnregister
                        && Service.appService.unregisterCalls == 0 && helper.hardware?.restores == 1,
                     "unregistration waits for recovery without attempting an extra restore")
        helper.watchdogTick()
        helper.hardware?.snapshotError = .noFans
        client.requestStatus()
        suite.expect(!helper.isRecovering && !helper.ownership.marker && !client.awaitingSystemControl
                        && Service.appService.unregisterCalls == 1 && helper.hardware?.restores == 2,
                     "the daemon can be removed after recovery even when RPM cannot be read")
    }

    private static func checkDisableDuringRecovery(_ suite: TestSuite, legacy: Bool) {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: DefaultsKey.fanControlRecoveryNeeded)
        defaults.set("", forKey: DefaultsKey.fanControlInterruptedStop)
        defaults.set(true, forKey: DefaultsKey.fanControlUnregisterPending)
        Environment.available = false
        Service.shared = Service()
        let client = Service.shared
        let helper = idleHelper()
        helper.isRecovering = true
        helper.ownership.marker = true
        connect(client, to: helper, session: UUID(), legacy: legacy)
        client.panelIsVisible = false
        Service.recoverIfNeeded()
        suite.expect(client.awaitingSystemControl && client.checkingUnregister && client.timer != nil
                        && defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                        && defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending)
                        && Service.appService.unregisterCalls == 0 && helper.hardware?.restores == 0,
                     "a relaunch preserves both a real recovery and a pending disable on modern and older helpers")
        helper.watchdogTick()
        client.timer?.fire()
        client.timer?.fire()
        suite.expect(!client.awaitingSystemControl && !client.checkingUnregister && client.timer == nil
                        && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                        && !defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending)
                        && Service.appService.unregisterCalls == (legacy ? 0 : 1) && client.interruptedStop == "",
                     "only confirmed idle clears the two pending operations while the original interruption is retained")
    }

    private static func checkUnregisterReservation(_ suite: TestSuite, reenable: Bool) {
        let client = Service.shared
        let helper = idleHelper()
        let requester = UUID(), other = UUID()
        connect(client, to: helper, session: requester)
        client.proxy.holdPreparation = true
        Environment.available = false
        client.syncWithPreferences()
        let denied = helper.applyConfiguration(session: other, configuration: .manual(level: 65), duration: nil)
        var legacyError: FanControlErrorCode?
        helper.startLegacySession(other) { legacyError = FanControlIPC.decode($0)?.error }
        suite.expect(helper.unregisterSession == requester && denied.error == .alreadyControlled && helper.owner == nil
                        && legacyError == .alreadyControlled && helper.hardware?.updates.isEmpty == true
                        && Service.appService.unregisterCalls == 0,
                     "modern and legacy clients cannot start a session between the removal reservation and unregister")
        Service.appService.fails = !reenable
        Environment.available = reenable
        if reenable {
            client.syncWithPreferences()
            let accepted = helper.applyConfiguration(session: other, configuration: .manual(level: 65), duration: nil)
            suite.expect(helper.unregisterSession == nil && accepted.succeeded && helper.owner == other && !client.isWorking,
                         "reenabling releases an in-flight reservation to a new owner before its delayed reply")
        }
        client.proxy.heldPreparation?()
        client.proxy.heldPreparation = nil
        let accepted = helper.applyConfiguration(session: other, configuration: .manual(level: 65), duration: nil)
        suite.expect(Service.appService.unregisterCalls == 0 && helper.unregisterSession == nil && accepted.succeeded
                        && helper.owner == other && !client.awaitingSystemControl && client.connection == nil,
                     "reenabling or a failed unregister releases the idle daemon to a subsequent owner")
    }

    private enum UnregisterRetry { case succeeds, relaunched, approvalRestored, reenabled, persistent }

    private static func checkUnregisterRetry(_ suite: TestSuite, outcome: UnregisterRetry) {
        let defaults = UserDefaults.standard
        let helper = idleHelper()
        let initial = Service.shared
        defaults.set(Service.helperVersion, forKey: DefaultsKey.fanControlHelperVersion)
        connect(initial, to: helper, session: UUID())
        initial.panelIsVisible = false
        Environment.available = false
        Service.appService.fails = true
        initial.syncWithPreferences()
        suite.expect(defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending) && initial.checkingUnregister
                        && defaults.string(forKey: DefaultsKey.fanControlHelperVersion) == Service.helperVersion
                        && !defaults.bool(forKey: DefaultsKey.fanControlRecoveryNeeded) && initial.interruption == nil
                        && helper.unregisterSession == nil && initial.connection == nil && initial.timer != nil,
                     "a failed unregister releases the daemon while retaining removal intent and its registered version")
        for _ in 0..<5 { initial.syncWithPreferences() }
        suite.expect(initial.proxy.statusReads == 1 && initial.proxy.preparationCount == 1,
                     "repeat preference notifications cannot bypass the unregister retry delay")

        let other = UUID()
        let otherApply = helper.applyConfiguration(session: other, configuration: .manual(level: 65), duration: nil)
        suite.expect(otherApply.succeeded && helper.owner == other,
                     "another client can acquire the daemon during the removal backoff")
        if outcome == .reenabled {
            let timer = initial.timer
            Environment.available = true
            initial.syncWithPreferences()
            for _ in 0..<65 { timer?.fire() }
            suite.expect(!defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending) && initial.timer == nil
                            && initial.proxy.statusReads == 1 && initial.proxy.preparationCount == 1
                            && helper.owner == other && Service.appService.unregisterCalls == 0,
                         "reenabling during removal backoff cancels every later attempt and preserves the new owner")
            return
        }
        let relaunch = outcome == .relaunched || outcome == .approvalRestored
        if outcome == .approvalRestored {
            initial.accessState = .requiresApproval
            for _ in 0..<65 { initial.timer?.fire() }
            suite.expect(initial.proxy.statusReads == 1 && initial.events.isEmpty && initial.timer != nil
                            && defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending),
                         "a failed removal retains its intent without contacting the daemon or prompting while approval is unavailable")
        }
        if relaunch {
            Service.restoreBeforeTerminationIfNeeded()
            Service.shared = Service()
        }
        let client = Service.shared
        connect(client, to: helper, session: UUID())
        client.panelIsVisible = false
        if relaunch {
            if outcome == .approvalRestored { client.accessState = .requiresApproval }
            Service.recoverIfNeeded()
            if outcome == .approvalRestored {
                suite.expect(client.proxy.statusReads == 0 && client.timer != nil && client.events.isEmpty
                                && defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending),
                             "launch with a pending unregister error preserves it while awaiting approval")
                client.accessState = .enabled
                client.timer?.fire()
                client.timer?.fire()
            }
        }
        else {
            client.timer?.fire()
            client.timer?.fire()
        }
        suite.expect(defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending) && helper.owner == other
                        && helper.hardware?.restores == 0 && Service.appService.unregisterCalls == 0,
                     "a retried removal checks the current owner again, including after relaunch")
        helper.restore(session: other) { _ in }
        Service.appService.fails = outcome == .persistent
        let before = client.proxy.preparationCount
        for _ in 0..<180 {
            guard let timer = client.timer else { break }
            if client.connection == nil {
                connect(client, to: helper, session: UUID())
                client.panelIsVisible = false
            }
            timer.fire()
        }
        if outcome == .persistent {
            suite.expect(client.proxy.preparationCount - before > 0 && client.proxy.preparationCount - before < 10
                            && defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending) && client.timer != nil
                            && Service.appService.unregisterCalls == 0 && helper.owner == nil && helper.unregisterSession == nil,
                         "persistent unregister failures back off without losing intent or holding the helper reservation")
        } else {
            suite.expect(Service.appService.unregisterCalls == 1 && client.proxy.preparationCount == before + 1
                            && !defaults.bool(forKey: DefaultsKey.fanControlUnregisterPending) && client.timer == nil
                            && defaults.string(forKey: DefaultsKey.fanControlHelperVersion) == nil,
                         "a transient unregister error is retried under a fresh reservation and completes once")
        }
    }

    private enum LostDisableRead { case disconnected, relaunched, unregistered }

    private static func checkReenabledBeforeRelease(_ suite: TestSuite) {
        let client = Service.shared
        let helper = idleHelper()
        let manual = FanControlConfiguration.manual(level: 65)
        connect(client, to: helper, session: UUID())
        client.applyConfiguration(manual)
        client.proxy.holdRestore = true
        Environment.available = false
        client.syncWithPreferences()
        Environment.available = true
        client.syncWithPreferences()
        suite.expect(client.requestInFlight == .restore && !UserDefaults.standard.bool(forKey: DefaultsKey.fanControlUnregisterPending),
                     "reenabling cancels removal while preserving the pending owner-checked release")
        client.proxy.heldRestore?()
        client.proxy.heldRestore = nil
        client.proxy.holdRestore = false
        client.applyConfiguration(manual)
        Service.restoreBeforeTerminationIfNeeded()
        suite.expect(Service.appService.unregisterCalls == 0 && client.proxy.ownedRestores == 2
                        && Service.resumableConfiguration == manual && helper.owner == nil,
                     "a new Apply and acknowledged quit after reenabling can still arm its own resume")
    }

    private static func checkReenabledWithOtherOwner(_ suite: TestSuite, telemetryError: FanControlRecoveryContract.FanControlHardwareError,
                                                     legacy: Bool) {
        let client = Service.shared
        let helper = idleHelper()
        let other = UUID()
        _ = helper.applyConfiguration(session: other, configuration: .manual(level: 65), duration: nil)
        helper.hardware?.snapshotError = telemetryError
        connect(client, to: helper, session: UUID(), legacy: legacy)
        client.panelIsVisible = false
        Environment.available = false
        client.syncWithPreferences()
        let timer = client.timer
        suite.expect(client.snapshot.isCooling && client.snapshot.fans.isEmpty && helper.owner == other
                        && helper.hardware?.restores == 0 && Service.appService.unregisterCalls == 0
                        && (timer != nil) == !legacy,
                     "unreadable fan telemetry during disable does not affect another owner's active control")
        Environment.available = true
        client.syncWithPreferences()
        timer?.fire()
        suite.expect(timer?.invalidated != false && client.timer == nil && client.connection == nil
                        && helper.owner == other && client.proxy.heartbeats == 0 && client.interruptedStop == nil,
                     "reenabling in the background drops removal polling without sending a heartbeat to the other owner")
    }

    private static func checkLostDisableRead(_ suite: TestSuite, lost: LostDisableRead) {
        let original = Service.shared
        let helper = idleHelper()
        connect(original, to: helper, session: UUID())
        original.proxy.holdNextStatus = true
        Environment.available = false
        original.syncWithPreferences()
        original.panelIsVisible = false
        original.stopIdleWorkIfPossible()
        let late = original.proxy.heldStatus
        original.proxy.heldStatus = nil
        suite.expect(late != nil && original.timer != nil
                        && UserDefaults.standard.bool(forKey: DefaultsKey.fanControlUnregisterPending)
                        && !UserDefaults.standard.bool(forKey: DefaultsKey.fanControlRecoveryNeeded),
                     "a removal requested from idle persists the wait before the first reply")
        if lost == .relaunched {
            Service.restoreBeforeTerminationIfNeeded()
            Service.shared = Service()
            Service.recoverIfNeeded()
        } else {
            original.connection?.invalidate()
        }
        late?()
        let client = Service.shared
        if lost == .unregistered {
            client.accessState = .notRegistered
        } else {
            connect(client, to: helper, session: UUID())
        }
        for _ in 0..<4 { client.timer?.fire() }
        suite.expect(client.timer == nil && client.connection == nil && !client.awaitingSystemControl
                        && !UserDefaults.standard.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                        && !UserDefaults.standard.bool(forKey: DefaultsKey.fanControlUnregisterPending)
                        && client.interruptedStop == nil && client.interruption == nil
                        && Service.appService.unregisterCalls == (lost == .unregistered ? 0 : 1),
                     "a lost initial disable read ends through a new reservation or a removed registration (\(lost))")
    }

    private enum HandoffOwner { case local, otherActive, otherReturnedToSystem }

    private static func checkHandoff(_ suite: TestSuite, owner: HandoffOwner, exiting: Bool, legacy: Bool) {
        let original = Service.shared
        let helper = idleHelper()
        let sessionA = UUID(), sessionB = UUID()
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        let manual = FanControlConfiguration.manual(level: 65)
        connect(original, to: helper, session: sessionA, legacy: legacy)
        let connection = original.connection
        original.applyConfiguration(curve)
        suite.expect(helper.owner == sessionA && Service.resumableConfiguration == nil,
                     "an active curve grants no persisted resume permission")
        if owner != .local {
            helper.hardware?.temperatures = []
            for _ in 0..<FanControlPolicy.temperatureFailureLimit { helper.watchdogTick() }
            let accepted = helper.applyConfiguration(session: sessionB, configuration: manual, duration: nil)
            suite.expect(accepted.succeeded && helper.owner == sessionB, "B takes over after A's sensor stop")
            if owner == .otherReturnedToSystem {
                helper.restore { data in
                    suite.expect(FanControlIPC.decode(data)?.succeeded == true && helper.lastStopReason == nil,
                                 "B explicitly returns to System, leaving an idle reply without a stop reason")
                }
            }
            helper.hardware?.temperatures = [.init(source: .hottestSoC, celsius: 60)]
        }
        let restores = helper.hardware?.restores ?? 0
        if exiting { Service.restoreBeforeTerminationIfNeeded() } else { original.workspaceWillSleep() }
        let verified = !legacy && owner == .local
        let context = "owner=\(owner), exiting=\(exiting), legacy=\(legacy)"
        suite.expect(original.proxy.heartbeats == 0 && original.proxy.statusReads == 0
                        && original.proxy.restores == 0 && original.proxy.ownedRestores == (legacy ? 0 : 1)
                        && (!legacy || connection?.invalidated == true),
                     "without a prior read, sleep or exit can request only its own verified handoff (\(context))")
        suite.expect(Service.resumableConfiguration == (verified ? curve : nil)
                        && helper.owner == (owner == .otherActive ? sessionB : nil)
                        && helper.hardware?.restores == restores + (owner == .local ? 1 : 0),
                     "a handoff preserves the other owner and authorizes resume only for its own confirmed release (\(context))")
        if exiting {
            Service.shared = Service()
            connect(Service.shared, to: helper, session: UUID(), legacy: legacy)
            Service.recoverIfNeeded()
        } else {
            original.requestStatus()
            original.workspaceDidWake()
        }
        let current = Service.shared
        current.retryResume()
        let writes = (exiting ? original.proxy.writes : []) + current.proxy.writes
        suite.expect(writes == (verified ? [curve, curve] : [curve]) && current.proxy.restores == 0
                        && (owner != .otherActive || (helper.owner == sessionB && helper.activeConfiguration == manual)),
                     "wake and relaunch preserve the other client's session and apply only a confirmed curve (\(context))")
    }

    private enum ExitReply { case lost, late, failed }

    private static func checkUnconfirmedExit(_ suite: TestSuite, reply: ExitReply) {
        let helper = idleHelper()
        let original = Service.shared
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        connect(original, to: helper, session: UUID())
        original.applyConfiguration(curve)
        var recordedBeforeSend = false
        let restore = original.proxy.onOwnedRestore
        original.proxy.onOwnedRestore = {
            recordedBeforeSend = UserDefaults.standard.bool(forKey: DefaultsKey.fanControlRecoveryNeeded)
                && UserDefaults.standard.string(forKey: DefaultsKey.fanControlInterruptedStop) == ""
                && UserDefaults.standard.string(forKey: DefaultsKey.fanControlResumeConfiguration) == nil
            restore?()
        }
        original.proxy.holdRestore = reply != .failed
        if reply == .failed { helper.hardware?.restoreResults = [false, true] }
        Service.restoreBeforeTerminationIfNeeded()
        let response = original.statusResponse
        let lateAck = original.proxy.heldRestore
        original.proxy.heldRestore = nil
        suite.expect(recordedBeforeSend && original.proxy.ownedRestores == 1 && original.proxy.restores == 0
                        && response?.succeeded == (reply != .failed) && response?.snapshot.stopReason == nil
                        && (lateAck != nil) == (reply != .failed) && Service.resumableConfiguration == nil,
                     "exit without a timely success cannot persist resume consent (\(reply))")
        Service.shared = Service()
        let relaunched = Service.shared
        connect(relaunched, to: helper, session: UUID())
        Service.recoverIfNeeded()
        if reply == .late { lateAck?() }
        if reply == .failed { helper.watchdogTick() }
        relaunched.requestStatus()
        relaunched.workspaceWillSleep()
        relaunched.workspaceDidWake()
        relaunched.retryResume()
        suite.expect(original.proxy.writes == [curve] && relaunched.proxy.writes.isEmpty
                        && relaunched.proxy.restores == 0 && helper.owner == nil
                        && Service.resumableConfiguration == nil && relaunched.interruption == .stopped(nil),
                     "relaunch, wake and a late ACK require Apply after an unconfirmed exit (\(reply))")
    }

    private enum SleepResumeChoice { case keep, forget, removeAndReinstall }

    private static func checkWakeBeforeReply(_ suite: TestSuite, choice: SleepResumeChoice) {
        let helper = idleHelper()
        let service = Service.shared
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        let session = UUID()
        connect(service, to: helper, session: session)
        service.applyConfiguration(curve)
        service.proxy.holdRestore = true
        service.workspaceWillSleep()
        guard let reply = service.proxy.heldRestore else {
            suite.expect(false, "sleep must await its own helper reply")
            return
        }
        service.proxy.heldRestore = nil
        service.workspaceDidWake()
        suite.expect(service.proxy.writes == [curve] && Service.resumableConfiguration == nil && helper.owner == nil,
                     "wake before the owned release reply waits without writing")
        switch choice {
        case .keep: break
        case .forget: service.forgetResume()
        case .removeAndReinstall:
            Environment.available = false
            service.syncWithPreferences()
            Environment.available = true
            service.syncWithPreferences()
        }
        reply()
        suite.expect(service.proxy.ownedRestores == 1 && service.proxy.restores == 0
                        && service.proxy.writes == (choice == .keep ? [curve, curve] : [curve])
                        && helper.owner == (choice == .keep ? session : nil) && Service.resumableConfiguration == nil,
                     "a late sleep ACK resumes only consent retained across wake (\(choice))")
    }

    private static func checkContestedWake(_ suite: TestSuite) {
        let helper = idleHelper()
        let client = Service.shared
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        let sessionB = UUID(), manual = FanControlConfiguration.manual(level: 65)
        connect(client, to: helper, session: UUID())
        client.applyConfiguration(curve)
        client.workspaceWillSleep()
        suite.expect(Service.resumableConfiguration == curve && client.proxy.ownedRestores == 1,
                     "the local sleep handoff confirms A's curve before B starts")
        let accepted = helper.applyConfiguration(session: sessionB, configuration: manual, duration: nil)
        let restores = helper.hardware?.restores
        client.workspaceDidWake()
        client.retryResume()
        suite.expect(accepted.succeeded && client.proxy.writes == [curve, curve] && client.proxy.restores == 0
                        && helper.owner == sessionB && helper.activeConfiguration == manual && helper.hardware?.restores == restores
                        && Service.resumableConfiguration == nil && client.scheduledResumes.isEmpty,
                     "B refusing A's actual automatic Apply on wake leaves B in control and revokes further retries")
    }

    private static func checkSleepDuringResumeRetry(_ suite: TestSuite) {
        let helper = idleHelper()
        let service = Service.shared
        let session = UUID()
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        connect(service, to: helper, session: session)
        service.applyConfiguration(curve)
        service.workspaceWillSleep()
        let hardware = helper.hardware
        hardware?.temperatures = [] // The first wake cannot start the curve yet.
        service.proxy.onStatus = { [unowned service] in
            // A failed start closes the handle. The following probe still reads the same fans.
            helper.hardware = hardware
            service.statusResponse = helper.statusResponse()
        }
        service.proxy.holdNextStatus = true
        service.workspaceDidWake()
        guard let reply = service.proxy.heldStatus else {
            suite.expect(false, "a refused automatic Apply must observe system control")
            return
        }
        service.proxy.heldStatus = nil
        suite.expect(helper.owner == nil && service.proxy.writes == [curve, curve] && service.proxy.restores == 0,
                     "a clean refusal at wake reads status without changing fan control")
        service.workspaceWillSleep()
        reply()
        hardware?.temperatures = [.init(source: .hottestSoC, celsius: 60)]
        service.retryResume()
        suite.expect(helper.owner == nil && service.scheduledResumes.isEmpty && service.proxy.writes == [curve, curve],
                     "an idle status arriving during sleep can neither schedule nor execute a resume retry")
        service.workspaceDidWake()
        suite.expect(helper.owner == session && service.proxy.writes == [curve, curve, curve] && service.proxy.ownedRestores == 1,
                     "the following wake can retry the earlier verified handoff once the sensor returns")
    }

    private static func checkRefusedRelaunch(_ suite: TestSuite, earlierStop: FanControlStopReason, legacy: Bool = false) {
        let helper = idleHelper()
        let original = Service.shared
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        connect(original, to: helper, session: UUID())
        original.applyConfiguration(curve)
        Service.restoreBeforeTerminationIfNeeded()
        suite.expect(Service.resumableConfiguration == curve && helper.owner == nil,
                     "A's confirmed exit grants exactly its locally released curve")

        let sessionB = UUID()
        let accepted = helper.applyConfiguration(session: sessionB, configuration: curve, duration: nil)
        suite.expect(accepted.succeeded && helper.owner == sessionB, "B takes control after A has quit")
        let device = helper.hardware
        switch earlierStop {
        case .heartbeatLost:
            helper.lastHeartbeatUptime -= FanControlPolicy.heartbeatLimit + 1
            helper.watchdogTick()
        case .temperatureUnavailable:
            device?.temperatures = []
            for _ in 0..<FanControlPolicy.temperatureFailureLimit { helper.watchdogTick() }
        case .recovery:
            helper.restore(session: sessionB) { _ in }
            device?.writeError = .unsafeControlState
            device?.restoreResults = [false, true]
            _ = helper.applyConfiguration(session: sessionB, configuration: curve, duration: nil)
            helper.watchdogTick()
        default:
            preconditionFailure("unexpected stop in the relaunch contract")
        }
        suite.expect(helper.owner == nil && !helper.isRecovering && helper.lastStopReason == earlierStop,
                     "B's completed stop is still the helper's global history (\(earlierStop))")

        Service.shared = Service()
        let client = Service.shared
        let newSession = UUID()
        connect(client, to: helper, session: newSession, legacy: legacy)
        let restores = device?.restores ?? 0
        device?.temperatures = [.init(source: .hottestSoC, celsius: 60)]
        device?.writeError = .operationFailed
        var refusal: FanControlResponse?
        let write = client.proxy.onApply
        client.proxy.onApply = { [unowned client] choice in
            write?(choice)
            refusal = client.statusResponse
        }
        client.proxy.onStatus = { [unowned client] in
            // A rolled-back start closes the device. The new status handle reads the same fans.
            helper.hardware = device
            client.statusResponse = helper.statusResponse()
        }
        Service.recoverIfNeeded()
        suite.expect(refusal?.error == .controlFailed && refusal?.snapshot.stopReason == earlierStop
                        && refusal?.localStopReason == nil && refusal?.retryableApply == (legacy ? nil : true)
                        && device?.restores == restores + 1 && device?.isManual == false,
                     "A's own refused write rolls back successfully while echoing B's stop (\(earlierStop))")
        if legacy {
            client.requestStatus()
            client.retryResume()
            client.workspaceWillSleep()
            client.workspaceDidWake()
            suite.expect(client.proxy.writes == [curve] && client.scheduledResumes.isEmpty
                            && client.proxy.restores == 0 && helper.owner == nil && Service.resumableConfiguration == nil,
                         "without local proof from an older helper, neither idle confirmation nor wake retries the refused write")
            return
        }
        suite.expect(client.proxy.writes == [curve] && client.scheduledResumes == [FanControlResumePolicy.retryDelays[0]]
                        && client.interruption == nil && !client.awaitingSystemControl && Service.resumableConfiguration == curve,
                     "identical local refusals schedule the same retry for every global reason (\(earlierStop))")
        let connection = client.connection
        client.workspaceDidWake()
        suite.expect(client.proxy.writes == [curve] && client.resumeFailures == 1 && client.connection === connection
                        && client.scheduledResumes == [FanControlResumePolicy.retryDelays[0]],
                     "a wake with no preceding sleep cannot bypass the pending retry or reset its budget")
        device?.writeError = nil
        helper.hardware = device
        client.retryResume()
        suite.expect(helper.owner == newSession && client.proxy.writes == [curve, curve]
                        && client.proxy.ownedRestores == 0 && client.proxy.restores == 0,
                     "the authorized retry can start A's curve when the local write recovers (\(earlierStop))")
    }

    private enum RepeatedFanEvent { case wakeDuringLaunch, duplicateWake, hubSync }

    private static func checkRepeatedEvent(_ suite: TestSuite, event: RepeatedFanEvent, beforeReply: Bool) {
        let helper = idleHelper()
        var client = Service.shared
        var session = UUID()
        let curve = FanControlConfiguration.curve([FanControlConfiguration.defaultCurve])
        connect(client, to: helper, session: session)
        if event != .hubSync {
            client.applyConfiguration(curve)
            if event == .wakeDuringLaunch {
                Service.restoreBeforeTerminationIfNeeded()
                Service.shared = Service()
                client = Service.shared
                session = UUID()
                connect(client, to: helper, session: session)
            } else {
                client.workspaceWillSleep()
            }
        }
        let previousWrites = client.proxy.writes
        let previousRestores = client.proxy.ownedRestores
        let connection = client.connection
        client.proxy.holdNextApply = true
        switch event {
        case .wakeDuringLaunch: Service.recoverIfNeeded()
        case .duplicateWake: client.workspaceDidWake()
        case .hubSync: client.applyConfiguration(curve)
        }
        guard let reply = client.proxy.heldApply else {
            suite.expect(false, "the original Apply must reach the helper (\(event))")
            return
        }
        client.proxy.heldApply = nil
        if !beforeReply { reply() }
        for _ in 0..<2 {
            // The installed Fan Control binding calls this same sync when the Hub keeps the selection.
            if event == .hubSync { client.syncWithPreferences() }
            else { client.workspaceDidWake() }
        }
        if beforeReply { reply() }
        let context = "\(event), beforeReply=\(beforeReply)"
        suite.expect(helper.owner == session && helper.activeConfiguration == curve && client.activeConfiguration == curve
                        && client.connection === connection && connection?.invalidated == false && !client.awaitingSystemControl
                        && client.proxy.writes == previousWrites + [curve] && client.proxy.ownedRestores == previousRestores
                        && client.proxy.restores == 0 && client.scheduledResumes.isEmpty,
                     "repeated notifications preserve A's original Apply, connection and active session (\(context))")
        client.workspaceWillSleep()
        suite.expect(helper.owner == nil && Service.resumableConfiguration == curve,
                     "the next real sleep can still confirm the same local release (\(context))")
        client.workspaceDidWake()
        suite.expect(helper.owner == session && client.proxy.writes == previousWrites + [curve, curve]
                        && client.proxy.ownedRestores == previousRestores + 1 && client.proxy.restores == 0,
                     "one real sleep/wake resumes exactly once after the repeated notification (\(context))")
    }

}
