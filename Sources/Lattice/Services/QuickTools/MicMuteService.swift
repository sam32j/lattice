// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import AudioToolbox
import CoreAudio
import Foundation

/// Global microphone mute: saves each controllable input's pre-mute level,
/// engages Core Audio's mute switch and zeros input volume, and restores the
/// saved level on unmute (including across restarts or device reconnects).
final class MicMuteService: ObservableObject {
    static let shared = MicMuteService()

    struct Warning: Equatable {
        let message: String
    }

    @Published private(set) var isMuted = false
    @Published private(set) var warning: Warning?
    @Published private(set) var shortcutRegistrationFailed = false

    var hasUnconfirmedInputs: Bool { false }
    var controlSymbol: String { isMuted ? "mic.slash.fill" : "mic" }

    static let ownDeviceNames: Set<String> = [
        "Lattice Mixer", "Lattice AirPlay", "Lattice Island Levels", "Lattice Recorder"
    ]
    static let fallbackVolume: Double = 0.75

    private struct InputDevice {
        let id: AudioDeviceID
        let uid: String
    }

    private let hotkey = QuickToolHotkey(id: 12)
    private let halQueue = DispatchQueue(label: "io.github.sam32j.lattice.micmute.hal", qos: .userInitiated)
    private let stateLock = NSLock()
    private var wantsMute = UserDefaults.standard.bool(forKey: DefaultsKey.micMuteActive)
    private var inputVolumeLifetime = UUID()
    private var generation = 0
    private var installedSelectors: Set<AudioObjectPropertySelector> = []
    private var watchedDeviceAddresses: [(device: AudioDeviceID, address: AudioObjectPropertyAddress)] = []
    private var deviceListenerClient: UnsafeMutableRawPointer?
    private var reassertCounts: [AudioDeviceID: Int] = [:]

    private static let listenerSelectors: [AudioObjectPropertySelector] = [
        kAudioHardwarePropertyDefaultInputDevice,
        kAudioHardwarePropertyDevices
    ]

    private static let listenerCallback: AudioObjectPropertyListenerProc = { _, _, _, client in
        guard let client else { return noErr }
        let service = AudioListenerClients.owner(of: client) as? MicMuteService ?? MicMuteService.shared
        DispatchQueue.main.async { [weak service] in
            service?.currentInputDidChange()
        }
        return noErr
    }

    private static let deviceListenerCallback: AudioObjectPropertyListenerProc = { object, _, _, client in
        guard let client else { return noErr }
        let service = AudioListenerClients.owner(of: client) as? MicMuteService ?? MicMuteService.shared
        service.reassertMuteIfNeeded(for: object)
        return noErr
    }
    private var listenerClient: UnsafeMutableRawPointer?

    private init() {
        hotkey.onPress = { [weak self] in self?.toggle() }
    }

    // MARK: - Public API

    func toggle() {
        apply(muted: nil, announce: true)
    }

    func setMuted(_ muted: Bool) {
        if muted && !AppFeature.micMute.isAvailable { return }
        apply(muted: muted, announce: true)
    }

    func syncWithPreferences() {
        let available = AppFeature.micMute.isAvailable
        let enabled = available && UserDefaults.standard.bool(forKey: DefaultsKey.micMuteShortcutEnabled)
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.micMuteShortcut, fallback: .micMuteDefault)
        shortcutRegistrationFailed = !hotkey.sync(enabled: enabled, shortcut: shortcut,
                                                  storageKey: DefaultsKey.micMuteShortcut)

        if available {
            if stateLock.withLock({ wantsMute }) {
                apply(muted: true, announce: false)
            } else {
                restoreReconnectedDevicesIfNeeded()
            }
        } else if stateLock.withLock({ wantsMute }) || isMuted {
            apply(muted: false, announce: false)
        }
        syncSystemListeners()
    }

    func suspend() {
        hotkey.unregister()
    }

    func currentInputDidChange() {
        let muted = stateLock.withLock { wantsMute }
        if muted {
            apply(muted: true, announce: false)
        } else {
            restoreReconnectedDevicesIfNeeded()
        }
    }

    func unmuteForTeardown() {
        removeSystemListeners()
        stateLock.withLock {
            wantsMute = false
            inputVolumeLifetime = UUID()
        }
        halQueue.sync {
            self.removeDeviceListeners()
            let defaults = UserDefaults.standard
            var saved = defaults.dictionary(forKey: DefaultsKey.micMuteSavedVolumes) as? [String: Double] ?? [:]
            for device in Self.controllableInputDevices() {
                if let level = saved.removeValue(forKey: device.uid) {
                    Self.writeUnmute(volume: level > 0 ? level : Self.fallbackVolume, on: device.id)
                }
            }
            defaults.removeObject(forKey: DefaultsKey.micMuteSavedVolumes)
            defaults.set(false, forKey: DefaultsKey.micMuteActive)
        }
        if Thread.isMainThread {
            isMuted = false
        } else {
            DispatchQueue.main.sync { self.isMuted = false }
        }
    }

    /// Serializes mixer slider writes with mute/unmute sweeps so an in-flight
    /// slider drag cannot reopen a microphone that was just muted.
    var inputVolumeAdjustmentLifetime: UUID? {
        stateLock.withLock { wantsMute ? nil : inputVolumeLifetime }
    }

    func withUnmutedInput(lifetime: UUID, _ adjustment: () -> Void) {
        halQueue.sync {
            guard inputVolumeAdjustmentLifetime == lifetime else { return }
            adjustment()
        }
    }

    // MARK: - Core Apply

    private func apply(muted requestedMuted: Bool?, announce: Bool) {
        generation &+= 1
        let currentGen = generation

        halQueue.async { [weak self] in
            guard let self else { return }
            let alreadyWantsMute = self.stateLock.withLock { self.wantsMute }
            let muted = requestedMuted ?? !alreadyWantsMute
            let defaults = UserDefaults.standard
            var saved = defaults.dictionary(forKey: DefaultsKey.micMuteSavedVolumes) as? [String: Double] ?? [:]
            if muted && !AppFeature.micMute.isAvailable {
                let hasPendingRestores = !saved.isEmpty
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == currentGen else { return }
                    if !alreadyWantsMute && !hasPendingRestores { self.removeSystemListeners() }
                    self.isMuted = alreadyWantsMute
                }
                return
            }

            if muted {
                if !alreadyWantsMute,
                   let defaultID = Self.defaultInputDeviceID(),
                   !Self.hasWritableControls(of: defaultID) {
                    // The active input cannot be muted (e.g. Continuity Camera iPhone).
                    // Leave state and all other inputs untouched and only show the error,
                    // while reconciling UI state with any preceding unmute on halQueue.
                    let hasPendingRestores = !saved.isEmpty
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.generation == currentGen else { return }
                        if !hasPendingRestores { self.removeSystemListeners() }
                        self.isMuted = false
                        guard announce else { return }
                        QuickToolHUD.show(icon: "mic.slash", message: L10n.shared.s.micMuteUnsupportedHUD)
                    }
                    return
                }
                self.stateLock.withLock {
                    self.wantsMute = true
                    self.inputVolumeLifetime = UUID()
                }
                let devices = Self.controllableInputDevices()
                for device in devices {
                    if saved[device.uid] == nil {
                        let current = Self.readInputVolume(of: device.id)
                        if let current, current > 0 {
                            saved[device.uid] = current
                        } else if current == nil {
                            saved[device.uid] = Self.fallbackVolume
                        }
                    }
                    Self.writeMute(on: device.id)
                }
                self.reassertCounts.removeAll()
                self.syncDeviceListeners(for: devices)
                defaults.set(saved, forKey: DefaultsKey.micMuteSavedVolumes)
                defaults.set(true, forKey: DefaultsKey.micMuteActive)
            } else {
                self.stateLock.withLock {
                    self.wantsMute = false
                    self.inputVolumeLifetime = UUID()
                }
                let devices = Self.controllableInputDevices()
                self.removeDeviceListeners()
                let defaultID = Self.defaultInputDeviceID()
                for device in devices {
                    if let savedLevel = saved.removeValue(forKey: device.uid) {
                        Self.writeUnmute(volume: savedLevel > 0 ? savedLevel : Self.fallbackVolume, on: device.id)
                    } else if device.id == defaultID, Self.isDeviceMuted(device.id) {
                        Self.writeUnmute(volume: Self.fallbackVolume, on: device.id)
                    }
                }
                if saved.isEmpty {
                    defaults.removeObject(forKey: DefaultsKey.micMuteSavedVolumes)
                } else {
                    defaults.set(saved, forKey: DefaultsKey.micMuteSavedVolumes)
                }
                defaults.set(false, forKey: DefaultsKey.micMuteActive)
            }

            let hasPendingRestores = !saved.isEmpty
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == currentGen else { return }
                if muted {
                    self.installSystemListeners()
                } else if !hasPendingRestores {
                    self.removeSystemListeners()
                }
                self.isMuted = muted
                guard announce else { return }
                self.announceChange(muted: muted)
            }
        }
    }

    private func restoreReconnectedDevicesIfNeeded() {
        halQueue.async { [weak self] in
            guard let self else { return }
            guard !self.stateLock.withLock({ self.wantsMute }) else { return }
            let defaults = UserDefaults.standard
            var saved = defaults.dictionary(forKey: DefaultsKey.micMuteSavedVolumes) as? [String: Double] ?? [:]
            guard !saved.isEmpty else {
                DispatchQueue.main.async { self.syncSystemListeners() }
                return
            }
            var changed = false
            for device in Self.controllableInputDevices() {
                if let level = saved.removeValue(forKey: device.uid) {
                    Self.writeUnmute(volume: level > 0 ? level : Self.fallbackVolume, on: device.id)
                    changed = true
                }
            }
            if changed {
                if saved.isEmpty {
                    defaults.removeObject(forKey: DefaultsKey.micMuteSavedVolumes)
                } else {
                    defaults.set(saved, forKey: DefaultsKey.micMuteSavedVolumes)
                }
            }
            if saved.isEmpty {
                DispatchQueue.main.async { self.syncSystemListeners() }
            }
        }
    }

    private func announceChange(muted: Bool) {
        let shownInIsland = NotchService.shared.showMicrophone(muted: muted)
        NotchService.shared.reactMascot(muted ? .hush : .perk)
        guard !shownInIsland else { return }
        QuickToolHUD.show(icon: muted ? "mic.slash.fill" : "mic.fill",
                          message: muted ? L10n.shared.s.micMutedHUD : L10n.shared.s.micUnmutedHUD)
    }

    // MARK: - System Listeners

    private func syncSystemListeners() {
        let saved = UserDefaults.standard.dictionary(forKey: DefaultsKey.micMuteSavedVolumes)
        let needed = stateLock.withLock { wantsMute } || (saved?.isEmpty == false)
        if needed { installSystemListeners() } else { removeSystemListeners() }
    }

    private func installSystemListeners() {
        let missing = Self.listenerSelectors.filter { !installedSelectors.contains($0) }
        guard !missing.isEmpty else { return }
        let client = listenerClient ?? AudioListenerClients.reserve(for: self)
        listenerClient = client
        let system = AudioObjectID(kAudioObjectSystemObject)
        for selector in missing {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectAddPropertyListener(system, &address, Self.listenerCallback, client) == noErr {
                installedSelectors.insert(selector)
            }
        }
        if installedSelectors.isEmpty {
            AudioListenerClients.forget(client)
            listenerClient = nil
        }
    }

    private func removeSystemListeners() {
        guard let client = listenerClient else { return }
        let system = AudioObjectID(kAudioObjectSystemObject)
        for selector in installedSelectors {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListener(system, &address, Self.listenerCallback, client)
        }
        installedSelectors.removeAll()
        AudioListenerClients.forget(client)
        listenerClient = nil
    }

    // MARK: - Per-Device Re-Assert Listeners (halQueue)

    private func syncDeviceListeners(for devices: [InputDevice]) {
        removeDeviceListeners()
        guard !devices.isEmpty else { return }
        let client = AudioListenerClients.reserve(for: self)
        deviceListenerClient = client
        for device in devices {
            let addresses = [Self.muteAddress()] + Self.volumeAddresses(of: device.id)
            for var address in addresses where Self.isSettable(device.id, address) {
                if AudioObjectAddPropertyListener(device.id, &address, Self.deviceListenerCallback, client) == noErr {
                    watchedDeviceAddresses.append((device.id, address))
                }
            }
        }
        if watchedDeviceAddresses.isEmpty {
            AudioListenerClients.forget(client)
            deviceListenerClient = nil
        }
    }

    private func removeDeviceListeners() {
        reassertCounts.removeAll()
        guard let client = deviceListenerClient else { return }
        for var entry in watchedDeviceAddresses {
            _ = AudioObjectRemovePropertyListener(entry.device, &entry.address, Self.deviceListenerCallback, client)
        }
        watchedDeviceAddresses.removeAll()
        AudioListenerClients.forget(client)
        deviceListenerClient = nil
    }

    private func reassertMuteIfNeeded(for device: AudioDeviceID) {
        halQueue.async { [weak self] in
            guard let self, self.stateLock.withLock({ self.wantsMute }) else { return }
            let volOpen = (Self.readInputVolume(of: device) ?? 0) > 0
            let switchOpen = Self.isSettable(device, Self.muteAddress()) && !Self.isMuteSwitchEngaged(device)
            guard volOpen || switchOpen else { return }
            let count = self.reassertCounts[device] ?? 0
            guard count < 5 else { return }
            self.reassertCounts[device] = count + 1
            Self.writeMute(on: device)
        }
    }

    private static func isMuteSwitchEngaged(_ device: AudioDeviceID) -> Bool {
        var addr = muteAddress()
        guard AudioObjectHasProperty(device, &addr) else { return true }
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &val) == noErr && val == 1
    }

    // MARK: - Core Audio Helpers

    private static func defaultInputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private static func controllableInputDevices() -> [InputDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else {
            return []
        }
        return ids.compactMap { id -> InputDevice? in
            guard hasInputStreams(id) else { return nil }
            if let name = stringProperty(id, selector: kAudioObjectPropertyName),
               ownDeviceNames.contains(name) { return nil }
            guard let uid = stringProperty(id, selector: kAudioDevicePropertyDeviceUID), !uid.isEmpty else { return nil }
            guard hasWritableControls(of: id) else { return nil }
            return InputDevice(id: id, uid: uid)
        }
    }

    private static func hasInputStreams(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func stringProperty(_ device: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func inputChannelCount(of device: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return 2 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return 2 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        let channels = list.reduce(0) { $0 + Int($1.mNumberChannels) }
        return max(channels, 2)
    }

    private static func volumeAddresses(of device: AudioDeviceID) -> [AudioObjectPropertyAddress] {
        let channels = inputChannelCount(of: device)
        var result = [
            AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                       mScope: kAudioObjectPropertyScopeInput,
                                       mElement: kAudioObjectPropertyElementMain),
            AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                       mScope: kAudioObjectPropertyScopeInput,
                                       mElement: kAudioObjectPropertyElementMain)
        ]
        for ch in 1...channels {
            result.append(AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                                     mScope: kAudioObjectPropertyScopeInput,
                                                     mElement: UInt32(ch)))
        }
        return result
    }

    private static func muteAddress(element: UInt32 = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                   mScope: kAudioObjectPropertyScopeInput,
                                   mElement: element)
    }

    private static func isSettable(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var addr = address
        guard AudioObjectHasProperty(device, &addr) else { return false }
        var settable = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(device, &addr, &settable) == noErr && settable.boolValue
    }

    private static func hasWritableControls(of device: AudioDeviceID) -> Bool {
        if isSettable(device, muteAddress()) { return true }
        return volumeAddresses(of: device).contains { isSettable(device, $0) }
    }

    private static func readInputVolume(of device: AudioDeviceID) -> Double? {
        for var address in volumeAddresses(of: device) where AudioObjectHasProperty(device, &address) {
            var value: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr {
                return Double(value)
            }
        }
        return nil
    }

    private static func isDeviceMuted(_ device: AudioDeviceID) -> Bool {
        var addr = muteAddress()
        if AudioObjectHasProperty(device, &addr) {
            var val: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &val) == noErr, val == 1 {
                return true
            }
        }
        if let vol = readInputVolume(of: device) { return vol == 0 }
        return false
    }

    private static func writeMute(on device: AudioDeviceID) {
        var muteAddr = muteAddress()
        if isSettable(device, muteAddr) {
            var on: UInt32 = 1
            _ = AudioObjectSetPropertyData(device, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &on)
        }
        for var address in volumeAddresses(of: device) where isSettable(device, address) {
            var zero: Float32 = 0
            _ = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &zero)
        }
    }

    private static func writeUnmute(volume: Double, on device: AudioDeviceID) {
        var muteAddr = muteAddress()
        if isSettable(device, muteAddr) {
            var off: UInt32 = 0
            _ = AudioObjectSetPropertyData(device, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
        }
        let clamped = Float32(max(0, min(1, volume)))
        for var address in volumeAddresses(of: device) where isSettable(device, address) {
            var value = clamped
            _ = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        }
    }
}
