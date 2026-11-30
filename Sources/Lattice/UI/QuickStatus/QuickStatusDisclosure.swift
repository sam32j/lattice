// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// Reveals `content` from its own top edge as the panel grows.
///
/// The panel's glass card, its clip and every row are drawn by SwiftUI in one
/// render pass, and the window is already at least as tall as the animation
/// needs, so the whole expand/collapse runs on one spring with nothing on a
/// second clock (the source of the old jiggle). Inserted content sits at its
/// final position and is unmasked downward on the same curve that pushes the
/// rows below it — the way a system menu section opens — instead of sliding in
/// over the header.
///
/// Changes must happen inside `QuickStatusMotion.animate` (or `withAnimation`
/// with `QuickStatusMotion.disclosure`) so the rows around it move together.
struct QuickStatusDisclosure<Content: View>: View {
    let isExpanded: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isExpanded {
                content()
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .transition(.quickStatusReveal)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

extension AnyTransition {
    /// A top-anchored unmask with a short fade, symmetric for removal.
    static var quickStatusReveal: AnyTransition {
        .modifier(
            active: QuickStatusRevealModifier(progress: 0),
            identity: QuickStatusRevealModifier(progress: 1)
        )
    }
}

private struct QuickStatusRevealModifier: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .mask(alignment: .top) {
                GeometryReader { geo in
                    Rectangle()
                        .frame(height: max(0, geo.size.height * min(1, progress)))
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            // Fade over the first part so a half-unmasked line never shows hard.
            .opacity(Double(min(1, max(0, progress) * 2.2)))
    }
}
