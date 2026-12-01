// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import CoreBluetooth
import Foundation
import SwiftUI

/// State of an inline Wi-Fi join started from the Quick Status panel.
enum QuickStatusWiFiJoinState: Equatable {
    case idle
    /// A secured network needs a password typed inline.
    case askingPassword(id: String, ssid: String, wrongPassword: Bool)
    /// `withPassword`: the join came from the inline prompt, which stays open
    /// (disabled) while joining so a wrong password does not collapse it.
    case joining(id: String, ssid: String, withPassword: Bool)
    case failed(id: String, ssid: String, message: String)

    var networkID: String? {
        switch self {
        case .idle: return nil
        case .askingPassword(let id, _, _), .joining(let id, _, _), .failed(let id, _, _): return id
        }
    }
}

/// The one motion curve every Quick Status expand/collapse uses. A critically
/// tuned spring with a hint of give, like the system menus; nil (no animation)
/// when Reduce Motion is on.
enum QuickStatusMotion {
    static var disclosure: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil
            : .spring(response: 0.34, dampingFraction: 0.86)
    }

    /// Settling time of `disclosure`, used to shrink the window after a collapse.
    static let settleDuration: TimeInterval = 0.5

    static func animate(_ change: () -> Void) {
        withAnimation(disclosure, change)
    }
}

/// Central observable store for Quick Status: coordinates event-driven monitors,
/// a 15-second fallback poll, and on-demand panel scans.
///
/// Every published value is only written when it actually changes. The menu bar
/// icon and the whole panel re-render on each `objectWillChange`, so an equal
/// write is never free.
@MainActor
final class QuickStatusStore: ObservableObject {
    static let shared = QuickStatusStore()

    @Published private(set) var iconState = QuickStatusIconState()
    @Published private(set) var bluetoothRadioOn = true
    @Published private(set) var bluetoothDevices: [QuickStatusBluetoothDevice] = []
    @Published private(set) var nearbyAppleDevices: [QuickStatusNearbyAppleDevice] = []
    @Published private(set) var scannedNetworks: [QuickStatusNetworkItem] = []
    @Published private(set) var isScanningNetworks = false
    @Published private(set) var chargeToFullInFlight = false
    @Published private(set) var lowPowerModeInFlight = false
    @Published private(set) var bluetoothTogglePending: String? = nil
    @Published private(set) var wifiJoin: QuickStatusWiFiJoinState = .idle
    /// Controllable AirPods listening modes, keyed by uppercase hex address.
    @Published private(set) var listeningModes: [String: QuickStatusListeningModeState] = [:]
    /// A mode change waiting for its read-back, keyed like `listeningModes`.
    @Published private(set) var listeningModeTargets: [String: QuickStatusListeningMode] = [:]

    private let batteryMonitor = QuickStatusBatteryMonitor()
    private let volumeMonitor = QuickStatusVolumeMonitor()
    private let networkMonitor = QuickStatusNetworkMonitor()
    private let bluetoothMonitor = QuickStatusBluetoothMonitor()
    private let listeningModeMonitor = QuickStatusListeningModeMonitor()
    private var fallbackTimer: Timer?
    private var isRunning = false
    private var isPopoverOpen = false
    private var popoverSessionID = UUID()
    private var chargeToFullRequestID: UUID?
    private var chargeToFullTimeout: DispatchWorkItem?
    private var bluetoothToggleRequestID: UUID?
    private var bluetoothToggleExpectedConnected: Bool?
    private var bluetoothToggleTimeout: DispatchWorkItem?
    private var locationObserver: AnyCancellable?

    private init() {
        batteryMonitor.onChange = { [weak self] battery in
            MainActor.assumeIsolated { self?.applyBattery(battery) }
        }
        volumeMonitor.onChange = { [weak self] volume in
            MainActor.assumeIsolated {
                guard let self, self.iconState.volume != volume else { return }
                self.iconState.volume = volume
            }
        }
        networkMonitor.onChange = { [weak self] wifi, connection, ssidData in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard self.iconState.wifi != wifi
                        || self.iconState.connection != connection
                        || self.iconState.currentWiFiSSIDData != ssidData else { return }
                let networkChanged = self.iconState.wifi.ssid != wifi.ssid
                    || self.iconState.currentWiFiSSIDData != ssidData
                    || self.iconState.wifi.isRadioOn != wifi.isRadioOn
                let radioWasOn = self.iconState.wifi.isRadioOn
                var next = self.iconState
                next.wifi = wifi
                next.currentWiFiSSIDData = ssidData
                next.connection = connection
                QuickStatusMotion.animate { self.iconState = next }
                // The list's "current" mark follows `iconState` live, so a new
                // connection needs no rescan; the next open refreshes quietly.
                if networkChanged { self.networkMonitor.invalidateScan() }
                // Wi-Fi just came back on: fill the (empty) list once the radio is up.
                if wifi.isRadioOn, !radioWasOn || self.scannedNetworks.isEmpty,
                   self.isPopoverOpen, !self.isScanningNetworks {
                    DispatchQueue.main.async { [weak self] in self?.refreshNetworks(force: true) }
                }
            }
        }
        bluetoothMonitor.onDevicesChange = { [weak self] powerOn, devices in
            MainActor.assumeIsolated {
                guard let self else { return }
                let shouldClearPending: Bool = {
                    guard let pendingID = self.bluetoothTogglePending else { return false }
                    if !powerOn { return true }
                    guard let updated = devices.first(where: { $0.id == pendingID }) else { return true }
                    return self.bluetoothToggleExpectedConnected == nil
                        || updated.isConnected == self.bluetoothToggleExpectedConnected
                }()
                guard self.bluetoothRadioOn != powerOn || self.bluetoothDevices != devices
                        || shouldClearPending else { return }
                QuickStatusMotion.animate {
                    if self.bluetoothRadioOn != powerOn { self.bluetoothRadioOn = powerOn }
                    if self.bluetoothDevices != devices { self.bluetoothDevices = devices }
                    if shouldClearPending { self.clearBluetoothTogglePending() }
                }
            }
        }
        listeningModeMonitor.onChange = { [weak self] states in
            MainActor.assumeIsolated {
                guard let self, self.listeningModes != states else { return }
                QuickStatusMotion.animate { self.listeningModes = states }
            }
        }
        bluetoothMonitor.onNearbyAppleChange = { [weak self] nearby in
            MainActor.assumeIsolated {
                guard let self, self.nearbyAppleDevices != nearby else { return }
                QuickStatusMotion.animate { self.nearbyAppleDevices = nearby }
            }
        }
    }

    private func applyBattery(_ battery: QuickStatusBatteryState) {
        guard iconState.battery != battery || (battery.isCharging && chargeToFullInFlight) else { return }
        // The "Charge to Full Now" row can appear or disappear with this change.
        QuickStatusMotion.animate {
            if battery.isCharging, chargeToFullInFlight {
                clearChargeToFullPending()
            }
            if iconState.battery != battery { iconState.battery = battery }
        }
    }

    private func clearChargeToFullPending() {
        chargeToFullInFlight = false
        chargeToFullRequestID = nil
        chargeToFullTimeout?.cancel()
        chargeToFullTimeout = nil
    }

    private func clearBluetoothTogglePending() {
        bluetoothTogglePending = nil
        bluetoothToggleRequestID = nil
        bluetoothToggleExpectedConnected = nil
        bluetoothToggleTimeout?.cancel()
        bluetoothToggleTimeout = nil
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        batteryMonitor.start()
        volumeMonitor.start()
        networkMonitor.start()
        listeningModeMonitor.start()
        // Pre-warm Bluetooth devices & accessory batteries so the panel is ready on open.
        bluetoothMonitor.refreshDevices()

        // Wi-Fi names appear the moment Location access is granted (from the
        // panel or from Settings), without waiting for the next poll.
        locationObserver = LocationPermissionAccess.shared.$authorization
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.networkMonitor.publishCurrent(force: true)
                if self.isPopoverOpen { self.refreshNetworks(force: true) }
            }

        fallbackTimer?.invalidate()
        let timer = Timer(timeInterval: 15.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.batteryMonitor.publishCurrent()
                self.networkMonitor.publishCurrent(force: true)
                if self.isPopoverOpen {
                    self.bluetoothMonitor.refreshDevices()
                    self.listeningModeMonitor.refresh()
                }
            }
        }
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        fallbackTimer = timer
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        isPopoverOpen = false
        popoverSessionID = UUID()
        clearChargeToFullPending()
        clearBluetoothTogglePending()
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        locationObserver = nil
        batteryMonitor.stop()
        volumeMonitor.stop()
        networkMonitor.stop()
        listeningModeMonitor.stop()
        bluetoothMonitor.stopNearbyBLEScan()
    }

    func setPopoverOpen(_ open: Bool) {
        guard isPopoverOpen != open else { return }
        isPopoverOpen = open
        popoverSessionID = UUID()
        if open {
            batteryMonitor.publishCurrent()
            volumeMonitor.publishCurrent()
            networkMonitor.publishCurrent(force: true)
            bluetoothMonitor.refreshDevices()
            listeningModeMonitor.refresh()
        } else {
            bluetoothMonitor.stopNearbyBLEScan()
            if case .joining = wifiJoin {} else { wifiJoin = .idle }  // panel is gone; no animation
        }
    }

    // MARK: - Panel sections

    /// The Bluetooth section was expanded or collapsed.
    func bluetoothSectionVisibilityChanged(_ visible: Bool) {
        if visible {
            bluetoothMonitor.refreshDevices(force: true)
            bluetoothMonitor.startNearbyBLEScanIfAuthorized()
        } else {
            bluetoothMonitor.stopNearbyBLEScan()
        }
    }

    func refreshBluetooth() {
        bluetoothMonitor.refreshDevices(force: true)
        bluetoothMonitor.startNearbyBLEScanIfAuthorized()
    }

    func refreshNetworks(force: Bool = false) {
        refreshNetworks(force: force, attempt: 0, session: popoverSessionID)
    }

    /// Scans for networks. Right after Wi-Fi turns on the radio needs a moment
    /// before a scan finds anything, so an empty result while the radio is on
    /// keeps the loading state and retries a few times instead of reporting
    /// "no networks".
    private func refreshNetworks(force: Bool, attempt: Int, session: UUID) {
        guard popoverSessionID == session, isPopoverOpen else {
            if isScanningNetworks { isScanningNetworks = false }
            return
        }
        guard iconState.wifi.isRadioOn, LocationPermissionAccess.shared.isGranted else {
            if !scannedNetworks.isEmpty { scannedNetworks = [] }
            if isScanningNetworks { isScanningNetworks = false }
            return
        }
        // Keep showing the last list while a refresh runs; the loading state is
        // only for a list that has nothing to show yet.
        if scannedNetworks.isEmpty, !isScanningNetworks { isScanningNetworks = true }
        networkMonitor.scanNetworks(force: force) { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, self.popoverSessionID == session else { return }
                switch result {
                case .stale:
                    if self.isScanningNetworks {
                        QuickStatusMotion.animate { self.isScanningNetworks = false }
                    }
                    if self.scannedNetworks.isEmpty, self.isPopoverOpen,
                       self.iconState.wifi.isRadioOn, LocationPermissionAccess.shared.isGranted {
                        self.refreshNetworks(force: true, attempt: 0, session: session)
                    }
                case .completed(let items):
                    guard self.iconState.wifi.isRadioOn else {
                        QuickStatusMotion.animate {
                            if !self.scannedNetworks.isEmpty { self.scannedNetworks = [] }
                            self.isScanningNetworks = false
                        }
                        return
                    }
                    if items.isEmpty, attempt < 5, self.isPopoverOpen {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + Double(attempt) * 0.6) { [weak self] in
                            guard let self, self.popoverSessionID == session, self.isPopoverOpen else { return }
                            self.refreshNetworks(force: true, attempt: attempt + 1, session: session)
                        }
                        return
                    }
                    QuickStatusMotion.animate {
                        if self.scannedNetworks != items { self.scannedNetworks = items }
                        self.isScanningNetworks = false
                    }
                }
            }
        }
    }

    // MARK: - Actions

    func toggleLowPowerMode() {
        guard !lowPowerModeInFlight else { return }
        lowPowerModeInFlight = true
        let next = !iconState.battery.isLowPowerMode
        QuickStatusLowPowerMode.set(next) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.lowPowerModeInFlight = false
                // `NSProcessInfoPowerStateDidChange` normally arrives first; read
                // again in case it is late.
                self.batteryMonitor.publishCurrent()
            }
        }
    }

    func triggerChargeToFullNow() {
        guard !chargeToFullInFlight else { return }
        let requestID = UUID()
        chargeToFullRequestID = requestID
        chargeToFullTimeout?.cancel()
        chargeToFullTimeout = nil
        QuickStatusMotion.animate { chargeToFullInFlight = true }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = QuickStatusPowerUIBridge.triggerChargeToFullNow()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, self.chargeToFullRequestID == requestID else { return }
                if !ok {
                    QuickStatusMotion.animate { self.clearChargeToFullPending() }
                    self.batteryMonitor.publishCurrent()
                    return
                }
                self.batteryMonitor.publishCurrent()
                // Never leave the button hidden if charging never starts.
                let timeout = DispatchWorkItem { [weak self] in
                    guard let self, self.chargeToFullRequestID == requestID,
                          self.chargeToFullInFlight, !self.iconState.battery.isCharging else { return }
                    QuickStatusMotion.animate { self.clearChargeToFullPending() }
                }
                self.chargeToFullTimeout = timeout
                DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
            }
        }
    }

    func toggleBluetoothPower() {
        bluetoothMonitor.setBluetoothPower(!bluetoothRadioOn) {}
    }

    func toggleBluetoothDevice(_ device: QuickStatusBluetoothDevice) {
        guard bluetoothTogglePending == nil else { return }
        let requestID = UUID()
        bluetoothTogglePending = device.id
        bluetoothToggleRequestID = requestID
        bluetoothToggleExpectedConnected = !device.isConnected
        bluetoothToggleTimeout?.cancel()
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.bluetoothToggleRequestID == requestID else { return }
            self.clearBluetoothTogglePending()
        }
        bluetoothToggleTimeout = timeout
        bluetoothMonitor.toggleConnection(address: device.id) {}
        // The refresh after the toggle clears this; never leave a row stuck.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
    }

    func toggleWiFiPower() {
        let next = !iconState.wifi.isRadioOn
        networkMonitor.setWiFiPower(next) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if next { self.refreshNetworks(force: true) } else { self.scannedNetworks = [] }
            }
        }
    }

    // MARK: - Wi-Fi joining

    func selectNetwork(_ network: QuickStatusNetworkItem) {
        if network.isCurrent || isConnected(to: network) { return }
        if case .joining = wifiJoin { return }
        if network.isEnterprise {
            openSystemSettings(.wifi)
            return
        }
        // Known networks and Personal Hotspots join with the password macOS has
        // saved (the prompt only appears if that fails); a new secured network
        // asks inline straight away.
        if network.isSecured && !network.isKnown && !network.isHotspot {
            setJoin(.askingPassword(id: network.id, ssid: network.ssid, wrongPassword: false))
            return
        }
        join(network: network, password: nil)
    }

    /// Whether the live connection (what the section header shows) is `network`.
    private func isConnected(to network: QuickStatusNetworkItem) -> Bool {
        network.matches(ssid: iconState.wifi.ssid, ssidData: iconState.currentWiFiSSIDData)
    }

    private func finishJoined(_ network: QuickStatusNetworkItem) {
        // Show the new connection at once.
        QuickStatusMotion.animate {
            wifiJoin = .idle
            scannedNetworks = scannedNetworks.map { $0.markingCurrent($0.id == network.id) }
        }
        // The header reads the new connection; the list is already right, so
        // there is nothing to rescan.
        networkMonitor.publishCurrent(force: true)
    }

    func submitPassword(_ password: String, for network: QuickStatusNetworkItem) {
        guard !password.isEmpty else { return }
        join(network: network, password: password)
    }

    func cancelJoin() {
        if case .joining = wifiJoin { return }
        setJoin(.idle)
    }

    private func setJoin(_ state: QuickStatusWiFiJoinState) {
        guard wifiJoin != state else { return }
        QuickStatusMotion.animate { wifiJoin = state }
    }

    private func join(network: QuickStatusNetworkItem, password: String?) {
        let expectedJoin = QuickStatusWiFiJoinState.joining(id: network.id, ssid: network.ssid, withPassword: password != nil)
        setJoin(expectedJoin)
        networkMonitor.join(networkID: network.id, ssid: network.ssid, ssidData: network.ssidData,
                            password: password) { [weak self] outcome in
            MainActor.assumeIsolated {
                guard let self, self.wifiJoin.networkID == network.id else { return }
                switch outcome {
                case .joined:
                    self.finishJoined(network)
                case .needsPassword(let wrong):
                    // The join may have landed even if it could not be confirmed
                    // (macOS redacts network names without Location access):
                    // never ask for a password for the network we are already on.
                    if self.isConnected(to: network) {
                        self.finishJoined(network)
                    } else {
                        self.networkMonitor.publishCurrent(force: true)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                            guard let self, self.wifiJoin == expectedJoin
                                    || self.isConnected(to: network) else { return }
                            if self.isConnected(to: network) {
                                self.finishJoined(network)
                            } else {
                                self.setJoin(.askingPassword(id: network.id, ssid: network.ssid, wrongPassword: wrong))
                            }
                        }
                    }
                case .failed(let message):
                    self.setJoin(.failed(id: network.id, ssid: network.ssid, message: message))
                }
            }
        }
    }

    // MARK: - Permissions

    func requestBluetoothPermission() {
        BluetoothPermissionAccess.shared.request { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .needsSettings:
                    BluetoothPermissionAccess.shared.openSettings()
                case .granted:
                    self?.refreshBluetooth()
                default:
                    break
                }
            }
        }
    }

    func requestLocationPermission() {
        LocationPermissionAccess.shared.request { result in
            if case .needsSettings = result {
                LocationPermissionAccess.shared.openSettings()
            }
            // `.granted` is handled by the authorization observer in `start()`.
        }
    }

    func openSystemSettings(_ pane: QuickStatusSystemSettingsPane) {
        guard let url = URL(string: pane.urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - AirPods Listening Mode

    private static func addressKey(_ id: String) -> String {
        String(id.filter(\.isHexDigit)).uppercased()
    }

    /// The listening-mode control for a connected device, when it has one.
    func listeningMode(for device: QuickStatusBluetoothDevice) -> QuickStatusListeningModeState? {
        guard device.isConnected else { return nil }
        return listeningModes[Self.addressKey(device.id)]
    }

    func listeningModeTarget(for device: QuickStatusBluetoothDevice) -> QuickStatusListeningMode? {
        listeningModeTargets[Self.addressKey(device.id)]
    }

    func setListeningMode(_ mode: QuickStatusListeningMode, for device: QuickStatusBluetoothDevice) {
        let key = Self.addressKey(device.id)
        guard listeningModeTargets[key] == nil,
              let state = listeningModes[key], state.current != mode else { return }
        listeningModeTargets[key] = mode
        listeningModeMonitor.setMode(mode, address: key) { [weak self] _ in
            MainActor.assumeIsolated {
                // The monitor republishes the confirmed (or unchanged) mode.
                self?.listeningModeTargets[key] = nil
            }
        }
    }

    // MARK: - Bluetooth Presentation

    /// Paired devices, with the battery level of a matching nearby beacon folded
    /// in when the profiler did not report one (AirPods in their case, for
    /// example). Each accessory appears once, as its Bluetooth device.
    var displayedBluetoothDevices: [QuickStatusBluetoothDevice] {
        let beacons = nearbyAppleDevices
        guard !beacons.isEmpty else { return bluetoothDevices }
        return bluetoothDevices.map { device in
            guard device.battery?.hasAnyLevel != true,
                  let beacon = matchingBeacon(for: device, in: beacons) else { return device }
            return QuickStatusBluetoothDevice(
                id: device.id, name: device.name, isConnected: device.isConnected,
                isInputDevice: device.isInputDevice, isAirPods: device.isAirPods,
                symbolName: device.symbolName,
                battery: QuickStatusBluetoothBattery(main: beacon.batteryPercent)
            )
        }
    }

    /// Nearby beacons that are not one of the paired devices above.
    var displayedNearbyDevices: [QuickStatusNearbyAppleDevice] {
        nearbyAppleDevices.filter { beacon in
            !bluetoothDevices.contains { matchingBeacon(for: $0, in: [beacon]) != nil }
        }
    }

    private func matchingBeacon(for device: QuickStatusBluetoothDevice,
                                in beacons: [QuickStatusNearbyAppleDevice]) -> QuickStatusNearbyAppleDevice? {
        let name = Self.normalizedName(device.name)
        return beacons.first { Self.normalizedName($0.name) == name }
    }

    private static func normalizedName(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Wi-Fi Grouping Helpers

    /// The scanned networks with "current" taken from the live connection, not
    /// from the moment of the scan, so the list never contradicts the header.
    private var liveNetworks: [QuickStatusNetworkItem] {
        let wifi = iconState.wifi
        let current: String? = {
            switch wifi {
            case .connected, .hotspot, .temporary, .shared, .noInternet: return wifi.ssid
            default: return nil
            }
        }()
        let currentData: Data? = {
            switch wifi {
            case .connected, .hotspot, .temporary, .shared, .noInternet: return iconState.currentWiFiSSIDData
            default: return nil
            }
        }()
        guard wifi.isRadioOn else { return [] }
        // Without a readable SSID keep what the scan saw.
        let hasCurrentIdentity = (currentData != nil && !(currentData?.isEmpty ?? true))
            || (current != nil && !(current?.isEmpty ?? true))
        guard hasCurrentIdentity else {
            if case .notAssociated = wifi { return scannedNetworks.map { $0.markingCurrent(false) } }
            return scannedNetworks
        }
        var items = scannedNetworks.map { $0.markingCurrent($0.matches(ssid: current, ssidData: currentData)) }
        items.sort { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            let order = lhs.ssid.localizedCaseInsensitiveCompare(rhs.ssid)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }
        return items
    }

    var hotspotNetworks: [QuickStatusNetworkItem] {
        liveNetworks.filter(\.isHotspot)
    }

    var knownNetworks: [QuickStatusNetworkItem] {
        liveNetworks.filter { $0.isKnown && !$0.isHotspot }
    }

    var nearbyNetworks: [QuickStatusNetworkItem] {
        liveNetworks.filter { !$0.isKnown && !$0.isHotspot }
    }
}
