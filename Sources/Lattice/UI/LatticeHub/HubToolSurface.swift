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
    @ViewBuilder let cellContent: (LatticeHubItem) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchPresentation) private var inNotch
    @State private var pressedTool: LatticeHubItem?
    @State private var activeTool: LatticeHubItem?
    @State private var targetIndex: Int?
    @State private var targetsHiddenTray = false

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
                    .scaleEffect(isPressed && !reduceMotion ? (inNotch ? 0.93 : 0.96) : 1)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: preview)
                    .opacity(activeTool == item ? 0 : 1)
                    .id(item.id)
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
                        toolItems: items, toolLayout: layout, onToolTap: onTap) { pressedItem, animated in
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
        .onChange(of: items) { _, _ in session.cancel() }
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
