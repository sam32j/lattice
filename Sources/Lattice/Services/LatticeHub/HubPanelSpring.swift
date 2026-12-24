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
        // At more than this it could not be held back in time.
        let most = CGFloat(Self.rate) * (abs(self.target - value) + 2 * Self.give)
        self.velocity = min(most, max(-most, velocity))
        damping = Self.damping(over: Double(abs(self.target - value)),
                               speed: Double(self.target >= value ? self.velocity : -self.velocity))
    }

    /// A long way swings further, and so does one begun at speed, so either is
    /// held back more: by as much as keeps the swing within `give`.
    private static func damping(over distance: Double, speed: Double) -> Double {
        guard swing(over: distance, speed: speed, damping: damping) > Double(give) else { return damping }
        var loose = damping, firm = 0.99
        for _ in 0..<16 {
            let middle = (loose + firm) / 2
            if swing(over: distance, speed: speed, damping: middle) > Double(give) { loose = middle } else { firm = middle }
        }
        return firm
    }

    /// How far past its place it goes, `speed` being towards it.
    private static func swing(over distance: Double, speed: Double, damping: Double) -> Double {
        let slowing = damping * rate, turning = rate * (1 - damping * damping).squareRoot()
        let push = (speed - slowing * distance) / turning
        var angle = atan2(speed, slowing * push - turning * distance)
        // Begun the other way, it first turns back, and only then goes past.
        if speed == 0 { angle = Double.pi } else if speed < 0 { angle += 2 * Double.pi }
        return exp(-slowing * angle / turning) * (push * sin(angle) - distance * cos(angle))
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
