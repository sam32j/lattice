// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AudioToolbox
import Combine
import CoreAudio
import Foundation

/// Production input and mute services use controlled HAL data, queues and
/// preferences. No microphone, hotkey or real user preference is changed.
enum MixerInputVolumeContract {
    final class DispatchQueue {
        static let main = DispatchQueue(label: "main", qos: .default)
        static var queues: [DispatchQueue] = []
        var work: [() -> Void] = []
        var delayed: [DispatchWorkItem] = []
        init(label: String, qos: DispatchQoS) { Self.queues.append(self) }
        func async(execute: @escaping () -> Void) { work.append(execute) }
        func asyncAfter(deadline: DispatchTime, execute: @escaping () -> Void) { work.append(execute) }
        func asyncAfter(deadline: DispatchTime, execute: DispatchWorkItem) { delayed.append(execute) }
        func sync<T>(execute: () -> T) -> T {
            while !work.isEmpty { run() }
            return execute()
        }
        func run() { if !work.isEmpty { work.removeFirst()() } }
        static func drain() {
            for _ in 0..<100 {
                if queues.allSatisfy({ $0.work.isEmpty }) { return }
                for q in queues { q.run() }
            }
            fatalError("queue did not settle")
        }
    }

    enum AppFeature {
        case mixer, audioPriority, micMute
        static var micMuteAvailable = true
        var isAvailable: Bool {
            switch self {
            case .micMute: return Self.micMuteAvailable
            default: return true
            }
        }
    }

    enum DefaultsKey {
        static let preferredInputDevice = "preferred"
        static let microphoneLevelControlEnabled = "microphoneLevelControlEnabled"
        static let audioPriorityInputEnabled = "audioPriorityInputEnabled"
        static let micMuteActive = "mute"
        static let micMuteSavedVolumes = "savedVolumes"
        static let micMuteShortcutEnabled = "shortcutEnabled"
        static let micMuteShortcut = "shortcut"
    }

    enum Defaults { static func sanitizedPreferredInputDeviceUID(_ s: String?) -> String? { s } }

    enum UserDefaults {
        static let standard = Store()
        final class Store {
            var values: [String: Any] = [:]
            func object(forKey k: String) -> Any? { values[k] }
            func string(forKey k: String) -> String? { values[k] as? String }
            func bool(forKey k: String) -> Bool {
                if let v = values[k] as? Bool { return v }
                if k == DefaultsKey.microphoneLevelControlEnabled { return true }
                return false
            }
            func double(forKey k: String) -> Double { values[k] as? Double ?? 0 }
            func dictionary(forKey k: String) -> [String: Any]? { values[k] as? [String: Any] }
            func set(_ v: Any, forKey k: String) { values[k] = v }
            func removeObject(forKey k: String) { values[k] = nil }
        }
    }

    final class QuickToolHotkey {
        var onPress: (() -> Void)?
        init(id: Int) {}
        func sync(enabled: Bool, shortcut: GlobalShortcut, storageKey: String) -> Bool { true }
        func unregister() {}
    }

    struct GlobalShortcut {
        static let micMuteDefault = GlobalShortcut()
        static func saved(for key: String, fallback: GlobalShortcut) -> GlobalShortcut { fallback }
    }

    enum QuickToolHUD {
        static var messages: [String] = []
        static func show(icon: String, message: String, showsFullMessage: Bool = false) {
            messages.append(message)
        }
    }

    final class NotchService {
        static let shared = NotchService()
        var showsMicrophone = false
        var microphone: [Bool] = []
        var reactions: [NotchMascotReaction] = []
        func showMicrophone(muted: Bool, unchanged: Bool = false) -> Bool {
            guard showsMicrophone else { return false }
            microphone.append(muted)
            return true
        }
        func reactMascot(_ reaction: NotchMascotReaction) { reactions.append(reaction) }
    }

    enum L10n {
        static let shared = Strings()
        struct Strings {
            var s: Strings { self }
            let micMutedHUD = "muted"
            let micUnmutedHUD = "unmuted"
            let micMuteUnsupportedHUD = "cannot mute"
        }
    }

    struct Key: Hashable {
        let d: UInt32
        let s: UInt32
        let e: UInt32
        let scope: AudioObjectPropertyScope
        init(_ d: UInt32, _ a: AudioObjectPropertyAddress) {
            self.d = d; s = a.mSelector; e = a.mElement; scope = a.mScope
        }
    }

    enum HAL {
        static var devices: [AudioDeviceID] = [10]
        static var current: AudioDeviceID = 10
        static var levels: [Key: Float] = [:]
        static var mute: [AudioDeviceID: UInt32] = [:]
        static var names: [AudioDeviceID: String] = [:]
        static var uids: [AudioDeviceID: String] = [:]
        static var running: Set<AudioDeviceID> = []
        static var reads = 0
        static var writes: [Key] = []

        static func key(_ d: AudioDeviceID, _ e: UInt32 = 0,
                        _ s: AudioObjectPropertySelector = kAudioDevicePropertyVolumeScalar,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeInput) -> Key {
            Key(d, AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: e))
        }

        static func reset() {
            devices = [10]
            current = 10
            levels = [:]
            mute = [:]
            names = [:]
            uids = [:]
            running = []
            reads = 0
            writes = []
            AppFeature.micMuteAvailable = true
            UserDefaults.standard.values = [:]
            QuickToolHUD.messages = []
            NotchService.shared.showsMicrophone = false
            NotchService.shared.microphone = []
            NotchService.shared.reactions = []
            MicMuteService.shared = MicMuteService()
            DispatchQueue.queues.forEach { $0.work.removeAll(); $0.delayed.removeAll() }
        }

        static func HasProperty(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>) -> Bool {
            let k = Key(id, a.pointee)
            switch a.pointee.mSelector {
            case kAudioDevicePropertyVolumeScalar, kAudioHardwareServiceDeviceProperty_VirtualMainVolume:
                return levels[k] != nil
            case kAudioDevicePropertyMute:
                return mute[id] != nil && a.pointee.mElement == 0
            case kAudioDevicePropertyDeviceIsRunningSomewhere:
                return devices.contains(id)
            default:
                return true
            }
        }

        static func IsPropertySettable(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>,
                                       _ out: UnsafeMutablePointer<DarwinBoolean>) -> OSStatus {
            out.pointee = DarwinBoolean(HasProperty(id, a))
            return noErr
        }

        static func GetPropertyDataSize(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>,
                                        _ qSize: UInt32, _ q: UnsafeRawPointer?,
                                        _ size: UnsafeMutablePointer<UInt32>) -> OSStatus {
            reads += 1
            switch a.pointee.mSelector {
            case kAudioHardwarePropertyDevices:
                size.pointee = UInt32(devices.count * MemoryLayout<AudioDeviceID>.size)
                return noErr
            case kAudioDevicePropertyStreams:
                size.pointee = devices.contains(id) ? UInt32(MemoryLayout<AudioStreamID>.size) : 0
                return noErr
            case kAudioDevicePropertyStreamConfiguration:
                size.pointee = UInt32(MemoryLayout<AudioBufferList>.size)
                return noErr
            default:
                size.pointee = 4
                return noErr
            }
        }

        static func GetPropertyData(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>,
                                    _ qSize: UInt32, _ q: UnsafeRawPointer?,
                                    _ size: UnsafeMutablePointer<UInt32>, _ out: UnsafeMutableRawPointer) -> OSStatus {
            reads += 1
            let k = Key(id, a.pointee)
            switch a.pointee.mSelector {
            case kAudioHardwarePropertyDefaultInputDevice:
                out.storeBytes(of: current, as: AudioDeviceID.self)
                return noErr
            case kAudioHardwarePropertyDevices:
                for (i, d) in devices.enumerated() {
                    out.storeBytes(of: d, toByteOffset: i * MemoryLayout<AudioDeviceID>.size, as: AudioDeviceID.self)
                }
                return noErr
            case kAudioDevicePropertyDeviceUID:
                let str = (uids[id] ?? "device-\(id)") as CFString
                out.storeBytes(of: Unmanaged.passRetained(str), as: Unmanaged<CFString>.self)
                return noErr
            case kAudioObjectPropertyName:
                let str = (names[id] ?? "Mic \(id)") as CFString
                out.storeBytes(of: Unmanaged.passRetained(str), as: Unmanaged<CFString>.self)
                return noErr
            case kAudioDevicePropertyVolumeScalar, kAudioHardwareServiceDeviceProperty_VirtualMainVolume:
                guard let v = levels[k] else { return kAudioHardwareUnknownPropertyError }
                out.storeBytes(of: v, as: Float32.self)
                return noErr
            case kAudioDevicePropertyMute:
                guard let m = mute[id] else { return kAudioHardwareUnknownPropertyError }
                out.storeBytes(of: m, as: UInt32.self)
                return noErr
            case kAudioDevicePropertyDeviceIsRunningSomewhere:
                let val: UInt32 = running.contains(id) ? 1 : 0
                out.storeBytes(of: val, as: UInt32.self)
                return noErr
            case kAudioDevicePropertyStreamConfiguration:
                let list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: 0, mData: nil))
                out.storeBytes(of: list, as: AudioBufferList.self)
                return noErr
            default:
                return kAudioHardwareUnknownPropertyError
            }
        }

        static func SetPropertyData(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>,
                                    _ qSize: UInt32, _ q: UnsafeRawPointer?,
                                    _ size: UInt32, _ data: UnsafeRawPointer) -> OSStatus {
            let k = Key(id, a.pointee)
            writes.append(k)
            switch a.pointee.mSelector {
            case kAudioHardwarePropertyDefaultInputDevice:
                current = data.load(as: AudioDeviceID.self)
                return noErr
            case kAudioDevicePropertyVolumeScalar, kAudioHardwareServiceDeviceProperty_VirtualMainVolume:
                levels[k] = data.load(as: Float32.self)
                return noErr
            case kAudioDevicePropertyMute:
                mute[id] = data.load(as: UInt32.self)
                return noErr
            default:
                return noErr
            }
        }

        static func AddPropertyListener(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>,
                                        _ cb: AudioObjectPropertyListenerProc, _ client: UnsafeMutableRawPointer?) -> OSStatus { noErr }
        static func RemovePropertyListener(_ id: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>,
                                           _ cb: AudioObjectPropertyListenerProc, _ client: UnsafeMutableRawPointer?) -> OSStatus { noErr }
    }

    static func run(_ suite: TestSuite) {
        // 1. Mute saves pre-mute volume, zeros volume & sets mute switch; unmute restores both.
        HAL.reset()
        HAL.levels[HAL.key(10)] = 0.6
        HAL.mute[10] = 0
        let service = MicMuteService.shared
        service.setMuted(true)
        DispatchQueue.drain()
        suite.expect(service.isMuted && HAL.levels[HAL.key(10)] == 0 && HAL.mute[10] == 1
                     && UserDefaults.standard.bool(forKey: DefaultsKey.micMuteActive)
                     && QuickToolHUD.messages == ["muted"],
                     "mute zeros volume, engages hardware switch, persists active flag, and announces")
        let saved = UserDefaults.standard.dictionary(forKey: DefaultsKey.micMuteSavedVolumes) as? [String: Double]
        suite.expect(abs((saved?["device-10"] ?? 0) - 0.6) < 0.001,
                     "mute remembers the pre-mute input volume by device UID")
        service.setMuted(false)
        DispatchQueue.drain()
        suite.expect(!service.isMuted && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.6) < 0.001 && HAL.mute[10] == 0
                     && !UserDefaults.standard.bool(forKey: DefaultsKey.micMuteActive)
                     && UserDefaults.standard.dictionary(forKey: DefaultsKey.micMuteSavedVolumes) == nil
                     && QuickToolHUD.messages == ["muted", "unmuted"],
                     "unmute restores saved volume, clears mute switch, and clears saved state")

        // 2. Switching / connecting a new device while muted mutes it and saves its volume.
        HAL.reset()
        HAL.devices = [10]
        HAL.levels[HAL.key(10)] = 0.5
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        HAL.devices = [10, 20]
        HAL.current = 20
        HAL.levels[HAL.key(20)] = 0.8
        MicMuteService.shared.currentInputDidChange()
        DispatchQueue.drain()
        suite.expect(HAL.levels[HAL.key(20)] == 0 && MicMuteService.shared.isMuted,
                     "connecting a new mic while muted silences it immediately")

        // 3. Disconnecting a headset while muted and unmuting restores the connected mic and
        //    automatically restores the headset when it reconnects.
        HAL.devices = [10]
        HAL.current = 10
        MicMuteService.shared.setMuted(false)
        DispatchQueue.drain()
        suite.expect(!MicMuteService.shared.isMuted && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.5) < 0.001
                     && MicMuteService.shared.warning == nil,
                     "unmuting with an unplugged headset restores the active mic without warning")
        HAL.devices = [10, 20]
        MicMuteService.shared.currentInputDidChange()
        DispatchQueue.drain()
        suite.expect(abs((HAL.levels[HAL.key(20)] ?? 0) - 0.8) < 0.001
                     && UserDefaults.standard.dictionary(forKey: DefaultsKey.micMuteSavedVolumes) == nil,
                     "reconnecting the unplugged headset restores its saved volume automatically")

        // 4. Control-less default input shows unsupported HUD without changing mute state;
        // switching back to a controllable input keeps it unmuted, and muting there skips own aggregate devices.
        HAL.reset()
        HAL.devices = [10, 20, 30]
        HAL.current = 30
        HAL.names[20] = "Lattice Mixer"
        HAL.levels[HAL.key(10)] = 0.5
        HAL.levels[HAL.key(20)] = 0.9
        // Device 30 has no volume or mute properties (like Continuity Camera iPhone).
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        suite.expect(!MicMuteService.shared.isMuted
                     && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.5) < 0.001
                     && HAL.levels[HAL.key(20)] == 0.9
                     && QuickToolHUD.messages == ["cannot mute"] && MicMuteService.shared.warning == nil,
                     "a control-less default input shows one-shot unsupported HUD without muting or toggling state")
        HAL.current = 10
        MicMuteService.shared.currentInputDidChange()
        DispatchQueue.drain()
        suite.expect(!MicMuteService.shared.isMuted && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.5) < 0.001,
                     "switching back to a controllable input stays unmuted after a blocked mute attempt")
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        suite.expect(MicMuteService.shared.isMuted && HAL.levels[HAL.key(10)] == 0 && HAL.levels[HAL.key(20)] == 0.9,
                     "own aggregate devices remain untouched when muting a controllable input")

        // 5. Feature unavailable blocks new mute requests and unmutes on preference sync.
        HAL.reset()
        HAL.levels[HAL.key(10)] = 0.5
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        AppFeature.micMuteAvailable = false
        MicMuteService.shared.syncWithPreferences()
        DispatchQueue.drain()
        suite.expect(!MicMuteService.shared.isMuted && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.5) < 0.001,
                     "disabling Mic Mute restores muted inputs")
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        suite.expect(!MicMuteService.shared.isMuted && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.5) < 0.001,
                     "new mute requests are ignored while Mic Mute is unavailable")

        // 6. Slider coordination: writes while muted are blocked; after unmute they apply cleanly.
        HAL.reset()
        HAL.levels[HAL.key(10)] = 0.5
        let manager = AudioInputDeviceManager()
        manager.start()
        DispatchQueue.drain()
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        suite.expect(MicMuteService.shared.inputVolumeAdjustmentLifetime == nil,
                     "slider adjustment lifetime is nil while muted")
        manager.setInputVolume(0.9)
        DispatchQueue.drain()
        suite.expect(HAL.levels[HAL.key(10)] == 0,
                     "slider writes cannot reopen a muted microphone")
        MicMuteService.shared.setMuted(false)
        DispatchQueue.drain()
        manager.setInputVolume(0.9)
        DispatchQueue.drain()
        suite.expect(abs((HAL.levels[HAL.key(10)] ?? 0) - 0.9) < 0.001,
                     "slider writes apply cleanly once unmuted")
        manager.stop()

        // 7. Teardown restores muted devices synchronously and clears defaults.
        HAL.reset()
        HAL.levels[HAL.key(10)] = 0.4
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        MicMuteService.shared.unmuteForTeardown()
        suite.expect(!MicMuteService.shared.isMuted && abs((HAL.levels[HAL.key(10)] ?? 0) - 0.4) < 0.001
                     && !UserDefaults.standard.bool(forKey: DefaultsKey.micMuteActive),
                     "unmuteForTeardown restores saved volume and clears mute state")

        // 8. Dynamic Island receives mute notifications & mascot reactions when enabled.
        HAL.reset()
        HAL.levels[HAL.key(10)] = 0.5
        NotchService.shared.showsMicrophone = true
        MicMuteService.shared.setMuted(true)
        DispatchQueue.drain()
        MicMuteService.shared.setMuted(false)
        DispatchQueue.drain()
        suite.expect(NotchService.shared.microphone == [true, false]
                     && NotchService.shared.reactions == [.hush, .perk]
                     && QuickToolHUD.messages.isEmpty,
                     "Dynamic Island handles mute/unmute notices and mascot reactions without duplicate HUD")

        reviewChecks(suite)
        HAL.reset()
    }
}
