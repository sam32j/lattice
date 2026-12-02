// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// Rows reordered by dragging, the way the audio priority list does it: a
/// drag gesture moves the row under the pointer while the rows it passes
/// slide aside, and the order is committed once, when the row is let go.
///
/// System drag and drop (`onDrag`/`onDrop`) left a row hidden behind its
/// outline whenever a drag ended outside the list or was cancelled, and it
/// fought the switches inside the rows. Here only the label starts a drag,
/// and a gesture the system cancels puts every row back.
struct ReorderableSettingsList<Item: Hashable, Label: View, Accessory: View>: View {
    let items: [Item]
    let onMove: ([Item]) -> Void
    /// Where the divider under each row starts.
    var dividerInset: CGFloat = 0
    @ViewBuilder let label: (Item) -> Label
    @ViewBuilder let accessory: (Item) -> Accessory

    @State private var dragging: Item?
    @State private var startIndex = 0
    @State private var translation: CGFloat = 0
    /// A released row is settling into its slot; a new drag waits for it.
    @State private var settling = false
    @State private var heights: [Item: CGFloat] = [:]
    @GestureState private var gestureActive = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var space: String { "reorderableSettingsList" }

    var body: some View {
        let target = proposedIndex()
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                let isDragged = dragging == item
                row(item, index: index, isDragged: isDragged)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[item] = $0 }
                    .offset(y: isDragged ? translation : shift(for: index, target: target))
                    .animation(isDragged || reduceMotion ? nil : .easeInOut(duration: 0.15), value: target)
                    .zIndex(isDragged ? 1 : 0)
            }
        }
        .coordinateSpace(name: Self.space)
        .onChange(of: gestureActive) { _, active in
            guard !active else { return }
            // One main-loop turn lets a normal release start settling before
            // a cancelled gesture's cleanup would reset it.
            DispatchQueue.main.async {
                if !settling, dragging != nil {
                    dragging = nil
                    translation = 0
                }
            }
        }
    }

    private func row(_ item: Item, index: Int, isDragged: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                label(item)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(reorderGesture(for: item, index: index))
                accessory(item)
            }
            if index < items.count - 1 {
                // Faded rather than removed, so the lifted row keeps its height.
                Divider().padding(.leading, dividerInset).opacity(isDragged ? 0 : 1)
            }
        }
        .background {
            // A lifted row reads as picked up: an opaque card with a shadow.
            if isDragged {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    .padding(.horizontal, -6)
            }
        }
    }

    private func height(of item: Item) -> CGFloat { heights[item] ?? 38 }

    /// The slot the dragged row would land in: past every row whose middle
    /// its own middle has crossed.
    private func proposedIndex() -> Int? {
        guard let dragging, items.indices.contains(startIndex), items[startIndex] == dragging else { return nil }
        var target = startIndex, travelled: CGFloat = 0
        if translation > 0 {
            for index in items.indices where index > startIndex {
                let row = height(of: items[index])
                guard translation > travelled + row / 2 else { break }
                travelled += row
                target = index
            }
        } else if translation < 0 {
            for index in items.indices.reversed() where index < startIndex {
                let row = height(of: items[index])
                guard -translation > travelled + row / 2 else { break }
                travelled += row
                target = index
            }
        }
        return target
    }

    private func shift(for index: Int, target: Int?) -> CGFloat {
        guard let target, let dragging, index != startIndex else { return 0 }
        let step = height(of: dragging)
        if startIndex < target, (startIndex + 1...target).contains(index) { return -step }
        if target < startIndex, (target...startIndex - 1).contains(index) { return step }
        return 0
    }

    private func settleOffset(to target: Int) -> CGFloat {
        if target > startIndex { return items[(startIndex + 1)...target].reduce(0) { $0 + height(of: $1) } }
        if target < startIndex { return -items[target..<startIndex].reduce(0) { $0 + height(of: $1) } }
        return 0
    }

    private func reorderGesture(for item: Item, index: Int) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .updating($gestureActive) { _, state, _ in state = true }
            .onChanged { value in
                guard !settling else { return }
                if dragging != item {
                    dragging = item
                    startIndex = index
                }
                translation = value.translation.height
            }
            .onEnded { _ in
                guard !settling, dragging == item, let target = proposedIndex() else { return }
                settling = true
                let start = startIndex, before = items
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                    translation = settleOffset(to: target)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.12)) {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        // Every row already sits where the new order puts it.
                        if target != start, items == before {
                            var reordered = before
                            reordered.move(fromOffsets: IndexSet(integer: start),
                                           toOffset: target > start ? target + 1 : target)
                            onMove(reordered)
                        }
                        dragging = nil
                        translation = 0
                        settling = false
                    }
                }
            }
    }
}
