// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// What the bar is made of in a window of its own: Liquid Glass, dimmed
/// enough to read over anything, with light catching its upper edge. Hung
/// under the island it is the island's black.
struct CommandBarBackdrop: View {
    let cornerRadius: CGFloat
    let hangsFromIsland: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Group {
            if hangsFromIsland {
                shape.fill(.black)
            } else if HUDBackdrop.drawsLiquidGlass(reduceTransparency: reduceTransparency) {
                HUDBackdrop(cornerRadius: cornerRadius)
                    .overlay(shape.fill(LinearGradient(colors: shade, startPoint: .top, endPoint: .bottom)))
                    .overlay(shape.strokeBorder(rim, lineWidth: 1))
            } else {
                HUDBackdrop(cornerRadius: cornerRadius, contrast: .high)
                    .overlay(shape.strokeBorder(rim, lineWidth: 1))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The field sits on the densest part, the list lets more light through.
    private var shade: [Color] {
        let plate = HUDBackdrop.plateOpacity(dark: isDark)
        if contrast == .increased { return [isDark ? .black : .white] }
        return isDark ? [Color(white: 0.06).opacity(plate + 0.1), Color(white: 0.03).opacity(plate)]
            : [.white.opacity(plate + 0.15), .white.opacity(plate)]
    }

    private var rim: LinearGradient {
        LinearGradient(colors: isDark ? [.white.opacity(0.28), .white.opacity(0.06), .white.opacity(0.12)]
                           : [.white.opacity(0.9), .white.opacity(0.25), .black.opacity(0.05)],
                       startPoint: .top, endPoint: .bottom)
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
