// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// The floating Hub's height on its way to the next page's. It slows into
/// place without swinging past it: the panel is a window, which would bare or
/// cut its page's end if it did.
struct HubPanelSpring: Equatable {
    static let response = 0.3
    private static let rate = 2 * Double.pi / response

    private(set) var value: CGFloat
    private(set) var target: CGFloat
    private(set) var velocity: CGFloat

    init(_ value: CGFloat, target: CGFloat? = nil, velocity: CGFloat = 0) {
        self.value = value
        self.target = target ?? value
        // Faster than this it would pass a target nearer than the last one.
        let most = CGFloat(Self.rate) * abs(self.target - value)
        self.velocity = self.target >= value ? min(velocity, most) : max(velocity, -most)
    }

    var settled: Bool { value == target }

    mutating func advance(_ elapsed: TimeInterval) {
        guard elapsed.isFinite, elapsed > 0, !settled else { return }
        let rate = CGFloat(Self.rate), time = CGFloat(elapsed)
        let away = value - target, push = velocity + rate * away, decay = exp(-rate * time)
        value = target + (away + push * time) * decay
        velocity = (velocity - rate * push * time) * decay
        if abs(value - target) < 0.5, abs(velocity) < 30 {
            value = target
            velocity = 0
        }
    }
}
