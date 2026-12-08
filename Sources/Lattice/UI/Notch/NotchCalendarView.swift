// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import EventKit

/// The month's row with its arrows and Today, the week as a strip of days,
/// and the chosen day's agenda below. The month title opens the month grid
/// in the strip's place; a swipe or the arrow keys move through the days.
struct NotchCalendarView: View {
    let size: CGSize
    @Environment(\.notchSettingsPreview) private var preview
    @Environment(\.notchBand) private var band
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var permissions = Permissions.shared
    @AppStorage(DefaultsKey.notchCalendarCountdown) private var countdownForEvery = false
    /// The day the agenda shows. The strip, the grid and the events read
    /// are built around it.
    @State private var selected = Calendar.current.startOfDay(for: Date())
    /// Today as of the last minute the page saw, so a selection left on
    /// today follows it past midnight.
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var showingMonth = false
    /// The month the grid is showing, browsed apart from the chosen day,
    /// which stays chosen until a day is picked; nil is the chosen day's
    /// month. Closing the grid goes back to the chosen day.
    @State private var browsedMonth: Date?
    @State private var pageWidth: CGFloat = 0
    /// Where the pages rest, as a week or month number (see `pageNumber`),
    /// once a swipe or a slide has moved them; nil rests them on the chosen
    /// day's page. Every change to it is sprung: a swipe's few large steps
    /// are smoothed into motion, and a slide that catches another, or a
    /// swipe that catches a slide, carries on at the speed the pages have.
    @State private var pagePosition: Double?
    /// Where the swipe under way took the pages from.
    @State private var grabbed: Double?
    /// Reading a browsed month waits for the browsing to rest.
    @State private var monthRead: Task<Void, Never>?
    /// How far the grid is uncovered, and how far faded in; it unrolls
    /// opening and fades closing.
    @State private var gridReveal: Double = 0
    @State private var gridOpacity: Double = 0
    /// The agenda is held back while the strip comes back from the grid.
    @State private var agendaShown = true
    @State private var agendaReveal: UUID?
    /// The view change's curve.
    private static let slideCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.25, y: 0.8),
                                                     endControlPoint: UnitPoint(x: 0.3, y: 1))
    /// A drag moved the pages, so the click that ends it chooses no day.
    @State private var dragged = false
    /// Non-zero once the active swipe has crossed the page-commit threshold
    /// and fired its threshold haptic (+1 forward, -1 backward).
    @State private var swipeCommitDirection = 0
    /// Slides are coming faster than the title's blur can finish: the title
    /// changes at once so every month passing stays legible.
    @State private var titleQuick = false
    @State private var lastSlide = Date.distantPast
    private var text: NotchCalendarStrings { FeatureStrings.notchCalendar(l10n.language) }
    private var page: NotchCalendarPageStrings { FeatureStrings.notchCalendarPage(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    var body: some View {
        Group {
            if permissions.calendarAccess == .fullAccess {
                TimelineView(.everyMinute) { context in
                    content(now: context.date)
                        .onChange(of: Calendar.current.startOfDay(for: context.date), initial: true) { _, day in
                            guard day != today else { return }
                            if selected == today { place(day) }
                            today = day
                        }
                }
                .notchBand(trailing: {
                    if rowOpensCalendar {
                        calendarAppButton
                    }
                })
            } else {
                permissionCard
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Day and month names follow the app's language; the order of the
        // date and the 12/24-hour clock follow the user's region.
        .environment(\.locale, locale)
        .onAppear { if ownsMonth { calendar.showMonth(selected) } }
        .onChange(of: selected) { previous, date in
            // A month read already covers every week of that month, so
            // moving the strip within it keeps the loaded events.
            guard ownsMonth, !Calendar.current.isDate(previous, equalTo: date, toGranularity: .month) else { return }
            // Wait briefly when stepping rapidly across month boundaries so
            // back-to-back week slides stay smooth before EventKit reads.
            monthRead?.cancel()
            let browsed = browsedMonth
            monthRead = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, ownsMonth else { return }
                // Picked in a browsed month, the day is that month's.
                if let browsed, !Calendar.current.isDate(browsed, equalTo: date, toGranularity: .month) {
                    calendar.showMonth(browsed, keeping: date)
                } else {
                    calendar.showMonth(date)
                }
            }
        }
        .onChange(of: browsedMonth) { _, month in
            guard ownsMonth else { return }
            // Months flicked through quickly are not each read: the read
            // waits until the browsing rests, so the slides stay smooth.
            monthRead?.cancel()
            let chosen = selected
            monthRead = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(month == nil ? 0 : 220))
                guard !Task.isCancelled, ownsMonth else { return }
                if let month, !Calendar.current.isDate(month, equalTo: chosen, toGranularity: .month) {
                    calendar.showMonth(month, keeping: chosen)
                } else {
                    calendar.showMonth(chosen)
                }
            }
        }
        // Escape returns from the month grid to the strip before the island closes.
        .onChange(of: showingMonth) { _, showing in
            guard !preview else { return }
            NotchService.shared.setPageLayer(.calendar, close: showing ? { closeMonth() } : nil)
        }
        .onChange(of: calendar.loading ? nil : calendar.revealing, initial: true) { _, target in
            guard !preview, let target,
                  let event = calendar.events.first(where: { $0.id == target }),
                  !Calendar.current.isDate(event.start, inSameDayAs: selected) else { return }
            select(event.start)
        }
        .onDisappear {
            monthRead?.cancel()
            monthRead = nil
            if ownsMonth { calendar.showMonth(nil) }
            if !preview { NotchService.shared.setPageLayer(.calendar, close: nil); calendar.revealing = nil }
        }
    }

    /// The month the service reads belongs to the island's own page; a preview
    /// in Settings borrows it only while the island shows another page.
    private var ownsMonth: Bool {
        !preview || !(NotchService.shared.expanded && NotchService.shared.selected == .calendar)
    }

    /// The grid keeps the agenda below it where the island leaves room for
    /// both; a shorter island shows the grid alone, and choosing a day
    /// returns to the strip with that day's agenda.
    private var monthGridHeight: CGFloat { NotchLayout.calendarMonthGridHeight(page: size.height) }
    private var monthShowsAgenda: Bool { NotchLayout.calendarMonthShowsAgenda(gridHeight: monthGridHeight) }

    private func content(now: Date) -> some View {
        let onToday = selected == today
            && (!showingMonth || Calendar.current.isDate(displayed, equalTo: today, toGranularity: .month))
        return VStack(alignment: .leading, spacing: NotchLayout.calendarSectionSpacing) {
            NotchCalendarHeader(displayed: displayed, showingMonth: showingMonth, onToday: onToday,
                                titleQuick: titleQuick, locale: locale, text: text, page: page,
                                toggleMonth: { showingMonth ? closeMonth() : openMonth() },
                                step: { step($0) }, goToday: { goToday() })
                .equatable()
            pager
            if !showingMonth || monthShowsAgenda {
                // The agenda stays put under the pages: a slide's new day
                // fades its events in as the page comes.
                NotchCalendarAgendaView(day: selected, now: now, eventIndex: calendar.eventIndex,
                                        loading: calendar.loading, agendaShown: agendaShown,
                                        countdownForEvery: countdownForEvery,
                                        chosenCountdowns: calendar.chosenCountdowns,
                                        rowOpensCalendar: rowOpensCalendar, preview: preview,
                                        revealing: calendar.loading ? nil : calendar.revealing,
                                        text: text, page: page,
                                        choose: { calendar.setCountdown($0, for: $1) },
                                        openCalendar: { event in if !dragged { openCalendar(showing: event) } },
                                        join: join, reveal: { reveal($0, proxy: $1) })
                    .equatable()
                    // Over the week's agenda a sideways swipe moves a day,
                    // where over the strip it moves a week.
                    .overlay {
                        if !showingMonth {
                            NotchSwipeArea(axis: .horizontal) { step in
                                if let day = Calendar.current.date(byAdding: .day, value: step, to: selected) {
                                    select(day)
                                    performSwipeHaptic()
                                }
                            }
                        }
                    }
                    .padding(.top, showingMonth ? 0 : 2)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
            }
        }
        .padding(.horizontal, NotchLayout.pageSideInset)
        .background {
            if !preview {
                SnippetKeyMonitor(handleKey: { keyCode, _, modifiers, composing, editing in
                    handleKey(keyCode, modifiers: modifiers, composing: composing, editing: editing)
                }, composed: {})
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
        }
    }

    // MARK: Pages

    /// The day the header names: where a slide is going, or the chosen day.
    /// The day or month the page is showing: the chosen day over the strip,
    /// the browsed month over the grid.
    private var displayed: Date { showingMonth ? (browsedMonth ?? selected) : selected }

    /// The grid's height: six rows with the agenda below them where the page
    /// has room for both, or the whole page, its rows sharing it, where not.
    private var gridHeight: CGFloat {
        monthShowsAgenda
            ? NotchLayout.calendarMonthWeekdayHeight + 6 * NotchLayout.calendarMonthAgendaRowHeight
            : monthGridHeight
    }

    private var daysHeight: CGFloat { showingMonth ? gridHeight : NotchLayout.calendarStripHeight }

    /// Opening the month, the strip fades where it is and the grid unrolls
    /// from the seam under the header behind a soft edge, its rows standing
    /// still, as the room grows and the agenda moves down. Closing it is a
    /// crossfade in turn: the grid fades as the room shrinks, then the strip
    /// fades in, then the day's events. Nothing is drawn over anything.
    ///
    /// Both views stay built, the hidden one at rest, so a change builds
    /// nothing and starts on its first frame.
    private static let openDuration = 0.36
    /// How long the grid takes to fade on closing, before the strip comes.
    private static let closeFade = 0.16

    /// The strip or the grid as a row of pages that follows a trackpad swipe
    /// or a drag and settles on one, as Calendar's own does. The pages run
    /// out to the island's sides and fade there, so nothing is cut hard at
    /// the page's inset.
    private var pager: some View {
        ZStack(alignment: .top) {
            pages(month: false)
                .animation(reduceMotion ? nil : showingMonth
                           ? .easeOut(duration: 0.14)
                           : .easeOut(duration: 0.2).delay(Self.closeFade)) {
                    $0.opacity(showingMonth ? 0 : 1).offset(y: showingMonth ? 6 : 0)
                }
                .allowsHitTesting(!showingMonth)
                .accessibilityHidden(showingMonth)
            pages(month: true)
                .modifier(NotchCalendarReveal(shown: gridReveal))
                .opacity(gridOpacity)
                .allowsHitTesting(showingMonth)
                .accessibilityHidden(!showingMonth)
        }
        // The month grows from the seam under the header: whatever crosses
        // the room's lower edge as it grows is cut there.
        .frame(height: daysHeight, alignment: .top)
        .clipped()
        .padding(.horizontal, -NotchLayout.pageSideInset)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .overlay {
            NotchSwipeArea(axis: .horizontal, track: { follow($0) }, settle: { settle($0) }) {
                step($0)
                performSwipeHaptic()
            }
        }
        .simultaneousGesture(pageDrag)
    }

    /// The strip's pages or the grid's. Weeks and months are numbered apart,
    /// so each has a pager of its own; the one not in view rests on the
    /// chosen day's page.
    private func pages(month: Bool) -> some View {
        let anchor = month ? (browsedMonth ?? selected) : selected
        let anchorPage = pageNumber(anchor, month: month)
        let resting = Double(anchorPage)
        let active = month == showingMonth
        let eventIndex = calendar.eventIndex
        return NotchCalendarPager(position: active ? (pagePosition ?? resting) : resting,
                                  inset: NotchLayout.pageSideInset,
                                  preloadNeighbors: active) { number in
            let date = shifted(anchor, by: number - anchorPage, month: month)
            if month {
                monthGrid(date, eventIndex: eventIndex)
                    // A page whose month and chosen day have not changed is
                    // not rebuilt as the pages slide or the day moves.
                    .equatable()
                    // Each month is a grid of its own. Months share their
                    // edge weeks, and cells kept by date would otherwise
                    // travel from one month's last rows to the next one's.
                    .id(Calendar.current.dateComponents([.year, .month], from: date))
                    .transition(.opacity)
            } else {
                NotchCalendarWeekStrip(selected: date, today: today, eventIndex: eventIndex, text: text,
                                       select: { if !dragged { select($0) } })
                    .equatable()
                    .transition(.opacity)
            }
        }
        .modifier(NotchCalendarPagerEdges(inset: NotchLayout.pageSideInset))
        .frame(height: month ? gridHeight : NotchLayout.calendarStripHeight)
    }

    private func monthGrid(_ date: Date, eventIndex: NotchCalendarEventIndex) -> NotchCalendarMonthGrid {
        // Only the visible month holding the chosen day draws its circle, so
        // navigating days in the week strip never rebuilds the hidden grid.
        let highlighted = showingMonth && Calendar.current.isDate(selected, equalTo: date, toGranularity: .month)
            ? selected : .distantPast
        return NotchCalendarMonthGrid(month: date,
                                      selected: highlighted,
                                      today: today, height: gridHeight,
                                      eventIndex: eventIndex, text: text) { day in
            guard !dragged else { return }
            if monthShowsAgenda {
                select(day)
            } else {
                // The grid alone: the day opens in the strip with its agenda.
                place(day)
                closeMonth()
            }
        }
    }

    /// A day's week or month counted from a fixed start, the same for every
    /// day it holds.
    private func pageNumber(_ date: Date) -> Int { pageNumber(date, month: showingMonth) }

    private func pageNumber(_ date: Date, month: Bool) -> Int {
        let calendar = Calendar.current
        if month {
            let parts = calendar.dateComponents([.year, .month], from: date)
            return (parts.year ?? 0) * 12 + (parts.month ?? 0)
        }
        let start = NotchCalendarSupport.weekDays(containing: date).first ?? date
        let days = calendar.dateComponents([.day], from: Self.pageOrigin, to: start).day ?? 0
        return Int((Double(days) / 7).rounded(.down))
    }

    private static let pageOrigin = Date(timeIntervalSinceReferenceDate: 0)

    private func shifted(_ date: Date, by pages: Int) -> Date { shifted(date, by: pages, month: showingMonth) }

    private func shifted(_ date: Date, by pages: Int, month: Bool) -> Date {
        Calendar.current.date(byAdding: month ? .month : .day, value: month ? pages : pages * 7, to: date) ?? date
    }

    private var pageDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard dragged || abs(value.translation.width) > abs(value.translation.height) else { return }
                dragged = true
                follow(Double(min(max(value.translation.width, -pageWidth), pageWidth)))
            }
            .onEnded { value in
                guard dragged else { return }
                settle(NotchPagerTracking.settle(travel: Double(value.translation.width),
                                                 velocity: Double(value.velocity.width), extent: Double(pageWidth)))
                // The click that ends the drag reaches a day's button after this.
                DispatchQueue.main.async { dragged = false }
            }
    }

    /// Calendar, by its own icon.
    private var calendarAppButton: some View {
        Button { openCalendar() } label: {
            Image(nsImage: Self.calendarIcon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 20, height: 20)
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .help(text.openCalendar)
        .accessibilityLabel(text.openCalendar)
    }

    private static let calendarIcon: NSImage = {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(systemSymbolName: "calendar", accessibilityDescription: nil) ?? NSImage()
    }()

    /// Calendar itself takes the row's trailing side where it fits beside
    /// the pin; elsewhere an empty day offers it, and every card opens it.
    private var rowOpensCalendar: Bool { !band.besideCamera || band.side >= 28 * 2 + 6 }

    // MARK: Moving through days

    /// A day on the page in view takes the circle to it; a day on another
    /// page slides that page in first.
    private func select(_ date: Date) {
        let day = Calendar.current.startOfDay(for: date)
        guard day != selected else { return }
        let samePage = showingMonth
            ? Calendar.current.isDate(day, equalTo: displayed, toGranularity: .month)
            : NotchCalendarSupport.weekDays(containing: day).first == NotchCalendarSupport.weekDays(containing: selected).first
        if samePage {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) { selected = day }
        } else {
            slide(to: day)
        }
    }

    /// Today chosen, its page brought back into view: over the grid, a month
    /// browsed away from today's slides back to it.
    private func goToday() {
        if selected != today {
            select(today)
        } else if showingMonth, !Calendar.current.isDate(displayed, equalTo: today, toGranularity: .month) {
            slide(to: today, choosing: false)
        }
    }

    /// A week over the strip, choosing the same weekday; a month over the
    /// grid, choosing nothing until a day is picked.
    private func step(_ offset: Int) {
        if showingMonth {
            slide(to: shifted(displayed, by: offset), choosing: false)
        } else {
            select(shifted(selected, by: offset))
        }
    }

    /// Carries the pages to the day's page, from wherever a swipe or a slide
    /// still under way has them. The day is chosen at once; only the pages
    /// travel, further pages a little longer.
    private func slide(to day: Date, choosing: Bool = true) {
        guard !reduceMotion, pageWidth > 0 else {
            if choosing { place(day) } else { browsedMonth = day }
            return
        }
        let started = Date()
        titleQuick = started.timeIntervalSince(lastSlide) < 0.6
        lastSlide = started
        let target = Double(pageNumber(day))
        let distance = abs(target - (pagePosition ?? Double(pageNumber(displayed))))
        withAnimation(.spring(response: min(0.5, 0.34 + 0.04 * max(0, distance - 1)), dampingFraction: 1)) {
            if choosing { selected = day }
            if showingMonth { browsedMonth = day }
            pagePosition = target
        }
    }

    /// Chooses a day without a slide, the pages resting on its page.
    private func place(_ day: Date) {
        var still = Transaction()
        still.disablesAnimations = true
        grabbed = nil
        swipeCommitDirection = 0
        withTransaction(still) {
            selected = Calendar.current.startOfDay(for: day)
            browsedMonth = nil
            pagePosition = nil
        }
    }

    /// The pages follow a swipe or a drag, a short spring behind the
    /// pointer: a trackpad flick comes in two or three large steps, and the
    /// spring turns them into motion rather than jumps.
    private func follow(_ travel: Double) {
        guard !reduceMotion, pageWidth > 0 else { return }
        if grabbed == nil { swipeCommitDirection = 0 }
        let start = grabbed ?? Double(pageNumber(displayed))
        grabbed = start
        let threshold = Double(pageWidth) * NotchPagerTracking.commitShare
        let crossed = abs(travel) >= threshold ? (travel < 0 ? 1 : -1) : 0
        if crossed != 0, crossed != swipeCommitDirection {
            swipeCommitDirection = crossed
            performSwipeHaptic()
        } else if crossed == 0, swipeCommitDirection != 0 {
            swipeCommitDirection = 0
        }
        withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.9)) {
            pagePosition = start - travel / Double(pageWidth)
        }
    }

    /// Let go: on to the next page the way it was swiped, or back to the
    /// one it was taken from, sprung from where the pages are.
    private func settle(_ direction: Int) {
        let startPage = Int((grabbed ?? Double(pageNumber(displayed))).rounded())
        let position = pagePosition ?? Double(startPage)
        let alreadyTapped = swipeCommitDirection != 0
        grabbed = nil
        swipeCommitDirection = 0
        let page = startPage + direction
        if page == pageNumber(displayed) {
            guard abs(position - Double(page)) > 0.0001 else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1)) {
                pagePosition = Double(page)
            }
        } else {
            slide(to: shifted(displayed, by: page - pageNumber(displayed)), choosing: !showingMonth)
            if !alreadyTapped { performSwipeHaptic() }
        }
    }

    private func performSwipeHaptic() {
        guard !preview, NotchSupport.usesHapticFeedback() else { return }
        TrackpadActuator.shared.actuate(waveform: 3) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func openMonth() { switchView(month: true) }

    private func closeMonth() { switchView(month: false) }

    /// Weeks and months are numbered apart, so the pages come to rest on the
    /// chosen day before the other view counts them.
    private func switchView(month: Bool) {
        var still = Transaction()
        still.disablesAnimations = true
        grabbed = nil
        // The grid opens on the chosen day's month, and closing it without
        // picking a day goes back to the day chosen before.
        withTransaction(still) { pagePosition = nil; browsedMonth = nil }
        guard !reduceMotion else {
            showingMonth = month; agendaShown = true
            gridReveal = month ? 1 : 0; gridOpacity = month ? 1 : 0
            return
        }
        let change = UUID()
        agendaReveal = change
        if month {
            withTransaction(still) { agendaShown = true; gridOpacity = 1; gridReveal = 0 }
            withAnimation(.timingCurve(Self.slideCurve, duration: Self.openDuration)) {
                showingMonth = true
                gridReveal = 1
            }
            return
        }
        // The events wait for the strip, and come in once it has settled.
        withTransaction(still) { agendaShown = false }
        withAnimation(.easeOut(duration: Self.closeFade)) {
            showingMonth = false
            gridOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeFade + 0.16) {
            guard agendaReveal == change, !showingMonth else { return }
            withTransaction(still) { gridReveal = 0 }
            withAnimation(.easeOut(duration: 0.22)) { agendaShown = true }
        }
    }

    /// Left and right move a day, up and down a week, wherever the page is;
    /// a typed key or a field's editing is left alone.
    private func handleKey(_ keyCode: UInt16, modifiers: NSEvent.ModifierFlags, composing: Bool,
                           editing: Bool) -> Bool {
        guard !composing, !editing, NotchService.shared.expanded, NotchService.shared.selected == .calendar,
              modifiers.intersection([.command, .option, .control]).isEmpty,
              let days = NotchCalendarSupport.keyStep(keyCode: keyCode),
              let date = Calendar.current.date(byAdding: .day, value: days, to: selected) else { return false }
        select(date)
        return true
    }

    /// The countdown's event opened from the closed island: its day, then
    /// the card itself once the read that opening the page starts is done.
    private func reveal(_ target: String, proxy: ScrollViewProxy) {
        if let event = calendar.events.first(where: { $0.id == target }),
           !Calendar.current.isDate(event.start, inSameDayAs: selected) {
            select(event.start)
        }
        DispatchQueue.main.async {
            guard !calendar.loading, calendar.revealing == target else { return }
            calendar.revealing = nil
            proxy.scrollTo(target, anchor: .center)
        }
    }

    private var permissionCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.clock").font(.system(size: 28))
            Text(permissions.calendarAccess == .denied || permissions.calendarAccess == .restricted
                 ? text.denied : text.permission)
                .font(.callout).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if permissions.calendarAccess == .denied || permissions.calendarAccess == .restricted {
                    Button(text.settings) { permissions.openCalendarSettings() }
                } else {
                    Button(text.allow) {
                        NotchService.shared.open(.calendar)
                        permissions.requestCalendar()
                    }
                    .disabled(permissions.requestingCalendar)
                }
                if permissions.requestingCalendar { ProgressView().controlSize(.small) }
            }
            if permissions.calendarRequestFailed {
                Text(text.requestFailed).font(.caption).foregroundStyle(.orange)
            }
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 12)
    }

    /// Calendar itself gets the link: another app claiming the `ical` scheme
    /// would not know EventKit's identifiers.
    private func openCalendar(showing event: NotchCalendarEvent? = nil) {
        guard let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        if let url = event.flatMap({ NotchCalendarSupport.eventURL($0) }) {
            NSWorkspace.shared.open([url], withApplicationAt: application, configuration: configuration)
        } else {
            NSWorkspace.shared.openApplication(at: application, configuration: configuration)
        }
    }

    /// Only a secure link to a known call service reaches here.
    private func join(_ event: NotchCalendarEvent) {
        guard let url = event.meetingURL, NotchCalendarSupport.isMeetingURL(url) else { return }
        if !NSWorkspace.shared.open(url) { NSSound.beep() }
    }
}

/// The month title and week/month navigation, isolated as `Equatable` so
/// swipe/drag `pagePosition` updates do not reformat the header title.
private struct NotchCalendarHeader: View, Equatable {
    let displayed: Date
    let showingMonth: Bool
    let onToday: Bool
    let titleQuick: Bool
    let locale: Locale
    let text: NotchCalendarStrings
    let page: NotchCalendarPageStrings
    let toggleMonth: () -> Void
    let step: (Int) -> Void
    let goToday: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func == (lhs: Self, rhs: Self) -> Bool {
        Calendar.current.isDate(lhs.displayed, equalTo: rhs.displayed, toGranularity: .month)
            && lhs.showingMonth == rhs.showingMonth && lhs.onToday == rhs.onToday
            && lhs.titleQuick == rhs.titleQuick && lhs.locale == rhs.locale
            && lhs.text == rhs.text && lhs.page == rhs.page
    }

    var body: some View {
        HStack(spacing: 8) {
            monthTitle
            Spacer(minLength: 4)
            navigation
        }
        .frame(height: NotchLayout.calendarHeaderHeight)
    }

    private var monthTitle: some View {
        Button(action: toggleMonth) {
            HStack(spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    Text(titled(.wide))
                    Text(titled(.abbreviated))
                }
                .lineLimit(1)
                .id(Calendar.current.dateComponents([.year, .month], from: displayed))
                .transition(reduceMotion ? .opacity : titleQuick ? .identity : AnyTransition(.blurReplace))
            }
            .padding(.horizontal, 7)
            .frame(height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .padding(.leading, -7)
        .help(showingMonth ? page.showWeek : page.showMonth)
        .accessibilityHint(showingMonth ? page.showWeek : page.showMonth)
        .accessibilityAddTraits(showingMonth ? .isSelected : [])
    }

    private func titled(_ width: Date.FormatStyle.Symbol.Month) -> AttributedString {
        typealias Field = AttributeScopes.FoundationAttributes.DateFieldAttribute
        typealias Typeface = AttributeScopes.SwiftUIAttributes.FontAttribute
        typealias Ink = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
        var title = displayed.formatted(Date.FormatStyle(locale: locale).month(width).year().attributed)
        title[Typeface.self] = .system(size: 15, weight: .bold)
        for run in title.runs where run[Field.self] == .year {
            title[run.range][Typeface.self] = .system(size: 15, weight: .medium)
            title[run.range][Ink.self] = .white.opacity(0.5)
        }
        return title
    }

    private var navigation: some View {
        let byWeek = !showingMonth
        return HStack(spacing: 2) {
            NotchIconButton(symbol: "chevron.left", title: byWeek ? text.previousWeek : text.previousMonth) {
                step(-1)
            }
            Button(action: goToday) {
                Text(text.today)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(.white.opacity(onToday ? 0.05 : 0.12), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 12))
            .disabled(onToday)
            .help(text.today)
            NotchIconButton(symbol: "chevron.right", title: byWeek ? text.nextWeek : text.nextMonth) {
                step(1)
            }
        }
    }
}

/// The chosen day's agenda, isolated as `Equatable` so pager swipe/drag
/// updates skip event lookup and row diffing altogether.
private struct NotchCalendarAgendaView: View, Equatable {
    let day: Date
    let now: Date
    let eventIndex: NotchCalendarEventIndex
    let loading: Bool
    let agendaShown: Bool
    let countdownForEvery: Bool
    let chosenCountdowns: Set<String>
    let rowOpensCalendar: Bool
    let preview: Bool
    let revealing: String?
    let text: NotchCalendarStrings
    let page: NotchCalendarPageStrings
    let choose: (Bool, NotchCalendarEvent) -> Void
    let openCalendar: (NotchCalendarEvent?) -> Void
    let join: (NotchCalendarEvent) -> Void
    let reveal: (String, ScrollViewProxy) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.day == rhs.day && lhs.now == rhs.now && lhs.eventIndex == rhs.eventIndex
            && lhs.loading == rhs.loading && lhs.agendaShown == rhs.agendaShown
            && lhs.countdownForEvery == rhs.countdownForEvery
            && lhs.chosenCountdowns == rhs.chosenCountdowns
            && lhs.rowOpensCalendar == rhs.rowOpensCalendar
            && lhs.preview == rhs.preview && lhs.revealing == rhs.revealing
            && lhs.text == rhs.text && lhs.page == rhs.page
    }

    var body: some View {
        let events = eventIndex.events(on: day)
        // A container of its own: a Group would hand the modifiers put on
        // the agenda, the day swipe among them, to each day's view, and the
        // swipe would be made afresh on every day it moves to, mid-gesture.
        ZStack {
            if loading || events.isEmpty {
                // Nothing to scroll: the message sits in the middle of the room.
                Group {
                    if loading { ProgressView().controlSize(.small) } else { emptyAgenda }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(day)
                .transition(.opacity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView { appointments(events) }
                        .scrollIndicators(.automatic)
                        .notchScrollEdgeFade()
                        .id(day)
                        .transition(.opacity)
                        .onChange(of: revealing, initial: true) { _, target in
                            guard !preview, let target, events.contains(where: { $0.id == target }) else { return }
                            reveal(target, proxy)
                        }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .opacity(agendaShown ? 1 : 0)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
    }

    @ViewBuilder private func appointments(_ events: [NotchCalendarEvent]) -> some View {
        let nextID = eventIndex.nextEvent(after: now)?.id
        LazyVStack(alignment: .leading, spacing: 8) {
            ForEach(events) { event in
                NotchCalendarEventRow(event: event, day: day, now: now,
                                      isNext: event.id == nextID, text: text, page: page,
                                      countdown: countdownChoice(event),
                                      choose: { choose($0, event) },
                                      open: { openCalendar(event) },
                                      join: join)
                    .equatable()
                    .id(event.id)
            }
        }
        .padding(.bottom, 4)
    }

    private func countdownChoice(_ event: NotchCalendarEvent) -> Bool? {
        guard !countdownForEvery, !event.allDay, event.start > now, !event.countdownKey.isEmpty else { return nil }
        return NotchCalendarSupport.isChosen(event, in: chosenCountdowns)
    }

    private var emptyAgenda: some View {
        VStack(spacing: 4) {
            Text(page.noEvents)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            // With no card to open it from and no room for it in the row.
            if !rowOpensCalendar {
                NotchPillButton(title: text.openCalendar) { openCalendar(nil) }
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 12)
    }
}

/// One appointment: its calendar's color down the leading edge, then what
/// it is, when, and where, with Join for a call. The card opens the event in
/// Calendar; its menu counts down to it on its own.
private struct NotchCalendarEventRow: View, Equatable {
    let event: NotchCalendarEvent
    let day: Date
    let now: Date
    let isNext: Bool
    let text: NotchCalendarStrings
    let page: NotchCalendarPageStrings
    /// Whether the event counts down on its own; nil when it cannot.
    let countdown: Bool?
    let choose: (Bool) -> Void
    let open: () -> Void
    let join: (NotchCalendarEvent) -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.locale) private var locale

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.event == rhs.event && lhs.day == rhs.day && lhs.now == rhs.now
            && lhs.isNext == rhs.isNext && lhs.text == rhs.text && lhs.page == rhs.page
            && lhs.countdown == rhs.countdown
    }

    private var ongoing: Bool { !event.allDay && event.start <= now && event.end > now }
    private var ended: Bool { event.end <= now }
    private var tint: Color { event.color.color }
    /// A call yet to end offers Join; one that has ended keeps its label.
    private var joins: Bool { event.meetingURL != nil && !ended }
    private static let cornerRadius: CGFloat = 18

    var body: some View {
        Button(action: open) { card }
            .buttonStyle(NotchButtonStyle(cornerRadius: Self.cornerRadius, lifts: false))
            // Join sits over the card where its copy in the card holds room,
            // so a click on it reaches the call, not Calendar.
            .overlay(alignment: .bottomTrailing) {
                if joins {
                    joinButton
                        .padding(.trailing, 12)
                        .padding(.bottom, 5)
                }
            }
            .opacity(ended ? 0.5 : 1)
            .help(text.openCalendar)
            .accessibilityHint(text.openCalendar)
            .modifier(NotchCountdownChoice(chosen: countdown, text: text, choose: choose))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 2) {
            if ongoing || isNext {
                Text(ongoing ? page.now : text.next)
                    .font(.system(size: 9, weight: .bold))
                    .textCase(.uppercase)
                    .tracking(0.4)
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
            Text(event.title.isEmpty ? text.untitled : event.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(timeText)
                    .lineLimit(1)
                // The mark of an event chosen to count down on its own.
                if countdown == true {
                    Image(systemName: "timer")
                        .accessibilityLabel(text.countdown)
                }
            }
            .font(.system(size: 12)).monospacedDigit()
            .foregroundStyle(.white.opacity(0.75))
            meta.padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 15)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .background(alignment: .leading) {
            Rectangle().fill(tint).frame(width: 3)
                .accessibilityHidden(true)
        }
        .background(tint.opacity(ongoing ? 0.18 : 0.10))
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .modifier(NotchControlSurface(cornerRadius: Self.cornerRadius, selected: ongoing, interactive: true))
        .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
    }

    /// The calendar's name, then the place or the call, and Join's room.
    private var meta: some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(event.calendar)
                .lineLimit(1)
                .layoutPriority(1)
            if let place = place {
                Label {
                    Text(place.text).lineLimit(1).truncationMode(.tail)
                } icon: {
                    Image(systemName: place.symbol)
                }
                .labelStyle(NotchCalendarMetaLabelStyle())
            }
            Spacer(minLength: 0)
            // Holds Join's width; the button itself is drawn over the card,
            // centred on this line, so the line keeps its own height.
            if joins { joinButton.hidden().frame(height: 0).accessibilityHidden(true) }
        }
        .font(.system(size: 11))
        .foregroundStyle(.white.opacity(0.55))
    }

    private var place: (text: String, symbol: String)? {
        if NotchCalendarSupport.locationIsMeeting(event.location, meeting: event.meetingURL), let url = event.meetingURL {
            return (NotchCalendarSupport.meetingLabel(url), "video")
        }
        let location = event.location.trimmingCharacters(in: .whitespacesAndNewlines)
        return location.isEmpty ? nil : (location, "mappin.and.ellipse")
    }

    private var joinButton: some View {
        Button { join(event) } label: {
            Text(page.join)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.black)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .frame(height: 22)
                .background(tint, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 11))
        .help(page.joinHelp)
        .accessibilityLabel(page.joinHelp)
    }

    private var timeText: String {
        let calendar = Calendar.current
        if event.allDay { return text.allDay }
        if calendar.isDate(event.start, inSameDayAs: day)
            && calendar.isDate(event.end.addingTimeInterval(-1), inSameDayAs: day) {
            return (event.start..<event.end).formatted(
                Date.IntervalFormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar))
        }
        return (event.start..<event.end).formatted(
            Date.IntervalFormatStyle(locale: locale, calendar: calendar).day().month(.abbreviated).hour().minute())
    }
}

/// A place or a call beside the calendar's name: a small glyph, then the text.
private struct NotchCalendarMetaLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 10, weight: .medium))
            configuration.title
        }
    }
}

/// A timed event yet to start offers its own countdown from its menu, and
/// to VoiceOver as an action, while the countdown for every event is off.
private struct NotchCountdownChoice: ViewModifier {
    let chosen: Bool?
    let text: NotchCalendarStrings
    let choose: (Bool) -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if let chosen {
            let title = chosen ? text.removeCountdown : text.addCountdown
            content
                .contextMenu { Button(title) { choose(!chosen) } }
                .accessibilityAction(named: Text(title)) { choose(!chosen) }
        } else {
            content
        }
    }
}

extension NotchCalendarColor {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}
