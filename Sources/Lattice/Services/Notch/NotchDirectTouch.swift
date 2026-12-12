// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Foundation

/// One finger on a touchscreen over the closed island. A touchscreen has no
/// pointer to hover with, so the island answers the finger itself: a tap does
/// what a click there does, a pull down opens it, and a sideways swipe over
/// the music strip skips the song. Each stroke settles on one of them, once.
///
/// Points are in screen coordinates, with y growing upward.
struct NotchDirectTouchGesture {
    enum Phase { case began, moved, ended, cancelled }
    enum Outcome: Equatable { case none, tap, pullDown, swipe(forward: Bool) }

    /// How far a finger may drift and still tap.
    static let tapSlop: CGFloat = 10
    /// How long a finger may rest and still tap.
    static let tapDuration: TimeInterval = 0.5
    /// How far down a finger pulls the island open.
    static let pullDistance: CGFloat = 22
    /// How far sideways a finger skips the song.
    static let swipeDistance: CGFloat = 40
    /// How much more one axis must move than the other to count as that way.
    static let dominance: CGFloat = 1.3

    private var start: CGPoint?
    private var began: TimeInterval = 0
    /// A stroke settles once: on an outcome, or on a second finger.
    private var settled = false

    var isTracking: Bool { start != nil }

    /// `fingers` is how many are on the glass; `swipes` whether a sideways
    /// stroke skips the song where this one is.
    mutating func update(_ phase: Phase, at point: CGPoint, time: TimeInterval,
                         fingers: Int = 1, swipes: Bool = false) -> Outcome {
        switch phase {
        case .began:
            if start == nil {
                start = point
                began = time
                settled = false
            }
            // A second finger is a gesture the island does not answer.
            if fingers > 1 { settled = true }
            return .none
        case .moved:
            guard let start, !settled else { return .none }
            if fingers > 1 { settled = true; return .none }
            let dx = point.x - start.x
            let down = start.y - point.y
            if down >= Self.pullDistance && down > abs(dx) * Self.dominance {
                settled = true
                return .pullDown
            }
            if swipes && abs(dx) >= Self.swipeDistance && abs(dx) > abs(down) * Self.dominance {
                settled = true
                // As on a phone: the song ahead comes in from the right.
                return .swipe(forward: dx < 0)
            }
            return .none
        case .ended:
            defer { reset() }
            guard let start, !settled else { return .none }
            let travel = hypot(point.x - start.x, point.y - start.y)
            return travel <= Self.tapSlop && time - began <= Self.tapDuration ? .tap : .none
        case .cancelled:
            reset()
            return .none
        }
    }

    mutating func reset() {
        start = nil
        settled = false
    }
}
