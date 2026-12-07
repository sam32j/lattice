// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Decorative motion is stepped on the bars' own layers at a limited rate,
/// without a SwiftUI timeline or repeated Canvas drawing in the app process.
struct NotchEqualizerBars: View {
    var isPlaying = true
    var bars = 4
    var barWidth: CGFloat = 2.5
    var height: CGFloat = 14
    var tint: Color = .white
    /// Multi-color artwork palette rendered as a flowing horizontal gradient
    /// ribbon across the waveform bars. Falls back to a harmonious ribbon
    /// derived from `tint` when empty.
    var palette: [Color] = []
    /// Band levels from 0 to 1 read from the player's audio. When present the
    /// bars follow them instead of the stepped synthetic motion.
    var live: [Double]? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let count = max(1, bars)
        NotchEqualizerBridge(animates: isPlaying && !reduceMotion, bars: count,
                             barWidth: barWidth, height: height, tint: NSColor(tint),
                             palette: palette.map(NSColor.init),
                             levels: isPlaying && !reduceMotion ? live : nil)
            .frame(width: CGFloat(count) * barWidth + CGFloat(count - 1) * barWidth * 0.85,
                   height: height)
            // A hosted view has no baseline of its own, so beside text it
            // would hang below the line and make the row taller. The bars
            // stand on the baseline like the glyphs next to them.
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            .alignmentGuide(.lastTextBaseline) { $0[.bottom] }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

private struct NotchEqualizerBridge: NSViewRepresentable {
    let animates: Bool
    let bars: Int
    let barWidth: CGFloat
    let height: CGFloat
    let tint: NSColor
    let palette: [NSColor]
    let levels: [Double]?

    func makeNSView(context: Context) -> NotchEqualizerView { NotchEqualizerView() }

    func updateNSView(_ view: NotchEqualizerView, context: Context) {
        view.configure(animates: animates, bars: bars, barWidth: barWidth, height: height,
                       tint: tint, palette: palette, levels: levels)
    }

    static func dismantleNSView(_ view: NotchEqualizerView, coordinator: ()) { view.stop() }
}

final class NotchEqualizerView: NSView {
    private var bars: [CAGradientLayer] = []
    private var barWidth: CGFloat = 0
    private var height: CGFloat = 0
    private var animates = false
    private var levels: [Double]?
    private var fallbackTint: NSColor = .white
    private var ribbonStops: [(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)] = []
    private var visibilityObservers: [NSObjectProtocol] = []
    /// Each bar's swing: its lowest and highest height, how long it takes
    /// to rise, and how far into its swing it starts.
    private var swings: [(low: CGFloat, high: CGFloat, rise: Double, lead: Double)] = []
    private(set) var motionStart: CFTimeInterval = 0
    /// Set once the view has joined the shared wave, so a hide, a cover or a
    /// display change does not start that wave over.
    private var joinedWave = false
    /// Heights copied from the wave already on screen. Kept through the frames
    /// that show this window, then dropped so the next level can move on.
    private var pinnedHeights: [CGFloat]?
    private lazy var clock = NotchDecorativeClock { [weak self] time in self?.step(at: time) }

    /// Every copy of the wave, the island and the ones on other displays,
    /// measures from this instant. Each copy keeping its own start made the
    /// bars jump when the windows traded places.
    private static let waveOrigin: CFTimeInterval = CACurrentMediaTime()
    static let holdWaveNotification = Notification.Name("NotchEqualizerHoldWave")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        visibilityObservers.forEach(NotificationCenter.default.removeObserver)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(animates: Bool, bars count: Int, barWidth: CGFloat, height: CGFloat,
                   tint: NSColor, palette: [NSColor] = [], levels: [Double]? = nil) {
        let count = max(1, count)
        self.animates = animates
        self.levels = levels
        self.barWidth = barWidth
        self.height = height
        self.fallbackTint = tint
        self.ribbonStops = Self.resolvedRibbonStops(palette: palette)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if bars.count != count {
            bars.forEach { $0.removeFromSuperlayer() }
            bars = (0..<count).map { _ in
                let bar = CAGradientLayer()
                bar.startPoint = CGPoint(x: 0.5, y: 0.0)
                bar.endPoint = CGPoint(x: 0.5, y: 1.0)
                layer?.addSublayer(bar)
                return bar
            }
        }
        applyBarColors()
        CATransaction.commit()
        updateBars()
    }

    private static func resolvedRibbonStops(palette: [NSColor]) -> [(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)] {
        guard !palette.isEmpty else { return [] }
        let colors: [NSColor] = palette.count >= 2
            ? Array(palette.prefix(4))
            : harmoniousRibbon(from: palette[0])
        return colors.compactMap { color in
            guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
            return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent)
        }
    }

    private static func harmoniousRibbon(from color: NSColor) -> [NSColor] {
        guard let rgb = color.usingColorSpace(.sRGB) else { return [color, color] }
        var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, alpha: CGFloat = 0
        rgb.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alpha)
        guard sat >= 0.08 else {
            return [rgb, rgb.withAlphaComponent(0.76), rgb]
        }
        let warmHue = (hue - 0.07 + 1).truncatingRemainder(dividingBy: 1)
        let coolHue = (hue + 0.08).truncatingRemainder(dividingBy: 1)
        let warm = NSColor(hue: warmHue, saturation: min(1, sat * 0.95), brightness: min(1, bri * 1.12), alpha: alpha)
        let cool = NSColor(hue: coolHue, saturation: min(1, sat * 1.05), brightness: min(1, max(0.72, bri * 0.96)), alpha: alpha)
        return [warm, rgb, cool]
    }

    /// Samples a static left-to-right linear gradient across `ribbonStops`
    /// (`position` in `0...1`) so each bar holds a fixed color from the artwork palette.
    private func sampleGradient(at position: Double) -> CGColor {
        let count = ribbonStops.count
        guard count >= 2 else { return fallbackTint.cgColor }
        let clamped = min(1, max(0, position))
        let scaled = clamped * Double(count - 1)
        let idx0 = min(count - 2, Int(scaled))
        let idx1 = idx0 + 1
        let frac = CGFloat(scaled - Double(idx0))
        let c0 = ribbonStops[idx0]
        let c1 = ribbonStops[idx1]
        return NSColor(
            srgbRed: c0.r + (c1.r - c0.r) * frac,
            green: c0.g + (c1.g - c0.g) * frac,
            blue: c0.b + (c1.b - c0.b) * frac,
            alpha: c0.a + (c1.a - c0.a) * frac
        ).cgColor
    }

    private func applyBarColors() {
        guard ribbonStops.count >= 2 else {
            let solid = fallbackTint.cgColor
            for bar in bars {
                bar.colors = nil
                bar.backgroundColor = solid
            }
            return
        }
        let denom = Double(max(1, bars.count - 1))
        for (index, bar) in bars.enumerated() {
            let color = sampleGradient(at: bars.count > 1 ? Double(index) / denom : 0)
            bar.colors = nil
            bar.backgroundColor = color
        }
    }

    func stop() {
        animates = false
        levels = nil
        updateBars()
        visibilityObservers.forEach(NotificationCenter.default.removeObserver)
        visibilityObservers = []
    }

    /// Draws the wave in its present pose. A display change asks for this
    /// while the copy is still covered, so uncovering it does not blink dots.
    func refreshMotion() { updateBars() }

    func barHeights() -> [CGFloat] { bars.map(\.bounds.height) }

    /// Shows `heights` until the window is on screen and the pose is let go.
    /// The island then covers a copy without the bars jumping to their own reading.
    func adopt(heights: [CGFloat]) {
        guard heights.count == bars.count else { return }
        pinnedHeights = heights
        updateBars()
    }

    func releasePose() { pinnedHeights = nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibilityObservers.forEach(NotificationCenter.default.removeObserver)
        visibilityObservers = []
        if let window {
            let names = [NSWindow.didChangeOcclusionStateNotification, Self.holdWaveNotification]
            visibilityObservers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    self?.updateBars()
                }
            }
        }
        updateBars()
    }

    override func viewDidHide() { super.viewDidHide(); updateBars() }
    override func viewDidUnhide() { super.viewDidUnhide(); updateBars() }
    override func layout() { super.layout(); updateBars() }

    var isMoving: Bool { clock.isRunning }

    private func updateBars() {
        let exposed = !isHiddenOrHasHiddenAncestor
            && window?.isVisible == true && window?.occlusionState.contains(.visible) == true
        // Offscreen only to change displays: keep the pose. Dropping to dots
        // and rising again is the blink while music plays.
        let held = (window as? NotchWaveHold)?.holdsWave == true
        let moving = animates && (exposed || held)
        let live = moving ? levels.flatMap { $0.isEmpty ? nil : $0 } : nil
        let center = Double(bars.count - 1) / 2
        swings = bars.indices.map { index in
            let distance = abs(Double(index) - center) / max(1, center)
            let envelope = pow(1 - distance, 1.5)
            return (low: max(barWidth, height * (0.12 + envelope * 0.25)),
                    high: max(barWidth, height * (0.12 + envelope * 0.88)),
                    rise: .pi / (5.2 + Double(index) * 0.61), lead: Double(index) * 0.17)
        }
        let swinging = moving && live == nil && swings.contains { $0.high > $0.low }
        // Metadata, tint and layout updates must not restart the motion.
        // Neither does becoming visible again: every copy shares one origin.
        if swinging, !joinedWave {
            motionStart = Self.waveOrigin
            joinedWave = true
        }
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            var resting: CGFloat = moving ? swings[index].low : barWidth
            // The reader already smooths its levels and sends thirty a
            // second, so a live bar is set straight onto the layer.
            if let live {
                let level = live[NotchAudioLevelSupport.barIndex(index, of: bars.count, bands: live.count)]
                resting = max(barWidth, height * CGFloat(0.1 + 0.9 * min(1, max(0, level))))
            } else if swinging {
                resting = swingHeight(index, at: now)
            }
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: resting)
            bar.position = CGPoint(x: CGFloat(index) * barWidth * 1.85 + barWidth / 2, y: bounds.midY)
            bar.cornerRadius = barWidth / 2
        }
        // The pose already on the other display wins over a fresh reading,
        // including one made because the window just became visible.
        if let pinned = pinnedHeights, pinned.count == bars.count, moving {
            for (index, bar) in bars.enumerated() { bar.bounds.size.height = pinned[index] }
        } else {
            pinnedHeights = nil
        }
        CATransaction.commit()
        if swinging { clock.start(in: self) } else { clock.stop() }
    }

    private func swingHeight(_ index: Int, at time: CFTimeInterval) -> CGFloat {
        let swing = swings[index]
        guard swing.high > swing.low else { return swing.low }
        let travel = NotchDecorativeClock.swing((time - motionStart + swing.lead) / swing.rise)
        return swing.low + (swing.high - swing.low) * CGFloat(travel)
    }

    func step(at time: CFTimeInterval) {
        guard clock.isRunning, pinnedHeights == nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() where index < swings.count {
            bar.bounds.size.height = swingHeight(index, at: time)
        }
        CATransaction.commit()
    }
}

/// A window offscreen only to change displays. The music wave reads this
/// and keeps its pose instead of falling to dots.
protocol NotchWaveHold: AnyObject {
    var holdsWave: Bool { get }
}

extension NSView {
    /// The equalizers under this view draw their present pose. A hosting view
    /// keeps them as descendants, including a copy another display is showing.
    func refreshEqualizerMotion() {
        if let bars = self as? NotchEqualizerView { bars.refreshMotion() }
        subviews.forEach { $0.refreshEqualizerMotion() }
    }

    func collectEqualizerHeights() -> [[CGFloat]] {
        var found: [[CGFloat]] = []
        if let bars = self as? NotchEqualizerView { found.append(bars.barHeights()) }
        subviews.forEach { found.append(contentsOf: $0.collectEqualizerHeights()) }
        return found
    }

    func adoptEqualizerHeights(_ heights: [[CGFloat]]) {
        var remaining = heights
        adoptEqualizerHeights(from: &remaining)
    }

    private func adoptEqualizerHeights(from heights: inout [[CGFloat]]) {
        if let bars = self as? NotchEqualizerView, !heights.isEmpty {
            bars.adopt(heights: heights.removeFirst())
        }
        subviews.forEach { $0.adoptEqualizerHeights(from: &heights) }
    }

    func releaseEqualizerPose() {
        if let bars = self as? NotchEqualizerView { bars.releasePose() }
        subviews.forEach { $0.releaseEqualizerPose() }
    }
}
