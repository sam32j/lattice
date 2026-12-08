// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import EventKit

/// EventKit objects stay on one actor; only immutable display values reach UI.
private actor NotchCalendarReader {
    private lazy var store = EKEventStore()

    func read(interval: DateInterval, excluded: Set<String>) -> [NotchCalendarEvent] {
        guard !Task.isCancelled, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let calendars = NotchCalendarSupport.calendarsToRead(store.calendars(for: .event), excluded: excluded,
                                                             identifier: \.calendarIdentifier)
        if calendars?.isEmpty == true { return [] }
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: calendars)
        var tints: [String: NotchCalendarColor] = [:]
        return store.events(matching: predicate).compactMap { event in
            guard event.status != .canceled,
                  event.attendees?.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) != true,
                  let identifier = event.eventIdentifier,
                  let start = event.startDate, let end = event.endDate else { return nil }
            let recurring = event.hasRecurrenceRules || event.isDetached
            let countdownKey = NotchCalendarSupport.countdownKey(
                identifier: identifier, occurrence: recurring ? event.occurrenceDate ?? start : nil)
            let calendarID = event.calendar.calendarIdentifier
            let color = tints[calendarID] ?? {
                let resolved = Self.tint(event.calendar)
                tints[calendarID] = resolved
                return resolved
            }()
            return NotchCalendarEvent(id: identifier + ":" + String(start.timeIntervalSinceReferenceDate),
                                      title: event.title ?? "", calendar: event.calendar.title,
                                      start: start, end: end, allDay: event.isAllDay,
                                      location: event.location ?? "", color: color,
                                      calendarItemIdentifier: event.calendarItemIdentifier,
                                      recurring: recurring, countdownKey: countdownKey,
                                      meetingURL: NotchCalendarSupport.meetingURL(
                                        url: event.url, location: event.location ?? "", notes: event.notes))
        }
    }

    struct Snapshot: Sendable {
        let index: NotchCalendarEventIndex
        let currentEvents: [NotchCalendarEvent]
        let intervals: [DateInterval]
    }

    func readSnapshot(interval: DateInterval, keptInterval: DateInterval?,
                      currentInterval: DateInterval, needsCurrentRead: Bool,
                      excluded: Set<String>, revision: UInt64, calendar: Calendar) -> Snapshot {
        var result = read(interval: interval, excluded: excluded)
        var intervals = [interval]
        if let keptInterval {
            let kept = read(interval: keptInterval, excluded: excluded)
            let ids = Set(result.map(\.id))
            result += kept.filter { !ids.contains($0.id) }
            intervals.append(keptInterval)
        }
        let ordered = NotchCalendarSupport.ordered(result)
        let index = NotchCalendarEventIndex(revision: revision, orderedEvents: ordered,
                                            intervals: intervals, calendar: calendar)
        let currentEvents = needsCurrentRead
            ? NotchCalendarSupport.ordered(read(interval: currentInterval, excluded: excluded))
            : ordered
        return Snapshot(index: index, currentEvents: currentEvents, intervals: intervals)
    }

    func calendars() -> [NotchCalendarChoice] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return store.calendars(for: .event).map {
            NotchCalendarChoice(id: $0.calendarIdentifier, title: $0.title,
                                sourceID: $0.source?.sourceIdentifier ?? "", source: $0.source?.title ?? "",
                                color: Self.tint($0))
        }
    }

    private static func tint(_ calendar: EKCalendar) -> NotchCalendarColor {
        let color = calendar.cgColor.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
        return color.map { NotchCalendarColor(red: $0.redComponent, green: $0.greenComponent,
                                              blue: $0.blueComponent) } ?? .fallback
    }
}

/// Owned by the notch lifecycle, including sleep and lock. No event text is
/// persisted; events chosen for the countdown are kept by identifier only.
final class NotchCalendarService: NSObject, ObservableObject {
    static let shared = NotchCalendarService()
    @Published private(set) var events: [NotchCalendarEvent] = []
    @Published private(set) var eventIndex: NotchCalendarEventIndex = .empty
    @Published private(set) var countdown: NotchCalendarCountdown?
    @Published private(set) var loading = false
    /// The event the Calendar page scrolls to once, after a click on the countdown.
    @Published var revealing: String?
    /// Countdown keys of the events chosen from their menu.
    @Published private(set) var chosenCountdowns = Set<String>()
    private var reader: NotchCalendarReader?
    private var task: Task<Void, Never>?
    private var refreshTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var permissionSubscription: AnyCancellable?
    private var generation = UUID()
    private var indexRevision: UInt64 = 0
    private var loadedIntervals: [DateInterval] = []
    private var visibleMonth: Date?
    /// A chosen day outside the month in view, still read so its agenda
    /// stays while the grid browses other months.
    private var keptDay: Date?
    private var countdownEnabled = false
    private var timeLeftEnabled = false
    /// How long before a start the island counts down, from Settings.
    private(set) var countdownLeadTime = NotchCalendarSupport.countdownLeadTime()
    private var excludedCalendars = Set<String>()

    private override init() { super.init() }

    /// Every event calendar on this Mac, for the Settings list. Works while
    /// the island's reader is stopped, since the list is edited from Settings.
    func calendarChoices() async -> [NotchCalendarChoice] {
        await (reader ?? NotchCalendarReader()).calendars()
    }

    func isChosen(_ event: NotchCalendarEvent) -> Bool {
        NotchCalendarSupport.isChosen(event, in: chosenCountdowns)
    }

    /// Counts down to one event, or stops, whatever the countdown for every event does.
    func setCountdown(_ chosen: Bool, for event: NotchCalendarEvent) {
        NotchCalendarSupport.setCountdown(chosen, for: event)
        let keys = Set(NotchCalendarSupport.chosenCountdowns().keys)
        guard keys != chosenCountdowns else { return }
        chosenCountdowns = keys
        if let countdown, !follows(countdown) { self.countdown = nil }
        refresh()
    }

    private func follows(_ countdown: NotchCalendarCountdown) -> Bool {
        countdown.ongoing ? timeLeftEnabled : countdownEnabled || isChosen(countdown.event)
    }

    private func nextRevision() -> UInt64 {
        indexRevision &+= 1
        if indexRevision == 0 { indexRevision = 1 }
        return indexRevision
    }

    private func clearEvents() {
        loadedIntervals = []
        if !events.isEmpty || !eventIndex.events.isEmpty {
            events = []
            eventIndex = NotchCalendarEventIndex(revision: nextRevision(), orderedEvents: [], intervals: [])
        }
    }

    func showMonth(_ month: Date?, keeping day: Date? = nil) {
        let browsing = day != nil || keptDay != nil
        visibleMonth = month
        keptDay = day
        // Keep loaded events when browsing or when the target day is already
        // covered by the loaded interval, so crossing into an adjacent month's
        // overlap week does not blink out mid-slide.
        let targetCovered = month.map { target in
            let start = Calendar.current.startOfDay(for: target)
            return loadedIntervals.contains { $0.start <= start && start < $0.end }
        } ?? false
        if !browsing && !targetCovered { clearEvents() }
        refresh()
    }

    func syncWithPreferences() {
        guard NotchCalendarSupport.isEnabled() else { stop(); return }
        let countdownEnabled = NotchCalendarSupport.showsCountdown()
        let timeLeftEnabled = NotchCalendarSupport.showsTimeLeft()
        let countdownLeadTime = NotchCalendarSupport.countdownLeadTime()
        let excludedCalendars = NotchCalendarSupport.excludedCalendars()
        let chosenCountdowns = Set(NotchCalendarSupport.chosenCountdowns().keys)
        guard reader == nil else {
            if self.countdownEnabled != countdownEnabled || self.timeLeftEnabled != timeLeftEnabled
                || self.countdownLeadTime != countdownLeadTime || self.excludedCalendars != excludedCalendars
                || self.chosenCountdowns != chosenCountdowns {
                if !excludedCalendars.isSubset(of: self.excludedCalendars) {
                    clearEvents()
                    countdown = nil
                }
                self.countdownEnabled = countdownEnabled
                self.timeLeftEnabled = timeLeftEnabled
                self.countdownLeadTime = countdownLeadTime
                self.excludedCalendars = excludedCalendars
                if self.chosenCountdowns != chosenCountdowns { self.chosenCountdowns = chosenCountdowns }
                if let countdown, !follows(countdown) { self.countdown = nil }
                refresh()
            }
            return
        }
        self.countdownEnabled = countdownEnabled
        self.timeLeftEnabled = timeLeftEnabled
        self.countdownLeadTime = countdownLeadTime
        self.excludedCalendars = excludedCalendars
        if self.chosenCountdowns != chosenCountdowns { self.chosenCountdowns = chosenCountdowns }
        reader = NotchCalendarReader()
        for name in [Notification.Name.EKEventStoreChanged, NSApplication.didBecomeActiveNotification,
                     .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in self?.refresh()
            })
        }
        permissionSubscription = Permissions.shared.$calendarAccess.removeDuplicates().dropFirst()
            .sink { [weak self] _ in self?.refresh() }
        refresh()
    }

    func refresh() {
        task?.cancel()
        refreshTimer?.invalidate(); refreshTimer = nil
        generation = UUID()
        guard NotchCalendarSupport.isEnabled(), let reader else { stop(); return }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            clearEvents(); countdown = nil; loading = false
            return
        }
        let requested = generation
        let now = Date()
        let activeCalendar = Calendar.current
        let interval = NotchCalendarSupport.readInterval(month: visibleMonth, now: now, calendar: activeCalendar)
        let keptInterval: DateInterval? = keptDay.flatMap { day in
            let start = activeCalendar.startOfDay(for: day)
            guard start < interval.start || start >= interval.end,
                  let end = activeCalendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            return DateInterval(start: start, end: end)
        }
        let currentInterval = NotchCalendarSupport.readInterval(month: nil, now: now, calendar: activeCalendar)
        let needsCurrentRead = NotchCalendarSupport.needsCurrentRead(
            visible: interval, current: currentInterval,
            countdownEnabled: countdownEnabled || timeLeftEnabled || !chosenCountdowns.isEmpty)
        let excluded = excludedCalendars
        let revision = nextRevision()
        loading = events.isEmpty
        task = Task { @MainActor [weak self] in
            let snapshot = await reader.readSnapshot(
                interval: interval, keptInterval: keptInterval,
                currentInterval: currentInterval, needsCurrentRead: needsCurrentRead,
                excluded: excluded, revision: revision, calendar: activeCalendar)
            guard !Task.isCancelled, let self, self.generation == requested,
                  NotchCalendarSupport.isEnabled() else { return }
            let now = Date()
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
                self.clearEvents(); self.countdown = nil; self.loading = false; self.task = nil
                return
            }
            self.loadedIntervals = snapshot.intervals
            self.events = snapshot.index.events
            self.eventIndex = snapshot.index
            let currentEvents = snapshot.currentEvents
            self.updateChosenCountdowns(currentEvents, now: now)
            self.countdown = NotchCalendarSupport.countdown(currentEvents, now: now, starts: self.countdownEnabled,
                                                            ends: self.timeLeftEnabled, chosen: self.chosenCountdowns,
                                                            leadTime: self.countdownLeadTime)
            self.loading = false
            self.task = nil
            let agendaRefresh = NotchCalendarSupport.nextRefresh(self.events, now: now)
            let countdownRefresh = NotchCalendarSupport.countdownTransition(
                currentEvents, now: now, starts: self.countdownEnabled, ends: self.timeLeftEnabled,
                chosen: self.chosenCountdowns, leadTime: self.countdownLeadTime)
            let nextRefresh = min(agendaRefresh, countdownRefresh ?? agendaRefresh)
            let timer = Timer(fireAt: nextRefresh,
                              interval: 0, target: self, selector: #selector(self.timedRefresh),
                              userInfo: nil, repeats: false)
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            self.refreshTimer = timer
        }
    }

    @objc private func timedRefresh() { refresh() }

    /// A chosen event read again keeps its current end, and one that has
    /// ended is forgotten. Only the week holding every countdown the island
    /// can show is read; a choice further ahead keeps its end until then.
    private func updateChosenCountdowns(_ events: [NotchCalendarEvent], now: Date) {
        guard !chosenCountdowns.isEmpty,
              let choices = NotchCalendarSupport.refreshedChoices(NotchCalendarSupport.chosenCountdowns(),
                                                                  events: events, now: now) else { return }
        NotchCalendarSupport.storeChosenCountdowns(choices)
        let keys = Set(choices.keys)
        if keys != chosenCountdowns { chosenCountdowns = keys }
    }

    func stop() {
        generation = UUID()
        task?.cancel(); task = nil
        refreshTimer?.invalidate(); refreshTimer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        permissionSubscription = nil
        reader = nil
        visibleMonth = nil
        countdownEnabled = false
        timeLeftEnabled = false
        excludedCalendars = []
        if !chosenCountdowns.isEmpty { chosenCountdowns = [] }
        clearEvents(); countdown = nil; loading = false
    }
}
