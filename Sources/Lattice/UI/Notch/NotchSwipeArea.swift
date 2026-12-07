// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

extension NotchPagingSwipe.Phase {
    init(_ event: NSEvent) {
        if !event.momentumPhase.isEmpty { self = .momentum }
        else if event.phase.contains(.began) || event.phase.contains(.mayBegin) { self = .began }
        else if !event.phase.intersection([.changed, .stationary]).isEmpty { self = .changed }
        else if event.phase.contains(.cancelled) { self = .cancelled }
        else if event.phase.isEmpty { self = .none }
        else { self = .ended }
    }
}

/// Laid over a pager, it takes only scroll events: one page per swipe or
/// wheel burst along its axis. Clicks and drags reach the controls beneath,
/// and a scroll across the axis goes on to the view around it. Given
/// `track`, a trackpad swipe drags the pages with it instead and `settle`
/// says where it was let go.
struct NotchSwipeArea: NSViewRepresentable {
    let axis: NotchPagingSwipe.Axis
    var enabled = true
    var track: ((Double) -> Void)? = nil
    var settle: ((Int) -> Void)? = nil
    let page: (Int) -> Void

    func makeNSView(context: Context) -> AreaView { AreaView(axis: axis) }

    func updateNSView(_ view: AreaView, context: Context) {
        view.page = page
        view.track = track
        view.settle = settle
        view.isEnabled = enabled && context.environment.isEnabled
    }

    final class AreaView: NSView {
        var page: ((Int) -> Void)?
        var track: ((Double) -> Void)?
        var settle: ((Int) -> Void)?
        var isEnabled = true
        private var swipe: NotchPagingSwipe
        private var tracking: NotchPagerTracking
        private let axis: NotchPagingSwipe.Axis

        init(axis: NotchPagingSwipe.Axis) {
            self.axis = axis
            swipe = NotchPagingSwipe(axis: axis)
            tracking = NotchPagerTracking(axis: axis)
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        /// Set while looking for what lies beneath, so the search passes through.
        private var seeking = false
        /// A gesture's start, held back until its first movement says which
        /// way it runs. A list beneath given the start of a sideways swipe
        /// would take the whole gesture for itself, and the pager would
        /// never see the rest.
        private var heldStart: NSEvent?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard !seeking, NSApp.currentEvent?.type == .scrollWheel else { return nil }
            return super.hitTest(point)
        }

        override func scrollWheel(with event: NSEvent) {
            guard isEnabled else { return pass(event) }
            let phase = NotchPagingSwipe.Phase(event)
            let dx = Double(event.scrollingDeltaX), dy = Double(event.scrollingDeltaY)
            // Keep `heldStart` pending across zero-delta stationary events until
            // actual movement reveals the gesture's direction.
            if heldStart != nil, phase == .changed, dx == 0, dy == 0 { return }
            let precise = event.hasPreciseScrollingDeltas
            if let track {
                let extent = Double(axis == .horizontal ? bounds.width : bounds.height)
                let outcome = tracking.handle(phase, dx: dx, dy: dy, precise: precise,
                                              timestamp: event.timestamp, extent: extent)
                if phase == .began { heldStart = event; return }
                switch outcome {
                case .pass: passHolding(event)
                case .hold: heldStart = nil
                case .track(let travel): heldStart = nil; track(travel)
                case .settle(let direction): heldStart = nil; settle?(direction)
                case .step(let direction): heldStart = nil; page?(direction)
                }
                return
            }
            let outcome = swipe.handle(phase, dx: dx, dy: dy, precise: precise, timestamp: event.timestamp)
            if phase == .began { heldStart = event; return }
            switch outcome {
            case .pass: passHolding(event)
            case .hold: heldStart = nil
            case .step(let direction): heldStart = nil; page?(direction)
            }
        }

        /// A gesture that turns out not to be this pager's goes beneath from
        /// its start.
        private func passHolding(_ event: NSEvent) {
            if let start = heldStart {
                heldStart = nil
                pass(start)
            }
            pass(event)
        }

        /// A scroll this pager does not take goes to the list it covers, such
        /// as an agenda under a sideways swipe area, or else on up the chain.
        private func pass(_ event: NSEvent) {
            if let scroll = scrollViewBeneath(event) ?? enclosingScrollView { scroll.scrollWheel(with: event) }
            else { nextResponder?.scrollWheel(with: event) }
        }

        private func scrollViewBeneath(_ event: NSEvent) -> NSScrollView? {
            guard let content = window?.contentView, let superview = content.superview else { return nil }
            seeking = true
            defer { seeking = false }
            var view = content.hitTest(superview.convert(event.locationInWindow, from: nil))
            while let current = view, current !== content {
                if let scroll = current as? NSScrollView { return scroll }
                view = current.superview
            }
            return nil
        }
    }
}
