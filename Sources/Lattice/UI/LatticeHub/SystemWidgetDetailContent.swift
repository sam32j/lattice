// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

enum SystemWidgetDetailContent {
    static func hasGraph(for kind: MetricDetailKind) -> Bool {
        switch kind {
        case .fan, .connectedDevices: return false
        default: return true
        }
    }

    static func disk(in snapshot: SystemSnapshot, index: Int) -> DiskDeviceReading? {
        guard let devices = snapshot.disk?.devices else { return nil }
        if devices.indices.contains(index) { return devices[index] }
        return devices.first(where: { $0.mountPath == "/" }) ?? devices.first(where: \.isInternal) ?? devices.first
    }

    static func factCount(for kind: MetricDetailKind, snapshot: SystemSnapshot, disk: DiskDeviceReading? = nil) -> Int {
        switch kind {
        case .disk:
            var count = 0
            let isAPFS = disk?.fileSystem?.localizedCaseInsensitiveContains("apfs") == true
            if isAPFS && disk?.purgeableBytes != nil { count += 1 }
            if disk?.smart?.powerCycles != nil { count += 1 }
            if disk?.smart?.powerOnHours != nil { count += 1 }
            return count
        case .battery, .power: return PowerSampler.hasInternalBattery ? 3 : 0
        case .memory: return 4
        case .network: return 2
        case .fan: return 0
        case .connectedDevices: return 0
        default: return 3
        }
    }

    static func batteryIsDischarging(_ power: PowerReading) -> Bool {
        !power.isCharging && (!power.externalConnected || (power.batteryWatts ?? 0) < 0)
    }

    static func batterySubtitle(_ power: PowerReading?, language: AppLanguage = L10n.shared.language) -> String {
        let s = SystemMonitorDetailStrings.localized(language)
        guard let power, power.hasBattery else { return s.readingBattery }
        if power.isCharging {
            return power.timeToFullSeconds.map { String(format: s.chargingMinToFullFormat, Int($0 / 60)) } ?? s.charging
        }
        if batteryIsDischarging(power) {
            if power.externalConnected { return s.discharging }
            return power.timeRemainingSeconds.map { String(format: s.onBatteryMinLeftFormat, Int($0 / 60)) } ?? s.onBattery
        }
        return s.pluggedIn
    }

    static func energyFacts(power: PowerReading?, hasBattery: Bool,
                            temperature: String?,
                            language: AppLanguage = L10n.shared.language) -> [(String, String, String?, String?)] {
        guard hasBattery else { return [] }
        let s = SystemMonitorDetailStrings.localized(language)
        if let power, !batteryIsDischarging(power) {
            let charge = power.batteryWatts.flatMap { $0 > 0 ? $0 : nil }
            return [(s.charger, power.adapterWatts.map(MetricFormat.watts) ?? "-", nil, nil),
                    (s.toBattery, charge.map(MetricFormat.watts) ?? "-", nil, nil),
                    (s.system, power.systemWatts.map(MetricFormat.watts) ?? "-", nil, nil)]
        }
        let health = power?.healthPercent.map { "\(Int($0.rounded()))%" } ?? "-"
        let cycles = power?.cycleCount.map { String(format: s.cyclesFormat, $0.formatted()) }
        let draw = power?.batteryWatts.flatMap { $0 < 0 ? -$0 : nil } ?? power?.systemWatts
        return [(s.health, health, cycles, nil),
                (s.draw, draw.map(MetricFormat.watts) ?? "-", nil, nil),
                (s.batteryTemp, temperature ?? "-", nil, nil)]
    }

    static func detailRows(for kind: MetricDetailKind, snapshot: SystemSnapshot, disk: DiskDeviceReading?,
                           formatTemperature: (Double) -> String = { _ in "" },
                           language: AppLanguage = L10n.shared.language) -> [(String, String)] {
        if SystemWidgetLayout.isEnergyMetric(kind) { return [] }
        let s = SystemMonitorDetailStrings.localized(language)
        switch kind {
        case .cpu, .gpu, .memory:
            return []
        case .battery:
            guard let power = snapshot.power else { return [] }
            var list: [(String, String)] = []
            if let health = power.healthPercent {
                list.append((s.health, "\(Int(health.rounded()))%"))
            }
            if let temp = snapshot.batteryTemperature {
                list.append((s.temp, formatTemperature(temp)))
            }
            if let cycles = power.cycleCount {
                list.append((s.powerCycles, "\(cycles)"))
            }
            return list
        case .network:
            var list: [(String, String)] = []
            list.append((s.sessionDownloads, MetricFormat.bytes(snapshot.netTotalDown ?? 0)))
            list.append((s.sessionUploads, MetricFormat.bytes(snapshot.netTotalUp ?? 0)))
            return list
        case .disk:
            guard let disk = disk, let smart = disk.smart else { return [] }
            var list: [(String, String)] = []
            if let h = smart.healthPercent {
                list.append((s.health, "\(h)%"))
            }
            if let t = smart.temperatureCelsius {
                list.append((s.driveTemp, formatTemperature(t)))
            }
            return list
        case .power:
            var list: [(String, String)] = []
            if let maxW = snapshot.power?.adapterMaxWatts {
                list.append((s.chargerRating, MetricFormat.watts(maxW)))
            }
            return list
        case .fan, .connectedDevices:
            return []
        }
    }

}

extension SystemNavigationState {
    func height(for snapshot: SystemSnapshot) -> CGFloat {
        guard let kind = selectedMetric else {
            return NotchSystemView.contentHeight(for: snapshot)
        }
        if kind == .fan {
            return SystemWidgetLayout.topInset
                + FanControlPage.height(fanCount: snapshot.fanSpeeds.count, state: FanControlModel.state)
        }
        let disk = SystemWidgetDetailContent.disk(in: snapshot, index: selectedDiskIndex)
        return SystemWidgetLayout.detailHeight(
            kind: kind,
            hasGraph: SystemWidgetDetailContent.hasGraph(for: kind),
            factCount: SystemWidgetDetailContent.factCount(for: kind, snapshot: snapshot, disk: disk),
            detailsCount: SystemWidgetDetailContent.detailRows(for: kind, snapshot: snapshot, disk: disk).count,
            hasDiskPicker: kind == .disk && (snapshot.disk?.devices.contains(where: { !$0.isInternal }) == true),
            deviceRowCount: kind == .connectedDevices
                ? SystemWidgetLayout.deviceRowCount(total: snapshot.connectedDevices.count, expanded: showMoreProcesses)
                : 0,
            navigation: self
        )
    }

    var effectiveHeight: CGFloat { height(for: SystemMonitor.shared.snapshot) }
}
