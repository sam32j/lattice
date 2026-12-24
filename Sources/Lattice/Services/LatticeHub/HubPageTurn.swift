// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics

/// Which Hub pages are drawn while one gives way to the next.
///
/// The page being left stays on screen, live, until the next one is laid out
/// behind it, and only then do they trade places. A first layout can take a
/// tenth of a second; the old page fills that time rather than an empty panel.
/// Liquid Glass can be neither pictured nor faded as a layer without losing
/// its look, so it is the page itself that stays.
struct HubPageTurn<Page: Hashable>: Equatable {
    struct Drawn: Equatable {
        let page: Page
        /// The room the page had. The one being left keeps it as the island
        /// takes the next one's size, so it never reflows on its way out.
        var size: CGSize?
    }

    private(set) var current: Drawn
    private(set) var leaving: Drawn?
    /// The page at full strength; the other, if any, is drawn at none. It
    /// moves on once `current` is ready to be seen.
    private(set) var shown: Page
    /// All Tools, which stays laid out behind a tool's page once it has been
    /// seen, so going back to it takes no time.
    private(set) var resting: Page?

    init(page: Page, size: CGSize?) {
        current = Drawn(page: page, size: size)
        shown = page
    }

    /// The page being left first, so the arriving one is drawn over it.
    var drawn: [Drawn] {
        let pages = [leaving, current].compactMap { $0 }
        guard let resting, !pages.contains(where: { $0.page == resting }) else { return pages }
        return [Drawn(page: resting, size: nil)] + pages
    }
    var isWaiting: Bool { shown != current.page }

    /// - Parameters:
    ///   - keepsLeaving: whether both pages may be mounted at once.
    ///   - keeping: a page to leave laid out once it has been shown.
    func turned(to page: Page, size: CGSize?, animated: Bool, keepsLeaving: Bool, keeping: Page? = nil) -> Self {
        var next = self
        next.resting = keeping == current.page ? keeping : (keeping == nil ? nil : resting)
        next.current = Drawn(page: page, size: size)
        if page != current.page {
            // Back to the page still on screen, there is nothing to trade.
            next.leaving = keepsLeaving && page != shown ? current : nil
        }
        if !animated {
            next.leaving = nil
            next.shown = page
        }
        return next
    }

    /// The arriving page is laid out: the two trade places.
    mutating func show() { shown = current.page }

    /// The trade is over. One that began since keeps its page.
    mutating func finish(_ page: Page) {
        if current.page == page, shown == page { leaving = nil }
    }
}
