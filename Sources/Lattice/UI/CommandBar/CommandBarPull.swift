// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import QuartzCore

/// Carries the bar's window while it is pulled off the island, and brings it
/// to rest where it is let go. One step per frame of the display places it
/// under the pointer. Whatever way it still has to go there closes on a
/// spring, so the bar gives before it lets go of the island and never jumps.
final class CommandBarPull: NSObject {
    /// How far the pointer pulls before the bar lets go, and how much of that
    /// way a bar hanging from the island gives.
    static let slack: CGFloat = 16
    private static let give: CGFloat = 0.4
    private static let whole: CGFloat = 1000

    private weak var panel: NSPanel?
    /// The point of the bar that is held: a share of its width, which may be
    /// growing, and points below its top.
    private var grip = CGPoint.zero
    /// Where that point belongs once nothing is held.
    private var rest: CGPoint?
    /// How far the bar was from there, and how much of that way is left.
    private var slip = CGVector.zero
    private var lag = CommandBarHeightSpring(0)
    private var tether: CommandBarTether?
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var settled: (() -> Void)?

    private static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Follows a press on a bar the island holds until it ends. `letGo` runs
    /// once the pull is long enough and takes the bar off the island, and
    /// answers with the window to carry. `dropped` runs when that one is let go.
    func follow(in window: NSWindow, hanging panel: NSPanel?, letGo: (CGPoint) -> NSPanel?, dropped: () -> Void) {
        stop()
        let start = NSEvent.mouseLocation
        let home = panel?.frame.origin
        var tried = false
        while let event = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), event.type != .leftMouseUp {
            guard !tried else { continue }
            let pointer = NSEvent.mouseLocation
            let way = CGVector(dx: pointer.x - start.x, dy: pointer.y - start.y)
            if hypot(way.dx, way.dy) >= Self.slack {
                tried = true
                if let taken = letGo(start) { hold(taken, by: start, from: home) }
            } else if let panel, let home, !Self.reducesMotion {
                panel.setFrameOrigin(CGPoint(x: home.x + way.dx * Self.give, y: home.y + way.dy * Self.give))
            }
        }
        if self.panel != nil {
            dropped()
        } else if let panel, let home, panel.isVisible, panel.frame.origin != home {
            settle(panel, in: CGRect(origin: home, size: panel.frame.size))
        }
    }

    /// The bar is held by the point pressed at `start`, when it still lay at
    /// `origin`: a hanging bar has given a little since.
    private func hold(_ panel: NSPanel, by start: CGPoint, from origin: CGPoint?) {
        self.panel = panel
        let pressed = CGRect(origin: origin ?? panel.frame.origin, size: panel.frame.size)
        grip = CGPoint(x: min(1, max(0, (start.x - pressed.minX) / max(1, pressed.width))), y: pressed.maxY - start.y)
        rest = nil
        slide(from: held(in: panel.frame))
    }

    /// Where the pointer holds the bar, at the size it is growing to.
    func frame(at size: CGSize) -> CGRect {
        let pointer = NSEvent.mouseLocation
        return CGRect(x: pointer.x - grip.x * size.width, y: pointer.y + grip.y - size.height,
                      width: size.width, height: size.height)
    }

    /// The liquid the bar pulls out of the island, drawn while there is any.
    func stretch() {
        guard !Self.reducesMotion else { return }
        tether = CommandBarTether()
    }

    /// Brings `panel` to `frame`, whose size it may still be growing to, and
    /// says so once it is there.
    func settle(_ panel: NSPanel, in frame: CGRect, then done: (() -> Void)? = nil) {
        if self.panel == nil { grip = CGPoint(x: 0.5, y: 0) }
        self.panel = panel
        let now = held(in: panel.frame)
        rest = held(in: frame)
        settled = done
        slide(from: now)
    }

    func stop() {
        link?.invalidate()
        link = nil
        if tether != nil { CommandBarDroplet.shared.cancel() }
        tether = nil
        panel = nil
        settled = nil
    }

    private func held(in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + grip.x * frame.width, y: frame.maxY - grip.y)
    }

    private func slide(from now: CGPoint) {
        let aim = rest ?? NSEvent.mouseLocation
        slip = CGVector(dx: now.x - aim.x, dy: now.y - aim.y)
        lag = CommandBarHeightSpring(Self.reducesMotion ? 0 : Self.whole, duration: 0.26)
        lag.aim(at: 0)
        guard link == nil, let panel else { return }
        last = 0
        let link = panel.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let panel, panel.isVisible else { stop(); return }
        let time = last == 0 ? link.duration : min(link.targetTimestamp - last, 1.0 / 30)
        last = link.targetTimestamp
        lag.advance(by: time)
        let left = lag.value / Self.whole
        let aim = rest ?? NSEvent.mouseLocation
        let size = panel.frame.size
        panel.setFrameOrigin(CGPoint(x: aim.x + slip.dx * left - grip.x * size.width,
                                     y: aim.y + slip.dy * left + grip.y - size.height))
        drawTether(to: panel.frame, after: time)
        guard rest != nil, lag.isSettled, tether == nil else { return }
        let done = settled
        stop()
        done?()
    }

    private func drawTether(to bar: CGRect, after time: TimeInterval) {
        guard var tether else { return }
        guard let island = NotchService.shared.commandBarDropSource() else {
            self.tether = nil
            CommandBarDroplet.shared.cancel()
            return
        }
        // Where the two face each other.
        let corner = CommandBarMetrics(.window).radius
        let left = max(island.hold.lowerBound, bar.minX + corner)
        let right = min(island.hold.upperBound, bar.maxX - corner)
        tether.advance(by: time, gap: island.frame.minY - bar.maxY, meets: right - left > 8)
        if tether.isGone {
            self.tether = nil
            CommandBarDroplet.shared.cancel()
        } else {
            self.tether = tether
            CommandBarDroplet.shared.draw(tether, from: island, to: bar, between: left...max(left, right))
        }
    }
}
