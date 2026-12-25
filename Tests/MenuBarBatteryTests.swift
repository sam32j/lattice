// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Production battery segments, attributed attachments and image drawing with
/// isolated preferences and readings. No status item or hardware is opened.
enum MenuBarBatteryTests {
    enum ReviewDefaults { static var current: UserDefaults! }
    enum MenuBarMetric { case battery, batteryTemperature }
    struct SystemSnapshot {
        var power: PowerReading?
        var batteryTemperature: Double?
    }
    enum Renderer {
        typealias MenuBarSegment = MenuBarBatteryTests.MenuBarSegment
        typealias MenuBarBlockStyle = MenuBarBatteryTests.MenuBarBlockStyle
        typealias SystemSnapshot = MenuBarBatteryTests.SystemSnapshot
        typealias MenuBarMetric = MenuBarBatteryTests.MenuBarMetric
        typealias MemoryPressure = MenuBarBatteryTests.MemoryPressure
        typealias MonitorLevel = MenuBarBatteryTests.MonitorLevel
        typealias PowerReading = MenuBarBatteryTests.PowerReading
        typealias ReviewDefaults = MenuBarBatteryTests.ReviewDefaults
        typealias MenuBarMetricSpacing = MenuBarBatteryTests.MenuBarMetricSpacing
        typealias MenuBarMetricAppearance = MenuBarBatteryTests.MenuBarMetricAppearance
        static let blockImageCache = NSCache<NSString, NSImage>()
        static let legacyBlockAttachmentNudge: CGFloat = 0
        static var style = MenuBarBlockStyle.dense
        static var overrideSegments: [MenuBarSegment]?
        static func blockJoined(_ groups: [[MenuBarSegment]], style: MenuBarBlockStyle) -> [MenuBarSegment] {
            groups.flatMap { $0 }
        }
        static func segments(for snapshot: SystemSnapshot, metrics: [MenuBarMetric], allowStacked: Bool) -> [MenuBarSegment] {
            overrideSegments ?? blockSegments(for: snapshot, metrics: metrics, style: style)
        }
        static func usesStackedLayout(for snapshot: SystemSnapshot, metrics: [MenuBarMetric], allowStacked: Bool) -> Bool { false }
        // Unrelated branches of the production attributed-string renderer
        // must not be reached by this battery-only fixture.
        static func symbolAttachment(named: String, stacked: Bool, enlarged: Bool = false) -> NSAttributedString { preconditionFailure() }
        static func usageBarBlockAttachment(label: String, fraction: Double?, level: MonitorLevel,
                                            style: MenuBarBlockStyle,
                                            pressure: MemoryPressure?) -> NSAttributedString { preconditionFailure() }
        static func networkBlockAttachment(down: String, up: String, style: MenuBarBlockStyle) -> NSAttributedString { preconditionFailure() }
        static func diskActivityBlockAttachment(read: String, write: String, style: MenuBarBlockStyle) -> NSAttributedString { preconditionFailure() }
    }

    static func run(_ suite: TestSuite) {
        let domain = "io.github.sam32j.lattice.tests.menu-bar-battery"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        ReviewDefaults.current = defaults
        defer {
            defaults.removePersistentDomain(forName: domain)
            ReviewDefaults.current = nil
            Renderer.overrideSegments = nil
            Renderer.blockImageCache.removeAllObjects()
        }
        defaults.set(true, forKey: DefaultsKey.menuBarCombineBattery)
        segmentContracts(suite, defaults: defaults)
        imageContracts(suite, defaults: defaults)
        levelContracts(suite)
    }

    /// One level for every surface: usage at 70% and 90%, battery at 20%
    /// and 10% left, memory by the pressure macOS reports.
    private static func levelContracts(_ suite: TestSuite) {
        suite.expect(MonitorLevel.usage(0.69) == .normal && MonitorLevel.usage(0.70) == .elevated
                        && MonitorLevel.usage(0.89) == .elevated && MonitorLevel.usage(0.90) == .critical,
                     "usage turns elevated at seventy percent and critical at ninety")
        suite.expect(MonitorLevel.remaining(0.21) == .normal && MonitorLevel.remaining(0.20) == .elevated
                        && MonitorLevel.remaining(0.10) == .critical,
                     "a battery turns elevated at twenty percent left and critical at ten")
        suite.expect(MonitorLevel.memory(pressure: .normal, fraction: 0.95) == .normal
                        && MonitorLevel.memory(pressure: .warning, fraction: 0.20) == .elevated
                        && MonitorLevel.memory(pressure: .critical, fraction: nil) == .critical,
                     "memory follows the pressure macOS reports, not how much is in use")
        suite.expect(MonitorLevel.memory(pressure: .unknown, fraction: 0.92) == .critical
                        && MonitorLevel.memory(pressure: nil, fraction: nil) == .normal,
                     "memory falls back to its share in use only when there is no pressure reading")
        suite.expect(MonitorLevel.elevated.statusColor == MonitorLevel.elevated.fillColor
                        && MonitorLevel.critical.statusColor == MonitorLevel.critical.fillColor,
                     "a mark and a fill share the same color once a reading needs attention")
    }

    private static func snapshot(_ percent: Int? = 10, temperature: Double? = 35, plugged: Bool = false) -> SystemSnapshot {
        var power = PowerReading()
        power.chargePercent = percent
        power.externalConnected = plugged
        return SystemSnapshot(power: power, batteryTemperature: temperature)
    }

    private static func segmentContracts(_ suite: TestSuite, defaults: UserDefaults) {
        for style in [MenuBarBlockStyle.readable, .dense] {
            for metrics: [MenuBarMetric] in [[.battery, .batteryTemperature], [.batteryTemperature, .battery]] {
                for percent in [10, 15, 25] {
                    let segments = Renderer.blockSegments(for: snapshot(percent), metrics: metrics, style: style)
                    suite.expect(segments.count == 1, "battery metrics combine in either order and block style")
                    if case let .metricBlock(label, value, minimum, _, pressure)? = segments.first {
                        suite.expect(label == "BAT" && value == "\(percent)% 35°" && minimum == "100% 999°" && pressure == nil,
                                     "the combined block preserves the reading, reserved width and absence of a pressure dot")
                    } else { suite.expect(false, "charge and temperature remain one metric block") }
                }
            }
            for input in [snapshot(10, temperature: nil), snapshot(10)] {
                let metrics: [MenuBarMetric] = input.batteryTemperature == nil ? [.battery, .batteryTemperature] : [.battery]
                let segments = Renderer.blockSegments(for: input, metrics: metrics, style: style)
                if case let .batteryBlock(percent, _, _, _)? = segments.first {
                    suite.expect(percent == 10, "the battery block keeps the charge")
                } else { suite.expect(false, "charge without a combined temperature keeps the battery block") }
            }
        }
    }

    private static func imageContracts(_ suite: TestSuite, defaults: UserDefaults) {
        func image(metrics: [MenuBarMetric] = [.battery, .batteryTemperature]) -> NSImage? {
            let attributed = Renderer.attributed(for: snapshot(), metrics: metrics)
            return attributed.length > 0 ? (attributed.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment)?.image : nil
        }
        for spacing in ["standard", "compact"] {
            defaults.set(spacing, forKey: DefaultsKey.menuBarMetricSpacing)
            for style in [MenuBarBlockStyle.readable, .dense] {
                Renderer.style = style
                for metrics: [MenuBarMetric] in [[.battery, .batteryTemperature], [.battery]] {
                    let reading = image(metrics: metrics)
                    suite.expect(reading != nil && reading === image(metrics: metrics),
                                 "the renderer reuses a battery image with identical readings and spacing")
                }
            }
        }
        Renderer.overrideSegments = [.metricBlock(label: "RAM", value: "42%", minimumValue: "100%", style: .dense, pressure: .warning)]
        let memory = image()
        suite.expect(memory.map { matchingPixels($0, color: .systemOrange) > 0 && matchingPixels($0, color: .systemRed) == 0 } == true,
                     "memory pressure draws in the shared elevated color")
        Renderer.overrideSegments = nil
    }

    /// Force the actual NSImage drawing closure into a bitmap and inspect its
    /// pixels. This proves image color, not the appearance of a live status item.
    private static func matchingPixels(_ image: NSImage, color: NSColor) -> Int {
        var matches = 0
        NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance {
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                                           pixelsWide: Int(ceil(image.size.width * 2)), pixelsHigh: Int(ceil(image.size.height * 2)),
                                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            bitmap.size = image.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .copy, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            guard let target = color.usingColorSpace(.deviceRGB) else { return }
            for x in 0..<bitmap.pixelsWide {
                for y in 0..<bitmap.pixelsHigh {
                    guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), pixel.alphaComponent > 0.5 else { continue }
                    if abs(pixel.redComponent - target.redComponent) < 0.08
                        && abs(pixel.greenComponent - target.greenComponent) < 0.08
                        && abs(pixel.blueComponent - target.blueComponent) < 0.08 { matches += 1 }
                }
            }
        }
        return matches
    }
}
