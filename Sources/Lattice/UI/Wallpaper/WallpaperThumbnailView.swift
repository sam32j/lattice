// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct WallpaperThumbnailView: View {
    let image: NSImage?
    var height: CGFloat = 54
    var isLoading: Bool = true
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Until its picture arrives the cell is a softly pulsing skeleton.
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.secondary.opacity(image == nil && isLoading ? (pulse ? 0.22 : 0.10) : 0.15))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            // The cell owns its size; an aspect-fill image must not widen it.
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .onAppear { startPulse() }
            .onChange(of: image == nil) { _, _ in startPulse() }
            .onChange(of: isLoading) { _, _ in startPulse() }
            .onChange(of: reduceMotion) { _, _ in startPulse() }
    }

    private func startPulse() {
        guard image == nil, isLoading, !reduceMotion else {
            withAnimation(nil) { pulse = false }
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
    }
}
