// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchNotificationsView: View {
    let size: CGSize
    @ObservedObject private var service = NotchNotificationService.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.notchSettingsPreview) private var preview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What was unread when the page opened, and where the reader is in it.
    @State private var feed = NotchNotificationFeed(read: NotchNotificationService.shared.readIDs)
    /// The feed's scroll position in messages, animated between them.
    @State private var position: Double = 0
    @State private var showingArchive = false
    @State private var expandedID: UUID?
    @State private var lastIndex = 0
    /// A press on the rail: the message it began on and whether it has
    /// moved far enough to scrub.
    @State private var scrub: (start: Int, scrubbing: Bool)?
    @State private var feedback: (id: UUID, message: String)?
    /// Whether the last move went on to a later message, so the header rises
    /// into place as the feed does, or back to an earlier one, so it drops.
    @State private var movedForward = true
    /// Where a swipe over the rail had got to when it last moved a message.
    @State private var railAnchor: Double?
    /// When the rail last moved a message, so a Magic Mouse's big deltas
    /// cannot run through the feed faster than it can be followed.
    @State private var railSteppedAt: TimeInterval = 0
    /// The message being archived, already left out of the counter while
    /// the feed slides past it.
    @State private var archiving: UUID?
    /// The feed's message track takes the archived message's leaving at
    /// once, renumbered under the message in view, while the rail and the
    /// counter animate it.
    @State private var snapping = false
    /// The rail's points of swipe travel per message.
    private static let railSwipeStep: Double = 18
    /// The shortest time between two messages on the rail.
    private static let railStepInterval: TimeInterval = 0.06
    private var text: NotchNotificationStrings { FeatureStrings.notchNotifications(l10n.language) }
    private var reader: NotchNotificationReaderStrings { FeatureStrings.notchNotificationReader(l10n.language) }
    private var formattingLocale: Locale { l10n.language.formattingLocale() }

    /// The rail's width at the trailing edge, which the text keeps clear of.
    private static let railWidth: CGFloat = 26
    /// The counter's line sits on the island's lower edge, below the page.
    private static let footerHeight: CGFloat = 26

    var body: some View {
        Group {
            if !permissions.accessibility {
                VStack(alignment: .leading, spacing: 10) {
                    PermissionRow(kind: .accessibility)
                    Text(text.privacy).font(.callout).foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, NotchLayout.pageSideInset)
            } else if service.items.isEmpty {
                NotchNotificationsEmptyState(symbol: "bell",
                                             message: service.monitoring ? reader.noRecent : text.waiting)
            } else {
                Group {
                    if showingArchive { archiveList } else { inbox }
                }
                .notchBand(trailing: { viewMenu })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.locale, formattingLocale)
        // Escape leaves the archived view for the feed before the island closes.
        .onChange(of: showingArchive) { _, showing in
            guard !preview else { return }
            NotchService.shared.setPageLayer(.notifications, close: showing ? { showingArchive = false } : nil)
        }
        .onDisappear {
            if !preview { NotchService.shared.setPageLayer(.notifications, close: nil) }
        }
    }

    // MARK: Switching views

    private var unreadCount: Int { service.items.filter { !service.readIDs.contains($0.id) }.count }

    private var viewMenu: some View {
        NotchMenuButton(title: reader.switchView, items: [
            NotchMenuItem(title: "\(reader.inbox)  \(unreadCount.formatted())", checked: !showingArchive) {
                showingArchive = false
            },
            NotchMenuItem(title: "\(reader.archive)  \(service.readIDs.count.formatted())", checked: showingArchive) {
                showingArchive = true
            },
            .separator,
            showingArchive
                ? NotchMenuItem(title: text.clearAll, symbol: "trash",
                                enabled: service.openingID == nil && !service.readIDs.isEmpty) {
                    Self.confirmClearArchivedAboveIsland()
                }
                // Reading is undone from Archived, so it asks nothing.
                : NotchMenuItem(title: reader.markAllRead, symbol: "checkmark.circle", enabled: unreadCount > 0) {
                    markAllRead()
                }
        ], cornerRadius: 9) {
            HStack(spacing: 2) {
                Image(systemName: showingArchive ? "archivebox" : "tray")
                    .font(.system(size: 13, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.75))
            .frame(width: 36, height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .accessibilityValue(showingArchive ? reader.archive : reader.inbox)
    }

    /// With the system banner dismissed, a banner shown while the island was
    /// closed may never reach Notification Center before macOS 27, so the
    /// island can hold the only copy. Clearing Archived asks first, above
    /// the island, and says what goes.
    static func confirmClearArchivedAboveIsland() {
        DispatchQueue.main.async {
            let l10n = L10n.shared
            let reader = FeatureStrings.notchNotificationReader(l10n.language)
            let action = FeatureStrings.notchNotifications(l10n.language).clearAll
            guard NSAlert.confirmAboveIsland(reader.clearArchivedTitle, message: reader.clearArchivedMessage,
                                             action: action, destructive: true,
                                             cancel: l10n.s.uninstallerCancel) else { return }
            NotchNotificationService.shared.clearArchived()
        }
    }

    /// Every message in the inbox moves to Archived, as if each were read.
    private func markAllRead() {
        let items = feed.items(service.items)
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            service.markAllRead()
            for item in items { feed.dismiss(item.id) }
            expandedID = nil
        }
    }

    // MARK: The feed

    @ViewBuilder private var inbox: some View {
        let items = feed.items(service.items)
        if let index = feed.activeIndex(in: items, previous: lastIndex) {
            let item = items[index]
            VStack(alignment: .leading, spacing: 0) {
                metaHeader(item)
                    .padding(.horizontal, NotchLayout.pageSideInset)
                ZStack(alignment: .trailing) {
                    NotchNotificationFeedTrack(position: position, count: items.count) { slide in
                        NotchNotificationMessage(item: items[slide],
                                                 expanded: expandedID == items[slide].id, bodyLines: bodyLines,
                                                 text: reader,
                                                 feedback: slide == index
                                                    ? (feedback?.id == item.id ? feedback?.message : nil)
                                                        ?? (service.unavailableID == item.id
                                                            ? text.unavailable : nil) : nil,
                                                 toggleExpanded: { toggleExpanded(items[slide].id) })
                            .padding(.leading, NotchLayout.pageSideInset)
                            .padding(.trailing, Self.railWidth + 6)
                            // The message is the page's subject: it stands in
                            // the middle of the room the header and the counter
                            // leave, a touch above centre. Opened in full, it
                            // reads from the top.
                            .padding(.bottom, expandedID == items[slide].id ? 0 : 10)
                            .frame(maxHeight: .infinity, alignment: expandedID == items[slide].id ? .top : .leading)
                    }
                    .transaction { if snapping { $0.animation = nil } }
                    .overlay {
                        NotchSwipeArea(axis: .vertical, enabled: expandedID != item.id) { step in
                            go(to: index + step, in: items, from: index)
                        }
                        .padding(.trailing, Self.railWidth)
                    }
                    if items.count > 1 { rail(items: items, active: index) }
                    if let scrub, scrub.scrubbing { peek(item, index: index, count: items.count) }
                }
                .frame(maxHeight: .infinity)
                footer(item, index: counted(index, in: items), count: items.count - (archiving == nil ? 0 : 1))
            }
            .background {
                if !preview {
                    SnippetKeyMonitor(handleKey: { keyCode, characters, modifiers, composing, editing in
                        handleKey(keyCode, characters: characters, modifiers: modifiers, composing: composing,
                                  editing: editing, items: items, index: index)
                    }, composed: {})
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
                }
            }
            .onAppear {
                feed.select(item.id)
                position = Double(index)
            }
            // A message arriving above, or the one in view leaving, moves the
            // feed under the reader; keep the same message in view, in place.
            .onChange(of: items.map(\.id)) {
                lastIndex = index
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { position = Double(index) }
            }
            .onChange(of: item.id) { _, id in
                feed.select(id)
                lastIndex = index
                feedback = nil
            }
            // A message held in view a moment counts as read.
            .task(id: item.id) {
                guard !preview else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, NotchService.shared.expanded,
                      NotchService.shared.selected == .notifications else { return }
                service.markRead(item.id)
            }
        } else {
            NotchNotificationsEmptyState(symbol: "checkmark.circle", message: reader.caughtUp)
        }
    }

    /// The body takes what the feed leaves after its title, at most four
    /// lines where it is short; Show more opens the rest.
    private var bodyLines: Int {
        let room = size.height - 30 - Self.footerHeight - 30 - 20 - 24
        return min(size.height > 220 ? 6 : 4, max(2, Int(room / NotchNotificationMessage.lineHeight)))
    }

    /// The message's app with its icon, and when it arrived, over the feed.
    /// Changing message, they rise into place.
    private func metaHeader(_ item: NotchSystemNotification) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                // Who and when, set quietly so the message below leads.
                NotchNotificationAppIcon(app: item.content.app, size: 18)
                Text(item.content.sourceName.isEmpty ? text.title : item.content.sourceName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                // The way into the app or the site, beside its name.
                if service.openingID == item.id {
                    ProgressView().controlSize(.mini).frame(width: 22, height: 22)
                } else if service.canOpen(item) {
                    headerButton("arrow.up.forward.app", title: text.open) { open(item) }
                        .disabled(service.openingID != nil)
                        .padding(.leading, -4)
                }
                Spacer(minLength: 6)
                Text(item.received, format: .dateTime.hour().minute())
                    .font(.system(size: 11.5)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
            .id(item.id)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .opacity.combined(with: .offset(y: movedForward ? 5 : -5)), removal: .identity))
            headerButton("xmark", title: reader.archiveAndNext) { archiveAndAdvance(item.id) }
                .disabled(service.openingID == item.id)
                .padding(.trailing, -5)
        }
        .frame(height: 30)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: item.id)
        .accessibilityElement(children: .contain)
    }

    private func open(_ item: NotchSystemNotification) {
        feedback = nil
        service.open(item.id) { result in
            if result == .unavailable || result == .uncertain {
                feedback = (item.id, text.unavailable)
            }
        }
    }

    private func headerButton(_ symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 11))
        .help(title)
        .accessibilityLabel(title)
    }

    /// Where the reader is, on the island's lower edge under a hairline,
    /// with the way to keep the message in view unread across from it.
    private func footer(_ item: NotchSystemNotification, index: Int, count: Int) -> some View {
        let read = service.readIDs.contains(item.id)
        return HStack(spacing: 8) {
            Text(String(format: reader.positionFormat, locale: formattingLocale, index + 1, count))
                .font(.system(size: 11.5)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.6))
                .contentTransition(.numericText(value: Double(index * 10_000 + count)))
                .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: count)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            Button { toggleRead(item.id) } label: {
                Text(reader.markUnread)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(read ? 1 : 0)
            .disabled(!read)
            .accessibilityHidden(!read)
            .animation(.easeOut(duration: 0.25), value: read)
        }
            .padding(.horizontal, NotchLayout.pageSideInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Self.footerHeight)
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.07)).frame(height: 1) }
            // Into the island's bottom margin, so the counter rides its edge.
            .padding(.bottom, -(NotchLayout.bottomInset - 4))
    }

    // MARK: The rail

    private func rail(items: [NotchSystemNotification], active: Int) -> some View {
        let count = items.count
        let offsets = NotchNotificationFeed.railOffsets(count: count, active: active)
        let window = NotchNotificationFeed.railWindow(count: count, active: active) ?? 0...0
        return GeometryReader { proxy in
            ZStack {
                ForEach(Array(items.enumerated()), id: \.element.id) { offset, item in
                    let visible = window.contains(offset)
                    let style = NotchNotificationFeed.dotStyle(index: offset, count: count, active: active)
                    let read = service.readIDs.contains(item.id)
                    Capsule(style: .continuous)
                        .fill(.white)
                        .frame(width: style == .far ? 4 : 6, height: style == .current ? 18 : style == .near ? 6 : 4)
                        .opacity(!visible ? 0 : style == .current ? 1 : style == .near ? (read ? 0.35 : 0.7)
                                 : (read ? 0.2 : 0.38))
                        .scaleEffect(visible ? 1 : 0.3)
                        .offset(y: offsets.indices.contains(offset) ? offsets[offset] : 0)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.white.opacity(scrub?.scrubbing == true ? 0.086 : 0))
            }
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0), value: active)
            // An archived message's dot shrinks away and the rest close up.
            .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0), value: count)
            .animation(.easeOut(duration: 0.2), value: scrub?.scrubbing == true)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let start = scrub?.start ?? active
                        let scrubbing = scrub?.scrubbing == true || abs(value.translation.height) >= 4
                        if scrub?.scrubbing != scrubbing { NSCursor.closedHand.set() }
                        scrub = (start, scrubbing)
                        guard scrubbing else { return }
                        let target = NotchNotificationFeed.scrubTarget(from: start, travel: value.translation.height,
                                                                       count: count)
                        if target != active { jump(to: target, in: items) }
                    }
                    .onEnded { value in
                        let scrubbed = scrub?.scrubbing == true
                        withAnimation(.easeOut(duration: 0.15)) { scrub = nil }
                        NSCursor.openHand.set()
                        guard !scrubbed else { return }
                        // A tap lands on the dot nearest it.
                        let y = value.location.y - proxy.size.height / 2
                        let nearest = offsets.enumerated().filter { window.contains($0.offset) }
                            .min { abs($0.element - y) < abs($1.element - y) }?.offset
                        if let nearest { go(to: nearest, in: items, from: active) }
                    }
            )
            .onHover { inside in
                if inside { NSCursor.openHand.push() } else { NSCursor.pop() }
            }
            // A trackpad swipe over the rail runs through as many messages
            // as it travels, where one over the message turns a single page.
            .overlay {
                NotchSwipeArea(axis: .vertical, track: { travel in
                    let anchor = railAnchor ?? 0
                    if railAnchor == nil { railAnchor = 0 }
                    // Forward is up, as the feed itself moves. A message per
                    // step of travel since the last one, and travel past that
                    // step is let go rather than caught up on, so the large
                    // deltas of a Magic Mouse flick move no faster than the
                    // reader can follow.
                    let moved = travel - anchor
                    let now = ProcessInfo.processInfo.systemUptime
                    guard abs(moved) >= Self.railSwipeStep, now - railSteppedAt >= Self.railStepInterval else { return }
                    railAnchor = travel
                    let target = active + (moved < 0 ? 1 : -1)
                    guard (0..<count).contains(target) else { return }
                    railSteppedAt = now
                    jump(to: target, in: items)
                }, settle: { _ in railAnchor = nil }) { step in
                    go(to: active + step, in: items, from: active)
                }
            }
        }
        .frame(width: Self.railWidth)
        .padding(.trailing, 2)
        .accessibilityElement()
        .accessibilityLabel(reader.scrub)
        .accessibilityValue(String(format: reader.positionFormat, locale: formattingLocale, active + 1, count))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: go(to: active + 1, in: items, from: active)
            case .decrement: go(to: active - 1, in: items, from: active)
            @unknown default: break
            }
        }
    }

    /// While scrubbing, where the reader has got to, beside the rail.
    private func peek(_ item: NotchSystemNotification, index: Int, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            (Text(String(format: reader.positionFormat, locale: formattingLocale, index + 1, count))
                + Text(" · ") + Text(item.content.sourceName.isEmpty ? text.title : item.content.sourceName)
                + Text(" · ") + Text(item.received, format: .dateTime.hour().minute()))
                .font(.system(size: 11)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.62))
            Text(item.content.compactTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
        }
        .lineLimit(1)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: 250, alignment: .leading)
        .background(Color(red: 0.165, green: 0.165, blue: 0.18),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.13)))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 8)
        .padding(.trailing, Self.railWidth + 8)
        .allowsHitTesting(false)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
        .accessibilityHidden(true)
    }

    // MARK: Moving

    /// Slides the feed to a message: briskly to the next, a little longer
    /// for a jump, eased at both ends.
    private func go(to target: Int, in items: [NotchSystemNotification], from index: Int) {
        guard !items.isEmpty else { return }
        var target = min(max(0, target), items.count - 1)
        if let archiving, items[target].id == archiving {
            let step = target >= index ? 1 : -1
            if items.indices.contains(target + step) {
                target += step
            } else if items.indices.contains(target - step) {
                target -= step
            } else {
                return
            }
        }
        guard target != index else { return }
        expandedID = nil
        movedForward = target > index
        NotchService.shared.provideHapticFeedback()
        let duration = NotchNotificationFeed.slideDuration(pages: target - index)
        // A spring carries the feed's speed into a move that overtakes one
        // still under way, so quick swipes run on smoothly instead of
        // restarting from rest each time.
        withAnimation(reduceMotion ? nil : .spring(duration: duration, bounce: 0)) {
            position = Double(target)
            feed.select(items[target].id)
            lastIndex = target
        }
    }

    /// A scrub keeps up with the pointer: each step is a short slide, so the
    /// rail's pill and the feed move with it rather than cutting.
    private func jump(to target: Int, in items: [NotchSystemNotification]) {
        guard items.indices.contains(target), items[target].id != archiving else { return }
        expandedID = nil
        movedForward = target > lastIndex
        NotchService.shared.provideHapticFeedback()
        withAnimation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0)) {
            position = Double(target)
            feed.select(items[target].id)
            lastIndex = target
        }
    }

    private func toggleRead(_ id: UUID) {
        if service.readIDs.contains(id) { service.markUnread(id) } else { service.markRead(id) }
    }

    private func toggleExpanded(_ id: UUID) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { expandedID = expandedID == id ? nil : id }
    }

    /// The close button reads the message and moves on; on the last one it
    /// steps back instead, and the feed keeps it until the page next opens.
    /// The close button archives the message and takes it out of the feed:
    /// the feed slides on to its neighbour, the next one or, at the end, the
    /// one before, and the closed one leaves once the slide is done.
    /// Where a message stands once the one being archived has left.
    private func counted(_ index: Int, in items: [NotchSystemNotification]) -> Int {
        guard let archiving, let gone = items.firstIndex(where: { $0.id == archiving }), gone < index else { return index }
        return index - 1
    }

    private func archiveAndAdvance(_ id: UUID) {
        guard archiving == nil else { return }
        service.markRead(id)
        let items = feed.items(service.items)
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard items.count > 1 else {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { feed.dismiss(id) }
            return
        }
        let target = index < items.count - 1 ? index + 1 : index - 1
        expandedID = nil
        movedForward = target > index
        // No alignment tap: archiving is not paging through the feed.
        archiving = id
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0), completionCriteria: .removed) {
            position = Double(target)
            feed.select(items[target].id)
            lastIndex = target
        } completion: {
            // The messages after the closed one move up a place; the reader
            // stays on the one it is showing. The track is renumbered at
            // once; the rail and the counter animate the change.
            snapping = true
            withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0)) {
                archiving = nil
                feed.dismiss(id)
                let remaining = feed.items(service.items)
                if let shown = remaining.firstIndex(where: { $0.id == feed.activeID }) {
                    position = Double(shown)
                    lastIndex = shown
                }
            }
            DispatchQueue.main.async { snapping = false }
        }
    }

    private func handleKey(_ keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags,
                           composing: Bool, editing: Bool, items: [NotchSystemNotification], index: Int) -> Bool {
        guard !composing, !editing, !showingArchive, NotchService.shared.expanded,
              NotchService.shared.selected == .notifications,
              let action = NotchNotificationFeed.move(keyCode: keyCode, characters: characters,
                                                      modifiers: modifiers) else { return false }
        switch action {
        case .step(let step): go(to: index + step, in: items, from: index)
        case .first: go(to: 0, in: items, from: index)
        case .last: go(to: items.count - 1, in: items, from: index)
        case .archive: archiveAndAdvance(items[index].id)
        }
        return true
    }

    // MARK: Archived

    private var archiveList: some View {
        let archived = service.items.filter { service.readIDs.contains($0.id) }
        return Group {
            if archived.isEmpty {
                NotchNotificationsEmptyState(symbol: "archivebox", message: reader.archiveEmpty)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(archived) { item in archiveRow(item, last: item.id == archived.last?.id) }
                    }
                    .padding(.horizontal, NotchLayout.pageSideInset)
                    .padding(.bottom, 4)
                }
                .scrollIndicators(.never)
                .notchScrollEdgeFade()
            }
        }
    }

    private func archiveRow(_ item: NotchSystemNotification, last: Bool) -> some View {
        HStack(spacing: 10) {
            NotchNotificationAppIcon(app: item.content.app, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.content.compactTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                (Text(item.content.sourceName.isEmpty ? text.title : item.content.sourceName) + Text(" · ")
                    + Text(item.received, format: .dateTime.hour().minute()))
                    .font(.system(size: 11.5)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                    service.markUnread(item.id)
                    feed.restore(item.id)
                }
            } label: {
                Text(reader.restore)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 11)
                    .frame(height: 24)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.17)))
                    .contentShape(Capsule())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 12))
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(.white.opacity(0.07)).frame(height: 1) }
        }
        .transition(.opacity)
    }
}

/// The page's empty states: a glyph over one line, always stacked.
private struct NotchNotificationsEmptyState: View {
    let symbol: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 52, height: 52)
                .modifier(NotchControlSurface(cornerRadius: 22, interactive: false))
                .accessibilityHidden(true)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.horizontal, NotchLayout.pageSideInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The feed as a column of messages a page tall, scrolled to `position`.
/// Animating the position draws every message it passes on the way.
private struct NotchNotificationFeedTrack<Slide: View>: View, Animatable {
    var position: Double
    let count: Int
    @ViewBuilder let slide: (Int) -> Slide

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let height = max(1, proxy.size.height)
            let lower = max(0, Int(position.rounded(.down)) - 1)
            let upper = min(count - 1, Int(position.rounded(.up)) + 1)
            ZStack(alignment: .top) {
                if lower <= upper {
                    ForEach(lower...upper, id: \.self) { index in
                        slide(index)
                            .frame(width: proxy.size.width, height: height, alignment: .topLeading)
                            .offset(y: (CGFloat(index) - CGFloat(position)) * height)
                            .allowsHitTesting(abs(Double(index) - position) < 0.5)
                            .accessibilityHidden(abs(Double(index) - position) >= 0.5)
                    }
                }
            }
            .frame(width: proxy.size.width, height: height, alignment: .top)
            // The feed fades into the header and the counter's line.
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: min(0.5, 8 / height)),
                    .init(color: .black, location: max(0.5, 1 - 6 / height)),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipped()
    }
}

/// One message in the feed: its title with a way back to unread once it is
/// read, then its body up to four lines, the rest a link away.
struct NotchNotificationMessage: View {
    let item: NotchSystemNotification
    let expanded: Bool
    let bodyLines: Int
    let text: NotchNotificationReaderStrings
    let feedback: String?
    let toggleExpanded: () -> Void
    @State private var truncated = false
    @State private var full: CGFloat = 0
    @State private var shown: CGFloat = 0
    private static let link = Color(red: 0.49, green: 0.72, blue: 1)
    private static let bodySize: CGFloat = 13.5
    private static let bodySpacing: CGFloat = 4
    /// One line of the body, its spacing included.
    static let lineHeight: CGFloat = 21

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The title leads at the page's largest size.
            Text(item.content.compactTitle)
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            // Who or where it is from, a step quieter than the title.
            if !item.content.detailSubtitle.isEmpty {
                Text(item.content.detailSubtitle).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 3)
            }
            if !item.content.body.isEmpty {
                messageBody
                    .padding(.top, 8)
                if truncated || expanded {
                    Button(action: toggleExpanded) {
                        Text(expanded ? text.showLess : text.showMore)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Self.link)
                            .padding(.top, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if let feedback {
                Text(feedback).font(.caption).foregroundStyle(.orange).lineLimit(1)
                    .padding(.top, 6)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var messageBody: some View {
        let body = Text(item.content.body).font(.system(size: Self.bodySize)).lineSpacing(Self.bodySpacing)
            .foregroundStyle(Color(red: 0.86, green: 0.87, blue: 0.89))
        if expanded {
            ScrollView {
                body.textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: CGFloat(bodyLines) * Self.lineHeight)
        } else {
            body.lineLimit(bodyLines)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The whole text, laid out unseen at the same width, says
                // whether the limit cut any of it.
                .background(alignment: .topLeading) {
                    Text(item.content.body).font(.system(size: Self.bodySize)).lineSpacing(Self.bodySpacing)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { full = $0 }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shown = $0 }
                .onChange(of: full) { truncated = full > shown + 1 }
                .onChange(of: shown) { truncated = full > shown + 1 }
        }
    }
}

/// A banner held open under the pointer: the whole message with its actions,
/// laid out with the fonts and limits the service measured it with.
struct NotchNotificationPreviewView: View {
    let notice: NotchNotice
    let content: NotchNotificationContent
    @ObservedObject var service: NotchService
    @ObservedObject private var notifications = NotchNotificationService.shared
    @ObservedObject private var l10n = L10n.shared
    private var text: NotchNotificationStrings { FeatureStrings.notchNotifications(l10n.language) }
    private var item: NotchSystemNotification? {
        notifications.items.first { $0.id == notice.notificationID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NotchNotificationPreviewLayout.spacing) {
            HStack(spacing: 8) {
                NotchNotificationAppIcon(app: content.app, size: NotchNotificationPreviewLayout.iconSize)
                Text(content.sourceName.isEmpty ? text.title : content.sourceName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let item {
                    Text(item.received, format: .dateTime.hour().minute())
                        .font(.system(size: 11)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.45))
                }
                NotchIconButton(symbol: "xmark", title: text.dismiss) { service.dismissNotification(notice) }
            }
            .frame(height: NotchNotificationPreviewLayout.headerHeight)
            if !content.title.isEmpty {
                Text(content.title)
                    .font(Font(NotchNotificationPreviewLayout.titleFont as CTFont))
                    .lineLimit(NotchNotificationPreviewLayout.titleLines)
            }
            if !content.detailSubtitle.isEmpty {
                Text(content.detailSubtitle)
                    .font(Font(NotchNotificationPreviewLayout.subtitleFont as CTFont))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(NotchNotificationPreviewLayout.subtitleLines)
            }
            if !content.body.isEmpty {
                Text(content.body)
                    .font(Font(NotchNotificationPreviewLayout.bodyFont as CTFont))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(NotchNotificationPreviewLayout.bodyLines)
                    .textSelection(.enabled)
            }
            HStack(spacing: 8) {
                if let item, notifications.canOpen(item) {
                    Button(text.open) { service.activateNotice(notice) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(notifications.openingID != nil)
                }
                if notifications.openingID == notice.notificationID { ProgressView().controlSize(.small) }
                Spacer(minLength: 8)
                if notifications.items.count > 1 {
                    Button { service.open(.notifications) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "tray.full").font(.system(size: 11, weight: .medium))
                            Text(notifications.items.count, format: .number)
                                .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        }
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(NotchButtonStyle(cornerRadius: 12))
                    .modifier(NotchControlSurface(cornerRadius: 18))
                    .help(text.title)
                    .accessibilityLabel(text.title)
                    .accessibilityValue(Text(notifications.items.count, format: .number))
                }
            }
            .frame(height: NotchNotificationPreviewLayout.actionHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(notice.accessibilityText)
        .environment(\.locale, l10n.language.formattingLocale())
    }
}

struct NotchNotificationAppIcon: View {
    let app: String
    let size: CGFloat
    @ObservedObject private var service = NotchNotificationService.shared

    var body: some View {
        Group {
            if let icon = service.icon(for: app) {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: size * 0.48, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: size, height: size)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: NotchLayout.innerRadius(size: size), style: .continuous))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
