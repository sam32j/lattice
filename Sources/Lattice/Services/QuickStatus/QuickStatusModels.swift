// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

enum QuickStatusMiddleSource: String, CaseIterable {
    case bluetoothDevice
    case network
}

enum QuickStatusVolumeStyle: String, CaseIterable {
    case arc
    case dots
}

enum QuickStatusBatteryColorRole: Equatable {
    case critical      // <= 10% (red)
    case lowPower      // Low Power Mode (yellow)
    case charging      // Charging or plugged in (green)
    case lowWarning    // 11...20% on battery (amber)
    case normal        // Monochrome ink
}

struct QuickStatusBatteryState: Equatable {
    var percentage: Int = 100
    var isPresent: Bool = true
    var isCharging: Bool = false
    var isCharged: Bool = false
    var isConnectedToPower: Bool = false
    var isLowPowerMode: Bool = false
    var timeToFullMinutes: Int? = nil
    var timeToEmptyMinutes: Int? = nil
    var adapterWatts: Int? = nil
    var isHeldAtChargeLimit: Bool = false
    var chargeLimitPercent: Int? = nil
    var canChargeToFullNow: Bool = false

    /// Baked opinionated color thresholds:
    /// <= 10% red, Low Power Mode yellow, Charging/Plugged green, 11–20% amber, else monochrome.
    var colorRole: QuickStatusBatteryColorRole {
        if isPresent && percentage <= 10 { return .critical }
        if isLowPowerMode { return .lowPower }
        if isCharging || isConnectedToPower || !isPresent { return .charging }
        if percentage <= 20 { return .lowWarning }
        return .normal
    }

    var progress: Double {
        guard isPresent else { return 1.0 }
        return min(1.0, max(0.0, Double(percentage) / 100.0))
    }

    static let placeholder = QuickStatusBatteryState()
}

enum QuickStatusWiFiState: Equatable {
    case connected(bars: Int, ssid: String?, rssi: Int?, band: String?)
    case hotspot(ssid: String?)
    case temporary(ssid: String?)
    case shared(ssid: String?)
    case notAssociated
    case noInternet(ssid: String? = nil)
    case off
    case unavailable

    var isRadioOn: Bool {
        switch self {
        case .off, .unavailable: return false
        default: return true
        }
    }

    var isNetworkError: Bool {
        switch self {
        case .notAssociated, .noInternet, .off, .unavailable: return true
        case .connected, .hotspot, .temporary, .shared: return false
        }
    }

    var ssid: String? {
        switch self {
        case .connected(_, let ssid, _, _),
             .hotspot(let ssid),
             .temporary(let ssid),
             .shared(let ssid),
             .noInternet(let ssid):
            return ssid
        default:
            return nil
        }
    }

    var signalBars: Int {
        if case .connected(let bars, _, _, _) = self { return bars }
        return 0
    }
}

enum QuickStatusConnectionKind: Equatable {
    case wifi
    case ethernet
    case other
    case offline
    case unknown
}

struct QuickStatusNetworkItem: Identifiable, Equatable {
    let id: String
    let ssid: String
    let ssidData: Data?
    let rssi: Int
    let isCurrent: Bool
    let isSecured: Bool
    /// 802.1X networks need a username/certificate; they are joined in System Settings.
    let isEnterprise: Bool
    let isKnown: Bool
    let isHotspot: Bool

    static func identity(ssid: String, ssidData: Data?) -> String {
        if let ssidData, !ssidData.isEmpty {
            return "hex:" + ssidData.map { String(format: "%02x", $0) }.joined()
        }
        return "ssid:" + ssid
    }

    func matches(ssid otherSSID: String?, ssidData otherData: Data?) -> Bool {
        if let ssidData, !ssidData.isEmpty, let otherData, !otherData.isEmpty {
            return ssidData == otherData
        }
        guard let otherSSID, !otherSSID.isEmpty else { return false }
        return ssid == otherSSID
    }

    func markingCurrent(_ current: Bool) -> QuickStatusNetworkItem {
        QuickStatusNetworkItem(id: id, ssid: ssid, ssidData: ssidData, rssi: rssi, isCurrent: current,
                               isSecured: isSecured, isEnterprise: isEnterprise,
                               isKnown: isKnown || current, isHotspot: isHotspot)
    }

    /// 0...1 fill for the variable `wifi` symbol, matching the system's three bars.
    var signalFraction: Double {
        switch rssi {
        case (-60)...: return 1.0
        case -70 ..< -60: return 0.67
        case -80 ..< -70: return 0.34
        default: return 0.05
        }
    }
}

struct QuickStatusVolumeState: Equatable {
    /// Continuous linear 0.0...1.0 scalar (never quantized for arc rendering).
    var scalar: Double? = 0.5
    var isMuted: Bool = false
    var deviceName: String? = nil
    var isBluetoothAudioOutput: Bool = false
    var activeBluetoothSymbol: String? = nil

    var effectiveScalar: Double {
        guard let scalar, !isMuted else { return 0.0 }
        return min(1.0, max(0.0, scalar))
    }

    var dotSteps: Int {
        guard let scalar, !isMuted else { return 0 }
        let clamped = min(1.0, max(0.0, scalar))
        if clamped == 0 { return 0 }
        if clamped <= 0.25 { return 1 }
        if clamped <= 0.50 { return 2 }
        if clamped <= 0.75 { return 3 }
        return 4
    }

    static let placeholder = QuickStatusVolumeState()
}

/// Structured Bluetooth device battery reading supporting both single-channel
/// peripherals (Magic Mouse, Keyboard, Headphones) and multi-part audio
/// accessories (AirPods Left / Right / Charging Case).
struct QuickStatusBluetoothBattery: Equatable {
    var main: Int? = nil
    var left: Int? = nil
    var right: Int? = nil
    var caseLevel: Int? = nil
    var mainIsCharging: Bool = false
    var leftIsCharging: Bool = false
    var rightIsCharging: Bool = false
    var caseIsCharging: Bool = false

    var hasAnyLevel: Bool {
        main != nil || left != nil || right != nil || caseLevel != nil
    }

    var isComponentLayout: Bool {
        left != nil || right != nil || caseLevel != nil
    }
}

struct QuickStatusBluetoothDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let isConnected: Bool
    let isInputDevice: Bool
    let isAirPods: Bool
    /// SF Symbol name, or `nil` to render the system Bluetooth rune (`NSImage.bluetoothTemplateName`).
    let symbolName: String?
    let battery: QuickStatusBluetoothBattery?
}

struct QuickStatusNearbyAppleDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let batteryPercent: Int
    let symbolName: String
    let lastSeen: Date
}

enum QuickStatusSystemSettingsPane {
    case battery
    case bluetooth
    case wifi

    var urlString: String {
        switch self {
        case .battery: return "x-apple.systempreferences:com.apple.Battery-Settings.extension"
        case .bluetooth: return "x-apple.systempreferences:com.apple.BluetoothSettings"
        case .wifi: return "x-apple.systempreferences:com.apple.wifi-settings-extension"
        }
    }
}

struct QuickStatusIconState: Equatable {
    var battery: QuickStatusBatteryState = .placeholder
    var wifi: QuickStatusWiFiState = .unavailable
    var currentWiFiSSIDData: Data? = nil
    var connection: QuickStatusConnectionKind = .unknown
    var volume: QuickStatusVolumeState = .placeholder

    var isNetworkOffline: Bool {
        switch connection {
        case .ethernet, .other: return false
        case .offline: return true
        case .wifi, .unknown: return wifi.isNetworkError
        }
    }
}
