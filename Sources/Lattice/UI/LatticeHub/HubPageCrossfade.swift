// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// All Tools, or the page of one of its tools.
enum HubPage: Hashable {
    case root
    case utility(LatticeHubItem)
}

/// Shows one Hub page at a time and fades between them with no empty frame,
/// in the island and the floating Hub alike. See `HubPageTurn`.
struct HubPageCrossfade<Content: View>: View {
    let page: HubPage
    let size: CGSize?
    /// Off while no one can see the change: the Hub is closed, or opens
    /// straight on a page.
    let animated: Bool
    /// Each presentation starts on its page, with nothing left to fade.
    let presentation: UUID
    /// Whether All Tools stays laid out behind a tool's page.
    let keepsRoot: Bool
    @ViewBuilder let content: (HubPage, CGSize?) -> Content
    @State private var turn: HubPageTurn<HubPage>

    init(page: HubPage, size: CGSize?, animated: Bool, presentation: UUID, keepsRoot: Bool = false,
         @ViewBuilder content: @escaping (HubPage, CGSize?) -> Content) {
        self.page = page
        self.size = size
        self.animated = animated
        self.presentation = presentation
        self.keepsRoot = keepsRoot
        self.content = content
        _turn = State(initialValue: HubPageTurn(page: page, size: size))
    }

    var body: some View {
        // Worked out here rather than after the change, so the arriving page
        // is never drawn at full strength ahead of its fade. Two tools' pages
        // are never mounted together: each claims the panel as it appears and
        // releases it as it goes, and the one leaving would go last.
        let turn = turn.turned(to: page, size: size, animated: animated,
                               keepsLeaving: page == .root || self.turn.current.page == .root,
                               keeping: keepsRoot ? .root : nil)
        HubPageLayout {
            ForEach(turn.drawn, id: \.page) { drawn in
                let isCurrent = drawn.page == page
                content(drawn.page, drawn.size)
                    .opacity(drawn.page == turn.shown ? 1 : 0)
                    .allowsHitTesting(isCurrent)
                    // Out of sight, its controls are out of Tab's reach too.
                    // Not before: they would dim while it fades.
                    .disabled(!isCurrent && drawn != turn.leaving)
                    .accessibilityHidden(!isCurrent)
                    .layoutValue(key: HubPageIsCurrent.self, value: isCurrent)
            }
        }
        .onChange(of: turn) { _, next in
            withoutAnimation { self.turn = next }
            if next.isWaiting { fadeIn(next.current.page) }
        }
        .onChange(of: presentation) { _, _ in
            withoutAnimation { self.turn = HubPageTurn(page: page, size: size) }
        }
    }

    /// Once this layout has reached the screen: begun with it, the fade would
    /// spend its first frames on the layout and start partway.
    private func fadeIn(_ page: HubPage) {
        DispatchQueue.main.async {
            guard turn.current.page == page, turn.isWaiting else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                turn.show()
            } completion: {
                // Taking a page down costs a frame or two, which would show
                // while the panel or the island is still coming to rest.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withoutAnimation { turn.finish(page) }
                }
            }
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

private struct HubPageIsCurrent: LayoutValueKey {
    static let defaultValue = true
}

/// As large as the page arriving, whatever the one leaving still takes, with
/// both pinned to its top.
private struct HubPageLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first { $0[HubPageIsCurrent.self] }?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let height = subview[HubPageIsCurrent.self] ? proposal.height : nil
            subview.place(at: bounds.origin, anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: height))
        }
    }
}
