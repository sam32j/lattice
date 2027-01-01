// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// The liquid between the island and the Command Bar being pulled out of it:
/// wide where the two part, thinning to a thread as they move apart, then
/// torn, each end drawing back into what it belongs to. Vertical places are
/// in points down from the top of the area it is drawn in.
struct CommandBarTether: Equatable {
    /// No thread is longer than this, nor lasts longer.
    static let reach: CGFloat = 72
    static let life: TimeInterval = 0.5
    static let recoil: TimeInterval = 0.16
    /// How far it reaches into the island and the bar, to join their edges.
    static let depth: CGFloat = 4
    private static let thread: CGFloat = 1.5
    private static let flare: CGFloat = 20

    /// Since the two first came apart.
    private(set) var age: TimeInterval = 0
    /// Since it tore, and how long it was then.
    private(set) var torn: (since: TimeInterval, length: CGFloat)?

    var isGone: Bool { (torn?.since ?? 0) >= Self.recoil }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.age == rhs.age && lhs.torn?.since == rhs.torn?.since && lhs.torn?.length == rhs.torn?.length
    }

    /// `gap` lies between the island's lower edge and the bar's upper one.
    /// The two still overlap below zero. `meets` says whether they face each other.
    mutating func advance(by time: TimeInterval, gap: CGFloat, meets: Bool) {
        if let torn { self.torn = (torn.since + time, torn.length); return }
        if gap > 0 || age > 0 { age += time }
        if Self.strain(gap: gap, age: age) >= 1 || !meets { torn = (0, min(Self.reach, max(0, gap))) }
    }

    /// From nothing to what tears it, by distance or by time.
    private static func strain(gap: CGFloat, age: TimeInterval) -> CGFloat {
        min(1, max(0, gap / reach, CGFloat(age / life)))
    }

    /// Its outline between the lower edge of `island` and the bar's at
    /// `bar`, around `centerX` and never wider than `span` to either side.
    func path(from island: CommandBarIsland, bar: CGFloat, centerX: CGFloat, span: CGFloat) -> CGPath? {
        let edge = island.frame.maxY, gap = bar - edge
        guard gap > 0, span > 0, !isGone else { return nil }
        let path = CGMutablePath()
        if let torn {
            let left = 1 - Self.ease(CGFloat(torn.since / Self.recoil))
            let length = min(gap, torn.length) / 2 * left
            Self.addStub(to: path, at: edge, of: island, down: 1, length: length, root: Self.flare * left, centerX: centerX, span: span)
            Self.addStub(to: path, at: bar, down: -1, length: length, root: Self.flare * left, centerX: centerX, span: span)
            return path
        }
        let hold = 1 - Self.strain(gap: gap, age: age)
        let waist = Self.thread + max(0, span * 0.6 - Self.thread) * hold * hold * hold
        let root = min(span, waist + min(Self.flare, gap * 0.8))
        let middle = (edge + bar) / 2, bend = gap * 0.3
        // Each corner lies along the edge it leaves, as liquid clings to it.
        let lean = (root - waist) * 0.12
        /// Where a side leaves the island, round its corner if need be, and
        /// how far down along it the curve starts out.
        func start(_ side: CGFloat) -> (y: CGFloat, along: CGFloat) {
            let rise = island.rise(at: centerX + side * root)
            return (edge - rise.height, min((root - waist - lean) * rise.slope, rise.height + gap * 0.25))
        }
        let left = start(-1), right = start(1)
        path.move(to: CGPoint(x: centerX - root, y: left.y - Self.depth))
        for side in [-1, 1] as [CGFloat] {
            // Down the left side, then up the right one.
            let from = side < 0 ? left.y : bar, to = side < 0 ? bar : right.y
            let way: CGFloat = side < 0 ? 1 : -1
            path.addLine(to: CGPoint(x: centerX + side * root, y: from - way * Self.depth))
            path.addLine(to: CGPoint(x: centerX + side * root, y: from))
            path.addCurve(to: CGPoint(x: centerX + side * waist, y: middle),
                          control1: CGPoint(x: centerX + side * (waist + lean), y: from + (side < 0 ? left.along : 0)),
                          control2: CGPoint(x: centerX + side * waist, y: middle - way * bend))
            path.addCurve(to: CGPoint(x: centerX + side * root, y: to),
                          control1: CGPoint(x: centerX + side * waist, y: middle + way * bend),
                          control2: CGPoint(x: centerX + side * (waist + lean), y: to + (side < 0 ? 0 : right.along)))
            path.addLine(to: CGPoint(x: centerX + side * root, y: to + way * Self.depth))
        }
        path.closeSubpath()
        return path
    }

    /// What a torn end leaves on an edge: a bump with a round tip.
    private static func addStub(to path: CGMutablePath, at y: CGFloat, of island: CommandBarIsland? = nil, down: CGFloat,
                                length: CGFloat, root: CGFloat, centerX: CGFloat, span: CGFloat) {
        guard length > 0.5 else { return }
        let root = min(span, root), tip = y + down * length
        let end = min(root * 0.4, 2.5), across = root * 0.85 - end
        func start(_ side: CGFloat) -> (y: CGFloat, along: CGFloat) {
            guard let rise = island?.rise(at: centerX + side * root) else { return (y, 0) }
            return (y - rise.height, min(across * rise.slope, rise.height + length * 0.4))
        }
        let left = start(-1), right = start(1)
        path.move(to: CGPoint(x: centerX - root, y: left.y - down * depth))
        path.addLine(to: CGPoint(x: centerX - root, y: left.y))
        path.addCurve(to: CGPoint(x: centerX - end, y: tip - down * end),
                      control1: CGPoint(x: centerX - end - root * 0.15, y: left.y + left.along),
                      control2: CGPoint(x: centerX - end, y: y + down * length * 0.5))
        path.addCurve(to: CGPoint(x: centerX + end, y: tip - down * end),
                      control1: CGPoint(x: centerX - end, y: tip + down * end * 0.35),
                      control2: CGPoint(x: centerX + end, y: tip + down * end * 0.35))
        path.addCurve(to: CGPoint(x: centerX + root, y: right.y),
                      control1: CGPoint(x: centerX + end, y: y + down * length * 0.5),
                      control2: CGPoint(x: centerX + end + root * 0.15, y: right.y + right.along))
        path.addLine(to: CGPoint(x: centerX + root, y: right.y - down * depth))
        path.closeSubpath()
    }

    private static func ease(_ share: CGFloat) -> CGFloat {
        let clamped = min(1, max(0, share))
        return clamped * clamped * (3 - 2 * clamped)
    }
}
