// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// One renderer for the HUD grid and island rail. Native receivers stay fixed
/// while intervening tiles move to open the exact slot used on drop.
struct HubToolSurface<Content: View>: View {
    let items: [LatticeHubItem]
    let layout: HubToolLayout
    let isEditing: Bool
    let session: HubDragSession
    let onTap: (LatticeHubItem) -> Void
    let onManage: () -> Void
    var pages: HubToolPages?
    @ViewBuilder let cellContent: (LatticeHubItem) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchPresentation) private var inNotch
    @State private var pressedTool: LatticeHubItem?
    @State private var activeTool: LatticeHubItem?
    @State private var targetIndex: Int?
    @State private var targetsHiddenTray = false
    /// The tools shown so far, so one put back can be told from the first draw.
    @State private var known: Set<LatticeHubItem.ID>?

    private static var slide: Double { 0.14 }

    private func rowStride(_ height: CGFloat) -> CGFloat {
        height + (inNotch ? HubStripLayout.rowSpacing : 10)
    }

    private var sourceIndex: Int? {
        guard let activeTool else { return nil }
        return items.firstIndex(of: activeTool)
    }

    private var insertionIndex: Int? {
        guard let index = targetIndex, layout.frames.indices.contains(index) else { return nil }
        return index
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let preview = HubStripLayout.previewIndex(for: index,
                    draggingFrom: sourceIndex, targetIndex: insertionIndex)
                let frame = layout.frames[preview]
                let isPressed = isEditing && pressedTool == item && activeTool == nil
                cellContent(item)
                    .modifier(HubGlassScale(scale: isPressed && !reduceMotion ? (inNotch ? 0.93 : 0.96) : 1))
                    .modifier(HubTileArrival(arrives: !reduceMotion && known.map { !$0.contains(item.id) } == true,
                                             delay: Self.slide * 0.8))
                    .frame(width: frame.width, height: frame.height)
                    // The long press below reaches only what its tiles cover.
                    .contentShape(Rectangle())
                    .modifier(HubTileSlot(origin: frame.origin, rowStride: rowStride(frame.height)))
                    .animation(reduceMotion ? nil : .easeInOut(duration: Self.slide), value: preview)
                    .environment(\.hubGlassLifted, activeTool == item)
                    .opacity(activeTool == item ? 0 : 1)
                    .id(item.id)
                    // One taken away goes at once, as its slot closes up.
                    .transition(.identity)
            }
            if sourceIndex != nil, let target = insertionIndex, !targetsHiddenTray {
                let frame = layout.frames[target]
                let radius: CGFloat = inNotch ? 26 : HubFloatingRadius.tile
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .simultaneousGesture(
            isEditing ? nil : LongPressGesture(minimumDuration: 0.8).onEnded { _ in
                onManage()
            }
        )
        .overlay {
            HubDragView(destination: .tools, session: session, isEnabled: isEditing,
                        toolItems: items, toolLayout: layout, toolPages: pages, onToolTap: onTap) { pressedItem, animated in
                let next: LatticeHubItem?
                if case .tool(let tool) = pressedItem { next = tool } else { next = nil }
                guard pressedTool != next else { return }
                if animated && !reduceMotion {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.62)) {
                        pressedTool = next
                    }
                } else {
                    var t = Transaction(animation: nil)
                    t.disablesAnimations = true
                    withTransaction(t) { pressedTool = next }
                }
            }
        }
        .onDisappear { session.cancel() }
        .onAppear { known = Set(items.map(\.id)) }
        .onChange(of: items) { _, items in
            session.cancel()
            known = Set(items.map(\.id))
        }
        .onChange(of: isEditing) { _, editing in if !editing { session.cancel() } }
        .onReceive(session.$active.map { active -> LatticeHubItem? in
            if case .tool(let item) = active { return item }
            return nil
        }.removeDuplicates()) { activeTool = $0 }
        .onReceive(session.$targetIndex.removeDuplicates()) { next in
            if activeTool != nil || targetIndex != nil { targetIndex = next }
        }
        .onReceive(session.$targetsHiddenTray.removeDuplicates()) { next in
            if activeTool != nil || targetsHiddenTray { targetsHiddenTray = next }
        }
    }
}

/// Places a tile in its slot. One moving along its row slides there; one that
/// wraps to another row shrinks away and grows back there, since its path
/// crosses the tiles sliding the other way.
private struct HubTileSlot: ViewModifier, Animatable {
    var origin: CGPoint
    let rowStride: CGFloat

    var animatableData: CGPoint.AnimatableData {
        get { origin.animatableData }
        set { origin.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        content
            .modifier(HubGlassScale(scale: max(0.001, HubStripLayout.wrapScale(y: origin.y, rowStride: rowStride))))
            .offset(x: origin.x, y: origin.y)
    }
}

/// A tool put back grows into its slot once the others have cleared it.
private struct HubTileArrival: ViewModifier {
    @State private var arrived: Bool
    let delay: Double

    init(arrives: Bool, delay: Double) {
        _arrived = State(initialValue: !arrives)
        self.delay = delay
    }

    func body(content: Content) -> some View {
        content
            .modifier(HubGlassScale(scale: arrived ? 1 : 0.001))
            // Only this tile: `withAnimation` would also restart the slides
            // under way around it.
            .animation(.easeOut(duration: 0.18).delay(delay), value: arrived)
            .onAppear { if !arrived { arrived = true } }
    }
}

struct HubFloatingToolGrid<Content: View>: View {
    let items: [LatticeHubItem]
    let isEditing: Bool
    let session: HubDragSession
    let onTap: (LatticeHubItem) -> Void
    let onManage: () -> Void
    @ViewBuilder let cellContent: (LatticeHubItem) -> Content

    var body: some View {
        GeometryReader { proxy in
            HubToolSurface(items: items, layout: .hud(count: items.count, width: proxy.size.width),
                isEditing: isEditing, session: session, onTap: onTap, onManage: onManage, cellContent: cellContent)
        }
        .frame(height: HubToolLayout.hudHeight(count: items.count))
    }
}
