// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit

/// The tools of the floating Hub lie in a scroll view with a margin, which
/// puts its resting place before zero. A drag may scroll it, but must never
/// take that margin for a distance already scrolled.
enum HubDragScrollingTests {
    private final class Document: NSView { override var isFlipped: Bool { true } }

    @MainActor static func run(_ suite: TestSuite) {
        let margin: CGFloat = 8
        func hub(height: CGFloat) -> (NSWindow, NSScrollView, NSView) {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 404, height: 302),
                                  styleMask: .borderless, backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 404, height: 302))
            scroll.automaticallyAdjustsContentInsets = false
            scroll.contentInsets = NSEdgeInsets(top: margin, left: margin, bottom: margin, right: margin)
            let tiles = Document(frame: CGRect(x: 0, y: 0, width: 388, height: height))
            scroll.documentView = tiles
            window.contentView?.addSubview(scroll)
            scroll.contentView.scroll(to: CGPoint(x: -margin, y: -margin))
            return (window, scroll, tiles)
        }
        /// Holds a tile at a point of the scroll view, measured from its top.
        func hold(_ fixture: (NSWindow, NSScrollView, NSView), at point: CGPoint, for time: TimeInterval) -> (CGPoint, Int) {
            let (window, scroll, tiles) = fixture
            let scrolling = HubDragScrolling()
            var updates = 0
            scrolling.update(anchor: tiles, screenPoint: window.convertPoint(
                toScreen: CGPoint(x: point.x, y: scroll.frame.height - point.y))) { _ in updates += 1 }
            RunLoop.main.run(until: Date().addingTimeInterval(time))
            scrolling.stop()
            return (scroll.contentView.bounds.origin, updates)
        }
        let fits = hub(height: 286)
        defer { fits.0.close() }
        let rest = fits.1.contentView.bounds.origin
        suite.expect(rest == CGPoint(x: -margin, y: -margin), "the tools rest inside their margin, not at zero")
        for point in [CGPoint(x: 200, y: 150), CGPoint(x: 10, y: 10), CGPoint(x: 396, y: 295)] {
            let (origin, updates) = hold(fits, at: point, for: 0.08)
            suite.expect(origin == rest && updates == 0,
                         "dragging a tool over a grid that fits moves none of the others out of line (\(point), \(origin))")
        }

        let tall = hub(height: 900)
        defer { tall.0.close() }
        suite.expect(hold(tall, at: CGPoint(x: 200, y: 150), for: 0.08).0 == rest,
                     "a tall grid stays where it is while the pointer is away from its edges")
        let (down, updates) = hold(tall, at: CGPoint(x: 200, y: 300), for: 0.25)
        suite.expect(down.y > 0 && down.x == rest.x && updates > 0,
                     "a tool held at the bottom scrolls a tall grid down, and only down (\(down))")
        tall.1.contentView.scroll(to: CGPoint(x: -margin, y: 900 + margin - 302 - 4))
        suite.expect(hold(tall, at: CGPoint(x: 200, y: 300), for: 0.2).0.y == 900 + margin - 302,
                     "scrolling ends with the margin below the last row in view")
        tall.1.contentView.scroll(to: CGPoint(x: -margin, y: 6))
        suite.expect(hold(tall, at: CGPoint(x: 200, y: 2), for: 0.25).0 == rest,
                     "a tool held at the top scrolls back to the resting place, margin included")
    }
}
