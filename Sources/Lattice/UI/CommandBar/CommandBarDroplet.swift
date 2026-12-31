// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import QuartzCore

/// The drop that carries the Command Bar out of the Dynamic Island, in a
/// window of its own at the island's level. `CommandBarDropletMotion` works
/// out every frame once. Core Animation plays them, and the app only hears
/// when the drop has landed.
final class CommandBarDroplet {
    static let shared = CommandBarDroplet()

    private var panel: OverlayPanel?
    private let stage = CALayer()
    private let neck = CAShapeLayer()
    private let bead = CALayer()
    private var generation = 0
    /// Where the last drop fell from, for the bar to rise back there.
    private var island: CommandBarIsland?
    /// A drop still on its way, before the bar shows.
    private var falling = false
    /// That drop's motion, where it plays and when it began, and what shows
    /// the bar, fading in over the seconds it is given.
    private var fall: (motion: CommandBarDropletMotion, root: CommandBarIsland, begin: CFTimeInterval)?
    private var reveal: ((TimeInterval) -> Void)?

    private init() {
        stage.isGeometryFlipped = true
        neck.fillColor = NSColor.black.cgColor
        bead.backgroundColor = NSColor.black.cgColor
        bead.cornerCurve = .continuous
        for layer in [stage, neck, bead] {
            layer.actions = ["position": NSNull(), "bounds": NSNull(), "path": NSNull(), "cornerRadius": NSNull(),
                             "opacity": NSNull(), "frame": NSNull()]
        }
        stage.addSublayer(neck)
        stage.addSublayer(bead)
    }

    /// How dense the drop is where the glass bar takes over from it, or it from the bar.
    private static let landedOpacity: Float = 0.88

    private static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Lets the drop fall from `island` into the bar's frame `bar`, both on
    /// screen. `revealed` runs once it has opened into the bar, for the bar
    /// itself to take its place, fading in over the seconds it is given.
    func drop(from island: CommandBarIsland, into bar: CGRect,
              revealed: @escaping (TimeInterval) -> Void) {
        cancel()
        self.island = island
        guard !Self.reducesMotion else { revealed(0); return }
        let current = generation
        falling = true
        let field = Self.field(of: bar)
        let area = Self.area(island: island.frame, reaching: bar)
        let local = Self.local(area)
        let root = CommandBarIsland(frame: local(island.frame), radius: island.radius)
        let motion = CommandBarDropletMotion.drop(edge: root.frame.maxY, centerX: root.frame.midX, bar: local(bar), field: local(field))
        let begin = CACurrentMediaTime()
        fall = (motion, root, begin)
        reveal = revealed
        prepare(in: area)
        play(motion, from: root, begin: begin, completion: nil)
        // The bar takes over once the shape has all but arrived, and the
        // drop fades through the last of its swing on top of it.
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.generation == current else { return }
            self.falling = false
            self.reveal = nil
            revealed(0)
            self.fadeOut(current)
        }
        // The island's black thins as the drop opens, into the glass of the bar.
        let thin = CAKeyframeAnimation(keyPath: "opacity")
        thin.values = [1, 1, Self.landedOpacity]
        thin.keyTimes = [0, 0.6, 1]
        thin.beginTime = begin
        thin.duration = max(0.01, motion.reveal)
        thin.fillMode = .backwards
        stage.add(thin, forKey: "reveal")
        stage.opacity = Self.landedOpacity
        CATransaction.commit()
    }

    /// Typing as the drop falls: the bar fades in at once with what is
    /// typed, and the rest of the fall plays under it as quickly and fades.
    func hurry() {
        guard falling, let fall, let reveal else { return }
        generation += 1
        let current = generation
        falling = false
        self.reveal = nil
        // The bar shows now: the wait for it ends, and whatever waited finds a newer generation.
        let density = stage.presentation()?.opacity ?? 1
        stage.removeAnimation(forKey: "reveal")
        let now = CACurrentMediaTime()
        let length = CommandBarDropletMotion.hurriedReveal
        play(fall.motion.remainder(from: fall.motion.frameIndex(at: now - fall.begin), within: length),
             from: fall.root, begin: now, completion: nil)
        reveal(length)
        fadeOut(current, from: density, duration: length)
        // On screen now, before the key's search runs on this turn of the main thread.
        CATransaction.flush()
    }

    /// Folds the bar at `bar` back into a drop that rises into the island.
    /// The bar's window is already gone. This draws its shape on the way.
    func retract(from bar: CGRect) {
        // Closed before the bar showed, the drop rises back the way it fell.
        if falling, !Self.reducesMotion, rewind() { return }
        let unseen = falling
        cancel()
        guard !unseen, !Self.reducesMotion, let island = NotchService.shared.commandBarDropSource() ?? island else {
            return
        }
        let current = generation
        let field = Self.field(of: bar)
        let area = Self.area(island: island.frame, reaching: bar)
        let local = Self.local(area)
        let root = CommandBarIsland(frame: local(island.frame), radius: island.radius)
        let fieldRect = local(field)
        let motion = CommandBarDropletMotion.retract(edge: root.frame.maxY, centerX: root.frame.midX, bar: local(bar), field: fieldRect)
        prepare(in: area)
        // The bar was glass, and thickens into the island's black on its way.
        thicken(from: Self.landedOpacity, over: motion.duration / 2)
        play(motion, from: root, begin: CACurrentMediaTime()) { [weak self] in
            guard let self, self.generation == current else { return }
            self.panel?.orderOut(nil)
        }
    }

    /// Stops whatever is falling or rising and takes the window away.
    func cancel() {
        generation += 1
        falling = false
        fall = nil
        reveal = nil
        for layer in [stage, neck, bead] { layer.removeAllAnimations() }
        panel?.orderOut(nil)
    }

    /// The falling drop goes back up the way it came, as motion of its own
    /// that ends inside the island, so nothing of the bar ever shows.
    private func rewind() -> Bool {
        guard let panel, panel.isVisible, let fall else { return false }
        generation += 1
        let current = generation
        falling = false
        reveal = nil
        // The bar will not show: the wait for it ends, and whatever waited finds a newer generation.
        let density = stage.presentation()?.opacity ?? 1
        stage.removeAnimation(forKey: "reveal")
        thicken(from: density, over: CommandBarDropletMotion.rewindLength / 2)
        let now = CACurrentMediaTime()
        let back = fall.motion.rewound(from: fall.motion.frameIndex(at: now - fall.begin),
                                       within: CommandBarDropletMotion.rewindLength)
        play(back, from: fall.root, begin: now) { [weak self] in
            guard let self, self.generation == current else { return }
            self.panel?.orderOut(nil)
        }
        return true
    }

    // MARK: The bar pulled out of the island

    /// Draws the liquid between `island` and a bar pulled out of it, both on
    /// screen, in a window that holds it until its torn ends are gone.
    func draw(_ tether: CommandBarTether, from island: CommandBarIsland, to bar: CGRect, between sides: ClosedRange<CGFloat>) {
        let room = CommandBarTether.reach * 3
        // As wide as the bar, whatever width the island is folding through.
        let width = CommandBarMetrics(.droplet).width
        let area = CGRect(x: (island.frame.midX - width / 2).rounded(), y: island.frame.minY - room,
                          width: width, height: room + island.radius + CommandBarTether.depth)
        if panel?.isVisible != true || panel?.frame.size != area.size {
            cancel()
            prepare(in: area)
        } else if panel?.frame != area {
            panel?.setFrame(area, display: false)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bead.bounds = .zero
        neck.path = tether.path(from: CommandBarIsland(frame: Self.local(area)(island.frame), radius: island.radius),
                                bar: area.maxY - bar.maxY,
                                centerX: (sides.lowerBound + sides.upperBound) / 2 - area.minX,
                                span: (sides.upperBound - sides.lowerBound) / 2)
        CATransaction.commit()
    }

    // MARK: Drawing

    /// The top of the bar at `bar`, where the drop lands and folds back from.
    private static func field(of bar: CGRect) -> CGRect {
        let height = min(bar.height, CommandBarMetrics(.droplet).fieldHeight)
        return CGRect(x: bar.minX, y: bar.maxY - height, width: bar.width, height: height)
    }

    /// The window spans the island's lower edge, a little inside it, down to
    /// below the bar, with room around for the spring to swing.
    private static func area(island: CGRect, reaching target: CGRect) -> CGRect {
        let margin: CGFloat = 28
        let minX = min(island.minX, target.minX) - margin
        let maxX = max(island.maxX, target.maxX) + margin
        let top = island.minY + CommandBarDropletMotion.rootDepth
        let bottom = target.minY - margin
        return CGRect(x: minX, y: bottom, width: maxX - minX, height: max(1, top - bottom))
    }

    /// Screen rectangles in the window's own points, from its top left.
    private static func local(_ area: CGRect) -> (CGRect) -> CGRect {
        { rect in CGRect(x: rect.minX - area.minX, y: area.maxY - rect.maxY, width: rect.width, height: rect.height) }
    }

    private func ensurePanel() -> OverlayPanel {
        if let panel { return panel }
        let panel = OverlayPanel(contentRect: CGRect(x: 0, y: 0, width: 10, height: 10),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        // Level with the island, so the drop grows out of its edge.
        panel.level = NotchPanel.normalLevel
        panel.collectionBehavior = NotchPanel.overlayCollectionBehavior
        let view = NSView(frame: panel.contentLayoutRect)
        let root = CALayer()
        root.actions = ["sublayers": NSNull(), "bounds": NSNull(), "position": NSNull()]
        view.layer = root
        view.wantsLayer = true
        root.addSublayer(stage)
        panel.contentView = view
        self.panel = panel
        return panel
    }

    private func prepare(in area: CGRect) {
        let panel = ensurePanel()
        panel.sharingType = NotchSupport.showsInCaptures() ? .readOnly : .none
        panel.setFrame(area, display: false)
        let scale = NSScreen.screens.first { $0.frame.intersects(area) }?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.frame = CGRect(origin: .zero, size: area.size)
        stage.opacity = 1
        stage.contentsScale = scale
        neck.frame = stage.bounds
        neck.contentsScale = scale
        bead.contentsScale = scale
        CATransaction.commit()
        // Under the island: the drop grows out from behind its edge and rises
        // back behind it, as liquid it holds.
        NotchService.shared.orderBelowIsland(panel)
    }

    private func play(_ motion: CommandBarDropletMotion, from root: CommandBarIsland, begin: CFTimeInterval,
                      completion: (() -> Void)?) {
        guard let last = motion.frames.last, motion.duration > 0 else { completion?(); return }
        let times = motion.keyTimes.map { NSNumber(value: $0) }
        func animation(_ key: String, _ values: [Any]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.values = values
            animation.keyTimes = times
            animation.duration = motion.duration
            animation.beginTime = begin
            animation.calculationMode = .linear
            animation.fillMode = .backwards
            return animation
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let completion { CATransaction.setCompletionBlock(completion) }
        neck.add(animation("path", motion.frames.map {
            CommandBarDropletMotion.neckPath($0, from: root)
        }), forKey: "drop")
        bead.add(animation("bounds", motion.frames.map { NSValue(rect: CGRect(origin: .zero, size: $0.bead.size)) }),
                 forKey: "dropBounds")
        bead.add(animation("position", motion.frames.map { NSValue(point: CGPoint(x: $0.bead.midX, y: $0.bead.midY)) }),
                 forKey: "dropPosition")
        bead.add(animation("cornerRadius", motion.frames.map { NSNumber(value: Double($0.radius)) }), forKey: "dropRadius")
        // Where the last frame leaves everything, once the animations are gone.
        neck.path = CommandBarDropletMotion.neckPath(last, from: root)
        bead.bounds = CGRect(origin: .zero, size: last.bead.size)
        bead.position = CGPoint(x: last.bead.midX, y: last.bead.midY)
        bead.cornerRadius = last.radius
        CATransaction.commit()
    }

    /// Turns back into the island's black on the way up.
    private func thicken(from density: Float, over duration: TimeInterval) {
        let thicken = CABasicAnimation(keyPath: "opacity")
        thicken.fromValue = density
        thicken.toValue = 1
        thicken.duration = duration
        stage.opacity = 1
        stage.add(thicken, forKey: "thicken")
    }

    /// The bar is in place under the drop, and the drop fades off it.
    private func fadeOut(_ current: Int, from density: Float = landedOpacity, duration: TimeInterval = 0.2) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.generation == current else { return }
            self.panel?.orderOut(nil)
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = density
        fade.toValue = 0
        fade.duration = duration
        stage.add(fade, forKey: "fade")
        stage.opacity = 0
        CATransaction.commit()
    }
}
