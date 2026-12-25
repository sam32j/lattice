// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// Reveal the editing section at its natural size, clipping from the bottom.
/// Layout and the hosting window follow the same interpolated content height.
struct HubAccordion<Content: View>: View {
    let isExpanded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        HubAccordionLayout(progress: isExpanded ? 1 : 0) {
            content.modifier(HubAccordionFade(progress: isExpanded ? 1 : 0))
        }
        .clipped()
        .allowsHitTesting(isExpanded)
        .accessibilityHidden(!isExpanded)
    }
}

/// The floating Hub's editor has its whole height at once. The panel is
/// resized once for it, and the panel's edge moves over it as over any other
/// page: a height animated here resized the window on every frame, which it
/// could not keep up with.
struct HubEditorReveal<Content: View>: View {
    let isExpanded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        HubEditorRevealLayout(isExpanded: isExpanded) {
            content.opacity(isExpanded ? 1 : 0)
        }
        .allowsHitTesting(isExpanded)
        .accessibilityHidden(!isExpanded)
    }
}

/// Closed it takes no room, and what is fading out stays where it was until
/// the panel's edge has passed over it.
private struct HubEditorRevealLayout: Layout {
    let isExpanded: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: size.width, height: isExpanded ? size.height : 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

private struct HubAccordionLayout: Layout {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: size.width, height: size.height * max(0, min(1, progress)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Clipping alone ends a collapse on a sliver of the section's top edge,
/// border and corners, still drawn after its button already reads closed.
/// The content's opacity follows the revealed fraction, so that sliver is
/// nearly transparent, and an opening section shows as soon as its room
/// grows, in step with a window that follows the same height.
private struct HubAccordionFade: ViewModifier, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(Double(max(0, min(1, progress))))
    }
}
