// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The caches side by side, the same in the window and the Dynamic Island: a
/// click shows one, a file dropped on one goes in, and held over it opens it.
struct FileCacheSwitcher: View {
    /// Offers the window in the menu, where it is not on screen itself.
    var offersWindow = false

    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        HStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                chips
                ScrollViewReader { scroll in
                    ScrollView(.horizontal) { chips }
                        .scrollIndicators(.hidden)
                        .notchScrollEdgeFade(.horizontal)
                        .onAppear { scroll.scrollTo(shelf.caches.current) }
                        .onChange(of: shelf.caches.current) { _, current in
                            withAnimation(.smooth(duration: 0.25)) { scroll.scrollTo(current) }
                        }
                }
            }
            FileCacheNewCacheButton().fixedSize()
        }
        .frame(height: 28)
        .animation(FileCacheWindowStage.reduceMotion ? nil : .smooth(duration: 0.25), value: shelf.caches)
    }

    private var chips: some View {
        HStack(spacing: 2) {
            ForEach(shelf.caches.ids, id: \.self) { cache in
                FileCacheChip(cache: cache, offersWindow: offersWindow)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
    }
}

/// One cache: its newest picture and how much is in it.
private struct FileCacheChip: View {
    let cache: UUID
    let offersWindow: Bool
    @EnvironmentObject private var shelf: FileCacheService
    @State private var hovered = false
    @State private var targeted = false

    var body: some View {
        let leaves = shelf.dragItems(for: shelf.items(in: cache))
        let current = shelf.caches.current == cache
        HStack(spacing: 5) {
            if let newest = leaves.last {
                Image(nsImage: newest.icon).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: newest.hasContentThumbnail ? 3 : 0, style: .continuous))
                    .frame(width: 20, height: 18)
                Text("\(leaves.count)").monospacedDigit().contentTransition(.numericText())
            } else {
                Image(systemName: "tray").frame(width: 20)
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white.opacity(current ? 1 : 0.6))
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background { Capsule().fill(.white.opacity(targeted ? 0.3 : current ? 0.18 : hovered ? 0.08 : 0)) }
        .scaleEffect(targeted ? 1.06 : 1)
        .overlay { FileCacheHandle(cache: cache, offersWindow: offersWindow, hovered: $hovered, targeted: $targeted) }
        .animation(.easeOut(duration: 0.13), value: targeted)
        .animation(.easeOut(duration: 0.13), value: hovered)
        .modifier(FileCacheAccessibility(cache: cache))
    }
}

private struct FileCacheNewCacheButton: View {
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared
    @State private var hovered = false
    @State private var targeted = false

    var body: some View {
        let title = FeatureStrings.fileCache(l10n.language).newCache
        // One empty cache is enough to be going on with.
        let waiting = shelf.currentItems.isEmpty
        Image(systemName: "plus")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(waiting ? 0.25 : hovered || targeted ? 1 : 0.6))
            .frame(width: 28, height: 28)
            .background { Circle().fill(.white.opacity(targeted ? 0.3 : hovered && !waiting ? 0.08 : 0)) }
            .overlay { FileCacheHandle(cache: nil, hovered: $hovered, targeted: $targeted) }
            .animation(.easeOut(duration: 0.13), value: hovered || targeted)
            .help(title)
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { shelf.startCache() }
            .disabled(waiting)
    }
}

/// The same on the small card, which only has room for a mark each.
struct FileCacheDots: View {
    @EnvironmentObject private var shelf: FileCacheService
    private static let most = 6

    var body: some View {
        let ids = shelf.caches.ids, index = ids.firstIndex(of: shelf.caches.current) ?? 0
        let first = min(max(0, index - Self.most / 2), max(0, ids.count - Self.most))
        HStack(spacing: 0) {
            ForEach(ids.dropFirst(first).prefix(Self.most), id: \.self) { FileCacheDot(cache: $0) }
        }
        .animation(.smooth(duration: 0.25), value: shelf.caches)
    }
}

private struct FileCacheDot: View {
    let cache: UUID
    @EnvironmentObject private var shelf: FileCacheService
    @State private var hovered = false
    @State private var targeted = false

    var body: some View {
        let current = shelf.caches.current == cache
        Capsule()
            .fill(.white.opacity(current ? 0.95 : hovered || targeted ? 0.7 : 0.35))
            .frame(width: current ? 12 : 6, height: 6)
            .scaleEffect(targeted ? 1.8 : 1)
            .frame(width: current ? 18 : 14, height: 28)
            .overlay { FileCacheHandle(cache: cache, hovered: $hovered, targeted: $targeted) }
            .animation(.easeOut(duration: 0.13), value: hovered || targeted)
            .modifier(FileCacheAccessibility(cache: cache))
    }
}

private struct FileCacheAccessibility: ViewModifier {
    let cache: UUID
    @EnvironmentObject private var shelf: FileCacheService
    @ObservedObject private var l10n = L10n.shared

    func body(content: Content) -> some View {
        let held = shelf.items(in: cache)
        let title = held.isEmpty ? l10n.s.shelfEmpty : FileCacheCountText.text(for: held.flatMap(\.tooltipLeafKinds))
        content
            .help(title)
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(shelf.caches.current == cache ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { shelf.openCache(cache) }
    }
}

/// Takes the clicks, drops and menu of a cache, or of a new one without `cache`.
private struct FileCacheHandle: NSViewRepresentable {
    let cache: UUID?
    var offersWindow = false
    @Binding var hovered: Bool
    @Binding var targeted: Bool

    func makeNSView(context: Context) -> FileCacheHandleView { FileCacheHandleView() }

    func updateNSView(_ view: FileCacheHandleView, context: Context) {
        view.cache = cache
        view.offersWindow = offersWindow
        view.hover = { hovered = $0 }
        view.target = { targeted = $0 }
    }
}

final class FileCacheHandleView: NSView {
    /// How long a file is held over a cache before that opens.
    private static let springDelay: TimeInterval = 0.45
    var cache: UUID?
    var offersWindow = false
    var hover: (Bool) -> Void = { _ in }
    var target: (Bool) -> Void = { _ in }
    private var spring: DispatchWorkItem?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes(FileCacheService.tileDropTypes)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }
    override func mouseDown(with event: NSEvent) { FileCacheService.shared.noteInteraction() }

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        if let cache { FileCacheService.shared.openCache(cache) } else { FileCacheService.shared.startCache() }
    }

    // MARK: Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let cache, !FileCacheService.shared.items(in: cache).isEmpty else { return nil }
        let menu = NSMenu()
        if offersWindow {
            menu.addItem(FileCacheActions.shared.windowItem(showing: cache))
            menu.addItem(.separator())
        }
        let clear = NSMenuItem(title: L10n.shared.s.shelfClearAll, action: #selector(clearCache), keyEquivalent: "")
        clear.target = self
        clear.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        menu.addItem(clear)
        return menu
    }

    @objc private func clearCache() { cache.map { FileCacheService.shared.clear($0) } }

    // MARK: Drops

    private func operation(for sender: NSDraggingInfo) -> NSDragOperation {
        // A cache that is not there yet has none of the dragged tiles in it.
        FileCacheService.shared.dropOperation(for: sender.draggingPasteboard, in: cache ?? UUID())
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation = operation(for: sender)
        target(operation != [])
        FileCacheService.shared.setDropTargeted(false)
        if let cache, cache != FileCacheService.shared.caches.current {
            let work = DispatchWorkItem { FileCacheService.shared.openCache(cache) }
            spring = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.springDelay, execute: work)
        }
        return operation
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { operation(for: sender) }

    override func draggingExited(_ sender: NSDraggingInfo?) { leave() }
    override func concludeDragOperation(_ sender: NSDraggingInfo?) { leave() }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        leave()
        let shelf = FileCacheService.shared
        if cache == nil { shelf.startCache() }
        return shelf.receive(sender, in: cache ?? shelf.caches.current)
    }

    private func leave() {
        spring?.cancel()
        spring = nil
        target(false)
    }
}
