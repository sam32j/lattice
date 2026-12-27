// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Runs the production sampling plan against scripted surfaces and features.
enum SystemMonitorPlanTests {
    enum PowerSampler { static let hasInternalBattery = false }

    class Fixture {
        var metricViewNeeds = SystemMonitorPanelNeeds.none
        var fullMonitorVisible = false
        var notchVisible = false
        var notchAccessoryMonitoring = false
        static var fanTelemetryAvailable: Bool { true }
    }

    static func run(_ suite: TestSuite) {
        let domain = "io.github.sam32j.lattice.tests.system-monitor-plan"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(true, forKey: AppFeature.connectedDevices.availabilityKey)
        defaults.set(true, forKey: DefaultsKey.panelShowFanControl)
        let monitor = Monitor()

        suite.expect(!monitor.currentPlan(defaults: defaults).needConnectedDevices,
                     "connected devices are not read while no surface shows them")
        monitor.metricViewNeeds = SystemMonitorPanelNeeds(system: true)
        suite.expect(monitor.currentPlan(defaults: defaults).needConnectedDevices,
                     "a System view reads connected devices for its device row")
        monitor.metricViewNeeds = SystemMonitorPanelNeeds(connectedDevices: true)
        suite.expect(monitor.currentPlan(defaults: defaults).needConnectedDevices,
                     "the device list reads connected devices")
        monitor.metricViewNeeds = .none
        monitor.fullMonitorVisible = true
        let preview = monitor.currentPlan(defaults: defaults)
        suite.expect(preview.needConnectedDevices && preview.needFanSpeed,
                     "the Settings island preview reads connected devices for its card, like the fan card")
        defaults.set(false, forKey: AppFeature.connectedDevices.availabilityKey)
        suite.expect(!monitor.currentPlan(defaults: defaults).needConnectedDevices,
                     "an uninstalled connected devices feature is not read, even for the preview")

        monitor.fullMonitorVisible = false
        monitor.metricViewNeeds = SystemMonitorPanelNeeds(system: true)
        defaults.set(true, forKey: AppFeature.monitorCPU.availabilityKey)
        defaults.set(true, forKey: DefaultsKey.menuBarCPU)
        suite.expect(monitor.currentPlan(defaults: defaults).needCPUCores,
                     "a System view reads every core for its per-core bars")
        monitor.metricViewNeeds = .none
        let menuBarCPU = monitor.currentPlan(defaults: defaults)
        suite.expect(menuBarCPU.needCPU && !menuBarCPU.needCPUCores,
                     "a CPU shown only in the menu bar does not read every core")
        monitor.metricViewNeeds = SystemMonitorPanelNeeds(system: true)
        defaults.set(false, forKey: AppFeature.monitorCPU.availabilityKey)
        suite.expect(!monitor.currentPlan(defaults: defaults).needCPUCores,
                     "an uninstalled CPU monitor does not read every core")

        monitor.metricViewNeeds = MetricDetailKind.power.monitorNeeds
        defaults.set(true, forKey: AppFeature.monitorPower.availabilityKey)
        defaults.set(false, forKey: DefaultsKey.menuBarPeripheralBattery)
        suite.expect(!monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "the Power and Battery time detail does not read peripheral batteries")
        defaults.set(true, forKey: DefaultsKey.menuBarPeripheralBattery)
        suite.expect(monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "the menu bar option still reads peripheral batteries on its own")
        defaults.set(false, forKey: DefaultsKey.menuBarPeripheralBattery)
        defaults.set(false, forKey: AppFeature.monitorPower.availabilityKey)
        suite.expect(!monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "an uninstalled Power monitor stops reading peripheral batteries")
        monitor.notchAccessoryMonitoring = true
        let accessoryPlan = monitor.currentPlan(defaults: defaults)
        suite.expect(accessoryPlan.needPeripheralBattery && !accessoryPlan.needPower && !accessoryPlan.needPowerDraw,
                     "accessory-only demand samples batteries without enabling Power Monitoring")
        defaults.set(true, forKey: AppFeature.notch.availabilityKey)
        defaults.set(true, forKey: AppFeature.notchAccessories.availabilityKey)
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(true, forKey: DefaultsKey.notchAccessoriesEnabled)
        suite.expect(NotchAccessorySupport.isEnabled(in: defaults)
                     && AppFeature.activeFeatures(using: .bluetooth,
                        isAvailable: { $0.isAvailable(in: defaults) }, boolFor: defaults.bool(forKey:),
                        stringFor: defaults.string(forKey:)).contains(.notchAccessories),
                     "accessories retain their runtime and Bluetooth demand with Power Monitoring uninstalled")
        monitor.notchAccessoryMonitoring = false
        suite.expect(!monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "releasing accessory demand stops accessory-only battery sampling")
        defaults.set(true, forKey: AppFeature.monitorPower.availabilityKey)
        defaults.set(true, forKey: "monitorPwrPeripherals")
        func powerUsesBluetooth() -> Bool {
            AppFeature.activeFeatures(using: .bluetooth, isAvailable: { $0 == .monitorPower },
                                      boolFor: defaults.bool(forKey:), stringFor: defaults.string(forKey:))
                .contains(.monitorPower)
        }
        suite.expect(!powerUsesBluetooth(), "retired panel options cannot claim Bluetooth access")
        defaults.set(true, forKey: DefaultsKey.menuBarPeripheralBattery)
        suite.expect(powerUsesBluetooth(), "the peripheral battery item accounts for Bluetooth use")
        defaults.set(false, forKey: DefaultsKey.menuBarPeripheralBattery)
        monitor.metricViewNeeds = .none
        suite.expect(!monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "a closed panel does not read peripheral batteries")
        monitor.fullMonitorVisible = true
        suite.expect(!monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "the Settings island preview shows no peripheral battery and does not read one")
        monitor.fullMonitorVisible = false
        monitor.metricViewNeeds = MetricDetailKind.battery.monitorNeeds
        suite.expect(monitor.currentPlan(defaults: defaults).needPeripheralBattery,
                     "Battery detail independently requests peripheral readings")
    }
}
