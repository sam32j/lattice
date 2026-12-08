// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if LATTICE_DEVELOPMENT
import os
import QuartzCore

/// Developer builds only: timestamps for the island's Mission Control and
/// full-screen transitions, read with
/// `log stream --predicate 'category == "NotchTrace"' --level debug`.
enum NotchTrace {
    private static let logger = Logger(subsystem: "io.github.sam32j.lattice", category: "NotchTrace")
    static func log(_ message: @autoclosure () -> String) {
        let text = message()
        logger.notice("\(CACurrentMediaTime(), format: .fixed(precision: 3)) \(text, privacy: .public)")
    }
}
#endif
