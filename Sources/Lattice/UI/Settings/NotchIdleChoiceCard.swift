// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// One thing the closed island can do while nothing is active, drawn as the
/// island doing it.
struct NotchIdleChoiceCard: View {
    enum Island: Equatable {
        /// Out of sight: only the outline of where it waits.
        case hidden
        case bare
        case showing(symbol: String, reading: String)
    }

    let title: String
    let island: Island
    let marked: Bool

    var body: some View {
        VStack(spacing: 12) {
            // One height whatever stands inside, so the cards line up.
            drawing.frame(height: 32)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(marked ? Color.settingsPicked.opacity(0.12) : Color.secondary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(marked ? Color.settingsPicked.opacity(0.7) : .clear, lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var drawing: some View {
        switch island {
        case .hidden:
            Capsule()
                .strokeBorder(Color.secondary.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                .frame(width: 62)
        case .bare:
            Capsule().fill(.black).frame(width: 62)
        case let .showing(symbol, reading):
            HStack(spacing: 0) {
                Image(systemName: symbol).font(.system(size: 11))
                Spacer(minLength: 0)
                Text(reading).font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(width: 92, height: 32)
            .background(.black, in: Capsule())
        }
    }
}
