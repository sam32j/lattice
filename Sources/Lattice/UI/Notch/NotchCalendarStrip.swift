// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The next timed event, or the one under way, stays readable beside the
/// camera and moves below a physical notch when the menu bar cannot spare
/// two useful wings. A camera capsule is too narrow for that row, so there
/// the event waits for room. Paired with another activity, that activity's mark
/// takes the title's side and the event keeps its dot and clock.
struct NotchCalendarStrip: View {
    @ObservedObject var service: NotchService
    /// Where the island draws it: its own strip as of the last update, or
    /// another display's when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchCalendarHideSeconds) private var hideSeconds = false

    private var geometry: NotchGeometry { displayGeometry ?? service.compactActivityGeometry }
    private var text: NotchCalendarStrings { FeatureStrings.notchCalendar(l10n.language) }
    private var usesFullRow: Bool { geometry.compactActivityUsesFooter || geometry.compactActivityWingWidth == 0 }
    /// Without wings or a row below, all that is left is the camera itself.
    private var behindCamera: Bool {
        geometry.isNotched && !geometry.compactActivityUsesFooter && geometry.compactActivityWingWidth == 0
    }

    var body: some View {
        // An event ending moves the countdown on, or clears it, before the
        // strip has left.
        NotchStripHold(calendar.countdown, shows: service.compactActivity == .calendar) { content($0) }
    }

    @ViewBuilder private func content(_ countdown: NotchCalendarCountdown?) -> some View {
        if let countdown {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let displayTitle = Self.displayTitle(countdown.event, untitled: text.untitled)
                let remaining = NotchCalendarSupport.countdownText(until: countdown.target, now: context.date,
                                                                   hideSeconds: hideSeconds)
                Group {
                    if let companion = service.compactCompanion, geometry.compactActivityWingWidth > 0 {
                        paired(countdown, companion: companion, title: displayTitle, remaining: remaining,
                               now: context.date)
                    } else {
                        Group {
                            if behindCamera {
                                Color.clear
                            } else if usesFullRow {
                                fullRow(countdown, title: displayTitle, remaining: remaining)
                            } else {
                                wings(countdown, title: displayTitle, remaining: remaining)
                            }
                        }
                        .frame(width: geometry.compactActivitySize.width - geometry.compactActivityHorizontalPadding * 2,
                               height: geometry.compactActivityContentHeight)
                        .background {
                            // Blank space around the event opens the island's usual page.
                            Button { service.openDefault() } label: { Color.clear.contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                        }
                        .contentShape(Rectangle())
                        .modifier(countdownAccessibility(countdown, title: displayTitle, now: context.date))
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, geometry.compactActivityHorizontalPadding)
                .padding(.top, geometry.compactActivityTopPadding)
            }
            .accessibilityIdentifier("notch.calendarCountdown")
        }
    }

    private func countdownAccessibility(_ countdown: NotchCalendarCountdown, title: String,
                                        now: Date) -> NotchCountdownAccessibility {
        NotchCountdownAccessibility(label: "\(countdown.ongoing ? text.ongoing : text.next): \(title)",
                                    value: NotchCalendarSupport.countdownAccessibilityText(
                                        until: countdown.target, now: now, locale: l10n.language.formattingLocale(),
                                        hideSeconds: hideSeconds),
                                    hint: FeatureStrings.notch(l10n.language).open, help: title,
                                    openEvent: { service.openCountdownEvent() },
                                    openDefault: { service.openDefault() })
    }

    private func fullRow(_ countdown: NotchCalendarCountdown, title: String, remaining: String) -> some View {
        // The row below the camera ends in the island's deep lower corners;
        // a fixed margin left the dot and the clock on their curve.
        HStack(spacing: 6) {
            Button { service.openCountdownEvent() } label: { Self.dot(countdown.event) }.buttonStyle(.plain)
            Button { service.openCountdownEvent() } label: {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1).truncationMode(.tail)
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
            Button { service.openCountdownEvent() } label: {
                Self.clock(remaining, ongoing: countdown.ongoing)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, rowInset)
    }

    private var rowInset: CGFloat { max(10, geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0)) }

    /// The title, led by the event's dot, stacks over its start or end time
    /// on the left wing, flush against the camera; the right wing hugs the
    /// time left.
    private func wings(_ countdown: NotchCalendarCountdown, title: String, remaining: String) -> some View {
        let inset = geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0)
        let clockWing = geometry.floats ? geometry.compactActivityWingWidth
            : NotchCalendarSupport.clockWing(in: geometry, reading: remaining)
        return HStack(spacing: 0) {
            // The event itself opens Calendar at it; the blank around it
            // opens the island as usual.
            Button { service.openCountdownEvent() } label: {
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(spacing: NotchCalendarSupport.stripTitleSpacing) {
                        Self.dot(countdown.event)
                        Text(title)
                            .font(.system(size: NotchCalendarSupport.stripStackedTitleSize, weight: .semibold))
                            .lineLimit(1).truncationMode(.tail)
                    }
                    Text(NotchCalendarSupport.stackedTimeText(countdown, locale: l10n.language.formattingLocale()))
                        .font(.system(size: NotchCalendarSupport.stripStackedTimeSize, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(countdown.ongoing ? Color.mint.opacity(0.7) : .white.opacity(0.55))
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, inset)
            .frame(width: geometry.compactActivityWingWidth, alignment: .trailing)
            .clipped()
            // Under the camera, as the music strip does: the island's own
            // page, never the event.
            Button { service.openDefault() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .frame(width: geometry.compactActivityCameraGap, height: geometry.compactActivityContentHeight)
            Button { service.openCountdownEvent() } label: {
                Self.clock(remaining, ongoing: countdown.ongoing)
            }
            .buttonStyle(.plain)
            .padding(.trailing, inset)
            .frame(width: clockWing, height: geometry.compactActivityContentHeight, alignment: .leading)
        }
        // The camera gap stays over the camera; the narrower right wing
        // leaves the island's trailing side snug to the clock.
        .frame(maxWidth: .infinity, alignment: .leading)
        // "1h 5m" becoming "59m", or "10:00" becoming "9:59", changes the
        // clock's shape: the island follows it to the new width.
        .onChange(of: NotchAgentSupport.readingShape(remaining)) { _, _ in service.refreshPresentation() }
    }

    /// Both sides sit at the ends, as a timer's pair does, and each opens
    /// its own page. Below a crowded notch the row splits the same way.
    private func paired(_ countdown: NotchCalendarCountdown, companion: NotchCompactActivity, title: String,
                        remaining: String, now: Date) -> some View {
        let footer = geometry.compactActivityUsesFooter
        let markInset = NotchCompanionMark.inset(companion, geometry: geometry)
        return HStack(spacing: 0) {
            Button { service.openActivity(companion.module) } label: {
                Group {
                    if geometry.compactActivityWingWidth >= 28 {
                        NotchCompanionMark(companion: companion, geometry: geometry)
                    }
                }
            }
            .padding(.leading, footer ? max(rowInset, markInset) : markInset)
            .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                   alignment: .leading)
            .accessibilityLabel(NotchCompanionMark.label(companion, language: l10n.language))
            .accessibilityHint(FeatureStrings.notch(l10n.language).open)
            Button { service.openDefault() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .frame(width: geometry.compactActivityCameraGap, height: geometry.compactActivityContentHeight)
            Button { service.openCountdownEvent() } label: {
                Self.clockMark(countdown, remaining: remaining)
            }
            .padding(.trailing, footer ? rowInset : geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0))
            .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                   alignment: .trailing)
            .modifier(countdownAccessibility(countdown, title: title, now: now))
        }
        // Blank space opens the island's usual page; only what is drawn
        // opens its own.
        .background {
            Button { service.openDefault() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
        }
    }

    static func displayTitle(_ event: NotchCalendarEvent, untitled: String) -> String {
        let title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? untitled : title
    }

    /// The event's dot and its clock, as the island draws them beside another activity.
    static func clockMark(_ countdown: NotchCalendarCountdown, remaining: String) -> some View {
        HStack(spacing: NotchCalendarSupport.stripClockSpacing) {
            dot(countdown.event)
            clock(remaining, ongoing: countdown.ongoing)
        }
    }

    private static func dot(_ event: NotchCalendarEvent) -> some View {
        Circle().fill(event.color.color).frame(width: NotchCalendarSupport.stripDotWidth,
                                               height: NotchCalendarSupport.stripDotWidth)
            .overlay { Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }

    /// Time left in an event under way takes the agenda's "happening now"
    /// color, so it never reads as a wait for the next one.
    private static func clock(_ remaining: String, ongoing: Bool) -> some View {
        Text(remaining)
            .font(.system(size: 13, weight: .medium)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(ongoing ? Color.mint : Color.white)
            .modifier(NotchRollingDigits(value: remaining, countsDown: true, everySecond: false))
    }
}

/// One control for the event: what it is, the time left and where it leads.
private struct NotchCountdownAccessibility: ViewModifier {
    let label: String
    let value: String
    let hint: String
    let help: String
    let openEvent: () -> Void
    let openDefault: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityHint(hint)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(help)) { openEvent() }
            .accessibilityAction(named: Text(hint)) { openDefault() }
    }
}
