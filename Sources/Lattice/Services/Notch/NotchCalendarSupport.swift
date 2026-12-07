// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import EventKit
import AppKit

struct NotchCalendarColor: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    static let fallback = Self(red: 0.35, green: 0.65, blue: 1)
}

struct NotchCalendarEvent: Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let calendar: String
    let start: Date
    let end: Date
    let allDay: Bool
    let location: String
    var color: NotchCalendarColor = .fallback
    var calendarItemIdentifier = ""
    var recurring = false
    /// How a countdown chosen from the event's menu remembers it; see
    /// `NotchCalendarSupport.countdownKey`.
    var countdownKey = ""
    /// The video call the event's card joins; see `NotchCalendarSupport.meetingURL`.
    var meetingURL: URL? = nil
}

/// What the closed island counts down to: an event's start or, while the
/// event is happening, its end.
struct NotchCalendarCountdown: Equatable, Sendable {
    let event: NotchCalendarEvent
    let ongoing: Bool

    var target: Date { ongoing ? event.end : event.start }

    /// A start shows within `leadTime` before it; an end, during the hour
    /// before it and only once its event has begun.
    func isShown(at now: Date, leadTime: TimeInterval) -> Bool {
        target > now && target.timeIntervalSince(now) <= (ongoing ? NotchCalendarSupport.timeLeftLeadTime : leadTime)
            && (!ongoing || event.start <= now)
    }
}

/// One calendar offered in Settings, grouped under its account like Calendar.app.
struct NotchCalendarChoice: Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let sourceID: String
    let source: String
    var color: NotchCalendarColor = .fallback
}

/// Pre-indexed view of ordered calendar events for O(1) per-day agenda and dot
/// lookups and O(1) SwiftUI view diffing during pager animations.
struct NotchCalendarEventIndex: Equatable, Sendable {
    let revision: UInt64
    let events: [NotchCalendarEvent]
    private let eventsByDay: [Date: [NotchCalendarEvent]]
    private let dotsByDay: [Date: [NotchCalendarColor]]
    private let indexedIntervals: [DateInterval]
    private let calendar: Calendar

    static let empty = NotchCalendarEventIndex(revision: 0, orderedEvents: [], intervals: [])

    init(revision: UInt64, orderedEvents: [NotchCalendarEvent],
         intervals: [DateInterval] = [], calendar: Calendar = .current) {
        self.revision = revision
        self.events = orderedEvents
        self.indexedIntervals = intervals
        self.calendar = calendar

        var byDay: [Date: [NotchCalendarEvent]] = [:]
        var seenPerDay: [Date: Set<String>] = intervals.count > 1 ? [:] : [:]
        let deduplicateDays = intervals.count > 1

        func indexEvent(_ event: NotchCalendarEvent, start: Date, end: Date) {
            var day = calendar.startOfDay(for: start)
            while day < end {
                if deduplicateDays {
                    if seenPerDay[day, default: []].insert(event.id).inserted {
                        byDay[day, default: []].append(event)
                    }
                } else {
                    byDay[day, default: []].append(event)
                }
                guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day), nextDay > day else { break }
                day = nextDay
            }
        }

        for event in orderedEvents {
            if intervals.isEmpty {
                indexEvent(event, start: event.start, end: event.end)
            } else {
                for interval in intervals where event.start < interval.end && event.end > interval.start {
                    indexEvent(event, start: max(event.start, interval.start), end: min(event.end, interval.end))
                }
            }
        }

        var sortedByDay: [Date: [NotchCalendarEvent]] = [:]
        sortedByDay.reserveCapacity(byDay.count)
        var dots: [Date: [NotchCalendarColor]] = [:]
        dots.reserveCapacity(byDay.count)
        for (day, dayEvents) in byDay {
            let sorted = dayEvents.sorted {
                if $0.allDay != $1.allDay { return $0.allDay }
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.id < $1.id
            }
            sortedByDay[day] = sorted
            var colors: [NotchCalendarColor] = []
            for event in sorted {
                if !colors.contains(event.color) {
                    colors.append(event.color)
                    if colors.count == 3 { break }
                }
            }
            dots[day] = colors
        }
        self.eventsByDay = sortedByDay
        self.dotsByDay = dots
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        if lhs.revision != 0 || rhs.revision != 0 {
            return lhs.revision == rhs.revision && lhs.calendar == rhs.calendar
        }
        return lhs.calendar == rhs.calendar && lhs.events == rhs.events
    }

    func events(on day: Date) -> [NotchCalendarEvent] {
        let start = calendar.startOfDay(for: day)
        if !indexedIntervals.isEmpty && !indexedIntervals.contains(where: { $0.start <= start && start < $0.end }) {
            return NotchCalendarSupport.events(events, on: day, calendar: calendar)
        }
        return eventsByDay[start] ?? []
    }

    func dots(on day: Date) -> [NotchCalendarColor] {
        let start = calendar.startOfDay(for: day)
        if !indexedIntervals.isEmpty && !indexedIntervals.contains(where: { $0.start <= start && start < $0.end }) {
            let dayEvents = NotchCalendarSupport.events(events, on: day, calendar: calendar)
            var colors: [NotchCalendarColor] = []
            for event in dayEvents {
                if !colors.contains(event.color) {
                    colors.append(event.color)
                    if colors.count == 3 { break }
                }
            }
            return colors
        }
        return dotsByDay[start] ?? []
    }

    func nextEvent(after now: Date) -> NotchCalendarEvent? {
        events.first { !$0.allDay && $0.end > now }
    }
}

enum NotchCalendarSupport {
    /// How long before its end the event under way counts down.
    static let timeLeftLeadTime: TimeInterval = 60 * 60

    /// Minutes before a start the countdown appears; the settings menu
    /// offers the presets, and any stored value is held to the range.
    static let defaultCountdownLeadMinutes = 60
    static let countdownLeadPresets = [15, 30, 60, 120]
    static let countdownLeadRange = 5...240

    static func countdownLeadMinutes(_ minutes: Int) -> Int {
        min(countdownLeadRange.upperBound, max(countdownLeadRange.lowerBound, minutes))
    }

    static func countdownLeadTime(in defaults: UserDefaults = .standard) -> TimeInterval {
        let stored = defaults.object(forKey: DefaultsKey.notchCalendarCountdownLead) as? Int
        return TimeInterval(countdownLeadMinutes(stored ?? defaultCountdownLeadMinutes) * 60)
    }

    static func monthDays(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        let offset = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        guard let start = calendar.date(byAdding: .day, value: -offset, to: month.start) else { return [] }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// The seven days around `date`, from the calendar's first weekday. Every
    /// week lies inside the 42-day grid `monthDays` reads for any of its days.
    static func weekDays(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let offset = (calendar.component(.weekday, from: day) - calendar.firstWeekday + 7) % 7
        guard let start = calendar.date(byAdding: .day, value: -offset, to: day) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    static func readInterval(month: Date?, now: Date, calendar: Calendar = .current) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: today) ?? now
        if let month {
            let days = monthDays(containing: month, calendar: calendar)
            if let first = days.first, let last = days.last,
               let end = calendar.date(byAdding: .day, value: 1, to: last) {
                return DateInterval(start: first, end: calendar.isDate(month, equalTo: now, toGranularity: .month)
                                    ? max(end, weekEnd) : end)
            }
        }
        return DateInterval(start: today, end: weekEnd)
    }

    static func needsCurrentRead(visible: DateInterval, current: DateInterval,
                                 countdownEnabled: Bool) -> Bool {
        countdownEnabled && (visible.start > current.start || visible.end < current.end)
    }

    /// End dates are exclusive, including all-day events and midnight boundaries.
    static func events(_ events: [NotchCalendarEvent], on day: Date,
                       calendar: Calendar = .current) -> [NotchCalendarEvent] {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return [] }
        return events.filter { $0.start < interval.end && $0.end > interval.start }.sorted {
            if $0.allDay != $1.allDay { return $0.allDay }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.id < $1.id
        }
    }

    static func requestFailed(status: EKAuthorizationStatus, hasError: Bool) -> Bool {
        hasError || ![.fullAccess, .denied, .restricted].contains(status)
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        NotchSupport.isEnabled(in: defaults)
            && AppFeature.notchCalendar.isAvailable(in: defaults)
            && defaults.bool(forKey: DefaultsKey.notchCalendarEnabled)
            && NotchSupport.modules(in: defaults).contains(.calendar)
    }

    static func showsCountdown(in defaults: UserDefaults = .standard) -> Bool {
        showsCountdown(chosen: false, in: defaults)
    }

    /// An event chosen from its menu counts down even while the countdown
    /// for every event is off.
    static func showsCountdown(chosen: Bool, in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && (chosen || defaults.bool(forKey: DefaultsKey.notchCalendarCountdown))
    }

    static func showsTimeLeft(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchCalendarTimeLeft)
    }

    static func hidesSeconds(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.notchCalendarHideSeconds)
    }

    /// The number beside a row of the month grid. Rows start on the calendar's
    /// first weekday, so the same calendar numbers them: every day of a row
    /// then shares one number, where ISO weeks would straddle two rows on a
    /// Mac whose week starts on Sunday.
    static func weekNumber(of date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.weekOfYear, from: date)
    }

    /// What VoiceOver reads for that number, since no day's label names its week.
    static func weekNumberLabel(of date: Date, text: NotchCalendarStrings, calendar: Calendar = .current) -> String {
        String(format: text.weekNumber, weekNumber(of: date, calendar: calendar))
    }

    static func startsWeek(_ date: Date, calendar: Calendar = .current) -> Bool {
        calendar.component(.weekday, from: date) == calendar.firstWeekday
    }

    /// Names the event a countdown was chosen for across refreshes, edits and
    /// relaunches: the event itself or, in a series, one occurrence by the
    /// date it first fell on, which moving that occurrence leaves unchanged.
    static func countdownKey(identifier: String, occurrence: Date?) -> String {
        guard let occurrence else { return identifier }
        return identifier + "@" + String(occurrence.timeIntervalSinceReferenceDate.rounded())
    }

    static func isChosen(_ event: NotchCalendarEvent, in chosen: Set<String>) -> Bool {
        !event.countdownKey.isEmpty && chosen.contains(event.countdownKey)
    }

    /// Events chosen from their menu in the island, by countdown key, each
    /// with the end it had when last read. Only these identifiers are kept,
    /// never an event's text, and each is forgotten once its event ends.
    static func chosenCountdowns(in defaults: UserDefaults = .standard) -> [String: Date] {
        (defaults.dictionary(forKey: DefaultsKey.notchCalendarChosenCountdowns) ?? [:]).compactMapValues { $0 as? Date }
    }

    static func setCountdown(_ chosen: Bool, for event: NotchCalendarEvent, in defaults: UserDefaults = .standard) {
        guard !event.countdownKey.isEmpty else { return }
        var choices = chosenCountdowns(in: defaults)
        choices[event.countdownKey] = chosen ? event.end : nil
        storeChosenCountdowns(choices, in: defaults)
    }

    static func storeChosenCountdowns(_ choices: [String: Date], in defaults: UserDefaults = .standard) {
        if choices.isEmpty { defaults.removeObject(forKey: DefaultsKey.notchCalendarChosenCountdowns) }
        else { defaults.set(choices, forKey: DefaultsKey.notchCalendarChosenCountdowns) }
    }

    /// The choices after a read: an event read again keeps its current end,
    /// so a moved event stays chosen, and a choice whose event has ended is
    /// forgotten. Nil when nothing changes, so a read writes no preference.
    static func refreshedChoices(_ choices: [String: Date], events: [NotchCalendarEvent],
                                 now: Date) -> [String: Date]? {
        var refreshed = choices
        for event in events where refreshed[event.countdownKey] != nil { refreshed[event.countdownKey] = event.end }
        refreshed = refreshed.filter { $0.value > now }
        return refreshed == choices ? nil : refreshed
    }

    /// Stored as excluded identifiers so a calendar added later starts shown.
    static func excludedCalendars(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: DefaultsKey.notchCalendarExcluded) ?? [])
    }

    static func setCalendar(_ identifier: String, shown: Bool, in defaults: UserDefaults = .standard) {
        var excluded = excludedCalendars(in: defaults)
        if shown { excluded.remove(identifier) } else { excluded.insert(identifier) }
        defaults.set(excluded.sorted(), forKey: DefaultsKey.notchCalendarExcluded)
    }

    /// The calendars to pass to EventKit: nil reads every calendar, including
    /// ones added later. An empty result means read nothing; the caller must
    /// not hand `[]` to EventKit, which treats it like nil.
    static func calendarsToRead<C>(_ calendars: [C], excluded: Set<String>,
                                   identifier: (C) -> String) -> [C]? {
        guard calendars.contains(where: { excluded.contains(identifier($0)) }) else { return nil }
        return calendars.filter { !excluded.contains(identifier($0)) }
    }

    /// Accounts in name order, each with its calendars in name order.
    static func grouped(_ choices: [NotchCalendarChoice]) -> [[NotchCalendarChoice]] {
        Dictionary(grouping: choices, by: \.sourceID).values
            .map { $0.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
            .sorted {
                let order = $0[0].source.localizedStandardCompare($1[0].source)
                return order == .orderedSame ? $0[0].sourceID < $1[0].sourceID : order == .orderedAscending
            }
    }

    static func ordered(_ events: [NotchCalendarEvent]) -> [NotchCalendarEvent] {
        var seen = Set<String>()
        return events.filter {
            $0.start.timeIntervalSinceReferenceDate.isFinite
                && $0.end.timeIntervalSinceReferenceDate.isFinite
                && $0.end > $0.start && seen.insert($0.id).inserted
        }.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.end != $1.end { return $0.end < $1.end }
            return $0.id < $1.id
        }
    }

    static func upcoming(_ events: [NotchCalendarEvent], now: Date) -> [NotchCalendarEvent] {
        ordered(events).filter { $0.end > now }
    }

    static func next(_ events: [NotchCalendarEvent], now: Date) -> NotchCalendarEvent? {
        upcoming(events, now: now).first { !$0.allDay }
    }

    /// The compact island counts down to the nearer of the moments it follows:
    /// a timed event's start, with the countdown on or for an event chosen
    /// from its menu, and, with time left on, the end of one in progress. A
    /// start that coincides with an end leaves the event under way. Starts
    /// show within `leadTime`; see `NotchCalendarCountdown.isShown`.
    static func countdown(_ events: [NotchCalendarEvent], now: Date, starts: Bool, ends: Bool,
                          chosen: Set<String> = [], leadTime: TimeInterval) -> NotchCalendarCountdown? {
        ordered(events).filter { !$0.allDay }
            .flatMap { event in
                followedMoments(event, starts: starts, ends: ends, chosen: chosen)
                    .map { NotchCalendarCountdown(event: event, ongoing: $0) }
            }
            .filter { $0.isShown(at: now, leadTime: leadTime) }
            .min { $0.target != $1.target ? $0.target < $1.target : $0.ongoing && !$1.ongoing }
    }

    /// Whether the island follows the event's start (false) and its end (true).
    private static func followedMoments(_ event: NotchCalendarEvent, starts: Bool, ends: Bool,
                                        chosen: Set<String>) -> [Bool] {
        (starts || isChosen(event, in: chosen) ? [false] : []) + (ends ? [true] : [])
    }

    /// The Controls tile names the next start at any distance within the
    /// week read, not only in the countdown's lead time. An appointment already
    /// in progress is known; the one after it is what comes next. The month
    /// grid can load weeks further ahead, where a weekday alone would read as
    /// this week's, so the tile stops at the week.
    static func tileEvent(_ events: [NotchCalendarEvent], now: Date,
                          calendar: Calendar = .current) -> NotchCalendarEvent? {
        let week = readInterval(month: nil, now: now, calendar: calendar)
        return ordered(events).first { !$0.allDay && $0.start > now && $0.start < week.end }
    }

    /// A start later today reads as its time; a later day adds its weekday.
    static func tileStartText(_ start: Date, now: Date, locale: Locale, calendar: Calendar = .current) -> String {
        var style = calendar.isDate(start, inSameDayAs: now)
            ? Date.FormatStyle.dateTime.hour().minute()
            : Date.FormatStyle.dateTime.weekday(.abbreviated).hour().minute()
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return start.formatted(style)
    }

    /// When the window before each moment followed opens and closes: the lead
    /// time before a start, the hour before an end, which opens no earlier
    /// than its event's start.
    static func countdownTransition(_ events: [NotchCalendarEvent], now: Date, starts: Bool, ends: Bool,
                                    chosen: Set<String> = [], leadTime: TimeInterval) -> Date? {
        ordered(events).filter { !$0.allDay }
            .flatMap { event in
                followedMoments(event, starts: starts, ends: ends, chosen: chosen).flatMap { ongoing in
                    ongoing ? [max(event.start, event.end.addingTimeInterval(-timeLeftLeadTime)), event.end]
                        : [event.start.addingTimeInterval(-leadTime), event.start]
                }
            }
            .filter { $0 > now }.min()
    }

    static let stripDotWidth: CGFloat = 6
    static let stripTitleSpacing: CGFloat = 5
    static let stripClockSpacing: CGFloat = 4
    /// The left wing stacks the title over its time in two short lines.
    static let stripStackedTitleSize: CGFloat = 10.5
    static let stripStackedTimeSize: CGFloat = 9

    /// The bare start or end time under the title on the left wing.
    static func stackedTimeText(_ countdown: NotchCalendarCountdown, locale: Locale) -> String {
        countdown.target.formatted(.dateTime.hour().minute().locale(locale))
    }

    /// Alone beside a camera, the right wing holds only the time left, so it
    /// is as wide as the clock it shows ("46m" or "46:01"), measured by the
    /// reading's shape so counting down within one shape never resizes it.
    static func clockWing(in geometry: NotchGeometry, reading: String) -> CGFloat {
        let wing = geometry.compactActivityWingWidth
        let clock = (NotchAgentSupport.readingShape(reading) as NSString).size(withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        ]).width.rounded(.up)
        return min(wing, geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0) + clock + 2)
    }

    /// The clock the strip shows now, which the right wing is sized to.
    static func currentReading(_ countdown: NotchCalendarCountdown, now: Date = Date()) -> String {
        countdownText(until: countdown.target, now: now, hideSeconds: hidesSeconds())
    }

    /// Reserve one clock shape for the selected lead, including restored
    /// values, so counting through 100 minutes does not resize the island.
    static func countdownShape(leadTime: TimeInterval) -> String {
        let minutes = leadTime.isFinite
            ? min(Double(countdownLeadRange.upperBound), max(60, ceil(leadTime / 60))) : 60
        return String(repeating: "0", count: max(2, String(Int(minutes)).count)) + ":00"
    }

    /// The time beside the countdown clock in the closed island: when the
    /// event starts or, while it is happening, when it ends.
    static func timeText(_ countdown: NotchCalendarCountdown, locale: Locale) -> String {
        (countdown.ongoing ? "→\u{2009}" : "·\u{2009}")
            + countdown.target.formatted(.dateTime.hour().minute().locale(locale))
    }

    static func countdownText(until start: Date, now: Date, hideSeconds: Bool = false) -> String {
        let seconds = max(0, Int(ceil(start.timeIntervalSince(now))))
        if hideSeconds {
            let minutes = seconds == 0 ? 0 : max(1, Int(ceil(Double(seconds) / 60)))
            if minutes >= 60 {
                let hours = minutes / 60
                let rem = minutes % 60
                return rem == 0 ? "\(hours)h" : "\(hours)h \(rem)m"
            }
            return "\(minutes)m"
        }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func countdownAccessibilityText(until start: Date, now: Date, locale: Locale, hideSeconds: Bool = false) -> String {
        let seconds = max(0, ceil(start.timeIntervalSince(now)))
        if hideSeconds {
            let minutes = seconds == 0 ? 0 : max(1, Int(ceil(seconds / 60)))
            return Duration.seconds(Double(minutes * 60)).formatted(.units(
                allowed: [.hours, .minutes], width: .wide,
                fractionalPart: .hide(rounded: .down)).locale(locale))
        }
        return Duration.seconds(seconds).formatted(.units(
            allowed: [.minutes, .seconds], width: .wide,
            fractionalPart: .hide(rounded: .down)).locale(locale))
    }

    /// The link Calendar resolves to one appointment. A series shares one
    /// identifier across its occurrences, so the clicked start (UTC, or the
    /// local day for all-day events) picks the right one.
    static func eventURL(_ event: NotchCalendarEvent, calendar: Calendar = .current) -> URL? {
        guard !event.calendarItemIdentifier.isEmpty,
              let identifier = event.calendarItemIdentifier
                .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        var path = "ical://ekevent/"
        if event.recurring {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = event.allDay ? calendar.timeZone : TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            path += formatter.string(from: event.start) + "/"
        }
        return URL(string: path + identifier + "?method=show&options=more")
    }

    /// Services whose links join a call. Only a secure link to one of them
    /// becomes the card's Join button, so no other link in an invitation
    /// opens from the island.
    static let meetingHosts = ["zoom.us", "zoom.com", "zoomgov.com", "meet.google.com", "teams.microsoft.com",
                               "teams.live.com", "webex.com", "whereby.com", "meet.jit.si", "facetime.apple.com",
                               "chime.aws", "meet.goto.com", "gotomeeting.com", "around.co", "bluejeans.com"]
    /// An invitation's notes can be long; links to a call sit near the top.
    static let meetingScanLimit = 16_384

    static func isMeetingURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(),
              url.path.count > 1 else { return false }
        return meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// The call an event joins: its own link first, then the first call link
    /// in its location and then in its notes.
    static func meetingURL(url: URL?, location: String, notes: String?) -> URL? {
        if let url, isMeetingURL(url) { return url }
        for text in [location, notes ?? ""] where !text.isEmpty {
            let scanned = String(text.prefix(meetingScanLimit))
            guard scanned.range(of: "https://", options: .caseInsensitive) != nil else { continue }
            let range = NSRange(scanned.startIndex..., in: scanned)
            let found = linkDetector?.matches(in: scanned, range: range).lazy
                .compactMap(\.url).first(where: isMeetingURL)
            if let found { return found }
        }
        return nil
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// A call's link as the card reads it: where it goes, without the scheme,
    /// a leading www or the query that carries its passcode.
    static func meetingLabel(_ url: URL) -> String {
        var host = url.host ?? ""
        if host.lowercased().hasPrefix("www.") { host.removeFirst(4) }
        let path = url.path == "/" ? "" : url.path
        return host + path
    }

    /// Whether a location only repeats the call's link, so the card names the
    /// call instead of a place.
    static func locationIsMeeting(_ location: String, meeting: URL?) -> Bool {
        guard let meeting else { return false }
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == meeting.absoluteString
            || URL(string: trimmed).map(isMeetingURL) == true
    }

    /// The page's arrow keys: left and right a day, up and down a week.
    static func keyStep(keyCode: UInt16) -> Int? {
        switch keyCode {
        case 123: return -1
        case 124: return 1
        case 125: return 7
        case 126: return -7
        default: return nil
        }
    }

    static func nextRefresh(_ events: [NotchCalendarEvent], now: Date,
                            calendar: Calendar = .current) -> Date {
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(900)
        return (upcoming(events, now: now).flatMap { [$0.start, $0.end] } + [midnight, now.addingTimeInterval(900)])
            .filter { $0 > now }.min() ?? now.addingTimeInterval(900)
    }
}
