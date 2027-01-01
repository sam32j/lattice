// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import QuartzCore

/// Brings the bar's window in, whole, from a little under its size, and moves
/// its lower edge as its list grows and shrinks, with the field above it
/// staying where it is, one step per frame of the display the bar is on.
/// At the foot of the screen the list lifts the field instead.
/// Pulled out of the island it also widens there, around where it is held.
final class CommandBarPanelMotion: NSObject {
    /// The size the bar arrives from, in thousandths, which the height's
    /// spring brings up to all of it as closely as it brings a height.
    private static let openingScale: CGFloat = 950
    private static let fullScale: CGFloat = 1000
    private static let fade: TimeInterval = 0.16

    private weak var panel: NSPanel?
    private var spring = CommandBarHeightSpring(0)
    private var width = CommandBarHeightSpring(0)
    /// The share of the bar's width that stays in place as it widens.
    private var anchor: CGFloat = 0.5
    /// As low as the bar's lower edge goes.
    private var floor = -CGFloat.infinity
    private var zoom = CommandBarHeightSpring(fullScale)
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    private static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The bar appears, fading in as it grows to its size around its middle.
    func open(_ panel: NSPanel) {
        stop()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fade
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        guard !Self.reducesMotion else { return }
        zoom = CommandBarHeightSpring(Self.openingScale, duration: 0.3)
        zoom.aim(at: Self.fullScale)
        scale(panel, zoom.value)
        start(panel)
    }

    func resize(_ panel: NSPanel, to height: CGFloat, above floor: CGFloat) {
        if Self.reducesMotion { stop() }
        // A bar already lower than that grows from where it is, without a jump.
        self.floor = min(floor, panel.frame.minY)
        guard !Self.reducesMotion else { set(CGSize(width: panel.frame.width, height: height), of: panel); return }
        if link == nil {
            guard abs(panel.frame.height - height) >= 1 else {
                set(CGSize(width: panel.frame.width, height: height), of: panel)
                return
            }
            start(panel)
        }
        spring.aim(at: height)
    }

    /// The bar out of the island takes the size it has in a window of its own.
    func grow(_ panel: NSPanel, to size: CGSize, around anchor: CGFloat) {
        stop()
        self.anchor = anchor
        guard !Self.reducesMotion else { set(size, of: panel); return }
        start(panel)
        width = CommandBarHeightSpring(panel.frame.width, duration: 0.34)
        spring = CommandBarHeightSpring(panel.frame.height, duration: 0.34)
        width.aim(at: size.width)
        spring.aim(at: size.height)
    }

    private func start(_ panel: NSPanel) {
        spring = CommandBarHeightSpring(panel.frame.height)
        width = CommandBarHeightSpring(panel.frame.width)
        self.panel = panel
        last = 0
        let link = panel.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        floor = -.infinity
        // Closed on its way in, the bar opens at its own size the next time.
        zoom = CommandBarHeightSpring(Self.fullScale)
        if let panel { scale(panel, zoom.value) }
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let panel, panel.isVisible else { stop(); return }
        // After a busy main thread the bar goes on from where it was.
        let time = last == 0 ? link.duration : min(link.targetTimestamp - last, 1.0 / 30)
        last = link.targetTimestamp
        if !spring.isSettled || !width.isSettled {
            spring.advance(by: time)
            width.advance(by: time)
            set(CGSize(width: width.value, height: spring.value), of: panel)
        }
        if !zoom.isSettled {
            zoom.advance(by: time)
            scale(panel, zoom.value)
        }
        // The shadow is cast by what is drawn, so it grows along.
        panel.invalidateShadow()
        if spring.isSettled, width.isSettled, zoom.isSettled { stop() }
    }

    /// Draws the bar smaller around its middle, in a window that already has
    /// the size it ends with.
    private func scale(_ panel: NSPanel, _ thousandths: CGFloat) {
        guard let layer = panel.contentView?.layer else { return }
        let scale = thousandths / Self.fullScale
        let x = (0.5 - layer.anchorPoint.x) * layer.bounds.width
        let y = (0.5 - layer.anchorPoint.y) * layer.bounds.height
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = scale == 1 ? CATransform3DIdentity
            : CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), scale, scale, 1), -x, -y, 0)
        CATransaction.commit()
    }

    private func set(_ size: CGSize, of panel: NSPanel) {
        var frame = panel.frame
        frame.origin = CGPoint(x: frame.minX - (size.width - frame.width) * anchor,
                               y: CommandBarMetrics.lowerEdge(of: frame, height: size.height, floor: floor))
        frame.size = size
        panel.setFrame(frame, display: true)
    }
}
