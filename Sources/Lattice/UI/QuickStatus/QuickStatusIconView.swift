// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import CoreGraphics
import CoreText
import SwiftUI

/// Exact CoreGraphics menu-bar icon renderer matching Status Trio's 120×120
/// vector geometry, split-gap progress, ink-centered typography/SF Symbols,
/// and 2x supersampled Retina rasterization.
enum QuickStatusIconRenderer {
    // MARK: - 120×120 Canvas Geometry (from Status Trio)

    private static let canvasSize: CGFloat = 120
    private static let artworkCenterX: CGFloat = 59.5
    private static let batteryCenterY: CGFloat = 61.48715261785473
    private static let batteryCenter = CGPoint(x: artworkCenterX, y: batteryCenterY)
    private static let batteryRadius: CGFloat = 51.5
    private static let batteryStart: CGFloat = 148.69008689281117 * .pi / 180
    private static let batterySweep: CGFloat = 242.6198262143777 * .pi / 180

    private static let valueTopGapWidth: CGFloat = 64
    private static let valueTopGapClearance: CGFloat = 6
    private static let boltTopGapWidth: CGFloat = 50

    // Baked user configuration: RingStrokeStyle.light (1.0), batterySymbolScale = 1.0 (textScale 1.8), wifiSymbolScale = 1.6
    private static let batteryLineWidth: CGFloat = 8.0
    private static let volumeArcLineWidth: CGFloat = 7.0
    private static let valueFontSize: CGFloat = 20.0 * 1.8 // 36pt on 120×120 canvas
    private static let boltCalibration: CGFloat = 220.0 / 180.0
    private static let boltPivot = CGPoint(x: artworkCenterX, y: 2.1)
    private static let plugHeightScale: CGFloat = 1.2
    private static let centerSymbolPointSize: CGFloat = 38.0 * 1.6 // 60.8pt on 120×120 canvas
    private static let inactiveTrackAlpha: CGFloat = 0.22

    private static let volumeArcStartAngle: CGFloat = 121.82 * .pi / 180
    private static let volumeArcEndAngle: CGFloat = 59.12 * .pi / 180
    private static let volumeDotRadius: CGFloat = 5.5
    private static let volumeDotCenters: [CGPoint] = [
        CGPoint(x: 33, y: 104.2),
        CGPoint(x: 50.5, y: 111.2),
        CGPoint(x: 68.5, y: 111.7),
        CGPoint(x: 86, y: 105.8),
    ]

    private static let ethernetStrokeWidth: CGFloat = 4.886659979939819
    private static let ethernetDotRadius: CGFloat = 2.4433299899699095
    private static let ethernetSourceBounds = CGRect(x: 56.132, y: 75.812, width: 87.736, height: 46.376)
    private static let ethernetTargetBounds = CGRect(x: 31.5, y: 51.19959879638917, width: 56, height: 29.60080240722166)

    // MARK: - Ink Offset Cache

    private struct SymbolInkKey: Hashable {
        let name: String
        let variableValue: Double
        let pointSize: Double
    }

    private static let cacheLock = NSLock()
    private static var symbolInkOffsetCache: [SymbolInkKey: CGFloat] = [:]

    private static let plugSymbolName: String = {
        for name in ["powerplug.portrait.fill", "powerplug.fill", "bolt.fill"] {
            if NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
                return name
            }
        }
        return "bolt.fill"
    }()

    private static let plugHeightPerPoint: CGFloat = {
        let ref: CGFloat = 200
        let config = NSImage.SymbolConfiguration(pointSize: ref, weight: .semibold)
        if let img = NSImage(systemSymbolName: plugSymbolName, accessibilityDescription: nil)?.withSymbolConfiguration(config),
           img.size.height.isFinite, img.size.height > 0 {
            return img.size.height / ref
        }
        return 1.34
    }()

    // MARK: - Public Entry Points

    /// Renders a crisp 2x-supersampled Retina `NSImage` ready for `NSStatusBarButton.image`.
    /// When the battery ring is monochrome (`.normal`), returns a template image so macOS
    /// natively adapts it to any menu bar appearance or Space transition.
    static func menuBarImage(
        state: QuickStatusIconState,
        middleSource: QuickStatusMiddleSource,
        prioritizeNetworkErrors: Bool,
        volumeStyle: QuickStatusVolumeStyle,
        size: CGFloat = 24,
        scale: CGFloat = 2,
        appearance: NSAppearance? = nil
    ) -> NSImage? {
        let isTemplate = state.battery.colorRole == .normal
        guard let cgImage = renderCGImage(
            state: state,
            middleSource: middleSource,
            prioritizeNetworkErrors: prioritizeNetworkErrors,
            volumeStyle: volumeStyle,
            size: size,
            scale: scale,
            appearance: appearance,
            supersample: 2
        ) else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: size, height: size))
        image.isTemplate = isTemplate
        return image
    }

    /// Renders a high-DPI preview image for SwiftUI Settings cards.
    static func previewImage(
        state: QuickStatusIconState,
        middleSource: QuickStatusMiddleSource,
        prioritizeNetworkErrors: Bool,
        volumeStyle: QuickStatusVolumeStyle,
        size: CGFloat = 32,
        scale: CGFloat = 2,
        darkMode: Bool
    ) -> NSImage? {
        let appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        guard let cgImage = renderCGImage(
            state: state,
            middleSource: middleSource,
            prioritizeNetworkErrors: prioritizeNetworkErrors,
            volumeStyle: volumeStyle,
            size: size,
            scale: scale,
            appearance: appearance,
            supersample: 2
        ) else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: size, height: size))
        image.isTemplate = false
        return image
    }

    // MARK: - CoreGraphics Supersampled Rasterizer

    private static func renderCGImage(
        state: QuickStatusIconState,
        middleSource: QuickStatusMiddleSource,
        prioritizeNetworkErrors: Bool,
        volumeStyle: QuickStatusVolumeStyle,
        size: CGFloat,
        scale: CGFloat,
        appearance: NSAppearance?,
        supersample: Int
    ) -> CGImage? {
        guard size.isFinite, scale.isFinite, size > 0, scale > 0 else { return nil }
        let ss = max(1, min(4, supersample))
        let workingScale = scale * CGFloat(ss)
        let workingDim = Int((size * workingScale).rounded(.up))
        guard workingDim > 0, workingDim <= 4096,
              let ctx = makeBitmapContext(dimension: workingDim) else { return nil }

        let resolvedAppearance = appearance ?? NSAppearance.currentDrawing()
        let palette = resolvePalette(appearance: resolvedAppearance)

        ctx.scaleBy(x: workingScale, y: workingScale)
        drawScene(
            state: state,
            middleSource: middleSource,
            prioritizeNetworkErrors: prioritizeNetworkErrors,
            volumeStyle: volumeStyle,
            in: ctx,
            size: size,
            palette: palette
        )
        guard let hiImage = ctx.makeImage() else { return nil }
        guard ss > 1 else { return hiImage }

        let finalDim = Int((size * scale).rounded(.up))
        guard finalDim > 0, finalDim <= 4096,
              let finalCtx = makeBitmapContext(dimension: finalDim) else { return hiImage }
        finalCtx.interpolationQuality = .high
        finalCtx.draw(hiImage, in: CGRect(x: 0, y: 0, width: finalDim, height: finalDim))
        return finalCtx.makeImage() ?? hiImage
    }

    private static func makeBitmapContext(dimension: Int) -> CGContext? {
        CGContext(
            data: nil,
            width: dimension,
            height: dimension,
            bitsPerComponent: 8,
            bytesPerRow: dimension * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    // MARK: - Appearance & Color Resolution

    private struct ResolvedPalette {
        let foreground: CGColor
        let inactive: CGColor
        let critical: CGColor
        let lowPower: CGColor
        let charging: CGColor
        let lowWarning: CGColor
    }

    private static func resolvePalette(appearance: NSAppearance) -> ResolvedPalette {
        let match = appearance.bestMatch(from: [.aqua, .darkAqua])
        var isDark = match == .darkAqua
        var critical = CGColor(red: 1.0, green: 59.0 / 255.0, blue: 48.0 / 255.0, alpha: 1)
        var lowPower = CGColor(red: 1.0, green: 204.0 / 255.0, blue: 0.0, alpha: 1)
        var charging = CGColor(red: 52.0 / 255.0, green: 199.0 / 255.0, blue: 89.0 / 255.0, alpha: 1)
        var lowWarning = CGColor(red: 1.0, green: 149.0 / 255.0, blue: 0.0, alpha: 1)

        appearance.performAsCurrentDrawingAppearance {
            if match == nil {
                let brightness = NSColor.labelColor.usingColorSpace(.deviceRGB)?.brightnessComponent ?? 0
                isDark = brightness > 0.5
            }
            critical = NSColor.systemRed.usingColorSpace(.deviceRGB)?.cgColor ?? critical
            lowPower = NSColor.systemYellow.usingColorSpace(.deviceRGB)?.cgColor ?? lowPower
            charging = NSColor.systemGreen.usingColorSpace(.deviceRGB)?.cgColor ?? charging
            lowWarning = NSColor.systemOrange.usingColorSpace(.deviceRGB)?.cgColor ?? lowWarning
        }

        let fg = CGColor(gray: isDark ? 1 : 0, alpha: 1)
        let inactive = fg.copy(alpha: inactiveTrackAlpha) ?? fg
        return ResolvedPalette(
            foreground: fg,
            inactive: inactive,
            critical: critical,
            lowPower: lowPower,
            charging: charging,
            lowWarning: lowWarning
        )
    }

    private static func ringColor(for role: QuickStatusBatteryColorRole, palette: ResolvedPalette) -> CGColor {
        switch role {
        case .critical: return palette.critical
        case .lowPower: return palette.lowPower
        case .charging: return palette.charging
        case .lowWarning: return palette.lowWarning
        case .normal: return palette.foreground
        }
    }

    // MARK: - Scene Drawing (120×120 Flipped Canvas)

    private static func drawScene(
        state: QuickStatusIconState,
        middleSource: QuickStatusMiddleSource,
        prioritizeNetworkErrors: Bool,
        volumeStyle: QuickStatusVolumeStyle,
        in ctx: CGContext,
        size: CGFloat,
        palette: ResolvedPalette
    ) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        let s = size / canvasSize
        ctx.translateBy(x: 0, y: size)
        ctx.scaleBy(x: s, y: -s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        drawBatteryRingAndAccessory(state.battery, in: ctx, palette: palette)
        drawCenterGlyph(
            state: state,
            middleSource: middleSource,
            prioritizeNetworkErrors: prioritizeNetworkErrors,
            in: ctx,
            foreground: palette.foreground
        )
        drawVolumeFooter(state.volume, style: volumeStyle, in: ctx, palette: palette)
    }

    // MARK: - Outer Battery Ring + Top Gap Accessory

    private static func drawBatteryRingAndAccessory(
        _ battery: QuickStatusBatteryState,
        in ctx: CGContext,
        palette: ResolvedPalette
    ) {
        let color = ringColor(for: battery.colorRole, palette: palette)
        let showsBolt = battery.isCharging
        let showsPlug = !battery.isCharging && (battery.isConnectedToPower || !battery.isPresent)
        let valueText = battery.isPresent ? "\(battery.percentage)" : nil

        let topGapWidth: CGFloat
        if showsBolt || showsPlug {
            topGapWidth = boltTopGapWidth
        } else if let text = valueText {
            let line = makeValueLine(text, color: color, fontSize: valueFontSize)
            let inkWidth = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds]).width
            topGapWidth = valueGapWidth(clearingInkWidth: inkWidth)
        } else {
            topGapWidth = valueTopGapWidth
        }

        // Split-gap progress: left visible half is 0–50%, right visible half is 50–100%.
        let drawProgress = splitFillProgress(forProgress: battery.progress, topGapWidth: topGapWidth)

        // Inactive groove
        ctx.setLineWidth(batteryLineWidth)
        ctx.setStrokeColor(palette.inactive)
        ctx.addPath(batteryArc(from: 0, to: 1, topGapWidth: topGapWidth))
        ctx.strokePath()

        // Active fill
        if drawProgress > 0 {
            ctx.setLineWidth(batteryLineWidth)
            ctx.setStrokeColor(color)
            ctx.addPath(batteryArc(from: 0, to: drawProgress, topGapWidth: topGapWidth))
            ctx.strokePath()
        }

        // Top accessory with Status Trio's subtle drop shadow
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: 0.75),
            blur: 0.75,
            color: CGColor(gray: 0, alpha: 0.38)
        )
        defer { ctx.restoreGState() }

        if showsBolt {
            let scale = chargingBoltScale()
            ctx.setFillColor(color)
            ctx.addPath(chargingBoltPath(scale: scale))
            ctx.fillPath()
        } else if showsPlug {
            let scale = chargingBoltScale()
            let boltHeight = chargingBoltPath(scale: 1).boundingBoxOfPath.height
            let targetHeight = boltHeight * scale * plugHeightScale
            let pointSize = max(12, targetHeight / plugHeightPerPoint)
            let center = topIndicatorCenter(boltScale: scale)
            drawOfficialSymbol(
                name: plugSymbolName,
                variableValue: 1.0,
                pointSize: pointSize,
                center: center,
                foreground: color,
                in: ctx
            )
        } else if let text = valueText {
            let line = makeValueLine(text, color: color, fontSize: valueFontSize)
            let inkBounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
            let baseline = valueBaseline(fontSize: valueFontSize)
            ctx.setFillColor(color)
            ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            ctx.textPosition = CGPoint(x: baseline.x - inkBounds.midX, y: baseline.y)
            CTLineDraw(line, ctx)
        }
    }

    // MARK: - Center Glyph (Bluetooth Audio / Wi-Fi / Hotspot / Ethernet)

    private static func drawCenterGlyph(
        state: QuickStatusIconState,
        middleSource: QuickStatusMiddleSource,
        prioritizeNetworkErrors: Bool,
        in ctx: CGContext,
        foreground: CGColor
    ) {
        if middleSource == .bluetoothDevice,
           state.volume.isBluetoothAudioOutput,
           let btSymbol = state.volume.activeBluetoothSymbol,
           !(prioritizeNetworkErrors && state.isNetworkOffline) {
            drawOfficialSymbol(
                name: btSymbol,
                variableValue: 1.0,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground,
                in: ctx
            )
            return
        }

        if state.connection == .ethernet {
            drawEthernet(in: ctx, foreground: foreground)
            return
        }

        switch state.wifi {
        case .connected(let bars, _, _, _):
            let clamped = min(3, max(0, bars))
            let variableValue = clamped == 0 ? 0.0 : Double(clamped) / 3.0
            drawOfficialSymbol(
                name: "wifi",
                variableValue: variableValue,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground,
                in: ctx
            )
        case .hotspot:
            drawOfficialSymbol(
                name: "personalhotspot",
                variableValue: 1.0,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground,
                in: ctx
            )
        case .temporary, .shared:
            drawOfficialSymbol(
                name: "wifi",
                variableValue: 1.0,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground,
                in: ctx
            )
        case .noInternet:
            drawOfficialSymbol(
                name: "wifi.exclamationmark",
                variableValue: 1.0,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground,
                in: ctx
            )
        case .notAssociated:
            drawOfficialSymbol(
                name: "wifi",
                variableValue: 0.0,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground.copy(alpha: 0.45) ?? foreground,
                in: ctx
            )
        case .off, .unavailable:
            drawOfficialSymbol(
                name: "wifi.slash",
                variableValue: 1.0,
                pointSize: centerSymbolPointSize,
                center: batteryCenter,
                foreground: foreground,
                in: ctx
            )
        }
    }

    // MARK: - Bottom Volume Indicator (Smooth Linear Arc or 4 Dots)

    private static func drawVolumeFooter(
        _ volume: QuickStatusVolumeState,
        style: QuickStatusVolumeStyle,
        in ctx: CGContext,
        palette: ResolvedPalette
    ) {
        switch style {
        case .arc:
            ctx.setLineWidth(volumeArcLineWidth)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(palette.inactive)
            ctx.addPath(volumeArcTrack())
            ctx.strokePath()

            let progress = volume.effectiveScalar
            if progress > 0.001 {
                ctx.setLineWidth(volumeArcLineWidth)
                ctx.setLineCap(.round)
                ctx.setStrokeColor(palette.foreground)
                ctx.addPath(volumeArcFill(progress: progress))
                ctx.strokePath()
            }
        case .dots:
            let activeCount = volume.dotSteps
            for (idx, center) in volumeDotCenters.enumerated() {
                ctx.setFillColor(idx < activeCount ? palette.foreground : palette.inactive)
                ctx.fillEllipse(in: CGRect(
                    x: center.x - volumeDotRadius,
                    y: center.y - volumeDotRadius,
                    width: volumeDotRadius * 2,
                    height: volumeDotRadius * 2
                ))
            }
        }
    }

    // MARK: - Geometry Helpers (from StatusIconGeometry)

    private static func batteryGapFraction(topGapWidth: CGFloat) -> Double {
        guard topGapWidth.isFinite, topGapWidth > 0 else { return 0 }
        let arcLength = batteryRadius * batterySweep
        guard arcLength > 0 else { return 0 }
        return min(1, max(0, Double(topGapWidth / arcLength)))
    }

    private static func valueGapWidth(clearingInkWidth inkWidth: CGFloat) -> CGFloat {
        guard inkWidth.isFinite, inkWidth > 0 else { return valueTopGapWidth }
        let halfSpan = inkWidth / 2 + valueTopGapClearance
        let ratio = min(1, max(0, Double(halfSpan / batteryRadius)))
        let required = 2 * batteryRadius * CGFloat(asin(ratio))
        guard required.isFinite else { return valueTopGapWidth }
        return max(valueTopGapWidth, required)
    }

    private static func splitFillProgress(forProgress progress: Double, topGapWidth: CGFloat) -> Double {
        let clamped = min(1, max(0, progress.isFinite ? progress : 0))
        let gap = batteryGapFraction(topGapWidth: topGapWidth)
        let visibleLength = 1 - gap
        guard visibleLength > 0 else { return 0 }
        let visibleCoord = clamped * visibleLength
        let gapStart = visibleLength / 2
        return visibleCoord <= gapStart ? visibleCoord : visibleCoord + gap
    }

    private static func batteryArc(from start: Double, to end: Double, topGapWidth: CGFloat) -> CGPath {
        let s = min(1, max(0, start))
        let e = min(1, max(0, end))
        let path = CGMutablePath()
        guard e > s else { return path }

        let gap = batteryGapFraction(topGapWidth: topGapWidth)
        let gapStart = (1 - gap) / 2
        let gapEnd = gapStart + gap

        // Each visible segment is its own subpath. Appending the second arc to
        // the first with `addArc` would join them with a straight line across
        // the top gap (under the value / bolt).
        let firstEnd = min(e, gapStart)
        if firstEnd > s {
            path.addPath(ringSegment(from: s, to: firstEnd))
        }
        let secondStart = max(s, gapEnd)
        if e > secondStart {
            path.addPath(ringSegment(from: secondStart, to: e))
        }
        return path
    }

    private static func ringSegment(from start: Double, to end: Double) -> CGPath {
        let segment = CGMutablePath()
        segment.addArc(
            center: batteryCenter,
            radius: batteryRadius,
            startAngle: batteryStart + batterySweep * CGFloat(start),
            endAngle: batteryStart + batterySweep * CGFloat(end),
            clockwise: false
        )
        return segment
    }

    private static func volumeArcTrack() -> CGPath {
        let path = CGMutablePath()
        path.addArc(
            center: batteryCenter,
            radius: batteryRadius,
            startAngle: volumeArcStartAngle,
            endAngle: volumeArcEndAngle,
            clockwise: true
        )
        return path
    }

    private static func volumeArcFill(progress: Double) -> CGPath {
        let clamped = min(1, max(0, progress))
        let path = CGMutablePath()
        guard clamped > 0 else { return path }
        let sweep = volumeArcStartAngle - volumeArcEndAngle
        let end = volumeArcStartAngle - sweep * CGFloat(clamped)
        path.addArc(
            center: batteryCenter,
            radius: batteryRadius,
            startAngle: volumeArcStartAngle,
            endAngle: end,
            clockwise: true
        )
        return path
    }

    private static func valueFont(size: CGFloat) -> NSFont {
        let fallback = NSFont.systemFont(ofSize: size, weight: .bold)
        guard let descriptor = fallback.fontDescriptor.withDesign(.rounded) else { return fallback }
        return NSFont(descriptor: descriptor, size: size) ?? fallback
    }

    private static func makeValueLine(_ text: String, color: CGColor, fontSize: CGFloat) -> CTLine {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: valueFont(size: fontSize),
            .kern: -fontSize * 0.04,
            .foregroundColor: NSColor(cgColor: color) ?? .white,
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    }

    private static func valueBaseline(fontSize: CGFloat) -> CGPoint {
        let slope: CGFloat = (24.0 - 17.0) / (32.0 - 20.0)
        return CGPoint(x: artworkCenterX, y: 17.0 + (fontSize - 20.0) * slope)
    }

    private static func chargingBoltScale() -> CGFloat {
        let boltHeight = chargingBoltPath(scale: 1).boundingBoxOfPath.height
        let refLine = CTLineCreateWithAttributedString(
            NSAttributedString(string: "100", attributes: [.font: valueFont(size: valueFontSize)])
        )
        let glyphHeight = CTLineGetBoundsWithOptions(refLine, [.useGlyphPathBounds]).height
        let targetHeight = (glyphHeight > 0 ? glyphHeight : boltHeight) * boltCalibration
        return boltHeight > 0 ? targetHeight / boltHeight : boltCalibration
    }

    private static func topIndicatorCenter(boltScale: CGFloat) -> CGPoint {
        let bolt = chargingBoltPath(scale: 1).boundingBoxOfPath
        return CGPoint(x: artworkCenterX, y: boltPivot.y + (bolt.midY - boltPivot.y) * boltScale)
    }

    private static func chargingBoltPath(scale: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 62.1, y: 2.2))
        path.addQuadCurve(to: CGPoint(x: 62.6, y: 3.3), control: CGPoint(x: 62.8, y: 2.5))
        path.addLine(to: CGPoint(x: 61.2, y: 7.8))
        path.addLine(to: CGPoint(x: 65.9, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 67.3, y: 8.6), control: CGPoint(x: 66.9, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 67.0, y: 10.0), control: CGPoint(x: 67.6, y: 9.3))
        path.addLine(to: CGPoint(x: 57.0, y: 21.3))
        path.addQuadCurve(to: CGPoint(x: 55.6, y: 21.6), control: CGPoint(x: 56.4, y: 22.0))
        path.addQuadCurve(to: CGPoint(x: 55.3, y: 20.5), control: CGPoint(x: 55.0, y: 21.3))
        path.addLine(to: CGPoint(x: 57.4, y: 14.1))
        path.addLine(to: CGPoint(x: 52.9, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 51.6, y: 13.3), control: CGPoint(x: 52.0, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 51.9, y: 12.0), control: CGPoint(x: 51.3, y: 12.6))
        path.addLine(to: CGPoint(x: 61.1, y: 2.7))
        path.addQuadCurve(to: CGPoint(x: 62.1, y: 2.2), control: CGPoint(x: 61.6, y: 2.1))
        path.closeSubpath()

        guard scale.isFinite, scale > 0, scale != 1 else { return path }
        var transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: boltPivot.x * (1 - scale),
            ty: boltPivot.y * (1 - scale)
        )
        return path.copy(using: &transform) ?? path
    }

    private static func drawEthernet(in ctx: CGContext, foreground: CGColor) {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let sx = ethernetTargetBounds.width / ethernetSourceBounds.width
            let sy = ethernetTargetBounds.height / ethernetSourceBounds.height
            return CGPoint(
                x: ethernetTargetBounds.minX + (x - ethernetSourceBounds.minX) * sx,
                y: ethernetTargetBounds.minY + (y - ethernetSourceBounds.minY) * sy
            )
        }
        ctx.setStrokeColor(foreground)
        ctx.setLineWidth(ethernetStrokeWidth)
        for poly in [
            [pt(79.32, 79.64), pt(59.96, 99), pt(79.32, 118.36)],
            [pt(120.68, 79.64), pt(140.04, 99), pt(120.68, 118.36)],
        ] {
            ctx.beginPath()
            ctx.move(to: poly[0])
            ctx.addLine(to: poly[1])
            ctx.addLine(to: poly[2])
            ctx.strokePath()
        }
        ctx.setFillColor(foreground)
        for p in [pt(84.688, 99), pt(100, 99), pt(115.312, 99)] {
            ctx.fillEllipse(in: CGRect(
                x: p.x - ethernetDotRadius,
                y: p.y - ethernetDotRadius,
                width: ethernetDotRadius * 2,
                height: ethernetDotRadius * 2
            ))
        }
    }

    // MARK: - Ink-Centered SF Symbol Drawing

    private static func drawOfficialSymbol(
        name: String,
        variableValue: Double,
        pointSize: CGFloat,
        center: CGPoint,
        foreground: CGColor,
        in ctx: CGContext
    ) {
        let nsColor = NSColor(cgColor: foreground) ?? .labelColor
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(.init(hierarchicalColor: nsColor))
        let symbolImage = NSImage(
            systemSymbolName: name,
            variableValue: variableValue,
            accessibilityDescription: nil
        )?.withSymbolConfiguration(config)
            ?? NSImage(systemSymbolName: "wifi", variableValue: 1.0, accessibilityDescription: nil)?
                .withSymbolConfiguration(config)
        guard let image = symbolImage else { return }

        let key = SymbolInkKey(name: name, variableValue: variableValue, pointSize: Double(pointSize))
        let inkOffsetX = cachedInkOffsetX(for: key, image: image)

        ctx.saveGState()
        defer { ctx.restoreGState() }
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = gc

        ctx.scaleBy(x: 1, y: -1)
        let targetRect = CGRect(
            x: center.x - image.size.width / 2 - inkOffsetX,
            y: -(center.y + image.size.height / 2),
            width: image.size.width,
            height: image.size.height
        )
        image.draw(in: targetRect)
    }

    private static func cachedInkOffsetX(for key: SymbolInkKey, image: NSImage) -> CGFloat {
        cacheLock.lock()
        if let cached = symbolInkOffsetCache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let measured = measureInkCenterOffsetX(of: image)
        cacheLock.lock()
        if symbolInkOffsetCache.count > 128 { symbolInkOffsetCache.removeAll(keepingCapacity: true) }
        symbolInkOffsetCache[key] = measured
        cacheLock.unlock()
        return measured
    }

    private static func measureInkCenterOffsetX(of image: NSImage) -> CGFloat {
        let pixelScale: CGFloat = 4
        let width = Int((image.size.width * pixelScale).rounded(.up))
        let height = Int((image.size.height * pixelScale).rounded(.up))
        guard width > 0, height > 0, width <= 2048, height <= 2048,
              let ctx = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return 0 }

        ctx.scaleBy(x: pixelScale, y: pixelScale)
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        image.draw(in: CGRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = ctx.data else { return 0 }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        let rowStride = ctx.bytesPerRow
        var minX = width
        var maxX = -1
        for y in 0..<height {
            let row = y * rowStride
            for x in 0..<width where bytes[row + x * 4 + 3] > 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
            }
        }
        guard minX <= maxX else { return 0 }
        let inkMidX = (CGFloat(minX) + CGFloat(maxX) + 1) / 2 / pixelScale
        return inkMidX - image.size.width / 2
    }
}

/// SwiftUI preview wrapper backed by the exact same CoreGraphics renderer as the menu bar icon.
struct QuickStatusIconView: View {
    @Environment(\.colorScheme) private var colorScheme
    let state: QuickStatusIconState
    let middleSource: QuickStatusMiddleSource
    let prioritizeNetworkErrors: Bool
    let volumeStyle: QuickStatusVolumeStyle
    var size: CGFloat = 32

    var body: some View {
        if let image = QuickStatusIconRenderer.previewImage(
            state: state,
            middleSource: middleSource,
            prioritizeNetworkErrors: prioritizeNetworkErrors,
            volumeStyle: volumeStyle,
            size: size,
            scale: 2,
            darkMode: colorScheme == .dark
        ) {
            Image(nsImage: image)
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Color.clear.frame(width: size, height: size)
        }
    }
}
