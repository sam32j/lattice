// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// The bar's sizes, by where it shows. The list's height follows from its
/// rows alone, so the bar knows how tall it opens before anything is drawn.
struct CommandBarMetrics: Equatable {
    /// The bar's width. Inside the island it takes the island's own instead.
    let width: CGFloat
    let fieldHeight: CGFloat
    let fieldFontSize: CGFloat
    let rowHeight: CGFloat
    let iconSize: CGFloat
    let radius: CGFloat
    /// Between the bar's edge and a row's highlight. The island has margins
    /// of its own.
    let inset: CGFloat
    /// As tall as the list ever gets before it scrolls.
    let listCeiling: CGFloat

    /// Between a row's highlight and its icon, which the field's symbol lines up with.
    static let rowPadding: CGFloat = 10
    static let rowSpacing: CGFloat = 2
    static let headingHeight: CGFloat = 26
    static let answerHeight: CGFloat = 52
    static let categoriesHeight: CGFloat = 40
    static let listBottom: CGFloat = 8

    init(_ presentation: CommandBarPresentation) {
        switch presentation {
        case .window:
            width = 640; fieldHeight = 58; fieldFontSize = 20; rowHeight = 40; iconSize = 26
            radius = 26; inset = 8; listCeiling = 430
        case .droplet:
            width = 520; fieldHeight = 52; fieldFontSize = 17; rowHeight = 38; iconSize = 24
            radius = 24; inset = 8; listCeiling = 342
        case .island:
            width = 424; fieldHeight = 40; fieldFontSize = 16; rowHeight = 36; iconSize = 22
            radius = 0; inset = 0; listCeiling = 306
        }
    }

    /// The list under the field. `answers` says of each row whether it is an
    /// answer, which stands taller than the rest.
    func listHeight(answers: [Bool], headings: Int) -> CGFloat {
        guard !answers.isEmpty else { return 0 }
        let rows = answers.reduce(CGFloat(0)) { $0 + ($1 ? Self.answerHeight : rowHeight) }
        let gaps = CGFloat(answers.count + headings - 1) * Self.rowSpacing
        return min(listCeiling, rows + CGFloat(headings) * Self.headingHeight + gaps + Self.listBottom)
    }

    /// The whole bar as it opens.
    func height(answers: [Bool], headings: Int) -> CGFloat {
        fieldHeight + listHeight(answers: answers, headings: headings)
    }
}

/// A height on its way to another, settling without a swing. Given a new
/// target on the way, it goes there from where it is, at the speed it has.
struct CommandBarHeightSpring {
    private(set) var value: CGFloat
    private(set) var target: CGFloat
    private var velocity: CGFloat = 0
    private let pace: CGFloat

    init(_ value: CGFloat, duration: TimeInterval = 0.24) {
        self.value = value
        target = value
        pace = 2 * .pi / CGFloat(duration)
    }

    var isSettled: Bool { abs(value - target) < 0.3 && abs(velocity) < 6 }

    mutating func aim(at height: CGFloat) { target = height }

    mutating func advance(by time: TimeInterval) {
        guard time > 0 else { return }
        let offset = value - target
        let push = velocity + pace * offset
        let decay = exp(-pace * CGFloat(time))
        let next = (offset + push * CGFloat(time)) * decay
        velocity = push * decay - pace * next
        value = target + next
        if isSettled { value = target; velocity = 0 }
    }
}
