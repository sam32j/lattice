// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import AudioToolbox
import CoreAudio
import CoreBluetooth
import CoreWLAN
import Foundation
import IOBluetooth
import IOKit
import IOKit.ps
import Network
import os

// MARK: - Dynamic PowerUI Charge-to-Full Bridge

/// Dynamically loads Apple's PowerUI smart-charging client on macOS 26.4+ Apple Silicon
/// without static private framework linkage. Never runs on unsupported OS/hardware.
enum QuickStatusPowerUIBridge {
    private static var loaded = false
    private static var clientClass: AnyClass?

    private static func ensureLoaded() -> AnyClass? {
        if loaded { return clientClass }
        loaded = true
        #if arch(arm64)
        let paths = [
            "/System/Library/PrivateFrameworks/PowerUI.framework/PowerUI",
            "/System/Library/PrivateFrameworks/PowerUI.framework/Versions/A/PowerUI",
        ]
        for path in paths {
            if dlopen(path, RTLD_LAZY) != nil,
               let cls = NSClassFromString("PowerUISmartChargeClient") {
                clientClass = cls
                return cls
            }
        }
        #endif
        return nil
    }

    private static func makeClient() -> NSObject? {
        guard let cls = ensureLoaded() else { return nil }
        let sel = NSSelectorFromString("initWithClientName:")
        guard let rawAlloc = (cls as? NSObject.Type)?.perform(NSSelectorFromString("alloc")) else {
            return nil
        }
        guard let alloc = rawAlloc.takeUnretainedValue() as? NSObject, alloc.responds(to: sel) else {
            rawAlloc.release()
            return nil
        }
        // `initWithClientName:` consumes the +1 ownership from `alloc` and returns a +1 object.
        return alloc.perform(sel, with: "io.github.sam32j.lattice.quickstatus")?.takeRetainedValue() as? NSObject
    }

    static func canOverrideChargeHold(battery: QuickStatusBatteryState) -> Bool {
        guard battery.isPresent, battery.isConnectedToPower, !battery.isCharging, !battery.isCharged,
              battery.percentage < 100 else {
            return false
        }
        return ensureLoaded() != nil
    }

    @discardableResult
    static func triggerChargeToFullNow() -> Bool {
        guard let client = makeClient() else { return false }
        let mclSel = NSSelectorFromString("temporarilyDisableMCL:")
        let obcSel = NSSelectorFromString("temporarilyEnableCharging:")
        typealias Fn = @convention(c) (AnyObject, Selector, AutoreleasingUnsafeMutablePointer<NSError?>?) -> ObjCBool

        if client.responds(to: mclSel) {
            let fn = unsafeBitCast(client.method(for: mclSel), to: Fn.self)
            var err: NSError?
            if fn(client, mclSel, &err).boolValue { return true }
        }
        if client.responds(to: obcSel) {
            let fn = unsafeBitCast(client.method(for: obcSel), to: Fn.self)
            var err: NSError?
            if fn(client, obcSel, &err).boolValue { return true }
        }
        return false
    }
}

// MARK: - Battery Monitor (Event-Driven)

final class QuickStatusBatteryMonitor {
    var onChange: ((QuickStatusBatteryState) -> Void)?
    private var runLoopSource: CFRunLoopSource?
    private var powerModeObserver: NSObjectProtocol?

    func start() {
        stop()
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<QuickStatusBatteryMonitor>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { monitor.publishCurrent() }
        }, context)?.takeRetainedValue() {
            runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        powerModeObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.publishCurrent()
        }
        publishCurrent()
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let obs = powerModeObserver {
            NotificationCenter.default.removeObserver(obs)
            powerModeObserver = nil
        }
    }

    func publishCurrent() {
        onChange?(Self.readCurrent())
    }

    static func readCurrent() -> QuickStatusBatteryState {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return QuickStatusBatteryState(
                percentage: 100, isPresent: false, isCharging: false, isCharged: true,
                isConnectedToPower: true, isLowPowerMode: lowPower
            )
        }

        let adapterWatts: Int? = {
            guard let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any],
                  let watts = details[kIOPSPowerAdapterWattsKey] as? Int, watts > 0 else {
                return nil
            }
            return watts
        }()

        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else {
                continue
            }
            let isPresent = (desc[kIOPSIsPresentKey] as? Bool) ?? true
            let current = (desc[kIOPSCurrentCapacityKey] as? Int) ?? 100
            let maxCap = max(1, (desc[kIOPSMaxCapacityKey] as? Int) ?? 100)
            let pct = min(100, max(0, Int((Double(current) / Double(maxCap) * 100.0).rounded())))
            let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let isCharged = (desc[kIOPSIsChargedKey] as? Bool) ?? false
            let powerSource = desc[kIOPSPowerSourceStateKey] as? String
            let isConnected = (powerSource == kIOPSACPowerValue)
            let rawToFull = desc[kIOPSTimeToFullChargeKey] as? Int
            let rawToEmpty = desc[kIOPSTimeToEmptyKey] as? Int
            let timeToFull = (rawToFull ?? -1) > 0 ? rawToFull : nil
            let timeToEmpty = (rawToEmpty ?? -1) > 0 ? rawToEmpty : nil
            let isHeld = isConnected && !isCharging && !isCharged && pct < 100

            var state = QuickStatusBatteryState(
                percentage: pct,
                isPresent: isPresent,
                isCharging: isCharging,
                isCharged: isCharged,
                isConnectedToPower: isConnected,
                isLowPowerMode: lowPower,
                timeToFullMinutes: timeToFull,
                timeToEmptyMinutes: timeToEmpty,
                adapterWatts: isConnected ? adapterWatts : nil,
                isHeldAtChargeLimit: isHeld,
                chargeLimitPercent: isHeld ? pct : nil,
                canChargeToFullNow: false
            )
            state.canChargeToFullNow = QuickStatusPowerUIBridge.canOverrideChargeHold(battery: state)
            return state
        }

        return QuickStatusBatteryState(
            percentage: 100, isPresent: false, isCharging: false, isCharged: true,
            isConnectedToPower: true, isLowPowerMode: lowPower, adapterWatts: adapterWatts
        )
    }

}

// MARK: - Smooth Linear Volume & Bluetooth Audio Output Monitor (Event-Driven)

final class QuickStatusVolumeMonitor {
    var onChange: ((QuickStatusVolumeState) -> Void)?
    private var observedDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var defaultDeviceListener: AudioObjectPropertyListenerBlock?
    private var volumeListener: AudioObjectPropertyListenerBlock?
    private var muteListener: AudioObjectPropertyListenerBlock?
    private var lastPublished: QuickStatusVolumeState?
    private let listenerQueue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.audio", qos: .userInteractive)

    /// All listener bookkeeping (`observedDeviceID` and the blocks) lives on
    /// `listenerQueue`, the same queue Core Audio calls the blocks on, so a
    /// device switch can never race a start/stop from the main thread.
    func start() {
        listenerQueue.sync { startOnQueue() }
    }

    func stop() {
        listenerQueue.sync { stopOnQueue() }
    }

    private func startOnQueue() {
        stopOnQueue()
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.rebindOutputDevice()
        }
        defaultDeviceListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, listenerQueue, block)
        rebindOutputDevice()
    }

    private func stopOnQueue() {
        unbindOutputDevice()
        if let block = defaultDeviceListener {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, listenerQueue, block)
            defaultDeviceListener = nil
        }
    }

    func publishCurrent() {
        listenerQueue.async { [weak self] in
            guard let self else { return }
            self.lastPublished = nil
            self.publishOnQueue()
        }
    }

    private func rebindOutputDevice() {
        unbindOutputDevice()
        let deviceID = Self.defaultOutputDeviceID()
        observedDeviceID = deviceID
        if deviceID != kAudioObjectUnknown {
            let volBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.publishOnQueue()
            }
            volumeListener = volBlock
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectAddPropertyListenerBlock(deviceID, &volAddr, listenerQueue, volBlock)

            var scalarAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectAddPropertyListenerBlock(deviceID, &scalarAddr, listenerQueue, volBlock)

            let mBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.publishOnQueue()
            }
            muteListener = mBlock
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectAddPropertyListenerBlock(deviceID, &muteAddr, listenerQueue, mBlock)
        }
        lastPublished = nil
        publishOnQueue()
    }

    /// Reads the device on `listenerQueue` and forwards only real changes, so a
    /// volume key held down (dozens of property callbacks a second) never floods
    /// the main thread with identical states.
    private func publishOnQueue() {
        let state = Self.readState(for: observedDeviceID)
        guard state != lastPublished else { return }
        lastPublished = state
        DispatchQueue.main.async { [weak self] in self?.onChange?(state) }
    }

    private func unbindOutputDevice() {
        let deviceID = observedDeviceID
        guard deviceID != kAudioObjectUnknown else { return }
        if let block = volumeListener {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &volAddr, listenerQueue, block)
            var scalarAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &scalarAddr, listenerQueue, block)
            volumeListener = nil
        }
        if let block = muteListener {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &muteAddr, listenerQueue, block)
            muteListener = nil
        }
        observedDeviceID = kAudioObjectUnknown
    }

    private static func defaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        return deviceID
    }

    private static func readState(for deviceID: AudioDeviceID) -> QuickStatusVolumeState {
        guard deviceID != kAudioObjectUnknown else {
            return QuickStatusVolumeState(scalar: nil, isMuted: false)
        }
        var scalar: Double?
        var fVal: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &volAddr),
           AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &size, &fVal) == noErr {
            scalar = Double(min(1, max(0, fVal)))
        } else {
            var scalarAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectHasProperty(deviceID, &scalarAddr),
               AudioObjectGetPropertyData(deviceID, &scalarAddr, 0, nil, &size, &fVal) == noErr {
                scalar = Double(min(1, max(0, fVal)))
            }
        }

        var isMuted = false
        var muteVal: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddr),
           AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
            isMuted = muteVal != 0
        }

        var nameRef: CFString?
        var nameSize = UInt32(MemoryLayout<CFString?>.size)
        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let deviceName: String? = withUnsafeMutablePointer(to: &nameRef) { ptr in
            if AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, ptr) == noErr,
               let str = ptr.pointee {
                return str as String
            }
            return nil
        }

        var transport: UInt32 = 0
        var tSize = UInt32(MemoryLayout<UInt32>.size)
        var tAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let isBT: Bool
        if AudioObjectGetPropertyData(deviceID, &tAddr, 0, nil, &tSize, &transport) == noErr {
            isBT = transport == kAudioDeviceTransportTypeBluetooth
                || transport == kAudioDeviceTransportTypeBluetoothLE
        } else {
            isBT = false
        }

        let symbol = isBT ? Self.bluetoothAudioSymbol(for: deviceName ?? "") : nil
        return QuickStatusVolumeState(
            scalar: scalar,
            isMuted: isMuted,
            deviceName: deviceName,
            isBluetoothAudioOutput: isBT,
            activeBluetoothSymbol: symbol
        )
    }

    static func bluetoothAudioSymbol(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpods.pro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("beats") { return "beats.headphones" }
        if lower.contains("homepod") { return "homepod" }
        if lower.contains("speaker") || lower.contains("jbl") || lower.contains("bose") || lower.contains("sonos") {
            return "hifispeaker"
        }
        return "headphones"
    }
}

// MARK: - Wi-Fi & Network Monitor (Event-Driven + On-Demand Scan)

final class QuickStatusNetworkMonitor: NSObject, CWEventDelegate {
    enum ScanResult: Equatable {
        case completed([QuickStatusNetworkItem])
        case stale
    }

    private struct PathAssociation {
        let ssidData: Data?
        let bssid: String?
    }

    var onChange: ((QuickStatusWiFiState, QuickStatusConnectionKind, Data?) -> Void)?
    /// `NWPathMonitor` cannot be restarted once cancelled, so each `start()`
    /// gets a fresh one.
    private var pathMonitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.network", qos: .utility)
    /// Scans block for seconds; they get their own queue so a scan never stalls
    /// path updates or state reads.
    private let scanQueue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.wifi-scan", qos: .utility)
    private let wifiClient = CWWiFiClient.shared()
    private var lastPath: NWPath?
    private var lastPathAssociation: PathAssociation?
    private var lastPublished: (QuickStatusWiFiState, QuickStatusConnectionKind, Data?)?
    private var readScheduled = false
    private var isMonitoring = false

    /// Scan bookkeeping, confined to the main thread.
    private var scanGeneration: UInt64 = 0
    private var inFlightScanGeneration: UInt64?
    private var scanWaitersByGeneration: [UInt64: [(ScanResult) -> Void]] = [:]
    private var lastScan: (date: Date, items: [QuickStatusNetworkItem])?
    /// A scan younger than this is reused as is; an older one is shown while a
    /// quiet rescan runs (the store keeps the old list until results differ).
    private static let scanReuseInterval: TimeInterval = 10
    /// The `CWNetwork` objects from the last accepted scan, keyed by
    /// raw-SSID-derived item ID, so a join associates with exactly the BSS the
    /// list showed. Confined to the main thread alongside `lastScan`.
    private var scannedNetworksByID: [String: CWNetwork] = [:]

    func start() {
        stop()
        isMonitoring = true
        wifiClient.delegate = self
        try? wifiClient.startMonitoringEvent(with: .ssidDidChange)
        try? wifiClient.startMonitoringEvent(with: .powerDidChange)
        try? wifiClient.startMonitoringEvent(with: .linkDidChange)
        // Link quality (RSSI) is deliberately not observed: it fires every few
        // seconds and the signal bars are refreshed by the fallback poll anyway.

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let iface = self.wifiClient.interface()
            self.lastPath = path
            self.lastPathAssociation = PathAssociation(ssidData: iface?.ssidData(), bssid: iface?.bssid())
            self.scheduleRead()
        }
        monitor.start(queue: monitorQueue)
        pathMonitor = monitor
        publishCurrent()
    }

    func stop() {
        guard isMonitoring else { return }
        isMonitoring = false
        try? wifiClient.stopMonitoringAllEvents()
        if wifiClient.delegate === self { wifiClient.delegate = nil }
        pathMonitor?.cancel()
        pathMonitor = nil
    }

    // A cached scan describes the old connection; drop it on any change.
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { connectionChanged() }
    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { connectionChanged() }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { connectionChanged() }

    private func connectionChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scanGeneration &+= 1
            self.lastScan = nil
        }
        publishCurrent()
    }

    /// Forgets the cached scan so the next `scanNetworks` scans again.
    func invalidateScan() {
        dispatchPrecondition(condition: .onQueue(.main))
        scanGeneration &+= 1
        lastScan = nil
    }

    func publishCurrent(force: Bool = false) {
        monitorQueue.async { [weak self] in
            if force { self?.lastPublished = nil }
            self?.scheduleRead()
        }
    }

    /// Coalesces bursts (a reconnect fires path + SSID + link events together)
    /// into one read, and forwards only states that actually changed.
    private func scheduleRead() {
        guard !readScheduled else { return }
        readScheduled = true
        monitorQueue.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.readScheduled = false
            let current = self.readCurrent()
            if let last = self.lastPublished, last.0 == current.0, last.1 == current.1, last.2 == current.2 { return }
            self.lastPublished = current
            DispatchQueue.main.async { self.onChange?(current.0, current.1, current.2) }
        }
    }

    private func readCurrent() -> (QuickStatusWiFiState, QuickStatusConnectionKind, Data?) {
        let path = lastPath
        let isSatisfied = path?.status == .satisfied
        let hasWired = path?.usesInterfaceType(.wiredEthernet) == true
        let hasWifiPath = path?.usesInterfaceType(.wifi) == true
        let isExpensiveWiFi = isSatisfied && hasWifiPath && (path?.isExpensive == true)

        let connection: QuickStatusConnectionKind
        if !isSatisfied && path != nil {
            connection = .offline
        } else if hasWired {
            connection = .ethernet
        } else if hasWifiPath {
            connection = .wifi
        } else if isSatisfied {
            connection = .other
        } else {
            connection = .unknown
        }

        guard let iface = wifiClient.interface() else {
            return (.unavailable, connection, nil)
        }
        guard iface.powerOn() else {
            return (.off, connection, nil)
        }
        let rssi = iface.rssiValue()
        let ssid = iface.ssid()
        let ssidData = iface.ssidData()
        let active = iface.bssid() != nil || ssid != nil || ssidData != nil
            || (iface.wlanChannel() != nil && iface.transmitRate() > 0)

        if !active {
            return (.notAssociated, connection, nil)
        }
        if let path, path.status != .satisfied, !hasWired {
            return (.noInternet(ssid: ssid), connection, ssidData)
        }
        if isExpensiveWiFi {
            return (.hotspot(ssid: ssid), connection, ssidData)
        }
        if let ssid, Self.looksLikeHotspot(ssid) {
            return (.hotspot(ssid: ssid), connection, ssidData)
        }
        let bars: Int
        switch rssi {
        case (-70)...: bars = 3
        case -78 ... -71: bars = 2
        case -88 ... -79: bars = 1
        default: bars = 0
        }
        let band: String? = {
            guard let ch = iface.wlanChannel() else { return nil }
            switch ch.channelBand {
            case .band2GHz: return "2.4 GHz"
            case .band5GHz: return "5 GHz"
            case .band6GHz: return "6 GHz"
            default: return nil
            }
        }()
        return (.connected(bars: bars, ssid: ssid, rssi: rssi, band: band), connection, ssidData)
    }

    func setWiFiPower(_ on: Bool, completion: @escaping () -> Void) {
        scanQueue.async { [weak self] in
            if let iface = self?.wifiClient.interface() {
                try? iface.setPower(on)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self?.invalidateScan()
                self?.publishCurrent(force: true)
                completion()
            }
        }
    }

    /// Scans on demand. Concurrent requests within the same connection generation
    /// share one scan, and a result younger than `scanReuseInterval` is reused
    /// unless `force` is set. Main thread only.
    func scanNetworks(force: Bool = false, completion: @escaping (ScanResult) -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        if !force, let lastScan, Date().timeIntervalSince(lastScan.date) < Self.scanReuseInterval {
            completion(.completed(lastScan.items))
            return
        }
        let generation = scanGeneration
        scanWaitersByGeneration[generation, default: []].append(completion)
        guard inFlightScanGeneration != generation else { return }
        inFlightScanGeneration = generation
        monitorQueue.async { [weak self] in
            guard let self else { return }
            let path = self.lastPath
            let association = self.lastPathAssociation
            self.scanQueue.async { [weak self] in
                guard let self else { return }
                let scan = self.performScan(path: path, pathAssociation: association)
                DispatchQueue.main.async {
                    if self.inFlightScanGeneration == generation {
                        self.inFlightScanGeneration = nil
                    }
                    // Only cache rows and commit the BSS lookup when no connection
                    // change invalidated this generation; stale waiters still fire
                    // so the store can clear its scanning indicator.
                    let isCurrent = self.scanGeneration == generation
                    if isCurrent {
                        self.lastScan = scan.items.isEmpty ? nil : (Date(), scan.items)
                        self.scannedNetworksByID = scan.networksByID
                    }
                    let result: ScanResult = isCurrent ? .completed(scan.items) : .stale
                    let waiters = self.scanWaitersByGeneration.removeValue(forKey: generation) ?? []
                    waiters.forEach { $0(result) }
                }
            }
        }
    }

    private static func matchesAssociation(_ association: PathAssociation?,
                                           ssidData: Data?,
                                           bssid: String?) -> Bool {
        guard let association, let ssidData, !ssidData.isEmpty,
              let pathSSIDData = association.ssidData, pathSSIDData == ssidData else {
            return false
        }
        if let bssid, !bssid.isEmpty, let pathBSSID = association.bssid, !pathBSSID.isEmpty {
            return bssid.caseInsensitiveCompare(pathBSSID) == .orderedSame
        }
        return true
    }

    private static func sameSSID(_ lhsSSID: String?, _ lhsData: Data?,
                                 _ rhsSSID: String?, _ rhsData: Data?) -> Bool {
        if let lhsData, !lhsData.isEmpty, let rhsData, !rhsData.isEmpty {
            return lhsData == rhsData
        }
        guard let lhsSSID, !lhsSSID.isEmpty, let rhsSSID, !rhsSSID.isEmpty else { return false }
        return lhsSSID == rhsSSID
    }

    private func performScan(path: NWPath?, pathAssociation: PathAssociation?)
        -> (items: [QuickStatusNetworkItem], networksByID: [String: CWNetwork]) {
        guard let iface = wifiClient.interface(), iface.powerOn() else { return ([], [:]) }
        let currentSSID = iface.ssid()
        let currentSSIDData = iface.ssidData()
        let currentBSSID = iface.bssid()
        let currentIsHotspot = path?.isExpensive == true
            && path?.usesInterfaceType(.wifi) == true
            && Self.matchesAssociation(pathAssociation, ssidData: currentSSIDData, bssid: currentBSSID)
        let profiles = iface.configuration()?.networkProfiles.array as? [CWNetworkProfile] ?? []
        let knownSSIDData: Set<Data> = Set(profiles.compactMap(\.ssidData).filter { !$0.isEmpty })
        let knownSSIDs: Set<String> = knownSSIDData.isEmpty
            ? Self.preferredNetworksFromNetworksetup(interface: iface.interfaceName)
            : []
        var itemsByID: [String: QuickStatusNetworkItem] = [:]
        var networksByID: [String: CWNetwork] = [:]
        if let networks = try? iface.scanForNetworks(withName: nil) {
            for net in networks {
                guard let ssid = net.ssid, !ssid.isEmpty else { continue }
                let ssidData = net.ssidData
                let itemID = QuickStatusNetworkItem.identity(ssid: ssid, ssidData: ssidData)
                let rssi = net.rssiValue
                if let existing = itemsByID[itemID], existing.rssi >= rssi { continue }
                let isCurrent = Self.sameSSID(ssid, ssidData, currentSSID, currentSSIDData)
                let isKnown: Bool = {
                    if !knownSSIDData.isEmpty {
                        return ssidData.map { knownSSIDData.contains($0) } ?? false
                    }
                    return knownSSIDs.contains(ssid)
                }()
                networksByID[itemID] = net
                itemsByID[itemID] = QuickStatusNetworkItem(
                    id: itemID,
                    ssid: ssid,
                    ssidData: ssidData,
                    rssi: rssi,
                    isCurrent: isCurrent,
                    isSecured: !net.supportsSecurity(.none),
                    isEnterprise: Self.isEnterprise(net),
                    isKnown: isKnown || isCurrent,
                    isHotspot: (isCurrent && currentIsHotspot) || Self.looksLikeHotspot(ssid)
                )
            }
        }
        // Only synthesize a current row when no scanned row is already marked
        // current (e.g., if `ssid()` returned a name while `ssidData()` returned
        // nil, a scanned row with bytes may already be matched by name).
        if let currentSSID, !currentSSID.isEmpty, !itemsByID.values.contains(where: \.isCurrent) {
            let currentID = QuickStatusNetworkItem.identity(ssid: currentSSID, ssidData: currentSSIDData)
            if itemsByID[currentID] == nil {
                itemsByID[currentID] = QuickStatusNetworkItem(
                    id: currentID,
                    ssid: currentSSID,
                    ssidData: currentSSIDData,
                    rssi: iface.rssiValue(),
                    isCurrent: true,
                    isSecured: true,
                    isEnterprise: false,
                    isKnown: true,
                    isHotspot: currentIsHotspot || Self.looksLikeHotspot(currentSSID)
                )
            }
        }
        let sorted = itemsByID.values.sorted { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            let order = lhs.ssid.localizedCaseInsensitiveCompare(rhs.ssid)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }
        return (sorted, networksByID)
    }

    // MARK: - Joining

    enum JoinOutcome: Equatable {
        case joined
        /// The network needs a password (none given, or the given one failed).
        case needsPassword(wrongPassword: Bool)
        case failed(String)
    }

    /// Joins the selected network from the last accepted scan. With a nil
    /// password a known network uses the credential macOS already stores for
    /// it; a secured network without one reports `.needsPassword` so the panel
    /// can ask inline. Main thread only.
    func join(networkID: String, ssid: String, ssidData: Data?, password: String?,
              completion: @escaping (JoinOutcome) -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        let strings = FeatureStrings.quickStatus(L10n.shared.language)
        let cachedNetwork = scannedNetworksByID[networkID]
        scanQueue.async { [weak self] in
            guard let self else { return }
            let outcome = self.performJoin(cachedNetwork: cachedNetwork, ssid: ssid, ssidData: ssidData,
                                           password: password, strings: strings)
            DispatchQueue.main.async {
                if outcome == .joined { self.invalidateScan() }
                self.publishCurrent(force: true)
                completion(outcome)
            }
        }
    }

    private static let joinLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "lattice",
                                        category: "QuickStatusWiFi")

    private func performJoin(cachedNetwork: CWNetwork?, ssid: String, ssidData: Data?,
                             password: String?, strings: QuickStatusStrings) -> JoinOutcome {
        guard let iface = wifiClient.interface(), iface.powerOn() else {
            return .failed(strings.wifiIsOff)
        }
        if Self.sameSSID(ssid, ssidData, iface.ssid(), iface.ssidData()) { return .joined }
        var network = cachedNetwork
        if network == nil {
            // The cached scan may be gone (Wi-Fi was toggled); look it up directly
            // by raw SSID bytes when available so byte-distinct SSIDs stay distinct.
            if let ssidData, !ssidData.isEmpty {
                network = (try? iface.scanForNetworks(withSSID: ssidData))?.first { $0.ssidData == ssidData }
            } else {
                network = (try? iface.scanForNetworks(withName: ssid))?.first { $0.ssid == ssid }
            }
        }
        guard let network else {
            return .failed(String(format: strings.networkOutOfRangeFormat, ssid))
        }
        let typed = password.flatMap { $0.isEmpty ? nil : $0 }

        // Open networks and user-entered passwords use CoreWLAN's credential API
        // directly so passwords are never exposed in subprocess arguments.
        if network.supportsSecurity(.none) || typed != nil {
            var joinError: Error?
            do { try iface.associate(to: network, password: typed) } catch { joinError = error }
            if Self.waitForAssociation(ssid: ssid, ssidData: ssidData ?? network.ssidData,
                                       network: network, interface: iface,
                                       timeout: joinError == nil ? 10 : 4) {
                return .joined
            }
            if typed != nil, let joinError, Self.isCredentialRejection(joinError) {
                return .needsPassword(wrongPassword: true)
            }
            return .failed(joinError?.localizedDescription ?? String(format: strings.networkOutOfRangeFormat, ssid))
        }

        // Known secured networks without an inline password use `networksetup`
        // with no password argument so macOS uses the saved keychain credential.
        guard let name = iface.interfaceName else { return .needsPassword(wrongPassword: false) }
        let result = Shell.run("/usr/sbin/networksetup", ["-setairportnetwork", name, ssid], timeout: 45)
        // It exits 0 even on failure and reports problems in its output
        // ("Could not find network …", "Failed to join network … Error: …").
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = output.lowercased()
        if lower.contains("could not find") {
            return .failed(String(format: strings.networkOutOfRangeFormat, ssid))
        }
        let timedOut = result.status == -1 || lower.contains("timed out") || lower.contains("timeout")
        let reportedFailure = result.status != 0 || lower.contains("failed") || lower.contains("error")
        if reportedFailure {
            Self.joinLog.notice("networksetup join reported: \(output, privacy: .public) (status \(result.status, privacy: .public))")
        }

        // The join can report an error (typically a timeout) and still complete
        // a moment later. Only where the interface actually lands decides.
        if Self.waitForAssociation(ssid: ssid, ssidData: ssidData ?? network.ssidData,
                                   network: network, interface: iface,
                                   timeout: reportedFailure ? 4 : 10) {
            return .joined
        }
        if timedOut {
            return .failed(output.isEmpty ? String(format: strings.networkOutOfRangeFormat, ssid) : output)
        }
        return .needsPassword(wrongPassword: false)
    }

    private static func isCredentialRejection(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == CWErrorDomain {
            switch ns.code {
            case CWErr.cwInvalidParameterErr.rawValue,
                 CWErr.cwChallengeFailureErr.rawValue,
                 CWErr.cwInvalidPMKErr.rawValue,
                 CWErr.cweapolErr.rawValue:
                return true
            case CWErr.cwTimeoutErr.rawValue,
                 CWErr.cwSupplicantTimeoutErr.rawValue:
                return false
            default:
                break
            }
        }
        let lower = ns.localizedDescription.lowercased()
        return lower.contains("password") || lower.contains("passphrase")
            || lower.contains("authentication") || lower.contains("credential")
    }

    /// Waits until the interface is confirmed to be associated with the target
    /// network by raw SSID bytes, SSID string, or BSSID. Never accepts link state + channel alone.
    private static func waitForAssociation(ssid: String, ssidData: Data?, network: CWNetwork,
                                           interface iface: CWInterface, timeout: TimeInterval) -> Bool {
        let targetBSSID = network.bssid?.lowercased()
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let currentData = iface.ssidData()
            let currentSSID = iface.ssid()
            if (currentData != nil && !(currentData?.isEmpty ?? true)) || (currentSSID != nil && !(currentSSID?.isEmpty ?? true)) {
                if Self.sameSSID(ssid, ssidData, currentSSID, currentData) { return true }
            } else if let targetBSSID, !targetBSSID.isEmpty,
                      let currentBSSID = iface.bssid()?.lowercased(),
                      currentBSSID == targetBSSID {
                return true
            }
            Thread.sleep(forTimeInterval: 0.25)
        } while Date() < deadline
        return false
    }

    /// Preferred (known) networks as `networksetup` lists them; used when
    /// CoreWLAN does not expose the interface configuration.
    private static func preferredNetworksFromNetworksetup(interface name: String?) -> Set<String> {
        guard let name else { return [] }
        let result = Shell.run("/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", name], timeout: 5)
        guard result.status == 0 else { return [] }
        return Set(result.output.split(separator: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty })
    }

    private static func isEnterprise(_ network: CWNetwork) -> Bool {
        let enterprise: [CWSecurity] = [.enterprise, .wpaEnterprise, .wpaEnterpriseMixed,
                                        .wpa2Enterprise, .wpa3Enterprise]
        let personal: [CWSecurity] = [.personal, .wpaPersonal, .wpaPersonalMixed,
                                      .wpa2Personal, .wpa3Personal, .wpa3Transition, .dynamicWEP, .WEP]
        return enterprise.contains { network.supportsSecurity($0) }
            && !personal.contains { network.supportsSecurity($0) }
    }

    private static func looksLikeHotspot(_ ssid: String) -> Bool {
        let lower = ssid.lowercased()
        return lower.contains("iphone") || lower.contains("ipad") || lower.contains("hotspot")
    }
}

// MARK: - Bluetooth & Accessory Battery Monitor (System Profiler + IOKit Accessory Power Sources)

final class QuickStatusBluetoothMonitor: NSObject, CBCentralManagerDelegate {
    var onDevicesChange: ((Bool, [QuickStatusBluetoothDevice]) -> Void)?
    var onNearbyAppleChange: (([QuickStatusNearbyAppleDevice]) -> Void)?

    /// `system_profiler` costs a second or more of CPU, so a refresh reuses a
    /// result this young unless the caller forces it (and even then never runs
    /// it more often than `minimumForcedInterval`).
    private static let profilerReuseInterval: TimeInterval = 20
    private static let minimumForcedInterval: TimeInterval = 2
    /// A nearby scan stops by itself after this long; the panel restarts it.
    private static let nearbyScanDuration: TimeInterval = 15
    private static let nearbyPublishInterval: TimeInterval = 1
    private static let nearbyExpiry: TimeInterval = 120

    private var centralManager: CBCentralManager?
    private var wantsNearbyScan = false
    private var nearbyStopWork: DispatchWorkItem?
    private var nearbyExpiryWork: DispatchWorkItem?
    private var nearbyByID: [UUID: QuickStatusNearbyAppleDevice] = [:]
    private var lastNearbyPublish: [QuickStatusNearbyAppleDevice] = []
    private var lastNearbyPublishDate = Date.distantPast
    private var nearbyPublishScheduled = false

    /// Separate queues: Core Bluetooth callbacks, the slow `system_profiler`
    /// read, and connection changes (`openConnection` can block for seconds)
    /// must never wait on one another.
    private let scanQueue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.ble", qos: .utility)
    private let readQueue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.bluetooth", qos: .utility)
    private let controlQueue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.bluetooth-control",
                                             qos: .userInitiated)

    // `readQueue` state.
    private var isRefreshInFlight = false
    private var pendingForce: Bool?
    private var lastProfilerRead: Date?
    /// Last successful `system_profiler` snapshot; never overwritten by fallback.
    private var lastProfilerDevices: [QuickStatusBluetoothDevice]?
    /// Last successful profiler battery readings keyed by normalized address.
    /// Reused on profiler failure only for devices live IOBluetooth still reports
    /// as connected, and cleared on disconnect.
    private var lastProfilerBatteries: [String: QuickStatusBluetoothBattery] = [:]
    private var lastPowerOn: Bool?

    func refreshDevices(force: Bool = false) {
        readQueue.async { [weak self] in self?.refreshOnQueue(force: force) }
    }

    private func refreshOnQueue(force: Bool) {
        if isRefreshInFlight {
            pendingForce = (pendingForce ?? false) || force
            return
        }
        isRefreshInFlight = true
        defer {
            isRefreshInFlight = false
            if let pending = pendingForce {
                pendingForce = nil
                readQueue.async { [weak self] in self?.refreshOnQueue(force: pending) }
            }
        }

        let powerOn = IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
        guard powerOn else {
            lastProfilerDevices = nil
            lastProfilerBatteries = [:]
            publishDevices(powerOn: false, devices: [])
            return
        }

        let accessoryBatteries = Self.readAccessoryPowerSources()
        let age = lastProfilerRead.map { Date().timeIntervalSince($0) } ?? .infinity
        let profilerDue = force ? age >= Self.minimumForcedInterval : age >= Self.profilerReuseInterval

        var devices: [QuickStatusBluetoothDevice]?
        if profilerDue {
            lastProfilerRead = Date()
            if let json = Self.runSystemProfilerBluetooth(),
               let parsed = Self.parseSystemProfilerDevices(json: json, accessoryBatteries: accessoryBatteries) {
                lastProfilerDevices = parsed
                var snapshot: [String: QuickStatusBluetoothBattery] = [:]
                for dev in parsed where dev.isConnected {
                    if let bat = dev.battery, bat.hasAnyLevel {
                        snapshot[Self.normalizedAddress(dev.id)] = bat
                    }
                }
                lastProfilerBatteries = snapshot
                devices = parsed
            }
        } else if let cached = lastProfilerDevices {
            // Between profiler reads, refresh the cheap parts: connection state
            // from IOBluetooth and battery levels from IOKit.
            devices = Self.refreshed(cached,
                                     accessoryBatteries: accessoryBatteries,
                                     savedBatteries: &lastProfilerBatteries)
        }
        let output = devices ?? Self.fallbackIOBluetoothDevices(
            accessoryBatteries: accessoryBatteries,
            savedBatteries: &lastProfilerBatteries
        )
        publishDevices(powerOn: true, devices: output)
    }

    private func publishDevices(powerOn: Bool, devices: [QuickStatusBluetoothDevice]) {
        guard powerOn != lastPowerOn || devices != lastPublishedDevices else { return }
        lastPowerOn = powerOn
        lastPublishedDevices = devices
        DispatchQueue.main.async { [weak self] in self?.onDevicesChange?(powerOn, devices) }
    }
    private var lastPublishedDevices: [QuickStatusBluetoothDevice]?

    func setBluetoothPower(_ on: Bool, completion: @escaping () -> Void) {
        controlQueue.async { [weak self] in
            if let handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY),
               let sym = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState") {
                typealias SetPowerFn = @convention(c) (Int32) -> Void
                unsafeBitCast(sym, to: SetPowerFn.self)(on ? 1 : 0)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self?.refreshDevices(force: true)
                completion()
            }
        }
    }

    func toggleConnection(address: String, completion: @escaping () -> Void) {
        controlQueue.async { [weak self] in
            let targetKey = Self.normalizedAddress(address)
            if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice],
               let dev = paired.first(where: { Self.normalizedAddress($0.addressString ?? "") == targetKey }) {
                if dev.isConnected() {
                    dev.closeConnection()
                } else {
                    dev.openConnection()
                }
            }
            DispatchQueue.main.async {
                self?.refreshDevices()
                completion()
            }
        }
    }

    // MARK: - Nearby Apple Device Battery (bounded BLE scan)

    /// Starts a short, bounded BLE scan for nearby Apple devices' battery
    /// advertisements. Duplicates are not requested, results are coalesced to
    /// at most one publish a second, and the scan stops itself.
    func startNearbyBLEScanIfAuthorized() {
        guard CBManager.authorization == .allowedAlways else { return }
        scanQueue.async { [weak self] in
            guard let self else { return }
            self.wantsNearbyScan = true
            if self.centralManager == nil {
                self.centralManager = CBCentralManager(
                    delegate: self,
                    queue: self.scanQueue,
                    options: [CBCentralManagerOptionShowPowerAlertKey: false]
                )
            } else {
                self.beginScanIfPossible()
            }
        }
    }

    func stopNearbyBLEScan() {
        scanQueue.async { [weak self] in
            guard let self else { return }
            self.wantsNearbyScan = false
            self.nearbyStopWork?.cancel()
            self.nearbyStopWork = nil
            if self.centralManager?.isScanning == true { self.centralManager?.stopScan() }
        }
    }

    private func beginScanIfPossible() {
        pruneAndPublishNearby()
        guard wantsNearbyScan, let central = centralManager, central.state == .poweredOn else { return }
        if !central.isScanning {
            central.scanForPeripherals(withServices: nil,
                                       options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        }
        nearbyStopWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.wantsNearbyScan = false
            if self.centralManager?.isScanning == true { self.centralManager?.stopScan() }
        }
        nearbyStopWork = work
        scanQueue.asyncAfter(deadline: .now() + Self.nearbyScanDuration, execute: work)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            beginScanIfPossible()
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        // Cheapest checks first: most advertisements are not Apple battery beacons.
        guard let mfg = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
              mfg.count >= 9 else { return }
        let bytes = [UInt8](mfg.prefix(9))
        guard bytes[0] == 0x4C, bytes[1] == 0x00, bytes[2] == 0x07 else { return }
        guard let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String),
              !name.isEmpty else { return }
        let rawBattery = Int(bytes[6] & 0x7F)
        guard (1...100).contains(rawBattery) else { return }

        let symbol = nearbyByID[peripheral.identifier]?.symbolName
            ?? Self.symbolForDevice(name: name, minorType: nil, majorType: nil) ?? "iphone"
        nearbyByID[peripheral.identifier] = QuickStatusNearbyAppleDevice(
            id: peripheral.identifier,
            name: name,
            batteryPercent: rawBattery,
            symbolName: symbol,
            lastSeen: Date()
        )
        scheduleNearbyPublish()
    }

    private func scheduleNearbyPublish() {
        guard !nearbyPublishScheduled else { return }
        nearbyPublishScheduled = true
        let wait = max(0, Self.nearbyPublishInterval - Date().timeIntervalSince(lastNearbyPublishDate))
        scanQueue.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self else { return }
            self.nearbyPublishScheduled = false
            self.lastNearbyPublishDate = Date()
            self.pruneAndPublishNearby()
        }
    }

    private func pruneAndPublishNearby() {
        let now = Date()
        let cutoff = now.addingTimeInterval(-Self.nearbyExpiry)
        nearbyByID = nearbyByID.filter { $0.value.lastSeen >= cutoff }
        scheduleNextNearbyExpiry(now: now)
        let list = nearbyByID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        // `lastSeen` changes on every sighting; compare what the row shows.
        let visible = list.map { [$0.id.uuidString, $0.name, String($0.batteryPercent), $0.symbolName] }
        let previous = lastNearbyPublish.map { [$0.id.uuidString, $0.name, String($0.batteryPercent), $0.symbolName] }
        guard visible != previous else { return }
        lastNearbyPublish = list
        DispatchQueue.main.async { [weak self] in self?.onNearbyAppleChange?(list) }
    }

    private func scheduleNextNearbyExpiry(now: Date) {
        nearbyExpiryWork?.cancel()
        nearbyExpiryWork = nil
        guard let earliest = nearbyByID.values.map(\.lastSeen).min() else { return }
        let delay = max(0.5, earliest.addingTimeInterval(Self.nearbyExpiry).timeIntervalSince(now) + 0.1)
        let work = DispatchWorkItem { [weak self] in self?.pruneAndPublishNearby() }
        nearbyExpiryWork = work
        scanQueue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Bounded `system_profiler -json SPBluetoothDataType` Reader

    private static func runSystemProfilerBluetooth() -> Data? {
        // `BoundedProcessRunner` watches the child through its termination
        // handler instead of parking a blocking wait on the shared thread pool.
        let result = BoundedProcessRunner.run("/usr/sbin/system_profiler",
                                              ["-json", "-detailLevel", "basic", "SPBluetoothDataType"],
                                              timeout: 6,
                                              maxOutputBytes: 2 * 1024 * 1024)
        guard result.status == 0, !result.timedOut else { return nil }
        // stdout and stderr share the pipe; keep only the JSON object.
        let data = result.output
        guard let open = data.firstIndex(of: UInt8(ascii: "{")),
              let close = data.lastIndex(of: UInt8(ascii: "}")), open < close else { return nil }
        return data.subdata(in: open..<(close + 1))
    }

    /// Updates a cached profiler list with live connection state (IOBluetooth)
    /// and battery readings (IOKit), both cheap.
    private static func refreshed(
        _ cached: [QuickStatusBluetoothDevice],
        accessoryBatteries: AccessoryBatterySnapshot,
        savedBatteries: inout [String: QuickStatusBluetoothBattery]
    ) -> [QuickStatusBluetoothDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var connectedByAddress: [String: Bool] = [:]
        for dev in paired {
            connectedByAddress[normalizedAddress(dev.addressString ?? "")] = dev.isConnected()
        }
        var connectedNameCounts: [String: Int] = [:]
        for device in cached {
            let addrKey = normalizedAddress(device.id)
            let isConnected = connectedByAddress[addrKey] ?? device.isConnected
            if isConnected {
                connectedNameCounts[device.name.lowercased(), default: 0] += 1
            } else {
                savedBatteries.removeValue(forKey: addrKey)
            }
        }
        var updated = cached.map { device -> QuickStatusBluetoothDevice in
            let addrKey = normalizedAddress(device.id)
            let isConnected = connectedByAddress[addrKey] ?? device.isConnected
            var battery = isConnected ? savedBatteries[addrKey] : nil
            let uniqueName = connectedNameCounts[device.name.lowercased()] == 1
            if isConnected, let live = accessoryBatteries.reading(forAddress: addrKey,
                                                                  name: device.name,
                                                                  isNameUniqueAmongConnected: uniqueName) {
                var merged = battery ?? QuickStatusBluetoothBattery()
                merged.main = live.main ?? merged.main
                merged.left = live.left ?? merged.left
                merged.right = live.right ?? merged.right
                merged.caseLevel = live.caseLevel ?? merged.caseLevel
                merged.mainIsCharging = live.mainIsCharging
                merged.leftIsCharging = live.leftIsCharging
                merged.rightIsCharging = live.rightIsCharging
                merged.caseIsCharging = live.caseIsCharging
                battery = merged.hasAnyLevel ? merged : nil
            }
            return QuickStatusBluetoothDevice(
                id: device.id, name: device.name, isConnected: isConnected,
                isInputDevice: device.isInputDevice, isAirPods: device.isAirPods,
                symbolName: device.symbolName, battery: battery
            )
        }
        sortDevices(&updated)
        return updated
    }

    /// Collapses duplicate records of one accessory, then orders the list.
    ///
    /// While AirPods connect or disconnect (taken out of the ears, put in the
    /// case), `system_profiler` and IOBluetooth can briefly report the same
    /// accessory twice — under two addresses, or once connected and once not.
    /// Records with the same name and kind are one device: keep a single row,
    /// connected if any record is, with the richest battery reading.
    private static func sortDevices(_ devices: inout [QuickStatusBluetoothDevice]) {
        var order: [String] = []
        var merged: [String: QuickStatusBluetoothDevice] = [:]
        for device in devices {
            let key = deviceKey(device)
            guard let existing = merged[key] else {
                order.append(key)
                merged[key] = device
                continue
            }
            merged[key] = preferred(existing, device)
        }
        devices = order.compactMap { merged[$0] }
        devices.sort { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            let lhsHasBat = lhs.battery?.hasAnyLevel == true
            let rhsHasBat = rhs.battery?.hasAnyLevel == true
            if lhsHasBat != rhsHasBat { return lhsHasBat }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func deviceKey(_ device: QuickStatusBluetoothDevice) -> String {
        let address = canonicalAddress(device.id)
        if !address.isEmpty { return address }
        let name = device.name.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name + "|" + (device.symbolName ?? "")
    }

    private static func preferred(_ a: QuickStatusBluetoothDevice,
                                  _ b: QuickStatusBluetoothDevice) -> QuickStatusBluetoothDevice {
        let aBattery = a.battery?.hasAnyLevel == true
        let bBattery = b.battery?.hasAnyLevel == true
        let primary: QuickStatusBluetoothDevice
        if a.isConnected != b.isConnected {
            primary = a.isConnected ? a : b
        } else if aBattery != bBattery {
            primary = aBattery ? a : b
        } else {
            primary = a
        }
        let other = primary.id == a.id ? b : a
        let isConnected = a.isConnected || b.isConnected
        let battery = isConnected ? (primary.battery?.hasAnyLevel == true ? primary.battery : other.battery) : nil
        return QuickStatusBluetoothDevice(
            id: primary.id, name: primary.name, isConnected: isConnected,
            isInputDevice: primary.isInputDevice || other.isInputDevice,
            isAirPods: primary.isAirPods || other.isAirPods,
            symbolName: primary.symbolName ?? other.symbolName, battery: battery
        )
    }

    /// One spelling for every source: `system_profiler` writes `04:9D:…`,
    /// IOBluetooth `04-9d-…`. Row identity must not depend on which one ran.
    private static func canonicalAddress(_ address: String) -> String {
        let hex = normalizedAddress(address)
        guard hex.count == 12 else { return address.uppercased() }
        var pairs: [String] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            pairs.append(String(hex[index..<next]))
            index = next
        }
        return pairs.joined(separator: ":")
    }

    private struct AccessoryBatterySnapshot {
        var byAddress: [String: QuickStatusBluetoothBattery] = [:]
        var byName: [String: QuickStatusBluetoothBattery] = [:]
        var ambiguousNames: Set<String> = []
        /// Every reading by its name, whether or not IOKit gave it an address,
        /// and the names more than one accessory shares.
        var byAnyName: [String: (address: String, battery: QuickStatusBluetoothBattery)] = [:]
        var sharedNames: Set<String> = []

        func reading(forAddress address: String,
                     name: String,
                     isNameUniqueAmongConnected: Bool) -> QuickStatusBluetoothBattery? {
            if !address.isEmpty, let matched = byAddress[address] {
                return matched
            }
            let key = name.lowercased()
            guard isNameUniqueAmongConnected, !ambiguousNames.contains(key) else { return nil }
            return byName[key]
        }
    }

    /// A connected accessory's live battery, read from IOKit at once, by the
    /// name it connected with; nil until it reports one, or when another
    /// accessory shares the name. Earbuds report their lower bud, as the
    /// system does, then the whole set, then their case.
    static func accessoryBatteryPercent(named name: String) -> Int? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        let snapshot = readAccessoryPowerSources()
        let battery: QuickStatusBluetoothBattery?
        if snapshot.sharedNames.contains(key) || snapshot.ambiguousNames.contains(key) {
            battery = nil
        } else {
            battery = snapshot.byAnyName[key]?.battery ?? snapshot.byName[key]
        }
        guard let battery else { return nil }
        let buds = [battery.left, battery.right].compactMap { $0 }
        return buds.min() ?? battery.main ?? battery.caseLevel
    }

    private static func parseSystemProfilerDevices(
        json: Data,
        accessoryBatteries: AccessoryBatterySnapshot
    ) -> [QuickStatusBluetoothDevice]? {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let raw = root["SPBluetoothDataType"] else {
            return nil
        }
        let sections: [[String: Any]]
        if let list = raw as? [[String: Any]] { sections = list }
        else if let single = raw as? [String: Any] { sections = [single] }
        else { return nil }

        var connectedNameCounts: [String: Int] = [:]
        var seenConnectedAddresses = Set<String>()
        for section in sections {
            guard let entries = section["device_connected"] as? [[String: Any]] else { continue }
            for entry in entries {
                for (name, value) in entry {
                    guard let props = value as? [String: Any],
                          let address = props["device_address"] as? String,
                          !address.isEmpty, !name.isEmpty else { continue }
                    let addrKey = normalizedAddress(address)
                    if !addrKey.isEmpty, !seenConnectedAddresses.insert(addrKey).inserted { continue }
                    connectedNameCounts[name.lowercased(), default: 0] += 1
                }
            }
        }

        var devices: [QuickStatusBluetoothDevice] = []
        var seenAddresses = Set<String>()

        for section in sections {
            for (collectionKey, isConnected) in [("device_connected", true), ("device_not_connected", false)] {
                guard let entries = section[collectionKey] as? [[String: Any]] else { continue }
                for entry in entries {
                    for (name, value) in entry {
                        guard let props = value as? [String: Any],
                              let address = props["device_address"] as? String,
                              !address.isEmpty, !name.isEmpty else {
                            continue
                        }
                        // Exclude unpaired scan ghosts / non-Bluetooth entries (matching Status Trio's isGhost rule).
                        let minorType = (props["device_minorType"] as? String)
                            ?? (props["device_minorClassOfDevice_string"] as? String)
                        let majorType = (props["device_majorType"] as? String)
                            ?? (props["device_majorClassOfDevice_string"] as? String)
                        guard minorType != nil || isConnected else { continue }

                        let addrKey = normalizedAddress(address)
                        if !addrKey.isEmpty, !seenAddresses.insert(addrKey).inserted { continue }

                        var battery: QuickStatusBluetoothBattery? = nil
                        if isConnected {
                            let main = parsePercentage(props["device_batteryLevelMain"])
                                ?? parsePercentage(props["device_batteryLevel"])
                            let left = parsePercentage(props["device_batteryLevelLeft"])
                            let right = parsePercentage(props["device_batteryLevelRight"])
                            let caseLevel = parsePercentage(props["device_batteryLevelCase"])
                            var parsed = QuickStatusBluetoothBattery(
                                main: main,
                                left: left,
                                right: right,
                                caseLevel: caseLevel
                            )
                            // Merge live IOKit accessory readings by address, or by name only
                            // when unambiguous among both connected devices and IOKit sources.
                            let uniqueName = connectedNameCounts[name.lowercased()] == 1
                            if let acc = accessoryBatteries.reading(forAddress: addrKey,
                                                                    name: name,
                                                                    isNameUniqueAmongConnected: uniqueName) {
                                if parsed.main == nil { parsed.main = acc.main }
                                if parsed.left == nil { parsed.left = acc.left }
                                if parsed.right == nil { parsed.right = acc.right }
                                if parsed.caseLevel == nil { parsed.caseLevel = acc.caseLevel }
                                parsed.mainIsCharging = parsed.mainIsCharging || acc.mainIsCharging
                                parsed.leftIsCharging = parsed.leftIsCharging || acc.leftIsCharging
                                parsed.rightIsCharging = parsed.rightIsCharging || acc.rightIsCharging
                                parsed.caseIsCharging = parsed.caseIsCharging || acc.caseIsCharging
                            }
                            if parsed.hasAnyLevel { battery = parsed }
                        }

                        let lower = name.lowercased()
                        let minorLower = (minorType ?? "").lowercased()
                        let isAirPods = lower.contains("airpods")
                        let isInput = minorLower.contains("keyboard") || minorLower.contains("mouse")
                            || minorLower.contains("trackpad") || minorLower.contains("pointing")
                            || lower.contains("keyboard") || lower.contains("mouse") || lower.contains("trackpad")
                        let symbol = symbolForDevice(name: name, minorType: minorType, majorType: majorType)

                        devices.append(QuickStatusBluetoothDevice(
                            id: canonicalAddress(address),
                            name: name,
                            isConnected: isConnected,
                            isInputDevice: isInput,
                            isAirPods: isAirPods,
                            symbolName: symbol,
                            battery: battery
                        ))
                    }
                }
            }
        }

        // Connected devices first (with battery-reporting devices leading), then disconnected alphabetically.
        sortDevices(&devices)
        return devices
    }

    private static func fallbackIOBluetoothDevices(
        accessoryBatteries: AccessoryBatterySnapshot,
        savedBatteries: inout [String: QuickStatusBluetoothBattery]
    ) -> [QuickStatusBluetoothDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var connectedAddresses = Set<String>()
        var connectedNameCounts: [String: Int] = [:]
        for dev in paired {
            guard let name = dev.name, !name.isEmpty, let address = dev.addressString else { continue }
            if dev.isConnected() {
                connectedAddresses.insert(normalizedAddress(address))
                connectedNameCounts[name.lowercased(), default: 0] += 1
            }
        }
        // Drop saved profiler readings for devices that are no longer connected.
        savedBatteries = savedBatteries.filter { connectedAddresses.contains($0.key) }

        var mapped: [QuickStatusBluetoothDevice] = paired.compactMap { dev in
            guard let name = dev.name, !name.isEmpty, let address = dev.addressString else { return nil }
            let lower = name.lowercased()
            let isConnected = dev.isConnected()
            // Match the profiler path's ghost rule: a disconnected phone,
            // computer or unclassified record is not an accessory to show.
            let major = dev.deviceClassMajor
            if !isConnected, [0x00, 0x01, 0x02, 0x1F].contains(Int(major)) { return nil }
            let isAirPods = lower.contains("airpods")
            let isInput = lower.contains("keyboard") || lower.contains("mouse") || lower.contains("trackpad")
            let addrKey = normalizedAddress(address)
            var battery: QuickStatusBluetoothBattery? = nil
            if isConnected {
                let saved = savedBatteries[addrKey]
                let uniqueName = connectedNameCounts[lower] == 1
                let live = accessoryBatteries.reading(forAddress: addrKey,
                                                      name: name,
                                                      isNameUniqueAmongConnected: uniqueName)
                if let live {
                    var merged = saved ?? QuickStatusBluetoothBattery()
                    merged.main = live.main ?? merged.main
                    merged.left = live.left ?? merged.left
                    merged.right = live.right ?? merged.right
                    merged.caseLevel = live.caseLevel ?? merged.caseLevel
                    merged.mainIsCharging = live.mainIsCharging
                    merged.leftIsCharging = live.leftIsCharging
                    merged.rightIsCharging = live.rightIsCharging
                    merged.caseIsCharging = live.caseIsCharging
                    battery = merged.hasAnyLevel ? merged : nil
                } else {
                    battery = saved
                }
            }
            return QuickStatusBluetoothDevice(
                id: canonicalAddress(address),
                name: name,
                isConnected: isConnected,
                isInputDevice: isInput,
                isAirPods: isAirPods,
                symbolName: symbolForDevice(name: name, minorType: nil, majorType: nil),
                battery: battery
            )
        }
        sortDevices(&mapped)
        return mapped
    }

    // MARK: - Live Accessory Battery Reader (IOKit `IOPSCopyPowerSourcesByType`)

    private typealias CopyPowerSourcesByTypeFn = @convention(c) (Int32) -> Unmanaged<CFTypeRef>?
    private static let copyPowerSourcesByType: CopyPowerSourcesByTypeFn? = {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
              let sym = dlsym(handle, "IOPSCopyPowerSourcesByType") else {
            return nil
        }
        return unsafeBitCast(sym, to: CopyPowerSourcesByTypeFn.self)
    }()

    /// Reads live accessory battery dictionaries directly from IOKit (no subprocess).
    /// Matches by Bluetooth address when IOKit supplies one, and tracks ambiguous
    /// name-only entries so devices sharing a name never overwrite one another.
    private static func readAccessoryPowerSources() -> AccessoryBatterySnapshot {
        guard let fn = copyPowerSourcesByType,
              let snapshot = fn(0)?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return AccessoryBatterySnapshot()
        }

        var result = AccessoryBatterySnapshot()
        var nameGroupIDs: [String: String] = [:]
        var nameSeenParts: [String: Set<String>] = [:]

        for item in list {
            guard let doc = IOPSGetPowerSourceDescription(snapshot, item)?.takeUnretainedValue() as? [String: Any],
                  (doc["Type"] as? String) == "Accessory Source" else {
                continue
            }
            let parentGroup = (doc["Group Identifier"] as? String)
                ?? (doc["Accessory Identifier"] as? String)
                ?? (doc["Serial Number"] as? String)
            if let combined = doc["Combined Parts"] as? [[String: Any]] {
                let parentName = (doc["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                for part in combined {
                    let name = ((part["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? parentName
                    mergeAccessoryDoc(part, name: name, fallbackGroup: parentGroup,
                                      into: &result, nameGroupIDs: &nameGroupIDs, nameSeenParts: &nameSeenParts)
                }
            } else {
                let name = (doc["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                mergeAccessoryDoc(doc, name: name, fallbackGroup: parentGroup,
                                  into: &result, nameGroupIDs: &nameGroupIDs, nameSeenParts: &nameSeenParts)
            }
        }
        return result
    }

    private static func bluetoothAddress(in doc: [String: Any], fallbackGroup: String?) -> String? {
        let candidates = [
            doc["Accessory Identifier"] as? String,
            doc["Group Identifier"] as? String,
            fallbackGroup,
        ]
        for raw in candidates.compactMap({ $0 }) {
            let hex = normalizedAddress(raw)
            if hex.count == 12 { return hex }
        }
        return nil
    }

    private static func mergeAccessoryDoc(
        _ doc: [String: Any],
        name: String,
        fallbackGroup: String?,
        into snapshot: inout AccessoryBatterySnapshot,
        nameGroupIDs: inout [String: String],
        nameSeenParts: inout [String: Set<String>]
    ) {
        let pct: Int? = {
            guard let cur = doc["Current Capacity"] as? Int else { return nil }
            let maxCap = (doc["Max Capacity"] as? Int) ?? 100
            guard maxCap > 0, cur >= 0 else { return nil }
            let val = Int((Double(cur) / Double(maxCap) * 100.0).rounded())
            return (0...100).contains(val) ? val : nil
        }()
        let isCharging: Bool = {
            if let num = doc["Is Charging"] as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() {
                return num.boolValue
            }
            return false
        }()
        guard pct != nil || isCharging else { return }

        let part = (doc["Part Identifier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "main"
        func apply(to entry: inout QuickStatusBluetoothBattery) {
            switch part {
            case "left":
                if let pct { entry.left = pct }
                if isCharging { entry.leftIsCharging = true }
            case "right":
                if let pct { entry.right = pct }
                if isCharging { entry.rightIsCharging = true }
            case "case":
                if let pct { entry.caseLevel = pct }
                if isCharging { entry.caseIsCharging = true }
            default:
                if let pct { entry.main = pct }
                if isCharging { entry.mainIsCharging = true }
            }
        }

        if let address = bluetoothAddress(in: doc, fallbackGroup: fallbackGroup) {
            var entry = snapshot.byAddress[address] ?? QuickStatusBluetoothBattery()
            apply(to: &entry)
            snapshot.byAddress[address] = entry
            if !name.isEmpty {
                let key = name.lowercased()
                if let known = snapshot.byAnyName[key], known.address != address {
                    snapshot.sharedNames.insert(key)
                } else {
                    snapshot.byAnyName[key] = (address, entry)
                }
            }
            return
        }

        guard !name.isEmpty else { return }
        let key = name.lowercased()
        let sourceGroup = (doc["Group Identifier"] as? String)
            ?? (doc["Accessory Identifier"] as? String)
            ?? (doc["Serial Number"] as? String)
            ?? fallbackGroup
        if let sourceGroup, !sourceGroup.isEmpty {
            if let existingGroup = nameGroupIDs[key], existingGroup != sourceGroup {
                snapshot.ambiguousNames.insert(key)
                snapshot.byName.removeValue(forKey: key)
                return
            }
            nameGroupIDs[key] = sourceGroup
        } else if nameSeenParts[key]?.contains(part) == true {
            snapshot.ambiguousNames.insert(key)
            snapshot.byName.removeValue(forKey: key)
            return
        }
        guard !snapshot.ambiguousNames.contains(key) else { return }
        nameSeenParts[key, default: []].insert(part)
        var entry = snapshot.byName[key] ?? QuickStatusBluetoothBattery()
        apply(to: &entry)
        snapshot.byName[key] = entry
    }

    // MARK: - Device Symbol Mapping (Minor Type + Apple Model Refinement, nil = Bluetooth Rune)

    private static func symbolForDevice(name: String, minorType: String?, majorType: String?) -> String? {
        let lower = name.lowercased()
        let minor = (minorType ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
        let major = (majorType ?? "").lowercased().filter { $0.isLetter || $0.isNumber }

        // Specific Apple audio models first
        if lower.contains("airpods max") { return availableSymbol(["airpodsmax", "headphones"]) }
        if lower.contains("airpods pro") { return availableSymbol(["airpods.pro", "airpodspro", "airpods", "headphones"]) }
        if lower.contains("airpods") { return availableSymbol(["airpods", "headphones"]) }
        if lower.contains("beats") { return availableSymbol(["beats.headphones", "headphones"]) }
        if lower.contains("homepod") { return availableSymbol(["homepod", "hifispeaker"]) }

        // Specific Apple input peripherals
        if lower.contains("magic mouse") { return availableSymbol(["magicmouse", "computermouse"]) }
        if lower.contains("magic trackpad") { return availableSymbol(["magictrackpad", "rectangle.and.hand.point.up.left"]) }
        if lower.contains("magic keyboard") { return availableSymbol(["keyboard"]) }

        // Classify from Bluetooth minorType (authoritative from system_profiler)
        if minor.contains("trackpad") || minor.contains("touchpad") {
            return availableSymbol(["magictrackpad", "rectangle.and.hand.point.up.left"])
        }
        if minor.contains("mouse") || minor.contains("pointing") || minor.contains("trackball") {
            return availableSymbol(["computermouse"])
        }
        if minor.contains("keyboard") || minor.contains("keypad") { return "keyboard" }
        if minor.contains("gamepad") || minor.contains("gamecontroller") || minor.contains("joystick") || minor.contains("controller") {
            return "gamecontroller"
        }
        if minor.contains("speaker") || minor.contains("loudspeaker") || minor.contains("hifi") {
            return "hifispeaker"
        }
        if minor.contains("headphone") || minor.contains("headset") || minor.contains("earphone") || minor.contains("earbud") || minor.contains("audio") {
            return "headphones"
        }
        if minor.contains("watch") { return availableSymbol(["applewatch", "watch.analog"]) }
        if minor.contains("tablet") { return availableSymbol(["ipad.landscape", "ipad"]) }
        if minor.contains("phone") || minor.contains("cellular") {
            return lower.contains("iphone") ? "iphone" : availableSymbol(["smartphone", "iphone"])
        }
        if minor.contains("laptop") || minor.contains("notebook") { return "laptopcomputer" }
        if minor.contains("desktop") || minor.contains("workstation") { return "desktopcomputer" }

        // Fallback name/major heuristics
        if lower.contains("trackpad") { return availableSymbol(["magictrackpad", "rectangle.and.hand.point.up.left"]) }
        if lower.contains("mouse") { return "computermouse" }
        if lower.contains("keyboard") { return "keyboard" }
        if lower.contains("xbox") || lower.contains("controller") || lower.contains("dualsense") || lower.contains("gamepad") {
            return "gamecontroller"
        }
        if lower.contains("watch") { return "applewatch" }
        if lower.contains("iphone") { return "iphone" }
        if lower.contains("ipad") { return availableSymbol(["ipad.landscape", "ipad"]) }
        if lower.contains("speaker") || lower.contains("soundlink") || lower.contains("bose") || lower.contains("jbl") || lower.contains("sonos") {
            return "hifispeaker"
        }
        if lower.contains("headphone") || major.contains("audio") { return "headphones" }

        // Returning nil tells the row to draw the authentic Bluetooth rune (`NSImage.bluetoothTemplateName`).
        return nil
    }

    private static func availableSymbol(_ candidates: [String]) -> String? {
        candidates.first { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
    }

    private static func normalizedAddress(_ address: String) -> String {
        address.filter(\.isHexDigit).uppercased()
    }

    private static func parsePercentage(_ value: Any?) -> Int? {
        let number: Double
        switch value {
        case let n as NSNumber:
            number = n.doubleValue
        case let s as String:
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            let stripped = trimmed.hasSuffix("%") ? String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines) : trimmed
            guard let parsed = Double(stripped) else { return nil }
            number = parsed
        default:
            return nil
        }
        guard number.isFinite, (0...100).contains(number) else { return nil }
        return Int(number.rounded())
    }
}
