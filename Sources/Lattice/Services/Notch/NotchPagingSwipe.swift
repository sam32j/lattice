// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Turns a trackpad swipe or a burst of wheel notches into one page, as a
/// phone's pager does: the week strip steps a week, the notification feed a
/// message. A gesture pages once in each direction however far it travels:
/// turned back, it pages back once, so a swipe can go back and forth a page
/// at a time. Its momentum is spent without paging again. A notched mouse
/// wheel pages once for every notch. Movement along the other axis is left to
/// whatever lies underneath, so a list still scrolls past the strip.
struct NotchPagingSwipe {
    enum Axis: Equatable { case horizontal, vertical }
    enum Phase: Equatable { case began, changed, ended, cancelled, momentum, none }
    enum Outcome: Equatable {
        /// Not this pager's gesture: hand it on.
        case pass
        /// Taken, without paging.
        case hold
        /// Page forward (+1) or back (-1).
        case step(Int)
    }

    let axis: Axis
    /// Points a trackpad travels along the axis before it pages.
    var threshold: Double = 56
    /// A wheel that goes quiet this long starts a new burst.
    static let wheelQuietPeriod: TimeInterval = 0.2
    /// Turning back pages back only after this long, so the jitter at the
    /// end of a quick flick is not taken for a swipe the other way.
    static let turnDelay: TimeInterval = 0.25
    /// Unphased scrolls this soon after a swipe are the tail of that swipe,
    /// as some drivers send its momentum, and never page again.
    static let tailPeriod: TimeInterval = 0.5

    private var travel: Double = 0
    /// This gesture has paged, or turned out to run along the axis.
    private var claimed = false
    /// This gesture was already forwarded to the view beneath; keep passing
    /// the rest of it so the pager never steals an ongoing scroll mid-gesture.
    private var passed = false
    /// The way this gesture last paged, which it pages again only once
    /// turned back.
    private var lastStep: Int?
    private var lastStepAt: TimeInterval = -.infinity
    private var lastWheel: TimeInterval?
    /// When a phased gesture last sent an event.
    private var lastPhased: TimeInterval = -.infinity

    init(axis: Axis, threshold: Double = 56) {
        self.axis = axis
        self.threshold = threshold
    }

    /// `dx` and `dy` are AppKit's scrolling deltas, which already follow the
    /// natural-scrolling setting: content moving left or up reads negative,
    /// and that is the way forward.
    mutating func handle(_ phase: Phase, dx: Double, dy: Double, precise: Bool,
                         timestamp: TimeInterval) -> Outcome {
        let along = axis == .horizontal ? dx : dy
        let across = axis == .horizontal ? dy : dx
        if phase != .none { lastPhased = timestamp }
        switch phase {
        case .began:
            // Which way it runs is not known yet; whatever lies beneath may
            // still take it. A quick flick's start already carries much of
            // its travel, which counts once the swipe is taken.
            reset()
            if abs(along) > abs(across) { travel = along }
            return .pass
        case .momentum:
            // A swipe's momentum belongs to the gesture that claimed it.
            return !passed && claimed ? .hold : .pass
        case .ended, .cancelled:
            let owned = !passed && claimed
            travel = 0
            return owned ? .hold : .pass
        case .changed:
            if passed { return .pass }
            if !claimed, along == 0, across == 0 { return .hold }
            guard claimed || abs(along) > abs(across) else { passed = true; return .pass }
            claimed = true
            return measure(along, at: timestamp)
        case .none:
            // The tail of a swipe some drivers send without phases.
            if timestamp - lastPhased < Self.tailPeriod { return claimed ? .hold : .pass }
            let burst = lastWheel.map { timestamp - $0 <= Self.wheelQuietPeriod } ?? false
            lastWheel = timestamp
            if !burst {
                reset()
                guard abs(along) > abs(across), along != 0 else { return .pass }
            }
            guard claimed || abs(along) > abs(across) else { return .pass }
            claimed = true
            // A smooth-scrolling device without phases is measured like a
            // swipe; a notched wheel pages once for every notch.
            if precise { return measure(along, at: timestamp) }
            guard along != 0 else { return .hold }
            let step = along < 0 ? 1 : -1
            lastStep = step
            lastStepAt = timestamp
            return .step(step)
        }
    }

    /// Travel since the last page, or since turning back from it. Going on
    /// the way it last paged counts for nothing, so turning back always
    /// takes the full threshold.
    private mutating func measure(_ along: Double, at timestamp: TimeInterval) -> Outcome {
        guard along != 0 else { return .hold }
        travel += along
        if let lastStep, (travel < 0 ? 1 : -1) == lastStep { travel = 0 }
        if lastStep != nil, timestamp - lastStepAt < Self.turnDelay { travel = 0 }
        guard abs(travel) >= threshold else { return .hold }
        let step = travel < 0 ? 1 : -1
        lastStep = step
        lastStepAt = timestamp
        travel = 0
        return .step(step)
    }

    private mutating func reset() {
        travel = 0
        claimed = false
        passed = false
        lastStep = nil
    }
}

/// A pager that follows the fingers: a trackpad swipe pulls the pages along
/// with it and, let go, settles on the page it was left nearer to or the one
/// it was flung toward. A mouse wheel still steps a whole page per burst.
struct NotchPagerTracking {
    enum Outcome: Equatable {
        /// Not this pager's gesture: hand it on.
        case pass
        /// Taken, with nothing to change.
        case hold
        /// The pages follow the gesture: points moved along the axis.
        case track(Double)
        /// Let go: settle back (0), forward (+1) or back a page (-1).
        case settle(Int)
        /// A wheel burst: slide a whole page.
        case step(Int)
    }

    let axis: NotchPagingSwipe.Axis
    private var wheel: NotchPagingSwipe
    private var travel: Double = 0
    private var velocity: Double = 0
    private var claimed = false
    private var passed = false
    private var lastTime: TimeInterval?
    private var lastPhased: TimeInterval = -.infinity
    /// A release this far past the middle of a page, or this fast toward a
    /// page, lands on it.
    static let commitShare = 0.35
    static let flingSpeed = 320.0
    /// How far ahead a fling's speed carries the release.
    static let projection = 0.15

    init(axis: NotchPagingSwipe.Axis) {
        self.axis = axis
        wheel = NotchPagingSwipe(axis: axis)
    }

    mutating func handle(_ phase: NotchPagingSwipe.Phase, dx: Double, dy: Double, precise: Bool,
                         timestamp: TimeInterval, extent: Double) -> Outcome {
        let along = axis == .horizontal ? dx : dy
        let across = axis == .horizontal ? dy : dx
        if phase != .none { lastPhased = timestamp }
        switch phase {
        case .began:
            reset()
            if abs(along) > abs(across) { travel = min(max(along, -extent), extent) }
            return .pass
        case .changed:
            if passed { return .pass }
            if !claimed, along == 0, across == 0 { return .hold }
            guard claimed || abs(along) > abs(across) else { passed = true; return .pass }
            claimed = true
            if let lastTime, timestamp > lastTime {
                let instant = along / max(timestamp - lastTime, 1.0 / 240)
                velocity = velocity * 0.6 + instant * 0.4
            }
            lastTime = timestamp
            travel = min(max(travel + along, -extent), extent)
            return .track(travel)
        case .ended:
            guard !passed, claimed else { return .pass }
            let page = Self.settle(travel: travel, velocity: velocity, extent: extent)
            travel = 0
            velocity = 0
            return .settle(page)
        case .cancelled:
            guard !passed, claimed else { return .pass }
            travel = 0
            velocity = 0
            return .settle(0)
        case .momentum:
            // A swipe's momentum belongs to the gesture that settled it.
            return !passed && claimed ? .hold : .pass
        case .none:
            // The unphased tail some drivers send after a swipe is its own.
            if timestamp - lastPhased < NotchPagingSwipe.tailPeriod { return claimed ? .hold : .pass }
            switch wheel.handle(.none, dx: dx, dy: dy, precise: precise, timestamp: timestamp) {
            case .pass: return .pass
            case .hold: return .hold
            case .step(let direction): return .step(direction)
            }
        }
    }

    /// Where a release lands. Content moved left or up reads negative, the
    /// way forward.
    static func settle(travel: Double, velocity: Double, extent: Double) -> Int {
        guard extent > 0 else { return 0 }
        guard abs(travel) >= 8 else { return 0 }
        let towardDrag = (velocity < 0) == (travel < 0)
        // Flung back the way it came: the drag is called off.
        if !towardDrag && abs(velocity) >= flingSpeed { return 0 }
        let flung = towardDrag && abs(velocity) >= flingSpeed
        let projected = travel + velocity * projection
        guard flung || ((projected < 0) == (travel < 0) && abs(projected) >= extent * commitShare) else { return 0 }
        return travel < 0 ? 1 : -1
    }

    private mutating func reset() {
        travel = 0
        velocity = 0
        claimed = false
        passed = false
        lastTime = nil
    }
}
