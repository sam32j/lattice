// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A download's progress as a ring around its arrow, the closed island's
/// mark for a transfer. Until the size is known a short arc circles the
/// track; with Reduce Motion it holds still.
struct NotchDownloadRing: View {
    /// Nil while the total is unknown.
    let fraction: Double?
    let size: CGFloat
    var tint: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lineWidth: CGFloat { max(1.5, (size * 0.13).rounded()) }

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.22), lineWidth: lineWidth)
            if let fraction {
                Circle()
                    .trim(from: 0, to: max(0.02, min(1, fraction)))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.3), value: fraction)
            } else if reduceMotion {
                arc(angle: .zero)
            } else {
                TimelineView(.animation) { context in
                    let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
                    arc(angle: .degrees(turn * 360))
                }
            }
            Image(systemName: "arrow.down")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(tint)
        }
        .padding(lineWidth / 2)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func arc(angle: Angle) -> some View {
        Circle()
            .trim(from: 0, to: 0.28)
            .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(angle - .degrees(90))
    }
}

/// The kind of file a download will be, as Finder draws its icon: what the
/// closed island shows for a transfer, where a name would crowd the wing.
struct NotchDownloadFileIcon: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Image(nsImage: Self.icon(for: NotchDownloadSupport.fileType(for: name)))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// Icons by type, so a download's progress ticks never ask the workspace again.
    @MainActor private static var icons: [UTType: NSImage] = [:]

    @MainActor private static func icon(for type: UTType) -> NSImage {
        if let icon = icons[type] { return icon }
        let icon = NSWorkspace.shared.icon(for: type)
        icons[type] = icon
        return icon
    }
}
