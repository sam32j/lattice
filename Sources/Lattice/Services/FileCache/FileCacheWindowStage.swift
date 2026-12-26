// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Moves the File Cache card inside its window. The window takes the room of
/// where the card is and where it is going at once, and the card alone grows
/// into it, so its edges are drawn with everything on it and never a step
/// behind, as a window resized on every frame would be.
final class FileCacheWindowStage: ObservableObject {
    /// Clear room around the card, for the little it swings past its place.
    static let margin: CGFloat = 14

    /// The card on a canvas of its own that stays put while the window's
    /// frame changes; `origin` is where the window's top left corner is on it.
    @Published private(set) var card = CGRect(origin: CGPoint(x: margin, y: margin), size: FileCacheWindowLayout.compact)
    @Published private(set) var origin = CGPoint.zero
    /// 0 as the pile, 1 as the grid.
    @Published private(set) var openness: CGFloat = 0
    /// 0 before it arrives and once it has left.
    @Published private(set) var presence: CGFloat = 1
    /// The point on the card it grows out of, which may lie beside it, and
    /// how small it starts out or ends up.
    @Published private(set) var anchor = UnitPoint.center
    @Published private(set) var shrunk: CGFloat = 1
    /// The form it is in or on its way to.
    @Published private(set) var expanded = false

    weak var panel: NSPanel?
    static let leaving: TimeInterval = 0.18
    private var moves = 0
    private var moving = false

    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The card on screen, or its place once it settles.
    var frame: CGRect {
        guard let panel else { return .zero }
        return CGRect(x: panel.frame.minX + card.minX - origin.x,
                      y: panel.frame.maxY - (card.minY - origin.y) - card.height,
                      width: card.width, height: card.height)
    }

    /// Puts the card somewhere at once.
    func place(_ frame: CGRect, expanded: Bool) {
        guard let panel else { return }
        moves += 1
        moving = false
        Self.unanimated {
            origin = .zero
            card = CGRect(x: Self.margin, y: Self.margin, width: frame.width, height: frame.height)
            openness = expanded ? 1 : 0
            self.expanded = expanded
        }
        panel.setFrame(frame.insetBy(dx: -Self.margin, dy: -Self.margin), display: false)
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// Lets the card grow or shrink into `target`. Asked again on the way, it
    /// turns there from where it is.
    func grow(into target: CGRect, expanded: Bool) {
        guard let panel, target != frame || expanded != self.expanded else { return }
        guard !Self.reduceMotion, panel.isVisible else { place(target, expanded: expanded); return }
        let place = target.insetBy(dx: -Self.margin, dy: -Self.margin)
        setWindow((moving ? panel.frame : frame.insetBy(dx: -Self.margin, dy: -Self.margin)).union(place))
        moves += 1
        moving = true
        let move = moves
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82), completionCriteria: .removed) {
            card = CGRect(x: origin.x + target.minX - panel.frame.minX, y: origin.y + panel.frame.maxY - target.maxY,
                          width: target.width, height: target.height)
            openness = expanded ? 1 : 0
            self.expanded = expanded
        } completion: { [weak self] in
            guard let self, move == self.moves else { return }
            self.moving = false
            self.setWindow(self.frame.insetBy(dx: -Self.margin, dy: -Self.margin))
        }
    }

    /// Grows the card out of a point on screen, which is the pointer's.
    func arrive(from point: CGPoint) {
        guard !Self.reduceMotion else { settle(); return }
        let frame = frame
        Self.unanimated {
            presence = 0
            shrunk = 0.4
            anchor = UnitPoint(x: (point.x - frame.minX) / frame.width, y: (frame.maxY - point.y) / frame.height)
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.74)) { presence = 1 }
    }

    func leave() {
        guard !Self.reduceMotion else { return }
        Self.unanimated {
            shrunk = 0.88
            anchor = .center
        }
        withAnimation(.easeIn(duration: Self.leaving)) { presence = 0 }
    }

    /// Puts the card there in full at once.
    func settle() { Self.unanimated { presence = 1 } }

    private func setWindow(_ frame: CGRect) {
        guard let panel, frame != panel.frame else { return }
        let old = panel.frame
        Self.unanimated {
            origin = CGPoint(x: origin.x + frame.minX - old.minX, y: origin.y + old.maxY - frame.maxY)
        }
        panel.setFrame(frame, display: false)
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    private static func unanimated(_ change: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}
