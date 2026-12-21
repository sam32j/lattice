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
    /// The width each bar is drawn at, and the slot it stands in. The bars
    /// are drawn as the system's are, a touch narrower than their slot and
    /// closer together, and keep to the trailing end of the room the layout
    /// gives them, so the edge they sit against keeps its inset.
    private var barWidth: CGFloat = 0
    private var slot: CGFloat = 0
    static let stroke: CGFloat = 0.944
    /// From one bar's centre to the next, in drawn bar widths.
    static let pitch: CGFloat = 1.65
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
    /// Following the player's levels, each bar is a weight on a spring
    /// pulled toward its level: it gathers speed, carries on a little past
    /// and settles, as the system's own wave does, rather than standing at
    /// whatever each reading says.
    private var liveTargets: [CGFloat]?
    private var springHeights: [CGFloat] = []
    private var springSpeeds: [CGFloat] = []
    private var springTime: CFTimeInterval = 0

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
        self.barWidth = barWidth * Self.stroke
        self.slot = barWidth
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
        // Only the cover's own colours, at most four: one it is made of
        // alone colours every bar.
        guard !palette.isEmpty else { return [] }
        return palette.prefix(4).compactMap { color in
            guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
            return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent)
        }
    }

    /// How much of bar `index` of `count` each of `colors` colours: the
    /// colours share the wave in equal runs, and a bar where two runs meet
    /// takes both, by how far it reaches into each. The rest are solid.
    static func barShares(_ index: Int, of count: Int, colors: Int) -> [Double] {
        guard colors > 1, count > 0 else { return [1] }
        let from = Double(index) * Double(colors) / Double(count)
        let to = Double(index + 1) * Double(colors) / Double(count)
        return (0..<colors).map { run in
            max(0, min(to, Double(run + 1)) - max(from, Double(run))) / (to - from)
        }
    }

    private func barColor(_ index: Int) -> CGColor {
        let shares = Self.barShares(index, of: bars.count, colors: ribbonStops.count)
        var mixed: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) = (0, 0, 0, 0)
        for (stop, share) in zip(ribbonStops, shares) {
            let share = CGFloat(share)
            mixed = (mixed.r + stop.r * share, mixed.g + stop.g * share, mixed.b + stop.b * share, mixed.a + stop.a * share)
        }
        return NSColor(srgbRed: mixed.r, green: mixed.g, blue: mixed.b, alpha: mixed.a).cgColor
    }

    private func applyBarColors() {
        guard !ribbonStops.isEmpty else {
            let solid = fallbackTint.cgColor
            for bar in bars {
                bar.colors = nil
                bar.backgroundColor = solid
            }
            return
        }
        for (index, bar) in bars.enumerated() {
            bar.colors = nil
            bar.backgroundColor = barColor(index)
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

    func barHeights() -> [CGFloat] {
        bars.map { ($0.presentation() ?? $0).bounds.height }
    }

    /// Shows `heights` until the window is on screen and the pose is let go.
    /// The island then covers a copy without the bars jumping to their own reading.
    func adopt(heights: [CGFloat]) {
        guard heights.count == bars.count else { return }
        pinnedHeights = heights
        updateBars()
        syncSpringsToPose(heights)
    }

    func releasePose() {
        if let pinned = pinnedHeights { syncSpringsToPose(pinned) }
        pinnedHeights = nil
    }

    private func syncSpringsToPose(_ heights: [CGFloat]) {
        guard liveTargets != nil, heights.count == bars.count else { return }
        springHeights = heights.map { min(height, max(barWidth, $0)) }
        springSpeeds = Array(repeating: 0, count: bars.count)
        springTime = CACurrentMediaTime()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibilityObservers.forEach(NotificationCenter.default.removeObserver)
        visibilityObservers = []
        // Rebind the display link whenever the view moves to another window
        // or display so it never stalls on a retired screen.
        clock.stop()
        if let window {
            let names = [NSWindow.didChangeOcclusionStateNotification,
                         NSWindow.didChangeScreenNotification,
                         Self.holdWaveNotification]
            visibilityObservers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] note in
                    if note.name == NSWindow.didChangeScreenNotification { self?.clock.stop() }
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
        liveTargets = live.map { live in
            bars.indices.map { index in Self.liveHeight(index, of: bars.count, levels: live, barWidth: barWidth, height: height) }
        }
        if liveTargets != nil, springHeights.count != bars.count {
            springHeights = bars.map { max(barWidth, $0.bounds.height) }
            springSpeeds = Array(repeating: 0, count: bars.count)
            springTime = now
        } else if liveTargets == nil {
            springHeights = []
            springSpeeds = []
        }
        let room = CGFloat(bars.count) * slot + CGFloat(bars.count - 1) * slot * 0.85
        let lead = room - CGFloat(bars.count - 1) * barWidth * Self.pitch - barWidth
        let preserveLiveBounds = liveTargets != nil && clock.isRunning && pinnedHeights == nil
        for (index, bar) in bars.enumerated() {
            var resting: CGFloat = moving ? swings[index].low : barWidth
            if liveTargets != nil {
                // Where its spring has it; the clock carries it on.
                resting = springHeights[index]
            } else if swinging {
                resting = swingHeight(index, at: now)
            }
            if !preserveLiveBounds || abs(bar.bounds.width - barWidth) > 0.001 {
                bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: resting)
            }
            bar.position = CGPoint(x: lead + CGFloat(index) * barWidth * Self.pitch + barWidth / 2, y: bounds.midY)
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
        if swinging || liveTargets != nil { clock.start(in: self) } else { clock.stop() }
    }

    /// Each bar its own band, the bass at the left, as the system's wave:
    /// the bars rise and fall apart from one another.
    static func liveHeight(_ index: Int, of count: Int, levels: [Double], barWidth: CGFloat, height: CGFloat) -> CGFloat {
        guard !levels.isEmpty, count > 0 else { return barWidth }
        let level = min(1, max(0, levels[NotchAudioLevelSupport.barIndex(index, of: count, bands: levels.count)]))
        let share = NotchAudioLevelSupport.restingShare
        return max(barWidth, height * CGFloat(share + (1 - share) * level))
    }

    // Quick enough to keep with the beat, loose enough to carry past it.
    private static let springStiffness: CGFloat = 900
    private static let springDamping: CGFloat = 2 * 0.55 * sqrt(900)

    /// Carries each bar's spring on to `time`.
    private func stepSprings(to time: CFTimeInterval, targets: [CGFloat]) {
        guard springHeights.count == targets.count else { return }
        var remaining = CGFloat(min(0.1, max(0, time - springTime)))
        springTime = time
        let step: CGFloat = 1 / 240
        while remaining > 0 {
            let dt = min(step, remaining)
            remaining -= dt
            for index in springHeights.indices {
                let pull = Self.springStiffness * (targets[index] - springHeights[index])
                springSpeeds[index] += (pull - Self.springDamping * springSpeeds[index]) * dt
                springHeights[index] += springSpeeds[index] * dt
            }
        }
        for index in springHeights.indices {
            springHeights[index] = min(height, max(barWidth, springHeights[index]))
        }
    }

    private func swingHeight(_ index: Int, at time: CFTimeInterval) -> CGFloat {
        let swing = swings[index]
        guard swing.high > swing.low else { return swing.low }
        let travel = NotchDecorativeClock.swing((time - motionStart + swing.lead) / swing.rise)
        return swing.low + (swing.high - swing.low) * CGFloat(travel)
    }

    func step(at time: CFTimeInterval) {
        guard clock.isRunning, pinnedHeights == nil else { return }
        if let targets = liveTargets {
            let elapsed = time - springTime
            stepSprings(to: time, targets: targets)
            // Each step glides to the next over its own length, so the
            // springs read as smooth at any refresh rate.
            CATransaction.begin()
            CATransaction.setAnimationDuration(min(0.07, max(0, elapsed)))
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
            for (index, bar) in bars.enumerated() where index < springHeights.count {
                bar.bounds.size.height = springHeights[index]
            }
            CATransaction.commit()
            return
        }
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
