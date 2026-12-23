// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// An edge of the floating Hub on its way to the next page's place. Like the
/// floating player it gives a little as it arrives, never by more than the
/// page's own margin, so no content is bared or cut.
struct HubPanelSpring: Equatable {
    static let response = 0.36
    static let damping = 0.74
    /// The furthest it may swing past its place.
    static let give: CGFloat = 10
    private static let rate = 2 * Double.pi / response

    private(set) var value: CGFloat
    private(set) var target: CGFloat
    private(set) var velocity: CGFloat
    private let damping: Double

    init(_ value: CGFloat, target: CGFloat? = nil, velocity: CGFloat = 0) {
        self.value = value
        self.target = target ?? value
        self.velocity = velocity
        damping = Self.damping(over: abs(self.target - value))
    }

    /// A long way swings further, so it is held back more.
    private static func damping(over distance: CGFloat) -> Double {
        guard distance > give else { return damping }
        let loss = log(Double(distance / give))
        return max(damping, loss / (Double.pi * Double.pi + loss * loss).squareRoot())
    }

    var settled: Bool { value == target }

    /// Worked out from the time alone, so it moves alike on any display and
    /// a late frame lands where it should.
    mutating func advance(_ elapsed: TimeInterval) {
        guard elapsed.isFinite, elapsed > 0, !settled else { return }
        let slowing = damping * Self.rate
        let swing = Self.rate * (1 - damping * damping).squareRoot()
        let away = Double(value - target), speed = Double(velocity)
        let push = (speed + slowing * away) / swing
        let decay = exp(-slowing * elapsed), c = cos(swing * elapsed), s = sin(swing * elapsed)
        value = target + CGFloat(decay * (away * c + push * s))
        velocity = CGFloat(decay * (speed * c - (slowing * push + swing * away) * s))
        if abs(value - target) < 0.3, abs(velocity) < 10 {
            value = target
            velocity = 0
        }
    }
}
