// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Today's red and the selection's white, shared by the strip and the grid.
private enum NotchCalendarDayStyle {
    static let today = Color(red: 1, green: 0.353, blue: 0.373)

    static func dots(_ events: [NotchCalendarEvent]) -> [NotchCalendarColor] {
        events.reduce(into: [NotchCalendarColor]()) { result, event in
            if result.count < 3 && !result.contains(event.color) { result.append(event.color) }
        }
    }

    /// The day's own colors, at most three, under its number.
    static func dotRow(_ colors: [NotchCalendarColor], size: CGFloat) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                Circle().fill(color.color).frame(width: size, height: size)
            }
        }
        .frame(height: size)
        .accessibilityHidden(true)
    }

    static func numberColor(isToday: Bool, selected: Bool, dimmed: Bool) -> Color {
        if selected { return isToday ? .white : .black }
        if isToday { return today }
        return .white.opacity(dimmed ? 0.35 : 1)
    }

    /// One size for a day's number in the strip and the grid, so opening
    /// the month changes nothing but the layout.
    static let digitSize: CGFloat = 13

    static func fill(isToday: Bool, selected: Bool) -> Color {
        selected ? (isToday ? today : Color(white: 0.95)) : .clear
    }

    /// The chosen day's circle. Choosing another day fades it out where it
    /// was and grows it in at the new day, so it never crosses other numbers.
    @ViewBuilder
    static func selection(isToday: Bool, chosen: Bool) -> some View {
        if chosen {
            Circle().fill(fill(isToday: isToday, selected: true))
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
    }
}

/// The pages around the one in view, laid along the row by their number:
/// a week or a month counted from a fixed start. A slide animates where
/// they rest, so pages keep their identity as they pass and a slide
/// overtaken by another carries on from where the pages are. A swipe moves
/// the position under the pointer. Only the pages in sight are built.
struct NotchCalendarPager<Page: View>: View, Animatable {
    /// The page number at rest in the middle, fractional while sliding.
    var position: Double
    /// The margin each page keeps at its sides, where a page on the move
    /// fades out rather than meeting a hard edge.
    var inset: CGFloat = 0
    /// A page by its number.
    @ViewBuilder let page: (Int) -> Page

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let lower = Int(position.rounded(.down)) - 1
            let upper = Int(position.rounded(.up)) + 1
            ZStack(alignment: .topLeading) {
                ForEach(lower...upper, id: \.self) { number in
                    let distance = Double(number) - position
                    page(number)
                        .padding(.horizontal, inset)
                        .frame(width: width, height: proxy.size.height)
                        .offset(x: CGFloat(distance) * width)
                        .allowsHitTesting(abs(distance) < 0.5)
                        .accessibilityHidden(abs(distance) >= 0.5)
                }
            }
            .frame(width: width, height: proxy.size.height, alignment: .topLeading)
        }
    }
}

/// The pager's sides fade over its inset, fixed to the row while the pages
/// move under them.
struct NotchCalendarPagerEdges: ViewModifier {
    let inset: CGFloat

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { proxy in
                let fade = min(0.5, inset / max(1, proxy.size.width))
                LinearGradient(stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: fade),
                    .init(color: .black, location: 1 - fade), .init(color: .clear, location: 1)
                ], startPoint: .leading, endPoint: .trailing)
            }
        }
        .clipped()
    }
}

/// The month grid unrolling from its top edge: it stays where it is and is
/// uncovered from the seam down behind a soft edge, so nothing in it moves
/// and no row is cut by a hard line on the way.
struct NotchCalendarReveal: ViewModifier, Animatable {
    var shown: Double
    /// How tall the soft edge is.
    var feather: CGFloat = 22
    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }
    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { proxy in
                let height = max(1, proxy.size.height)
                let edge = CGFloat(shown) * (height + feather)
                let solid = min(1, max(0, (edge - feather) / height))
                let clear = min(1, max(solid, edge / height))
                LinearGradient(stops: [
                    .init(color: .black, location: 0), .init(color: .black, location: solid),
                    .init(color: .clear, location: clear), .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// One week as a row of days: the weekday's letter, the day's number in a
/// circle and its events as dots. The month, the arrows and Today are in
/// the row above.
struct NotchCalendarWeekStrip: View {
    let selected: Date
    let now: Date
    let events: [NotchCalendarEvent]
    let text: NotchCalendarStrings
    let select: (Date) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            ForEach(NotchCalendarSupport.weekDays(containing: selected), id: \.self) { date in
                dayButton(date)
            }
        }
        .frame(height: NotchLayout.calendarStripHeight)
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(selected, format: .dateTime.month(.wide).year()))
    }

    private var weekdaySymbols: [String] {
        var calendar = Calendar.current
        calendar.locale = locale
        return calendar.veryShortStandaloneWeekdaySymbols
    }

    private func dayButton(_ date: Date) -> some View {
        let calendar = Calendar.current
        let isToday = calendar.isDate(date, inSameDayAs: now)
        let chosen = calendar.isDate(date, inSameDayAs: selected)
        let dayEvents = NotchCalendarSupport.events(events, on: date)
        return Button { select(date) } label: {
            VStack(spacing: 3) {
                Text(weekdaySymbols[calendar.component(.weekday, from: date) - 1])
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                // The number alone: a formatted day carries the language's suffix,
                // as 28日 or 28일, which the circle cuts off.
                Text(calendar.component(.day, from: date), format: .number)
                    .font(.system(size: NotchCalendarDayStyle.digitSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(NotchCalendarDayStyle.numberColor(isToday: isToday, selected: chosen, dimmed: false))
                    .frame(width: 30, height: 30)
                    .background {
                        NotchCalendarDayStyle.selection(isToday: isToday, chosen: chosen)
                    }
                NotchCalendarDayStyle.dotRow(NotchCalendarDayStyle.dots(dayEvents), size: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: NotchLayout.calendarStripHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12, lifts: false))
        .help(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale)))
        .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).day().month(.wide).year()))
        .accessibilityValue([isToday ? text.today : "", dayEvents.isEmpty ? "" : text.hasEvents]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The month in the strip's place: the weekday line, then six rows sharing
/// the height it is given. Days outside the month stay, dimmed, so every
/// row is a whole week.
struct NotchCalendarMonthGrid: View {
    let month: Date
    let selected: Date
    let now: Date
    let height: CGFloat
    let events: [NotchCalendarEvent]
    let text: NotchCalendarStrings
    let select: (Date) -> Void
    @Environment(\.locale) private var locale
    @AppStorage(DefaultsKey.notchCalendarWeekNumbers) private var weekNumbers = false
    private var columns: [GridItem] { NotchCalendarWeekNumber.columns(numbered: weekNumbers) }

    private var rowHeight: CGFloat { NotchLayout.calendarMonthRowHeight(height: height) }
    private var circle: CGFloat { min(26, rowHeight - 4) }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 0) {
            if weekNumbers {
                Color.clear.frame(height: NotchLayout.calendarMonthWeekdayHeight).accessibilityHidden(true)
            }
            ForEach(0..<7, id: \.self) { column in
                let index = (Calendar.current.firstWeekday - 1 + column) % 7
                Text(weekdaySymbols[index])
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity).frame(height: NotchLayout.calendarMonthWeekdayHeight)
                    .accessibilityHidden(true)
            }
            ForEach(NotchCalendarSupport.monthDays(containing: month), id: \.self) { date in
                if weekNumbers, NotchCalendarSupport.startsWeek(date) {
                    NotchCalendarWeekNumber(date: date, text: text, digit: circle, spacing: 1, height: rowHeight)
                }
                dayButton(date)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .top)
        .frame(height: height, alignment: .top)
    }

    private var weekdaySymbols: [String] {
        var calendar = Calendar.current
        calendar.locale = locale
        return calendar.veryShortStandaloneWeekdaySymbols
    }

    private func dayButton(_ date: Date) -> some View {
        let calendar = Calendar.current
        let isToday = calendar.isDate(date, inSameDayAs: now)
        let chosen = calendar.isDate(date, inSameDayAs: selected)
        let inMonth = calendar.isDate(date, equalTo: month, toGranularity: .month)
        let dayEvents = NotchCalendarSupport.events(events, on: date)
        return Button { select(date) } label: {
            NotchCalendarMonthDay(circle: circle, height: rowHeight, chosen: chosen && inMonth) {
                Text(calendar.component(.day, from: date), format: .number)
                    .font(.system(size: min(NotchCalendarDayStyle.digitSize, circle * 0.6), weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(NotchCalendarDayStyle.numberColor(isToday: isToday, selected: chosen && inMonth,
                                                                       dimmed: !inMonth))
            } selection: {
                NotchCalendarDayStyle.selection(isToday: isToday, chosen: chosen && inMonth)
            } dots: {
                NotchCalendarDayStyle.dotRow(NotchCalendarDayStyle.dots(dayEvents), size: 3)
            }
        }
        .buttonStyle(NotchButtonStyle(lifts: false, highlights: false))
        .help(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale)))
        .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).day().month(.wide).year()))
        .accessibilityValue([isToday ? text.today : "", dayEvents.isEmpty ? "" : text.hasEvents]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A day of the month grid. The pointer lights a circle behind the number,
/// the shape the chosen day wears, where the strip's wider cells take a
/// rounded square.
private struct NotchCalendarMonthDay<Number: View, Selection: View, Dots: View>: View {
    let circle: CGFloat
    let height: CGFloat
    let chosen: Bool
    @ViewBuilder let number: Number
    @ViewBuilder let selection: Selection
    @ViewBuilder let dots: Dots
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 1) {
            number
                .frame(width: circle, height: circle)
                .background {
                    ZStack {
                        Circle().fill(.white.opacity(hovered && !chosen ? 0.12 : 0))
                        selection
                    }
                }
            dots
        }
        .frame(maxWidth: .infinity).frame(height: height)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovered)
    }
}

/// The number of the week a row of the month grid holds, in a narrow column
/// ahead of its days. It is laid out like a day, above the room a day keeps
/// for its event dots, so both sit on one line. No day's label names its
/// week, so VoiceOver reads the number as a week ahead of the row's days.
struct NotchCalendarWeekNumber: View {
    static let width: CGFloat = 18
    let date: Date
    let text: NotchCalendarStrings
    let digit: CGFloat
    let spacing: CGFloat
    let height: CGFloat

    static func columns(numbered: Bool) -> [GridItem] {
        (numbered ? [GridItem(.fixed(width), spacing: 0)] : [])
            + Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
    }

    var body: some View {
        VStack(spacing: spacing) {
            Text(NotchCalendarSupport.weekNumber(of: date), format: .number)
                .font(.system(size: 9, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
                .frame(height: digit)
                .accessibilityLabel(NotchCalendarSupport.weekNumberLabel(of: date, text: text))
            Color.clear.frame(height: 3)
        }
        .frame(width: Self.width, height: height)
    }
}

/// The strip and the grid are rebuilt only when what they show changes, not
/// on every frame of a slide; their actions read the page's state when used.
extension NotchCalendarWeekStrip: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selected == rhs.selected && lhs.now == rhs.now && lhs.events == rhs.events && lhs.text == rhs.text
    }
}

extension NotchCalendarMonthGrid: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.month == rhs.month && lhs.selected == rhs.selected && lhs.now == rhs.now && lhs.height == rhs.height
            && lhs.events == rhs.events && lhs.text == rhs.text
    }
}
