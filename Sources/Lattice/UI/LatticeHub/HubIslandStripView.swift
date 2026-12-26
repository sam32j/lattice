// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import SwiftUI

/// Paging and live slot feedback share the native session used by the hide
/// tray. Only a changed destination index updates SwiftUI while dragging.
struct HubIslandStripView<Content: View>: View {
    let items: [LatticeHubItem]
    let notchWidth: CGFloat
    let columns: Int
    let isEditing: Bool
    @ObservedObject var launcher: LatticeHubService
    let session: HubDragSession
    let visible: HubVisiblePage
    let onTap: (LatticeHubItem) -> Void
    let cellContent: (LatticeHubItem, @escaping () -> Void) -> Content

    init(
        items: [LatticeHubItem], notchWidth: CGFloat, columns: Int,
        isEditing: Bool, launcher: LatticeHubService, session: HubDragSession,
        visible: HubVisiblePage,
        onTap: @escaping (LatticeHubItem) -> Void,
        @ViewBuilder cellContent: @escaping (LatticeHubItem, @escaping () -> Void) -> Content
    ) {
        self.items = items
        self.notchWidth = notchWidth
        self.columns = columns
        self.isEditing = isEditing
        self.launcher = launcher
        self.session = session
        self.visible = visible
        self.onTap = onTap
        self.cellContent = cellContent
    }

    init(
        items: [LatticeHubItem], notchWidth: CGFloat, columns: Int,
        isEditing: Bool, launcher: LatticeHubService, session: HubDragSession,
        visible: HubVisiblePage,
        onTap: @escaping (LatticeHubItem) -> Void,
        @ViewBuilder cellContent: @escaping (LatticeHubItem) -> Content
    ) {
        self.init(
            items: items, notchWidth: notchWidth, columns: columns,
            isEditing: isEditing, launcher: launcher, session: session,
            visible: visible, onTap: onTap
        ) { item, _ in
            cellContent(item)
        }
    }

    @StateObject private var scrollState = HubScrollState()
    @State private var isTrackingOffset = false
    @State private var isDragging = false

    private var isShowingHubGrid: Bool {
        let notch = NotchService.shared
        return notch.expanded && [.hub, .controls, .mixer].contains(notch.selected)
            && launcher.activeUtility == nil
    }

    private var layout: HubToolLayout {
        .island(count: items.count, width: notchWidth, columns: columns)
    }

    var body: some View {
        Group {
            if layout.isPaged {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        ZStack(alignment: .topLeading) {
                            HubScrollOffsetTracker { offset in
                                // AppKit reports offset zero while a ScrollView is being
                                // mounted or torn down. Those reports must not overwrite
                                // the page saved before opening a child module.
                                guard isTrackingOffset, isShowingHubGrid else { return }
                                let page = pageIndex(at: offset)
                                if let target = scrollState.programmaticTargetPage,
                                   page != target { return }
                                scrollState.currentOffset = offset
                                // Scroll bounds notifications arrive on every animation frame.
                                // A redundant @Published assignment still broadcasts a change
                                // and redraws the entire Island/Hub view hierarchy.
                                commitPageIfChanged(page)
                            } onScrollStart: { startOffset in
                                guard isTrackingOffset, isShowingHubGrid else { return }
                                scrollState.programmaticTargetPage = nil
                                scrollState.gestureStartOffset = startOffset
                                scrollState.gestureStartPage = pageIndex(at: startOffset)
                            } onScrollEnd: {
                                guard isTrackingOffset, isShowingHubGrid else { return }
                                scrollState.gestureStartOffset = nil
                                let page = pageIndex(at: scrollState.currentOffset)
                                if let target = scrollState.programmaticTargetPage,
                                   page != target { return }
                                commitPageIfChanged(page)
                            }
                            .frame(width: 0, height: 0)
                            .allowsHitTesting(false)

                            // Invisible targets match the non-uniform first/last page offsets.
                            HStack(spacing: 0) {
                                ForEach(0..<layout.pages, id: \.self) { page in
                                    let start = layout.pageOffset(
                                        for: page,
                                        viewportWidth: notchWidth)
                                    let end =
                                        page + 1 < layout.pages
                                        ? layout.pageOffset(for: page + 1, viewportWidth: notchWidth)
                                        : layout.size.width

                                    Color.clear
                                        .frame(width: max(0, end - start), height: layout.size.height)
                                        .id("hub_island_page_\(page)")
                                }
                            }
                            .scrollTargetLayout()

                            surface(proxy: proxy)
                        }
                    }
                    .scrollIndicators(.never)
                    // Mount already on the saved page. Scrolling there from
                    // onAppear happens a run-loop turn later, so returning
                    // from a utility could draw page one for a frame or two
                    // (whenever that turn came after the first draw) before
                    // snapping to the page the user left.
                    .defaultScrollAnchor(initialScrollAnchor)
                    .scrollDisabled(isDragging)
                    .scrollTargetBehavior(
                        HubIslandPagingBehavior(
                            layout: layout, viewportWidth: notchWidth, state: scrollState)
                    )
                    // The neighboring page's tiles run on to the island's edge,
                    // where the page's edge fade dissolves them.
                    .scrollClipDisabled()
                    .overlay {
                        HubStripEdgeNavigation(visible: visible, session: session,
                                               layout: layout, viewportWidth: notchWidth) { page in
                            scrollToPage(page, proxy: proxy)
                        }
                    }
                    .onAppear {
                        isTrackingOffset = false
                        let target = min(max(0, launcher.hubIslandPage), max(0, layout.pages - 1))
                        scrollState.currentPage = target
                        visible.show(target)
                        scrollState.currentOffset = layout.pageOffset(for: target, viewportWidth: notchWidth)
                        scrollState.programmaticTargetPage = target > 0 ? target : nil
                        DispatchQueue.main.async {
                            proxy.scrollTo("hub_island_page_\(target)", anchor: .leading)
                            isTrackingOffset = true
                        }
                    }
                    .onChange(of: launcher.selectedIndex) { _, _ in
                        scrollToSelectedItem(proxy: proxy)
                    }
                    .onChange(of: launcher.navigationToken) { _, _ in
                        scrollToSelectedItem(proxy: proxy)
                    }
                    // A floating-Hub presentation may change presentationID
                    // while the Island stays open; it must not reset Island paging.
                    .onChange(of: layout.pages) { _, pageCount in
                        if visible.page >= pageCount {
                            scrollToPage(max(0, pageCount - 1), proxy: proxy)
                        }
                    }
                }
            } else {
                surface(proxy: nil)
            }
        }
        .frame(width: notchWidth, height: layout.size.height, alignment: .leading)
        .onDisappear {
            isTrackingOffset = false
            session.cancel()
        }
        .onChange(of: isEditing) { _, editing in
            if !editing { session.cancel() }
        }
        .onReceive(session.$active.map { $0 != nil }.removeDuplicates()) { active in
            isDragging = active
        }
    }

    /// A swipe passes the halfway point with the scroll still moving. Only
    /// the edge views observe the page, so no tile is built again there.
    private func commitPageIfChanged(_ page: Int) {
        scrollState.currentPage = page
        visible.show(page)
        launcher.hubIslandPage = page
    }

    /// The saved page as a fraction of the strip's scrollable width.
    private var initialScrollAnchor: UnitPoint {
        let target = min(max(0, launcher.hubIslandPage), max(0, layout.pages - 1))
        let scrollable = layout.size.width - notchWidth
        guard target > 0, scrollable > 0 else { return .leading }
        let offset = layout.pageOffset(for: target, viewportWidth: notchWidth)
        return UnitPoint(x: min(1, max(0, offset / scrollable)), y: 0)
    }

    private func pageIndex(at offset: CGFloat) -> Int {
        (0..<layout.pages).min { lhs, rhs in
            abs(layout.pageOffset(for: lhs, viewportWidth: notchWidth) - offset)
                < abs(layout.pageOffset(for: rhs, viewportWidth: notchWidth) - offset)
        } ?? 0
    }

    private func scrollToSelectedItem(proxy: ScrollViewProxy) {
        guard let index = launcher.selectedIndex, items.indices.contains(index) else { return }
        let capacity = max(1, columns * 2)
        scrollToPage(index / capacity, proxy: proxy)
    }

    private func scrollToPage(_ targetPage: Int, proxy: ScrollViewProxy) {
        let page = min(max(0, targetPage), max(0, layout.pages - 1))
        scrollState.programmaticTargetPage = page
        scrollState.currentOffset = layout.pageOffset(for: page, viewportWidth: notchWidth)
        commitPageIfChanged(page)

        withAnimation(.easeInOut(duration: 0.25)) {
            proxy.scrollTo("hub_island_page_\(page)", anchor: .leading)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if scrollState.programmaticTargetPage == page {
                scrollState.programmaticTargetPage = nil
            }
        }
    }

    private func handleTap(for item: LatticeHubItem, proxy: ScrollViewProxy?) {
        if layout.isPaged, let index = items.firstIndex(of: item), let proxy {
            let capacity = max(1, columns * 2)
            let itemPage = min(max(0, index / capacity), layout.pages - 1)
            if itemPage != scrollState.currentPage {
                scrollToPage(itemPage, proxy: proxy)
                return
            }
        }
        onTap(item)
    }

    @ViewBuilder
    private func surface(proxy: ScrollViewProxy?) -> some View {
        HubToolSurface(
            items: items, layout: layout, isEditing: isEditing,
            session: session, onTap: { handleTap(for: $0, proxy: proxy) },
            onManage: { launcher.isEditing = true },
            pages: proxy.map { proxy in
                HubToolPages(viewportWidth: notchWidth, current: { visible.page },
                             show: { scrollToPage($0, proxy: proxy) })
            },
            cellContent: { item in
                cellContent(item, { handleTap(for: item, proxy: proxy) })
            })
    }
}

/// Whether the island's tools are sliding. Tiles passing under a still pointer
/// would each light up their glass in turn, which made a swipe stutter, so
/// they leave hover alone until the page rests.
@MainActor
final class HubStripMotion {
    static let shared = HubStripMotion()
    let rested = PassthroughSubject<Void, Never>()
    private(set) var isMoving = false
    private var movedAt: TimeInterval = 0
    private static let restDelay: TimeInterval = 0.12

    func moved() {
        movedAt = ProcessInfo.processInfo.systemUptime
        guard !isMoving else { return }
        isMoving = true
        settle(after: Self.restDelay)
    }

    private func settle(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            let left = Self.restDelay - (ProcessInfo.processInfo.systemUptime - self.movedAt)
            guard left <= 0.005 else { return self.settle(after: left) }
            self.isMoving = false
            self.rested.send()
        }
    }
}

/// The page in view, published apart from the scroll state so that only the
/// strip's edges follow it.
final class HubVisiblePage: ObservableObject {
    @Published private(set) var page = 0

    func show(_ page: Int) {
        if self.page != page { self.page = page }
    }
}

/// Dissolves the neighboring pages' tiles into the island's edges.
struct HubStripEdgeFade: View {
    @ObservedObject var visible: HubVisiblePage
    let layout: HubToolLayout
    let viewportWidth: CGFloat

    /// Opaque over the page's own tiles, clearing only across its neighbors.
    var body: some View {
        let room = layout.previewRoom(for: visible.page, viewportWidth: viewportWidth)
        HStack(spacing: 0) {
            if layout.isPaged {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width(room.leading))
            }
            Color.black
            if layout.isPaged {
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width(room.trailing))
            }
        }
        .padding(.horizontal, -HubStripLayout.edgeMargin)
        // Room for a tile's shadow above and below.
        .padding(.vertical, -LatticeHubView.tileBleed)
        .animation(.easeOut(duration: 0.2), value: visible.page)
    }

    private func width(_ room: CGFloat) -> CGFloat {
        HubStripLayout.edgeMargin + max(0, room - HubStripLayout.spacing)
    }
}

/// Clickable strips cover the full area beyond this page's first/last tile,
/// including the neighboring page preview. The current grid stays clickable.
private struct HubStripEdgeNavigation: View {
    @ObservedObject var visible: HubVisiblePage
    let session: HubDragSession
    let layout: HubToolLayout
    let viewportWidth: CGFloat
    let show: (Int) -> Void

    var body: some View {
        let page = min(max(0, visible.page), layout.pages - 1)
        let room = layout.previewRoom(for: page, viewportWidth: viewportWidth)
        HStack(spacing: 0) {
            if page > 0, room.leading > 0 {
                strip(room.leading) { show(page - 1) }
                    .accessibilityLabel("Previous page")
            }
            Spacer(minLength: 0)
            if page < layout.pages - 1, room.trailing > 0 {
                strip(room.trailing) { show(page + 1) }
                    .accessibilityLabel("Next page")
            }
        }
        .buttonStyle(.plain)
        .frame(width: viewportWidth + HubStripLayout.edgeMargin * 2, height: layout.size.height)
        .allowsHitTesting(session.active == nil)
    }

    private func strip(_ room: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Color.clear.frame(width: room + HubStripLayout.edgeMargin, height: layout.size.height)
                .contentShape(Rectangle())
        }
    }
}

final class HubScrollState: ObservableObject {
    var currentPage: Int = 0
    var currentOffset: CGFloat = 0
    var gestureStartOffset: CGFloat? = nil
    var gestureStartPage: Int = 0
    var programmaticTargetPage: Int? = nil

    func reset() {
        currentPage = 0
        currentOffset = 0
        gestureStartOffset = nil
        gestureStartPage = 0
        programmaticTargetPage = nil
    }
}

private struct HubScrollOffsetTracker: NSViewRepresentable {
    let onOffsetChange: (CGFloat) -> Void
    let onScrollStart: (CGFloat) -> Void
    let onScrollEnd: () -> Void

    func makeNSView(context: Context) -> TrackerNSView {
        let view = TrackerNSView()
        view.onOffsetChange = onOffsetChange
        view.onScrollStart = onScrollStart
        view.onScrollEnd = onScrollEnd
        return view
    }

    func updateNSView(_ nsView: TrackerNSView, context: Context) {
        nsView.onOffsetChange = onOffsetChange
        nsView.onScrollStart = onScrollStart
        nsView.onScrollEnd = onScrollEnd
    }
}

final class TrackerNSView: NSView {
    var onOffsetChange: ((CGFloat) -> Void)?
    var onScrollStart: ((CGFloat) -> Void)?
    var onScrollEnd: (() -> Void)?

    private var boundsObserver: NSObjectProtocol?
    private var startObserver: NSObjectProtocol?
    private var endObserver: NSObjectProtocol?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        attachObservers()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        attachObservers()
    }

    private func attachObservers() {
        guard let scrollView = enclosingScrollView else { return }
        let clipView = scrollView.contentView

        if boundsObserver == nil {
            clipView.postsBoundsChangedNotifications = true
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clipView,
                queue: .main
            ) { [weak self] _ in
                guard let self, let clip = self.enclosingScrollView?.contentView else { return }
                MainActor.assumeIsolated { HubStripMotion.shared.moved() }
                self.onOffsetChange?(clip.bounds.origin.x)
            }
        }

        if startObserver == nil {
            startObserver = NotificationCenter.default.addObserver(
                forName: NSScrollView.willStartLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                guard let self, let clip = self.enclosingScrollView?.contentView else { return }
                self.onScrollStart?(clip.bounds.origin.x)
            }
        }

        if endObserver == nil {
            endObserver = NotificationCenter.default.addObserver(
                forName: NSScrollView.didEndLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                self?.onScrollEnd?()
            }
        }
    }

    deinit {
        if let boundsObserver { NotificationCenter.default.removeObserver(boundsObserver) }
        if let startObserver { NotificationCenter.default.removeObserver(startObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }
}

private struct HubIslandPagingBehavior: ScrollTargetBehavior {
    let layout: HubToolLayout
    let viewportWidth: CGFloat
    let state: HubScrollState

    private func offset(for page: Int, maxScroll: CGFloat) -> CGFloat {
        min(max(0, layout.pageOffset(for: page, viewportWidth: viewportWidth)), maxScroll)
    }

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let maxScroll = max(0, context.contentSize.width - context.containerSize.width)
        guard maxScroll > 0 else { return }
        let maxPage = max(0, layout.pages - 1)

        if let request = state.programmaticTargetPage {
            let page = min(max(0, request), maxPage)
            let snapped = offset(for: page, maxScroll: maxScroll)
            state.currentPage = page
            state.currentOffset = snapped
            target.rect.origin.x = snapped
            return
        }

        let startPage = min(
            max(
                0,
                state.gestureStartOffset != nil
                    ? state.gestureStartPage : state.currentPage), maxPage)
        let startX = offset(for: startPage, maxScroll: maxScroll)
        let displacement =
            state.gestureStartOffset != nil
            ? state.currentOffset - startX
            : target.rect.origin.x - startX

        let page = HubIslandPagingLogic.targetPage(
            startPage: startPage, displacement: displacement,
            velocity: context.velocity.dx, maxPage: maxPage)
        let snapped = offset(for: page, maxScroll: maxScroll)

        state.currentPage = page
        state.currentOffset = snapped
        state.gestureStartOffset = nil
        target.rect.origin.x = snapped
    }
}
