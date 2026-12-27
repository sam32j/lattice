// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// File Cache's floating window: a small pile to drag out of, which opens
/// into a grid. The pictures on the pile travel to their tiles on the way.
struct FileCacheWindowView: View {
    @ObservedObject var stage: FileCacheWindowStage
    @EnvironmentObject private var shelf: FileCacheService
    @State private var scroll = FileCacheScrollBox()

    var body: some View {
        FileCacheWindowCard(openness: stage.openness, expanded: stage.expanded, size: stage.card.size, scroll: scroll)
            // Comes into focus as it grows out of the pointer.
            .blur(radius: 14 * max(0, 1 - stage.presence))
            .modifier(FileCacheCardSurface(targeted: shelf.dropTargeted))
            .onHover { shelf.setPointerInsidePanel($0) }
            .scaleEffect(stage.shrunk + (1 - stage.shrunk) * stage.presence, anchor: stage.anchor)
            .opacity(min(1, max(0, stage.presence * 1.8)))
            .offset(x: stage.card.minX, y: stage.card.minY)
            // Only the window's own corner moves without an animation.
            .offset(x: -stage.origin.x, y: -stage.origin.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
    }
}

/// How far the grid was scrolled, read as the card turns back into a pile and
/// never a reason to draw it again.
final class FileCacheScrollBox { var offset: CGPoint = .zero }

/// The card at any point between its two forms.
private struct FileCacheWindowCard: View, Animatable {
    var openness: CGFloat
    let expanded: Bool
    /// The card's size on the way too, as the pictures are placed from its middle.
    var size: CGSize
    let scroll: FileCacheScrollBox

    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var animatableData: AnimatablePair<CGFloat, CGSize.AnimatableData> {
        get { AnimatablePair(openness, size.animatableData) }
        set {
            openness = newValue.first
            size.animatableData = newValue.second
        }
    }

    var body: some View {
        // The pictures alone make the way between the two: the small card's
        // controls go before the grid's come, once there is room for them.
        let grid = ramp(openness, 0.62, 0.98), pile = 1 - ramp(openness, 0, 0.3)
        let flying = !shelf.currentItems.isEmpty && openness < 0.995
        let piled = flying ? self.piled : []
        ZStack(alignment: .top) {
            WindowMoveHandle(acceptsDrops: true)
            // Kept ready behind the pile, as laying it all out takes longer
            // than the first frame of opening has.
            FileCacheGridView(leading: { shelf.setWindowExpanded(false) }, dismissSymbol: "xmark",
                          dismissHelp: l10n.s.menuClose, onDismiss: { shelf.close() },
                          awaited: Set(piled.compactMap { $0.tile == nil ? nil : $0.tileID }),
                          scrolled: { scroll.offset = $0.offset },
                          dormant: !expanded && openness < 0.01)
                .opacity(grid)
                .allowsHitTesting(openness > 0.9)
                .accessibilityHidden(!expanded)
            compact
                .frame(width: FileCacheWindowLayout.compact.width, height: FileCacheWindowLayout.compact.height)
                .opacity(pile)
                .allowsHitTesting(openness < 0.1)
                .accessibilityHidden(expanded)
            if flying { pictures(piled).allowsHitTesting(false).transition(.identity) }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private var gridHeight: CGFloat {
        FileCacheWindowLayout.gridSize(tileCount: shelf.visibleItems.count).height
    }

    private func ramp(_ value: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat {
        let t = min(1, max(0, (value - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    // MARK: Pile

    private var compact: some View {
        ZStack {
            if shelf.currentItems.isEmpty {
                FileCacheEmptyDrop()
                    .padding(EdgeInsets(top: 52, leading: 12, bottom: 12, trailing: 12))
            } else {
                FileCachePileHandle(expand: { shelf.setWindowExpanded(true) })
                    .frame(width: Self.pileArea.width, height: Self.pileArea.height)
                    .position(x: Self.pileArea.midX, y: Self.pileArea.midY)
                    .help(FeatureStrings.fileCache(l10n.language).showAll)
                    .accessibilityElement()
                    .accessibilityLabel(count)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { shelf.setWindowExpanded(true) }
                Button { shelf.setWindowExpanded(true) } label: {
                    HStack(spacing: 5) {
                        Text(count).lineLimit(1).contentTransition(.numericText())
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).opacity(0.6)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(maxWidth: 160)
                    .frame(height: 28)
                    .contentShape(Capsule())
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 14))
                .modifier(HubFloatingGlass(shape: Capsule(), emphasis: 0.6, interactive: false))
                .fixedSize()
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 14)
                .animation(.smooth(duration: 0.25), value: count)
            }
            HStack {
                NotchIconButton(symbol: "xmark", title: l10n.s.menuClose) { shelf.close() }
                    .modifier(FileCacheControlGlass())
                Spacer(minLength: 0)
                if shelf.caches.ids.count > 1 {
                    FileCacheDots().transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                NotchIconButton(symbol: shelf.isPinned ? "pin.fill" : "pin",
                                title: shelf.isPinned ? l10n.s.shelfUnpin : l10n.s.shelfPin,
                                selected: shelf.isPinned) { shelf.togglePin() }
                    .modifier(FileCacheControlGlass())
            }
            .animation(.smooth(duration: 0.25), value: shelf.caches.ids.count > 1)
            .padding(10)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var count: String { FileCacheCountText.text(for: shelf.currentItems.flatMap(\.tooltipLeafKinds)) }

    /// The middle of the small card, below its buttons and above its count.
    private static let pileArea = CGRect(x: 22, y: 46, width: 152, height: 108)
    private static let pictureRoom = CGRect(x: 46, y: 54, width: 104, height: 84)

    // MARK: Pictures

    private struct Picture: Identifiable {
        let id: UUID
        let image: NSImage
        let rounded: Bool
        let depth: Int
        /// Shows on the pile; the rest come out from behind it.
        let onPile: Bool
        let tileID: UUID?
        /// Its tile's picture, or nil past what the grid shows.
        let tile: CGRect?
    }

    private func pictures(_ piled: [Picture]) -> some View {
        // Both forms share the card's middle, which is where each is measured from.
        let centre = size.width / 2
        return ZStack(alignment: .topLeading) {
            ForEach(piled) { picture in
                // Each sets off a little after the one before it.
                let lag = 0.05 * CGFloat(picture.depth)
                let way = max(0, openness * (1 + lag) - lag)
                let pose = FileCacheWindowLayout.pilePose(depth: picture.depth)
                let small = FileCacheTileLayout.fitted(picture.image.size, in: Self.pictureRoom)
                    .offsetBy(dx: pose.offset.width - FileCacheWindowLayout.compact.width / 2, dy: pose.offset.height)
                let large = picture.tile?.offsetBy(dx: -FileCacheWindowLayout.gridWidth / 2, dy: 0) ?? small
                let scale = 1 + (large.width / max(1, small.width) - 1) * way
                Image(nsImage: picture.image).resizable().interpolation(.high)
                    // Tints the symbols of text and links alone, as their tiles do.
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .frame(width: max(1, small.width), height: max(1, small.height))
                    .clipShape(RoundedRectangle(cornerRadius: picture.rounded ? 9 : 0, style: .continuous))
                    .shadow(color: .black.opacity(0.35 * max(0, 1 - way)), radius: 5, y: 2)
                    .scaleEffect(max(0.05, scale))
                    .rotationEffect(.degrees(pose.angle * (1 - way)))
                    .position(x: centre + small.midX + (large.midX - small.midX) * way,
                              y: small.midY + (large.midY - small.midY) * way)
                    .opacity(picture.tile == nil ? 1 - ramp(openness, 0, 0.4) : picture.onPile ? 1 : ramp(openness, 0, 0.25))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .zIndex(Double(-picture.depth))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(FileCacheWindowStage.reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.74), value: piled.map(\.id))
        .accessibilityHidden(true)
    }

    /// The pile, and after it whatever else is in the grid to begin with.
    private var piled: [Picture] {
        let tiles = shelf.visibleItems
        let pile: [Picture] = shelf.leaves.suffix(FileCacheWindowLayout.pileDepth).reversed().enumerated().map { depth, item in
            // A file inside a pile goes to the pile's tile.
            let index = tiles.firstIndex { $0.id == item.id }
                ?? tiles.firstIndex { shelf.dragItems(for: $0).contains { $0.id == item.id } }
            return picture(of: item, depth: depth, onPile: true, tile: index.map { ($0, tiles[$0].id) })
        }
        let going = Set(pile.compactMap(\.tileID))
        let rest = tiles.enumerated().lazy.filter { !going.contains($1.id) }.map { index, item in
            picture(of: item, depth: FileCacheWindowLayout.pileDepth, onPile: false, tile: (index, item.id))
        }
        .filter { $0.tile != nil }
        .prefix(FileCacheWindowLayout.columns * (FileCacheWindowLayout.visibleRows + 1))
        return pile + rest
    }

    private func picture(of item: FileCacheService.Item, depth: Int, onPile: Bool, tile: (index: Int, id: UUID)?) -> Picture {
        let area = tile.map { tile in
            FileCacheTileLayout.pictureArea.offsetBy(
                dx: FileCacheWindowLayout.gridPadding + FileCacheTileLayout.inset
                    + CGFloat(tile.index % FileCacheWindowLayout.columns) * (FileCacheTileLayout.tileSize.width + FileCacheTileLayout.spacing),
                dy: FileCacheWindowLayout.headerHeight + FileCacheTileLayout.inset - scroll.offset.y
                    + CGFloat(tile.index / FileCacheWindowLayout.columns) * (FileCacheTileLayout.tileSize.height + FileCacheTileLayout.spacing))
        }
        let shown = area.flatMap { $0.minY >= FileCacheWindowLayout.headerHeight - 4 && $0.maxY < gridHeight ? $0 : nil }
        return Picture(id: item.id, image: item.icon, rounded: item.hasContentThumbnail, depth: depth, onPile: onPile,
                       tileID: tile?.id,
                       tile: shown.map {
                           FileCacheTileLayout.fitted(item.icon.size, in: item.hasContentThumbnail ? $0 : $0.insetBy(dx: 0, dy: 2))
                       })
    }
}

/// Over the pile: a click opens it and a drag takes everything along.
private struct FileCachePileHandle: NSViewRepresentable {
    let expand: () -> Void

    func makeNSView(context: Context) -> FileCachePileView { FileCachePileView() }
    func updateNSView(_ view: FileCachePileView, context: Context) { view.expand = expand }
}

final class FileCachePileView: FileCachePanelMoveView, NSDraggingSource {
    var expand: () -> Void = {}
    private var pressed: NSPoint?
    private var preparing: DispatchWorkItem?
    private var preparingID: UUID?
    private var lastDrag: NSEvent?

    override init(frame: NSRect) {
        super.init(frame: frame)
        acceptsDrops = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseDown(with event: NSEvent) {
        FileCacheService.shared.noteInteraction()
        cancelPreparing()
        pressed = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        lastDrag = event
        guard let pressed, hypot(event.locationInWindow.x - pressed.x, event.locationInWindow.y - pressed.y) > 4 else { return }
        self.pressed = nil
        beginDrag()
    }

    override func mouseUp(with event: NSEvent) {
        cancelPreparing()
        if pressed != nil { expand() }
        pressed = nil
    }

    private func cancelPreparing() {
        preparing?.cancel()
        preparing = nil
        preparingID = nil
    }

    private func beginDrag() {
        let shelf = FileCacheService.shared
        let dragged = shelf.leaves
        guard let source = window, !dragged.isEmpty else { return }
        let id = UUID()
        preparingID = id
        preparing = shelf.prepareDrag(dragged) { [weak self, weak source] prepared in
            guard let self, self.preparingID == id, let event = self.lastDrag else { return }
            self.cancelPreparing()
            guard let source, self.window === source, source.isVisible,
                  NSEvent.pressedMouseButtons & 1 != 0, shelf.leaves.map(\.id) == dragged.map(\.id) else { return }
            shelf.finishPreparingDrag(prepared)
            guard !prepared.living.isEmpty else { return }
            // The newest file is first, so it is on top as it was on the pile.
            let items = prepared.living.reversed().enumerated().map { depth, entry in
                let item = NSDraggingItem(pasteboardWriter: shelf.pasteboardWriter(for: entry))
                let nudge = CGFloat(min(depth, FileCacheWindowLayout.pileDepth - 1)) * 4
                item.setDraggingFrame(FileCacheTileLayout.fitted(entry.icon.size, in: self.bounds.insetBy(dx: 24, dy: 12))
                    .offsetBy(dx: nudge, dy: -nudge), contents: entry.icon)
                return item
            }
            shelf.beginInternalDrag(items: prepared.living, from: source,
                                    containsPackageContent: prepared.containsPackageContent)
            shelf.beginInteraction()
            self.beginDraggingSession(with: items, event: event, source: self)
        }
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        FileCacheService.shared.sourceOperationMask(for: context)
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        FileCacheService.shared.followInternalDrag(to: screenPoint, from: self)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        DispatchQueue.main.async {
            FileCacheService.shared.completeInternalDrag(dropAccepted: operation != [])
            FileCacheService.shared.absorbOwnDrag()
        }
    }
}
