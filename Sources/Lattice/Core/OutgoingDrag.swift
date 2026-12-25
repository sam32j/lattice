// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// A file being dragged out of one of the app's own windows. macOS moves its
/// picture from this app's main thread, so anything else running there shows
/// as the file sticking on its way. Work that can wait does, until the drop.
/// The island opening or closing is drawn there too, and is waited for alike.
enum OutgoingDrag {
    private(set) static var isActive = false
    /// How many islands are changing shape.
    private static var moving = 0
    private static var waiting: [(key: String, work: () -> Void)] = []

    static func begin() { isActive = true }

    static func end() {
        guard isActive else { return }
        isActive = false
        // The drop itself and what the app does about it go first.
        release(after: 0.5)
    }

    static func islandMoves(_ moves: Bool) {
        moving = max(0, moving + (moves ? 1 : -1))
        if moving == 0 { release(after: 0.1) }
    }

    private static func release(after delay: TimeInterval) {
        guard !waiting.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard !isActive, moving == 0 else { return }
            let due = waiting
            waiting = []
            due.forEach { $0.work() }
        }
    }

    /// Whether the work has to wait. It is then kept, once for each key, and
    /// run after the drag or the motion.
    static func postpones(_ key: String, _ work: @escaping () -> Void) -> Bool {
        guard isActive || moving > 0 else { return false }
        waiting.removeAll { $0.key == key }
        waiting.append((key, work))
        return true
    }
}
