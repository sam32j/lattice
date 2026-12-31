// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// What the bar is made of in a window of its own: the open island's glass in
/// the bar's shape, shaded from the top as the island is, so the bar looks the
/// same hanging from the island, floating on its own, or on its way between.
struct CommandBarBackdrop: View {
    let cornerRadius: CGFloat

    @AppStorage(DefaultsKey.notchTranslucentBackground) private var translucent = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    var body: some View {
        Group {
            if HUDBackdrop.drawsLiquidGlass(reduceTransparency: reduceTransparency) {
#if compiler(>=6.2)
                if #available(macOS 26, *) {
                    Color.clear
                        .glassEffect(.clear, in: shape)
                        .environment(\.appearsActive, true)
                        .materialActiveAppearance(.active)
                        .overlay(shape.fill(LinearGradient(stops: shade, startPoint: .top, endPoint: .bottom)))
                }
#endif
            } else if translucent, !reduceTransparency {
                HUDBackdrop(cornerRadius: cornerRadius, contrast: .high)
            } else {
                shape.fill(.black)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// As dense as the island: all but black behind the field and the first
    /// rows, and clearing only toward the lower edge.
    private var shade: [Gradient.Stop] {
        let clearing = contrast == .increased ? 0.1 : 0.34
        return (0...16).map { index in
            let share = Double(index) / 16
            return Gradient.Stop(color: .black.opacity(0.94 - clearing * Double(NotchGlassShade.clearing(at: share))),
                                 location: share)
        }
    }
}

/// Hangs the bar's content from the top of its window. The window's height
/// follows the content on its own time, so on the way the content reaches
/// past the lower edge or stops short of it, and the field never moves.
/// Offered endless room it answers with the height the content wants.
struct CommandBarWindowLayout: Layout {
    /// Taller than any screen: an offer to measure with, not a window.
    static let endless: CGFloat = 100_000

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let wanted = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        guard let height = proposal.height, height < Self.endless else { return wanted }
        return CGSize(width: wanted.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
