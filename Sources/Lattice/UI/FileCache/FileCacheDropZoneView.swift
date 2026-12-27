// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The shelf docked under the menu bar icon or at the top center of the
/// screen. It is a single thing in one place:
/// a small pill when idle, the full shelf card when opened or when a drag needs
/// a target. It shrinks and grows in place, never a second window and never a
/// new menu bar icon. Shown and hidden by FileCacheService.
struct DockedFileCacheView: View {
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        // No open/close animation on purpose: the panel resize and the SwiftUI
        // content swap cannot be kept in step, and half-synced frames lag.
        Group {
            if shelf.dockedExpanded {
                FileCacheView(dismissHelp: l10n.s.shelfCollapse, onDismiss: { shelf.collapseDocked() })
            } else if shelf.dockedPlacement == .topCenter {
                FileCacheTopCenterBadge()
            } else {
                FileCachePill()
            }
        }
    }
}

/// The collapsed shelf under the menu bar icon: a glass capsule with the
/// brand mark, the item count and a chevron to expand. It is also a drop
/// target, so a file dropped on it lands in the shelf just the same.
private struct FileCachePill: View {
    @EnvironmentObject private var shelf: FileCacheService

    var body: some View {
        FileCacheCapsule {
            FileCacheCaughtMark(width: 15)
            if shelf.itemCount > 0 {
                Text("\(shelf.itemCount)").monospacedDigit().contentTransition(.numericText())
            }
        }
    }
}

/// The collapsed shelf docked at the top center of the screen, which names
/// the shelf, since there is no menu bar icon above to explain it.
private struct FileCacheTopCenterBadge: View {
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        FileCacheCapsule {
            FileCacheCaughtMark(width: 17)
            Text(shelf.items.isEmpty ? l10n.s.shelfTitle
                 : FileCacheCountText.text(for: shelf.items.flatMap(\.tooltipLeafKinds)))
                .lineLimit(1)
                .frame(maxWidth: 160)
                .fixedSize()
        }
    }
}

private struct FileCacheCapsule<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared
    @State private var hovered = false

    var body: some View {
        let targeted = shelf.dropTargeted
        HStack(spacing: 7) {
            content()
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .opacity(hovered || targeted ? 1 : 0.55)
        }
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 13)
        .frame(height: 34)
        .modifier(FileCacheCardSurface(cornerRadius: 17, targeted: targeted))
        .scaleEffect(targeted ? 1.06 : 1)
        .contentShape(Capsule())
        .onHover { hovered = $0 }
        .onTapGesture { shelf.expandDocked() }
        .animation(.easeOut(duration: 0.13), value: targeted)
        .animation(.easeOut(duration: 0.15), value: shelf.dockedJustCaught)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(l10n.s.shelfTitle)
        .accessibilityValue("\(shelf.itemCount)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { shelf.expandDocked() }
        .padding(8)
    }
}

/// The Lattice mark, so the capsule is unmistakably the app's; it turns into
/// a green tick for a beat right after a catch.
private struct FileCacheCaughtMark: View {
    let width: CGFloat
    @EnvironmentObject private var shelf: FileCacheService

    var body: some View {
        if shelf.dockedJustCaught {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: width - 1, weight: .semibold))
                .foregroundStyle(.green)
                .transition(.scale.combined(with: .opacity))
        } else {
            BrandMark(width: width, tint: .white).opacity(0.9)
        }
    }
}
