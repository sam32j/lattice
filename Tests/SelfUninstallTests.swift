// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

protocol SelfUninstallFanControlXPCProtocol {
    func restoreAutomatic(withReply reply: @escaping (Data) -> Void)
}

/// Runs the production clear and uninstall bodies with the password request,
/// tccutil and every removal step replaced by doubles that log what ran.
enum SelfUninstallContract {
    static var events: [String] = []
    static var suspensionAllowed = true
    static var sleepRestoreAllowed = true
    static var detachAllowed = true
    static var ruleRemovalAllowed = true
    static var tccResetAllowed = true
    static var fanHelperWasRegistered = true
    static var fanRegistrationRestored = true
    static var loginRemovalAllowed = true
    enum InputEventTap {
        static var isBlocked = false
        static func blockUntilRestart() {
            guard !isBlocked else { return }
            isBlocked = true
            events.append("block input")
        }
    }

    enum DispatchQueue {
        static let main = Queue()
        enum QoS { case userInitiated }
        static func global(qos: QoS) -> Queue { main }
        final class Queue {
            var pending: [() -> Void] = []
            func async(execute: @escaping () -> Void) { pending.append(execute) }
            func flush() {
                while !pending.isEmpty { pending.removeFirst()() }
            }
        }
    }
    enum Sudoers {
        static var ruleFilesPresent: Bool { true }
        static func isConfigured() -> Bool { true }
        static func remove(completion: @escaping (Bool) -> Void) {
            events.append("rule")
            DispatchQueue.main.async { completion(ruleRemovalAllowed) }
        }
    }
    enum Shell {
        static func run(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
            events.append("tccutil")
            return (tccResetAllowed ? 0 : 1, "")
        }
    }
    struct Permissions {
        static let shared = Permissions()
        func refresh() { events.append("refresh permissions") }
    }
    struct BrightnessService {
        static let shared = BrightnessService()
        func resumeInputTaps() { events.append("resume brightness") }
    }
    enum SpacesOrderHold {
        static var restores = true
        static func restoreForRemoval() -> Bool { events.append("spaces"); return restores }
    }
    enum AppFeature: CaseIterable { case any }
    struct FeatureRuntime {
        static let shared = FeatureRuntime()
        func sync(_ features: [AppFeature]) { events.append("resume features") }
    }
    struct AppShortcutService {
        static let shared = AppShortcutService()
        func syncWithPreferences() { events.append("resume app shortcuts") }
    }
    struct StayAwakeManager {
        static let shared = StayAwakeManager()
        func resumeAfterSystemTeardown() { events.append("restore keep awake") }
    }
    struct L10n {
        struct Text {
            let advancedUninstallFailedBody = "stopped"
            let advancedClearFailed = "rule kept"
        }
        static let shared = L10n()
        let s = Text()
        let language = "en"
    }
    enum FanControlService {
        static var hasRegisteredHelperForRemoval: Bool {
            events.append("fan registration")
            return fanHelperWasRegistered
        }
        static func allowRegistrationAfterFailedRemoval() { events.append("allow fan registration") }
        static func restoreRegistrationAfterFailedRemoval() -> Bool {
            events.append("restore fan registration")
            return fanRegistrationRestored
        }
    }
    enum FeatureStrings {
        struct FanStrings { let helperUnavailable = "fan unavailable" }
        static func fanControl(_ language: String) -> FanStrings { FanStrings() }
    }

    // MARK: Fan helper removal contract

    enum FanControlRemovalError: Error { case operationNotPermitted }

    final class SMAppService {
        enum Status { case notRegistered, enabled, requiresApproval, notFound }
        var status: Status = .notFound
        var unregisterFails = false
        var unregisterAttempts = 0
        var registerAttempts = 0
        var onUnregister: (() -> Void)?
        func register() throws { registerAttempts += 1 }
        func unregister() throws {
            unregisterAttempts += 1
            onUnregister?()
            if unregisterFails { throw FanControlRemovalError.operationNotPermitted }
            status = .notRegistered
        }
    }

    enum DefaultsKey {
        static let fanControlRecoveryNeeded = "fanControlRecoveryNeeded"
    }

    final class UserDefaults {
        static let standard = UserDefaults()
        var values: [String: Bool] = [:]
        func bool(forKey key: String) -> Bool { values[key] ?? false }
    }

    enum FanControlIdentifiers {
        static let helperID = "io.github.sam32j.lattice.tests.fan-control"
        static let helperCodeRequirement = "identifier \"io.github.sam32j.lattice.tests.fan-control\""
    }

    typealias FanControlXPCProtocol = SelfUninstallFanControlXPCProtocol

    struct NSXPCInterface {
        init(with protocol: Any.Type) {}
    }

    final class NSXPCConnection {
        enum Options { case privileged }
        static var restoreReply: Data?
        static var restoreCalls = 0
        var remoteObjectInterface: NSXPCInterface?
        init(machServiceName: String, options: Options) {}
        func setCodeSigningRequirement(_ requirement: String) {}
        func activate() {}
        func invalidate() {}
        func remoteObjectProxyWithErrorHandler(_ handler: @escaping (Error) -> Void) -> Any {
            Proxy(handler: handler)
        }
        private struct Proxy: FanControlXPCProtocol {
            let handler: (Error) -> Void
            func restoreAutomatic(withReply reply: @escaping (Data) -> Void) {
                NSXPCConnection.restoreCalls += 1
                if let data = NSXPCConnection.restoreReply { reply(data) }
                else { handler(FanControlRemovalError.operationNotPermitted) }
            }
        }
    }

    typealias FanControlIPC = FanControlResumeContract.FanControlIPC

    static var appService = SMAppService()

    private static func runFanControlRemoval(_ suite: TestSuite) {
        func reset(status: SMAppService.Status, recoveryNeeded: Bool = false,
                   unregisterFails: Bool = false, restoreReply: Data? = nil) {
            let service = SMAppService()
            service.status = status
            service.unregisterFails = unregisterFails
            appService = service
            UserDefaults.standard.values = recoveryNeeded ? [DefaultsKey.fanControlRecoveryNeeded: true] : [:]
            NSXPCConnection.restoreCalls = 0
            NSXPCConnection.restoreReply = restoreReply
        }

        // Fresh install: macOS reports `.notFound` for an unregistered bundled
        // daemon and throws `Operation not permitted` if unregister() is called.
        reset(status: .notFound, unregisterFails: true)
        suite.expect(!FanControlRemoval.hasRegisteredHelperForRemoval
                        && FanControlRemoval.restoreAndUnregisterForRemoval()
                        && appService.unregisterAttempts == 0,
                     "an unregistered bundled daemon reporting notFound detaches cleanly without calling unregister")

        reset(status: .notFound, recoveryNeeded: true, unregisterFails: true)
        suite.expect(!FanControlRemoval.restoreAndUnregisterForRemoval() && appService.unregisterAttempts == 0,
                     "a missing helper with pending fan recovery stops removal without unregistering")

        reset(status: .notRegistered, unregisterFails: true)
        suite.expect(!FanControlRemoval.hasRegisteredHelperForRemoval
                        && FanControlRemoval.restoreAndUnregisterForRemoval()
                        && appService.unregisterAttempts == 0,
                     "a notRegistered daemon detaches cleanly without calling unregister")

        reset(status: .requiresApproval, recoveryNeeded: false, unregisterFails: false)
        suite.expect(FanControlRemoval.hasRegisteredHelperForRemoval
                        && FanControlRemoval.restoreAndUnregisterForRemoval()
                        && appService.unregisterAttempts == 1 && appService.status == .notRegistered,
                     "a pending approval registration is unregistered during removal")

        reset(status: .requiresApproval, recoveryNeeded: false, unregisterFails: true)
        suite.expect(!FanControlRemoval.restoreAndUnregisterForRemoval() && appService.unregisterAttempts == 1,
                     "a failed unregister on a pending approval registration stops removal")

        reset(status: .requiresApproval, recoveryNeeded: true, unregisterFails: false)
        suite.expect(!FanControlRemoval.restoreAndUnregisterForRemoval() && appService.unregisterAttempts == 0,
                     "a pending fan recovery keeps an unapproved helper registered and stops removal")

        let restoredAutomatic = FanControlIPC.encode(FanControlResponse(
            succeeded: true, snapshot: .empty, error: nil,
            supportsOwnedRestore: nil, localStopReason: nil, retryableApply: nil))
        reset(status: .enabled, restoreReply: restoredAutomatic)
        suite.expect(FanControlRemoval.hasRegisteredHelperForRemoval
                        && FanControlRemoval.restoreAndUnregisterForRemoval()
                        && NSXPCConnection.restoreCalls == 1 && appService.unregisterAttempts == 1,
                     "an enabled helper restores automatic control before unregistering")

        let stillCooling = FanControlIPC.encode(FanControlResponse(
            succeeded: true,
            snapshot: FanControlSnapshot(fans: [], isCooling: true, endsAt: nil, stopReason: nil,
                                         coolingLevel: 50, configuration: nil),
            error: nil, supportsOwnedRestore: nil, localStopReason: nil, retryableApply: nil))
        reset(status: .enabled, restoreReply: stillCooling)
        suite.expect(!FanControlRemoval.restoreAndUnregisterForRemoval()
                        && NSXPCConnection.restoreCalls == 1 && appService.unregisterAttempts == 0,
                     "an enabled helper that remains in manual control is never unregistered")

        // A request that ends during the removal must not bring the helper back.
        for fails in [false, true] {
            reset(status: .enabled, unregisterFails: fails, restoreReply: restoredAutomatic)
            appService.onUnregister = { try? FanControlRemoval.registerHelper() }
            let removed = FanControlRemoval.restoreAndUnregisterForRemoval()
            suite.expect(removed == !fails && appService.registerAttempts == 0,
                         "the helper is not registered again while it is being removed")
            try? FanControlRemoval.registerHelper()
            suite.expect(appService.registerAttempts == (fails ? 1 : 0),
                         "a removed helper stays away, and one that could not be removed can be loaded again")
            appService.registerAttempts = 0
            FanControlRemoval.allowRegistrationAfterFailedRemoval()
            try? FanControlRemoval.registerHelper()
            suite.expect(appService.registerAttempts == 1,
                         "an uninstall that stops later lets the helper be registered again")
        }
    }

    static func run(_ suite: TestSuite) {
        func reset(allowRule: Bool, spacesRestore: Bool = true) {
            events = []
            suspensionAllowed = true
            sleepRestoreAllowed = true
            detachAllowed = true
            ruleRemovalAllowed = allowRule
            tccResetAllowed = true
            fanHelperWasRegistered = true
            fanRegistrationRestored = true
            loginRemovalAllowed = true
            InputEventTap.isBlocked = false
            SpacesOrderHold.restores = spacesRestore
        }

        reset(allowRule: true)
        suspensionAllowed = false
        var cleared: Bool?
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == true
                        && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "a mouse journal kept for a disconnected device does not block clearing permissions, found \(events)")

        reset(allowRule: true)
        sleepRestoreAllowed = false
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == true
                        && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "permission reset does not change sleep settings, found \(events)")

        reset(allowRule: true)
        detachAllowed = false
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == true
                        && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "permission reset removes login without depending on fan helper removal, found \(events)")

        reset(allowRule: false)
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == true
                        && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "permission reset needs no privileged rule removal or password, found \(events)")

        reset(allowRule: true)
        tccResetAllowed = false
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == false
                        && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "a failed TCC reset keeps input blocked because grants may be partially revoked, found \(events)")

        reset(allowRule: true)
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == true
                        && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "clear permissions succeeds without uninstalling system integrations, found \(events)")

        reset(allowRule: true)
        loginRemovalAllowed = false
        Host.clearPermissions { cleared = $0 }
        DispatchQueue.main.flush()
        suite.expect(cleared == false && InputEventTap.isBlocked
                     && events == ["block input", "suspend", "login", "tccutil", "refresh permissions"],
                     "login removal failure is reported without skipping TCC reset or rearming input, found \(events)")

        reset(allowRule: false)
        var failure: String?
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "rule kept"
                        && events == ["suspend", "spaces", "sleep", "rule", "restore keep awake", "refresh permissions", "resume features", "resume app shortcuts", "resume brightness"],
                     "a refused password request stops a full uninstall before anything is removed, found \(events)")

        reset(allowRule: true)
        sleepRestoreAllowed = false
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "stopped"
                        && events == ["suspend", "spaces", "sleep", "refresh permissions", "resume features", "resume app shortcuts", "resume brightness"],
                     "failed sleep restoration does not reset the closed-lid session, found \(events)")

        reset(allowRule: true)
        tccResetAllowed = false
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "rule kept"
                        && events == ["suspend", "spaces", "sleep", "rule", "fan registration", "fan", "block input", "tccutil", "allow fan registration", "restore fan registration", "restore keep awake", "refresh permissions"],
                     "a failed permission reset restores the prior fan helper and keeps login, found \(events)")

        reset(allowRule: true)
        tccResetAllowed = false
        fanRegistrationRestored = false
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "rule kept\nfan unavailable"
                        && events == ["suspend", "spaces", "sleep", "rule", "fan registration", "fan", "block input", "tccutil", "allow fan registration", "restore fan registration", "restore keep awake", "refresh permissions"],
                     "failed fan registration tells the user the helper is unavailable, found \(events)")

        reset(allowRule: true)
        tccResetAllowed = false
        fanHelperWasRegistered = false
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "rule kept"
                        && events == ["suspend", "spaces", "sleep", "rule", "fan registration", "fan", "block input", "tccutil", "allow fan registration", "restore keep awake", "refresh permissions"],
                     "a failed reset does not register a helper the user never had, but lets them add one, found \(events)")

        reset(allowRule: true)
        detachAllowed = false
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "stopped"
                        && events == ["suspend", "spaces", "sleep", "rule", "fan registration", "fan", "restore keep awake", "refresh permissions", "resume features", "resume app shortcuts", "resume brightness"],
                     "a failed fan-helper detach keeps permissions and login intact, found \(events)")

        reset(allowRule: true)
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == nil
                        && events == ["suspend", "spaces", "sleep", "rule", "fan registration", "fan", "block input", "tccutil", "login", "preferences", "trash"],
                     "a full uninstall detaches the fan helper before permission reset and login afterward, found \(events)")

        reset(allowRule: true)
        suspensionAllowed = false
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "stopped"
                        && events == ["suspend", "refresh permissions", "resume features", "resume app shortcuts", "resume brightness"],
                     "a full uninstall still waits for mouse acceleration before deleting its journal, found \(events)")

        reset(allowRule: true, spacesRestore: false)
        failure = nil
        Host.uninstallCompletely { failure = $0 }
        DispatchQueue.main.flush()
        suite.expect(failure == "stopped"
                        && events == ["suspend", "spaces", "refresh permissions", "resume features", "resume app shortcuts", "resume brightness"],
                     "a failed Space restore stops a full uninstall before sleep, the rule or anything else is touched, found \(events)")

        runFanControlRemoval(suite)
    }
}
