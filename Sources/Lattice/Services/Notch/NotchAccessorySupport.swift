// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum NotchAccessorySupport {
    static let lowThreshold = 20
    static let recoveryThreshold = 25
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        NotchSupport.isEnabled(in: defaults) && AppFeature.notchAccessories.isAvailable(in: defaults)
            && defaults.bool(forKey: DefaultsKey.notchAccessoriesEnabled)
    }

    static func symbol(for kind: PeripheralBatteryKind, name: String) -> String {
        let kind = kind == .device
            ? PeripheralBatterySupport.kind(product: name, primaryUsagePage: nil, primaryUsage: nil, usagePairs: [])
            : kind
        switch kind {
        case .audio:
            let model = name.lowercased()
            if model.contains("airpods max") { return "airpodsmax" }
            if model.contains("airpods pro") { return "airpodspro" }
            if model.contains("airpods") { return "airpods" }
            return "headphones"
        case .keyboard: return "keyboard"
        case .mouse: return "computermouse"
        case .trackpad: return "rectangle.and.hand.point.up.left"
        case .device: return "dot.radiowaves.left.and.right"
        }
    }

    /// Audio output devices (headphones, AirPods, Beats, speakers) and input
    /// peripherals (Magic Mouse, Magic Keyboard, trackpads) announce connections.
    /// Continuity and companion devices such as iPhone, iPad, Mac, and Apple
    /// Watch are ignored.
    static func announcesConnection(majorClass: UInt32, minorClass: UInt32 = 0, name: String = "") -> Bool {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Explicitly ignore continuity devices regardless of class bits.
        if lower.contains("iphone") || lower.contains("ipad") || lower.contains("apple watch") {
            return false
        }
        switch majorClass {
        case 0x04:
            // Audio/Video: wearable headset, hands-free, loudspeaker,
            // headphones, portable audio, HiFi audio.
            return [0x01, 0x02, 0x05, 0x06, 0x07, 0x0A].contains(minorClass)
                || isAudioOutputName(lower)
        case 0x05:
            // Peripheral: pointing bit (0x20) covers mice/trackpads and
            // keyboard bit (0x10) covers Magic Keyboard / Bluetooth keyboards.
            return (minorClass & 0x30) != 0 || isInputDeviceName(lower)
        case 0x00, 0x1F:
            // Unclassified / miscellaneous: only allow if the name clearly
            // identifies a supported audio output or input peripheral.
            return isAudioOutputName(lower) || isInputDeviceName(lower)
        default:
            return false
        }
    }

    private static func isAudioOutputName(_ lower: String) -> Bool {
        let keywords = ["airpods", "beats", "powerbeats", "headphone", "earbud", "headset",
                        "buds", "bose", "sony wh", "sony wf", "sennheiser", "jabra", "speaker", "homepod"]
        return keywords.contains { lower.contains($0) }
    }

    private static func isInputDeviceName(_ lower: String) -> Bool {
        let keywords = ["mouse", "trackpad", "keyboard"]
        return keywords.contains { lower.contains($0) }
    }

    /// Maps an accessory to a bundled photorealistic product render asset name
    /// in `Resources/Accessories/<name>.png`.
    static func productAssetName(name: String, majorClass: UInt32 = 0, minorClass: UInt32 = 0) -> String? {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpods-max" }
        if lower.contains("airpods pro") { return "airpods-pro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("beats") || lower.contains("powerbeats") { return "beats" }
        if lower.contains("keyboard") { return "magic-keyboard" }
        if lower.contains("mouse") || lower.contains("trackpad") { return "magic-mouse" }
        if majorClass == 0x04 && [0x01, 0x02, 0x05, 0x06, 0x07, 0x0A].contains(minorClass) {
            return "beats"
        }
        if majorClass == 0x05 {
            if (minorClass & 0x20) != 0 { return "magic-mouse" }
            if (minorClass & 0x10) != 0 { return "magic-keyboard" }
        }
        return nil
    }

    /// Audio wearables (AirPods, Beats, headphones) gently rotate in 3D;
    /// pointer devices stay still.
    static func rotatesProductArtwork(assetName: String?) -> Bool {
        guard let assetName else { return false }
        return ["airpods-pro", "airpods-max", "airpods", "beats"].contains(assetName)
    }

    /// Maps an accessory to a macOS CoreTypes UTType identifier whose
    /// `NSWorkspace.shared.icon(for:)` returns a fallback icon.
    static func productTypeIdentifier(name: String, majorClass: UInt32 = 0, minorClass: UInt32 = 0) -> String? {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "com.apple.airpods-max" }
        if lower.contains("airpods pro") {
            if lower.contains("3") { return "com.apple.airpods-pro-2025" }
            if lower.contains("2") { return "com.apple.airpods-pro-gen2" }
            return "com.apple.airpods-pro"
        }
        if lower.contains("airpods") {
            if lower.contains("4") { return "com.apple.airpods-gen4" }
            if lower.contains("3") { return "com.apple.airpods-gen3" }
            if lower.contains("2") { return "com.apple.airpods-gen2" }
            return "com.apple.airpods"
        }
        if lower.contains("powerbeats pro") { return "com.apple.power-beats-pro" }
        if lower.contains("powerbeats") { return "com.apple.power-beats-4" }
        if lower.contains("beats studio pro") { return "com.apple.beats-studio-pro" }
        if lower.contains("beats studio buds+") || lower.contains("beats studio buds plus") {
            return "com.apple.beats-studio-buds-plus"
        }
        if lower.contains("beats studio buds") { return "com.apple.beats-studio-buds" }
        if lower.contains("beats solo buds") { return "com.apple.beats-solo-buds" }
        if lower.contains("beats solo") { return "com.apple.beats-solo-4" }
        if lower.contains("beats fit pro") { return "com.apple.beats-fit-pro" }
        if lower.contains("beats flex") { return "com.apple.beats-flex" }
        if lower.contains("beats pill") { return "com.apple.beats-pill" }
        if lower.contains("beatsx") || lower.contains("beats x") { return "com.apple.beats-x" }
        if lower.contains("beats") { return "com.apple.beats-headphones" }
        if lower.contains("magic mouse") { return "com.apple.magic-mouse" }
        if lower.contains("magic trackpad") || lower.contains("trackpad") {
            return "com.apple.graphic-icon.trackpad-and-mouse"
        }
        if lower.contains("mouse") { return "com.apple.magic-mouse" }
        if majorClass == 0x04 && [0x01, 0x02, 0x06].contains(minorClass) {
            return "com.apple.accessory.headphones"
        }
        if majorClass == 0x05 && (minorClass & 0x20) != 0 {
            return (minorClass & 0x0F) == 0x05
                ? "com.apple.graphic-icon.trackpad-and-mouse"
                : "com.apple.magic-mouse"
        }
        return nil
    }

    /// A name says what an accessory is only until someone renames it. The
    /// Bluetooth class of device it announces still does, from a speaker or
    /// a car down to the trackpad that sets a pointer's digitizer bits.
    /// Major and minor classes as the Bluetooth assigned numbers define them.
    static func symbol(name: String, majorClass: UInt32, minorClass: UInt32) -> String {
        let named = PeripheralBatterySupport.kind(product: name, primaryUsagePage: nil, primaryUsage: nil, usagePairs: [])
        guard named == .device else { return symbol(for: named, name: name) }
        switch (majorClass, minorClass) {
        case (0x04, 0x04): return "mic"
        case (0x04, 0x05), (0x04, 0x07), (0x04, 0x0A): return "hifispeaker"
        case (0x04, 0x08): return "car"
        case (0x04, 0x0E), (0x04, 0x0F): return "tv"
        case (0x04, 0x12): return "gamecontroller"
        case (0x04, 0x01), (0x04, 0x02), (0x04, 0x06): return symbol(for: .audio, name: name)
        case (0x05, let minor) where [0x01, 0x02].contains(minor & 0x0F): return "gamecontroller"
        case (0x05, let minor) where minor & 0x0F == 0x03: return "av.remote"
        case (0x05, let minor) where minor & 0x30 == 0x20:
            return minor & 0x0F == 0x05 ? symbol(for: .trackpad, name: name) : symbol(for: .mouse, name: name)
        case (0x05, let minor) where minor & 0x10 != 0: return symbol(for: .keyboard, name: name)
        case (0x06, let minor) where minor & 0x20 != 0: return "printer"
        case (0x07, 0x01): return "applewatch"
        case (0x07, 0x05): return "eyeglasses"
        case (0x08, _): return "gamecontroller"
        default: return symbol(for: .device, name: name)
        }
    }

    static func identity(_ device: PeripheralBatteryDevice) -> String {
        // The existing sampler coalesces the same physical accessory by name
        // when its reading moves between HID, system metadata and Bluetooth.
        device.kind.rawValue + ":" + device.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// Missing telemetry is not a disconnection or a recharge. A low episode
/// survives both, until an actual reading reaches the recovery threshold.
struct NotchAccessoryBatteryState {
    private var lowEpisodes: [String: Bool] = [:]
    private var insertionOrder: [String] = []
    private var lastObservation: [String: TimeInterval] = [:]

    func isFresh(_ device: PeripheralBatteryDevice, in sample: PeripheralBatterySample,
                 observedAfter activation: TimeInterval) -> Bool {
        let key = NotchAccessorySupport.identity(device)
        guard (0...100).contains(device.percent), let observedAt = sample.observedAt[device.id],
              observedAt.isFinite else { return false }
        return observedAt >= activation && observedAt > (lastObservation[key] ?? -.greatestFiniteMagnitude)
    }

    mutating func consume(_ sample: PeripheralBatterySample, observedAfter activation: TimeInterval) -> [PeripheralBatteryDevice] {
        let fresh = sample.devices.filter { isFresh($0, in: sample, observedAfter: activation) }
        for device in fresh {
            lastObservation[NotchAccessorySupport.identity(device)] = sample.observedAt[device.id]
        }
        return consume(fresh)
    }

    mutating func consume(_ devices: [PeripheralBatteryDevice]) -> [PeripheralBatteryDevice] {
        var alerts: [PeripheralBatteryDevice] = []
        for device in devices where (0...100).contains(device.percent) {
            let key = NotchAccessorySupport.identity(device)
            guard let low = lowEpisodes[key] else {
                lowEpisodes[key] = device.percent <= NotchAccessorySupport.lowThreshold
                insertionOrder.append(key)
                if insertionOrder.count > 128 {
                    let oldest = insertionOrder.removeFirst()
                    lowEpisodes.removeValue(forKey: oldest)
                    lastObservation.removeValue(forKey: oldest)
                }
                continue
            }
            if device.percent >= NotchAccessorySupport.recoveryThreshold {
                lowEpisodes[key] = false
            } else if device.percent <= NotchAccessorySupport.lowThreshold, !low {
                lowEpisodes[key] = true
                alerts.append(device)
            }
        }
        return PeripheralBatterySupport.sorted(alerts)
    }
}

struct NotchAccessoryConnectionState {
    private var connectedIDs: Set<String> = []
    mutating func establishBaseline(_ ids: Set<String>) { connectedIDs = ids }
    mutating func connected(_ id: String) -> Bool {
        guard !id.isEmpty else { return false }
        return connectedIDs.insert(id).inserted
    }
    mutating func disconnected(_ id: String) { connectedIDs.remove(id) }
}
