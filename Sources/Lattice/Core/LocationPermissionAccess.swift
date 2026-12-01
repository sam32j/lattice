// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import CoreLocation

enum LocationAuthorizationPolicy {
    enum Status { case granted, missing, unknown }

    static func status(_ authorization: CLAuthorizationStatus) -> Status {
        switch authorization {
        case .authorizedAlways:
            return .granted
        case .notDetermined, .denied, .restricted:
            return .missing
        @unknown default:
            return .unknown
        }
    }

    static func canRequest(_ authorization: CLAuthorizationStatus) -> Bool {
        authorization == .notDetermined
    }
}

/// Side-effect-free Location authorization observer for Wi-Fi SSID & network
/// name access. Prompts only when `request(completion:)` is invoked explicitly.
///
/// The status comes from Core Location's delegate callback, never from a
/// synchronous `authorizationStatus` read on the main thread: that read waits
/// on a reply from `locationd` and can hang the app while `locationd` is busy.
/// Core Location calls the delegate once right after the manager is created
/// and again on every change (including changes made in System Settings).
final class LocationPermissionAccess: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationPermissionAccess()

    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined
    /// True once Core Location has reported a status at least once.
    @Published private(set) var hasReportedStatus = false
    @Published private(set) var hasRequestedThisSession = false
    private var manager: CLLocationManager?
    private var completions: [(SettingsPermissionResult) -> Void] = []
    private var requestTimeout: DispatchWorkItem?

    private override init() {
        super.init()
        let create = { [self] in
            // The delegate is called on the thread that created the manager,
            // so it must be one with a run loop: the main thread.
            let mgr = CLLocationManager()
            mgr.delegate = self
            manager = mgr
        }
        if Thread.isMainThread { create() } else { DispatchQueue.main.sync(execute: create) }
    }

    var isGranted: Bool {
        LocationAuthorizationPolicy.status(authorization) == .granted
    }

    var canRequest: Bool {
        !isGranted
            && (!hasReportedStatus || LocationAuthorizationPolicy.canRequest(authorization))
            && !hasRequestedThisSession
    }

    /// Kept for callers that refresh on appearance. The delegate already keeps
    /// `authorization` current, so this does no blocking work.
    func refresh() {}

    func request(completion: ((SettingsPermissionResult) -> Void)? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !isGranted else {
            completion?(.granted)
            return
        }
        // Denied/restricted, or a prompt that was already requested this session
        // without an answer (Core Location never says whether it showed one):
        // the only way forward is System Settings.
        guard hasReportedStatus ? LocationAuthorizationPolicy.canRequest(authorization) : true,
              !hasRequestedThisSession else {
            completion?(.needsSettings)
            return
        }
        hasRequestedThisSession = true
        if let completion { completions.append(completion) }
        // Lattice is an agent app. The Location prompt is attributed to the
        // requesting app and may not surface while that app is inactive.
        NSApp.activate(ignoringOtherApps: true)
        manager?.requestWhenInUseAuthorization()

        // If the user ignores or never sees the prompt, don't leave callers
        // waiting forever; report "not granted" so the UI can offer Settings.
        requestTimeout?.cancel()
        let timeout = DispatchWorkItem { [weak self] in self?.finishPending() }
        requestTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 60, execute: timeout)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus  // answered from the delegate's report
        let apply = { [weak self] in
            guard let self else { return }
            if status != self.authorization { self.authorization = status }
            if !self.hasReportedStatus { self.hasReportedStatus = true }
            if status != .notDetermined { self.finishPending() }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    private func finishPending() {
        requestTimeout?.cancel()
        requestTimeout = nil
        let pending = completions
        completions.removeAll()
        let result: SettingsPermissionResult = isGranted ? .granted : .denied
        pending.forEach { $0(result) }
    }

    func openSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }
}
