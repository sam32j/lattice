// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Pure geometry for anchoring the panel to a status item whose window frame
/// may be lying. macOS 27 can leave a (re)created status item's window frame
/// stranded at the slot it was born in (the far right of the status area)
/// while the icon is drawn — and clicked — at the user's arranged spot, and
/// the mismatch survives relaunches. A popover anchored through that frame
/// opens against the screen edge instead of under the icon. The click that is
/// opening the panel is the one position the window server vouches for, so it
/// outranks the reported frame when the two clearly disagree.
///
/// A menu bar set to hide itself parks that same window outside the visible
/// area once the bar slides away, which strands the panel in the same way the
/// moment its content changes height. Both cases are handled by pinning the
/// panel to an anchor captured while the bar was still up.
enum StatusItemAnchorSupport {
    /// How far down from the top of a screen a status item's window can sit and
    /// still describe a menu bar. Clears the taller bar drawn around a camera
    /// housing with room to spare, while staying far from any ordinary window.
    /// Measured off the screen's own top edge, never off the area left over
    /// after the bar: a fullscreen screen reserves nothing, and a band derived
    /// from the visible area would collapse there and reject a status item
    /// revealed on hover exactly while it is on screen and clickable.
    static let menuBarBand: CGFloat = 48

    /// Whether a status item's reported window frame is worth anchoring to.
    /// A bar that hides itself parks its window out of the visible area, so
    /// the frame still exists but points nowhere, and a panel positioned
    /// through it collapses into a screen corner. A frame only counts when it
    /// has real size and its middle sits in the bar band of an attached screen.
    static func isTrustworthyStatusFrame(_ frame: CGRect,
                                         screenFrames: [CGRect] = NSScreen.screens.map(\.frame),
                                         band: CGFloat = menuBarBand) -> Bool {
        guard frame.width > 0, frame.height > 0 else { return false }
        return screenFrames.contains { screen in
            guard screen.intersects(frame) else { return false }
            return frame.midY <= screen.maxY && frame.midY >= screen.maxY - band
        }
    }
}

/// Why the menu bar panel closed. Only a plain dismissal hands activation back
/// to the app that was in front: an action starts its work right after the
/// close (often opening another app), and an outside click can land on
/// something that does not take activation, such as another menu bar item.
enum PanelCloseReason {
    /// Esc while the panel has focus.
    case escape
    /// A click on the status item (or its metric item) that owns the panel.
    case statusItem
    /// A click the dismissal monitors saw outside the panel.
    case outsideClick
    /// A panel row or button that closes the panel on its way to other work.
    case action
}
