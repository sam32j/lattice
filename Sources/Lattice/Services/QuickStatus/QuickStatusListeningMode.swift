// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import CoreAudio
import Foundation

/// AirPods (and Beats) listening modes as the Bluetooth audio device reports
/// them through Core Audio.
enum QuickStatusListeningMode: UInt32, CaseIterable, Equatable, Hashable {
    case off = 1
    case noiseCancellation = 2
    case transparency = 3
    case adaptive = 4

    /// Left-to-right order, matching Control Center. Off is only shown while it
    /// is the active mode (its permission is a separate system setting).
    static let displayOrder: [QuickStatusListeningMode] = [.transparency, .adaptive, .noiseCancellation]

    /// The `lsms` support-mask bit (`off` has none).
    var supportBit: UInt32? {
        switch self {
        case .noiseCancellation: return 1 << 0
        case .transparency: return 1 << 1
        case .adaptive: return 1 << 2
        case .off: return nil
        }
    }

    /// Control Center's artwork names, with public fallbacks.
    var symbolCandidates: [String] {
        switch self {
        case .transparency: return ["person.open.fill", "person.wave.2.fill", "ear"]
        case .adaptive: return ["person.and.sparkles.fill", "sparkles", "wand.and.stars"]
        case .noiseCancellation: return ["person.closed.fill", "person.fill", "ear.trianglebadge.exclamationmark"]
        case .off: return ["nosign", "circle.slash"]
        }
    }
}

extension QuickStatusListeningModeStrings {
    func title(for mode: QuickStatusListeningMode) -> String {
        switch mode {
        case .off: return off
        case .noiseCancellation: return noiseCancellation
        case .transparency: return transparency
        case .adaptive: return adaptive
        }
    }

    func compactTitle(for mode: QuickStatusListeningMode) -> String {
        switch mode {
        case .off: return compactOff
        case .noiseCancellation: return compactNoiseCancellation
        case .transparency: return compactTransparency
        case .adaptive: return compactAdaptive
        }
    }
}

/// One controllable AirPods endpoint.
struct QuickStatusListeningModeState: Equatable {
    let audioDeviceID: AudioDeviceID
    /// Uppercase hex Bluetooth address (no separators), parsed from the Core
    /// Audio device UID (`04-9D-…:output`).
    let address: String
    let available: [QuickStatusListeningMode]
    let current: QuickStatusListeningMode?
}

/// Reads and switches AirPods listening modes through the Bluetooth audio
/// device's private Core Audio properties: `lstm` (current mode, settable) and
/// `lsms` (supported-mode mask) — the same ones Control Center drives. Every
/// access is runtime-gated: if a system update drops them, the control simply
/// does not appear. Changes made elsewhere (a press on the AirPods stem,
/// Control Center) arrive through property listeners.
final class QuickStatusListeningModeMonitor {
    var onChange: (([String: QuickStatusListeningModeState]) -> Void)?

    private static let modeSelector: AudioObjectPropertySelector = 0x6C73_746D // 'lstm'
    private static let supportSelector: AudioObjectPropertySelector = 0x6C73_6D73 // 'lsms'

    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.listening-mode",
                                      qos: .userInitiated)
    // `queue` state.
    private var isRunning = false
    private var hasPublishedSinceStart = false
    private var devicesListener: AudioObjectPropertyListenerBlock?
    private var modeListeners: [AudioDeviceID: AudioObjectPropertyListenerBlock] = [:]
    private var states: [String: QuickStatusListeningModeState] = [:]
    private var refreshScheduled = false

    func start() {
        queue.async { [weak self] in
            guard let self, !self.isRunning else { return }
            self.isRunning = true
            self.hasPublishedSinceStart = false
            self.registerDevicesListenerIfNeeded()
            self.refreshOnQueue()
        }
    }

    private func registerDevicesListenerIfNeeded() {
        guard devicesListener == nil else { return }
        var address = Self.systemDevicesAddress
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.scheduleRefresh() }
        if AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, block) == noErr {
            devicesListener = block
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self, self.isRunning else { return }
            self.isRunning = false
            self.hasPublishedSinceStart = false
            if let block = self.devicesListener {
                var address = Self.systemDevicesAddress
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, self.queue, block)
                self.devicesListener = nil
            }
            for (device, block) in self.modeListeners {
                var address = Self.address(Self.modeSelector)
                AudioObjectRemovePropertyListenerBlock(device, &address, self.queue, block)
            }
            self.modeListeners.removeAll()
            self.states.removeAll()
            DispatchQueue.main.async { [weak self] in self?.onChange?([:]) }
        }
    }

    func refresh() {
        queue.async { [weak self] in self?.refreshOnQueue() }
    }

    /// Switches the AirPods with `address` to `mode` and confirms it by reading
    /// the mode back (the setter's success only means the request was accepted).
    func setMode(_ mode: QuickStatusListeningMode, address: String, completion: @escaping (Bool) -> Void) {
        queue.async { [weak self] in
            guard let self, let state = self.states[address] else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let device = state.audioDeviceID
            var ok = false
            if Self.readUInt32(device, Self.modeSelector) == mode.rawValue {
                ok = true
            } else if Self.isSettable(device, Self.modeSelector),
                      Self.writeUInt32(device, Self.modeSelector, mode.rawValue) == noErr {
                for _ in 0..<24 {
                    Thread.sleep(forTimeInterval: 0.05)
                    if Self.readUInt32(device, Self.modeSelector) == mode.rawValue { ok = true; break }
                }
            }
            self.refreshOnQueue()
            DispatchQueue.main.async { completion(ok) }
        }
    }

    // MARK: - Discovery

    private func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        // Device-list changes come in bursts while AirPods connect.
        queue.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.refreshScheduled = false
            self?.refreshOnQueue()
        }
    }

    private func refreshOnQueue() {
        guard isRunning else { return }
        registerDevicesListenerIfNeeded()
        var next: [String: QuickStatusListeningModeState] = [:]
        var seenDevices = Set<AudioDeviceID>()

        for device in Self.allDevices() where Self.isBluetooth(device) {
            guard let uid = Self.deviceUID(device), uid.lowercased().hasSuffix(":output") else { continue }
            let address = String(uid.prefix { $0 != ":" }.filter(\.isHexDigit)).uppercased()
            guard address.count == 12,
                  let raw = Self.readUInt32(device, Self.modeSelector),
                  let mask = Self.readUInt32(device, Self.supportSelector),
                  Self.isSettable(device, Self.modeSelector) else { continue }

            let current = QuickStatusListeningMode(rawValue: raw)
            var available = QuickStatusListeningMode.displayOrder.filter { mode in
                mode.supportBit.map { mask & $0 != 0 } ?? false
            }
            if current == .off { available.insert(.off, at: 0) }
            guard available.count >= 2 else { continue }

            seenDevices.insert(device)
            next[address] = QuickStatusListeningModeState(audioDeviceID: device, address: address,
                                                          available: available, current: current)
            if modeListeners[device] == nil {
                var propertyAddress = Self.address(Self.modeSelector)
                let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.scheduleRefresh() }
                if AudioObjectAddPropertyListenerBlock(device, &propertyAddress, queue, block) == noErr {
                    modeListeners[device] = block
                }
            }
        }

        for (device, block) in modeListeners where !seenDevices.contains(device) {
            var propertyAddress = Self.address(Self.modeSelector)
            AudioObjectRemovePropertyListenerBlock(device, &propertyAddress, queue, block)
            modeListeners[device] = nil
        }

        guard !hasPublishedSinceStart || next != states else { return }
        hasPublishedSinceStart = true
        states = next
        DispatchQueue.main.async { [weak self] in self?.onChange?(next) }
    }

    // MARK: - Core Audio helpers

    private static var systemDevicesAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                   mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector,
                                   mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func allDevices() -> [AudioDeviceID] {
        var address = systemDevicesAddress
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devices) == noErr
        else { return [] }
        return devices
    }

    private static func isBluetooth(_ device: AudioDeviceID) -> Bool {
        var address = address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &transport) == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }

    private static func deviceUID(_ device: AudioDeviceID) -> String? {
        var address = address(kAudioDevicePropertyDeviceUID)
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr,
              let value = uid?.takeRetainedValue() else { return nil }
        return value as String
    }

    private static func readUInt32(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = address(selector)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr,
              size == UInt32(MemoryLayout<UInt32>.size) else { return nil }
        var value: UInt32 = 0
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func isSettable(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> Bool {
        var address = address(selector)
        var settable = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(device, &address, &settable) == noErr && settable.boolValue
    }

    private static func writeUInt32(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector,
                                    _ value: UInt32) -> OSStatus {
        var address = address(selector)
        var mutable = value
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &mutable)
    }
}

/// Resolves (and caches) listening-mode artwork: Control Center's private
/// symbols when available, public SF Symbols otherwise.
enum QuickStatusListeningModeSymbols {
    private static var cache: [QuickStatusListeningMode: NSImage] = [:]

    static func image(for mode: QuickStatusListeningMode) -> NSImage {
        if let cached = cache[mode] { return cached }
        var resolved: NSImage?
        for name in mode.symbolCandidates {
            if let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) {
                resolved = image
                break
            }
            let selector = NSSelectorFromString("imageWithPrivateSystemSymbolName:")
            if NSImage.responds(to: selector),
               let image = NSImage.perform(selector, with: name)?.takeUnretainedValue() as? NSImage {
                resolved = image
                break
            }
        }
        let image = resolved ?? NSImage()
        image.isTemplate = true
        cache[mode] = image
        return image
    }
}
