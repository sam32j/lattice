// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// File Cache as a card of its own: the grid on dark glass, for the drop zone
/// under the menu bar. The floating window shows the same grid (see
/// `FileCacheWindowView`), opened out of its pile.
struct FileCacheView: View {
    let dismissHelp: String
    let onDismiss: () -> Void

    @EnvironmentObject private var shelf: FileCacheService

    var body: some View {
        let size = FileCacheWindowLayout.gridSize(tileCount: shelf.visibleItems.count)
        FileCacheGridView(leading: nil, dismissSymbol: "chevron.up", dismissHelp: dismissHelp, onDismiss: onDismiss)
            .frame(width: size.width, height: size.height)
            .background { WindowMoveHandle(acceptsDrops: true) }
            .modifier(FileCacheCardSurface(targeted: shelf.dropTargeted))
            .onHover { shelf.setPointerInsidePanel($0) }
    }
}

/// The dark glass File Cache is on wherever it floats, the Hub's own.
struct FileCacheCardSurface: ViewModifier {
    var cornerRadius: CGFloat = FileCacheWindowLayout.cornerRadius
    let targeted: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background { FileCacheDropGlow(lit: targeted) }
            .background { HubDynamicGlassBackdrop(cornerRadius: cornerRadius) }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(.white.opacity(targeted ? 0.34 : 0.14), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .animation(.easeOut(duration: 0.15), value: targeted)
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
            .environment(\.notchForeground, .white)
            .environment(\.notchRoundControls, true)
            .environment(\.notchHeaderIcons, true)
    }
}

/// A round glass control, or a group of them sharing one piece of glass.
struct FileCacheControlGlass: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(3)
            .modifier(HubFloatingGlass(shape: Capsule(), emphasis: 0.6, interactive: false))
    }
}

/// The tiles under a title, with their controls floating over the last row.
struct FileCacheGridView: View {
    /// Goes back to the pile, where there is one.
    let leading: (() -> Void)?
    let dismissSymbol: String
    let dismissHelp: String
    let onDismiss: () -> Void
    /// Tiles whose picture is still on its way there.
    var awaited: Set<UUID> = []
    var scrolled: ((FileCacheTilesScroll) -> Void)?
    /// Behind the pile, waiting to be opened.
    var dormant = false

    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var details = FileCacheDetails.shared
    @State private var scroll = FileCacheTilesScroll()

    var body: some View {
        // The controls keep to the card's edges while it grows; the tiles are
        // laid out once at their full size, and uncovered by it.
        Color.clear
            .overlay(alignment: .top) {
                if shelf.currentItems.isEmpty {
                    FileCacheEmptyDrop()
                        .padding(EdgeInsets(top: FileCacheWindowLayout.headerHeight, leading: 14,
                                            bottom: alone ? 14 : FileCacheWindowLayout.footerRoom + 6, trailing: 14))
                } else {
                    let full = FileCacheWindowLayout.gridSize(tileCount: shelf.visibleItems.count)
                    tiles
                        .id(shelf.caches.current)
                        .transition(.opacity)
                        .frame(width: full.width, height: full.height - FileCacheWindowLayout.headerHeight)
                        .padding(.top, FileCacheWindowLayout.headerHeight)
                }
            }
            .overlay(alignment: .top) { header.frame(height: FileCacheWindowLayout.headerHeight) }
            .overlay(alignment: .bottom) {
                if !alone { controls.padding(.horizontal, 12).padding(.bottom, 10) }
            }
            .animation(.easeOut(duration: 0.18), value: shelf.caches.current)
    }

    /// Nothing in it and no other cache to go to.
    private var alone: Bool { shelf.currentItems.isEmpty && shelf.caches.ids.count == 1 }

    private var header: some View {
        HStack(spacing: 8) {
            if let leading {
                NotchIconButton(symbol: "chevron.left", title: l10n.s.shelfCollapse, action: leading)
                    .modifier(FileCacheControlGlass())
            }
            FileCacheSummary()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .overlay(WindowMoveHandle(acceptsDrops: true))
            HStack(spacing: 2) {
                if leading != nil {
                    NotchIconButton(symbol: shelf.isPinned ? "pin.fill" : "pin",
                                    title: shelf.isPinned ? l10n.s.shelfUnpin : l10n.s.shelfPin,
                                    selected: shelf.isPinned) { shelf.togglePin() }
                }
                NotchIconButton(symbol: dismissSymbol, title: dismissHelp, action: onDismiss)
            }
            .modifier(FileCacheControlGlass())
        }
        // A title at the edge clears the round corner.
        .padding(.leading, leading == nil ? 20 : 12)
        .padding(.trailing, 12)
    }

    private var tiles: some View {
        FileCacheTilesView(items: shelf.visibleItems,
                       contentRevision: shelf.contentRevision,
                       selection: shelf.selection,
                       expandedBatches: shelf.expandedBatches,
                       pinnedIDs: shelf.pinnedIDs,
                       revealID: shelf.revealTargetID,
                       revealSerial: shelf.addSerial,
                       detailsRevision: details.revision,
                       awaited: awaited,
                       footerRoom: FileCacheWindowLayout.footerRoom,
                       dormant: dormant,
                       scrolled: { now in
                           if scroll != now { scroll = now }
                           scrolled?(now)
                       })
            .padding(.horizontal, FileCacheWindowLayout.gridPadding)
            .mask { FileCacheTilesFade(scroll: scroll, footer: FileCacheWindowLayout.footerRoom) }
    }

    private var controls: some View {
        HStack {
            FileCacheSwitcher().modifier(FileCacheControlGlass())
            Spacer(minLength: 8)
            if !shelf.currentItems.isEmpty {
                HStack(spacing: 2) {
                    FileCacheShareButton()
                    FileCacheTrashButton()
                }
                .modifier(FileCacheControlGlass())
            }
        }
    }
}

/// How many there are and what they weigh, or the same of what is selected.
struct FileCacheSummary: View {
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var details = FileCacheDetails.shared

    var body: some View {
        let leaves = shelf.leavesForActions
        VStack(alignment: .leading, spacing: 1) {
            Text(title(leaves))
                .font(.system(size: 13, weight: .semibold))
                .contentTransition(.numericText())
            if let size = details.totalSize(of: leaves) {
                Text(size)
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                    .contentTransition(.numericText())
            }
        }
        .lineLimit(1)
        .animation(.smooth(duration: 0.2), value: leaves)
        .accessibilityElement(children: .combine)
        .onAppear { details.load(shelf.leaves) }
        .onChange(of: shelf.contentRevision) { details.load(shelf.leaves) }
    }

    private func title(_ leaves: [FileCacheService.Item]) -> String {
        if shelf.currentItems.isEmpty { return l10n.s.shelfTitle }
        return shelf.selection.isEmpty ? FileCacheCountText.text(for: leaves.flatMap(\.tooltipLeafKinds))
            : String(format: l10n.s.shelfSelectedFormat, leaves.count)
    }
}

/// Shares the selection, or everything without one.
struct FileCacheShareButton: View {
    /// The system share sheet points at a real view, which SwiftUI does not
    /// hand out; this invisible one sits behind the button.
    @State private var anchor = FileCacheSharePickerAnchor.Anchor()
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchIconButton(symbol: "square.and.arrow.up", title: l10n.s.shelfActionShare) {
            let urls = shelf.fileURLsForActions()
            if !urls.isEmpty { anchor.present(urls) }
        }
        .background(FileCacheSharePickerAnchor(anchor: anchor))
        .disabled(!shelf.hasFilesForActions)
    }
}

/// Takes the selection out at once; emptying it all is asked about first.
struct FileCacheTrashButton: View {
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        if shelf.selection.isEmpty {
            CaptureDeleteConfirmationButton(presentation: .control, title: l10n.s.shelfClearAll) { shelf.clear() }
        } else {
            NotchIconButton(symbol: "trash", title: l10n.s.shelfRemoveSelected) {
                shelf.removeItems(Array(shelf.selection))
            }
        }
    }
}

/// The tiles fade where they run on past an edge, and under the controls that
/// float over the last of them.
struct FileCacheTilesFade: View {
    let scroll: FileCacheTilesScroll
    var axis: Axis = .vertical
    var footer: CGFloat = 0

    var body: some View {
        let vertical = axis == .vertical
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            edge(from: vertical ? .top : .leading, to: vertical ? .bottom : .trailing, length: 18, faded: scroll.beforeStart)
            Color.black
            edge(from: vertical ? .bottom : .trailing, to: vertical ? .top : .leading, length: 18 + footer, faded: scroll.pastEnd)
        }
        .animation(.easeOut(duration: 0.18), value: scroll.beforeStart)
        .animation(.easeOut(duration: 0.18), value: scroll.pastEnd)
    }

    private func edge(from: UnitPoint, to: UnitPoint, length: CGFloat, faded: Bool) -> some View {
        ZStack {
            LinearGradient(stops: LockScreenPlayerLayout.easedStops(from: 0, to: 1), startPoint: to, endPoint: from)
            Color.black.opacity(faded ? 0 : 1)
        }
        .frame(width: axis == .vertical ? nil : length, height: axis == .vertical ? length : nil)
    }
}

/// A dragged file is over the place: a light that comes up from the middle
/// and is gone before any edge, so it stays part of what it lies on.
struct FileCacheDropGlow: View {
    let lit: Bool

    var body: some View {
        EllipticalGradient(stops: (0...8).map { step in
            let t = Double(step) / 8
            return Gradient.Stop(color: .white.opacity(0.2 * (1 - t * t * (3 - 2 * t))), location: t)
        }, center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .opacity(lit ? 1 : 0)
            .scaleEffect(lit ? 1 : 0.7)
            .animation(.smooth(duration: 0.3), value: lit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What an empty File Cache asks for, lying straight on the island or the
/// window. All of either is the place to drop, and lights up as one.
struct FileCacheEmptyPrompt: View {
    let message: String
    let lit: Bool

    var body: some View {
        VStack(spacing: 11) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 30, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .symbolEffect(.bounce, value: lit)
                .scaleEffect(lit ? 1.12 : 1)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .foregroundStyle(.white.opacity(lit ? 1 : 0.55))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: 0.25), value: lit)
        .accessibilityElement(children: .combine)
    }
}

struct FileCacheEmptyDrop: View {
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        FileCacheEmptyPrompt(message: l10n.s.shelfEmpty, lit: shelf.dropTargeted)
            .overlay(WindowMoveHandle(acceptsDrops: true))
    }
}

/// Hosts the invisible view the system share sheet is anchored to. SwiftUI
/// creates and owns that view, so the button reaches whichever one is on
/// screen right now through the box below.
struct FileCacheSharePickerAnchor: NSViewRepresentable {
    final class Anchor {
        fileprivate weak var view: NSView?
        private let presenter = FileCacheSharePresenter()

        @discardableResult
        func present(_ urls: [URL], completion: ((Bool) -> Void)? = nil) -> Bool {
            guard let view else { return false }
            return presenter.present(for: urls, from: view, completion: completion)
        }
    }

    let anchor: Anchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}
