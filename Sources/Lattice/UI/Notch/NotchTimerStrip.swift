// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The clock keeps the right of the camera. The left shows the timer's mark,
/// or its explicitly chosen companion: a download, working agents, the next
/// event's clock or the music playing, each opening its own page. The wings
/// are as wide as the wider side needs, and both sit at the ends, where the
/// island shows.
struct NotchTimerStrip: View {
    @ObservedObject var service: NotchService
    /// Where the island draws it: its own strip as of the last update, or
    /// another display's when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var timer = NotchTimerService.shared
    // The companion's label reads these.
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    private var geometry: NotchGeometry { displayGeometry ?? service.compactActivityGeometry }
    private var companion: NotchCompactActivity? { service.compactCompanion }
    private var iconSize: CGFloat { NotchTimerSupport.stripIconSize(height: geometry.compactActivityContentHeight) }
    private var textSize: CGFloat { NotchTimerSupport.stripTextSize(height: geometry.compactActivityContentHeight) }
    private var iconInset: CGFloat {
        guard !geometry.compactActivityUsesFooter else { return 0 }
        if let companion { return NotchCompanionMark.inset(companion, geometry: geometry) }
        return geometry.compactActivityEdgeInset(boxHeight: iconSize, radius: iconSize / 2)
    }
    private var textInset: CGFloat {
        guard !geometry.compactActivityUsesFooter else { return 0 }
        // Digits carry no descenders, so their ink is about the cap height.
        return geometry.compactActivityEdgeInset(boxHeight: textSize * 0.72, radius: 0)
    }


    private var timerTint: Color {
        let session = timer.session

        guard session.mode == .pomodoro else {
            return .orange
        }

        if session.completed {
            return .green
        }

        switch session.phase {
        case .shortBreak:
            return .blue

        case .longBreak:
            return .green

        default:
            return .orange
        }
    }

    private var timerSymbol: String {
        let session = timer.session

        if session.completed {
            return "checkmark.circle"
        }

        if session.isPaused {
            return "pause.circle"
        }

        if session.mode == .pomodoro {
            switch session.phase {
            case .focus:
                return "tachometer"

            case .shortBreak, .longBreak:
                return "cup.and.saucer"

            default:
                break
            }
        }

        return session.countsUp ? "stopwatch" : "timer"
    }




    var body: some View {
        HStack(spacing: 0) {
            Button {
                if companion == .calendar { service.openCountdownEvent() }
                else { service.openActivity(companion?.module ?? .timer) }
            } label: {
                Group {
                    if geometry.compactActivityWingWidth >= 28 {
                        if let companion {
                            NotchCompanionMark(companion: companion, geometry: geometry)
                        } else {
                            Image(systemName: timerSymbol)
                                .font(.system(size: iconSize, weight: .medium))
                                .foregroundStyle(timerTint)
                                // The gauge's arc is open at its lower right,
                                // where only light dots are, so its ink sits
                                // up and left of its frame: centred in the
                                // round end by eye rather than by frame.
                                .offset(x: timerSymbol == "tachometer" ? iconSize * 0.035 : 0,
                                        y: timerSymbol == "tachometer" ? iconSize * 0.05 : 0)
                        }
                    }
                }
            }
            .padding(.leading, iconInset)
            .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                   alignment: .leading)
            .accessibilityLabel(companion.map { NotchCompanionMark.label($0, language: l10n.language) }
                                ?? FeatureStrings.notchActivities(l10n.language).phase(timer.session.phase))
            Button { service.openDefault() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .frame(width: geometry.compactActivityCameraGap, height: geometry.compactActivityContentHeight)
            if timer.session.isRunning {
                TimelineView(.periodic(from: Date(timeIntervalSinceNow: NotchTimerSupport.tickScheduleOffset(
                    for: timer.session, at: timer.now)), by: 1)) { _ in reading }
            } else {
                reading
            }
        }
        .frame(height: geometry.compactActivityContentHeight)
        // Blank space opens the island's usual page; only what is drawn
        // opens its own.
        .background {
            Button { service.openDefault() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
        }
        .padding(.horizontal, geometry.compactActivityHorizontalPadding)
        .padding(.top, geometry.compactActivityTopPadding)
        .buttonStyle(.plain)
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
    }

    private var reading: some View {
        let now = timer.now
        let text = NotchTimerSupport.compactText(for: timer.session, at: now,
                                                 locale: Locale(identifier: l10n.language.rawValue))
        return Button {
            // The reading is the timer's own, so it opens the Timer page as
            // its mark does.
            service.openActivity(.timer)
        } label: {
            Group {
                if geometry.compactActivityWingWidth >= 42 {
                    Text(text)
                        .font(.system(size: textSize, weight: .medium)).monospacedDigit()
                        .foregroundStyle(timerTint)
                        .lineLimit(1).minimumScaleFactor(0.65)
                        // Each digit simply changes, minutes and hours as the seconds do.
                        .contentTransition(.identity)
                        // A reading that gains or loses a character, like
                        // 10m becoming 9m, resizes the wings; the service
                        // measures the same reading.
                        .onChange(of: NotchAgentSupport.readingShape(text)) { _, _ in
                            DispatchQueue.main.async { service.refreshPresentation() }
                        }
                }
            }
        }
        .padding(.trailing, textInset)
        .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
               alignment: .trailing)
        .accessibilityLabel(FeatureStrings.notchActivities(l10n.language).phase(timer.session.phase))
        .accessibilityValue(NotchTimerSupport.clockText(for: timer.session, at: now))
    }
}

/// What shares a strip with a timer or an event, drawn at the strip's left
/// end: a download's progress, the working agents' marks, the event's dot
/// and clock or the playing track's cover.
struct NotchCompanionMark: View {
    let companion: NotchCompactActivity
    let geometry: NotchGeometry
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var calendar = NotchCalendarService.shared

    var body: some View {
        switch companion {
        case .downloads:
            downloadIndicator
        case .agents:
            let working = Self.working
            HStack(spacing: 1) {
                ForEach(working) { NotchAgentGlyph(provider: $0, size: Self.agentMarkSize(working.count, geometry)) }
            }
        case .calendar:
            if let countdown = calendar.countdown {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    NotchCalendarStrip.clockMark(countdown, remaining: NotchCalendarSupport.countdownText(
                        until: countdown.target, now: context.date,
                        hideSeconds: NotchCalendarSupport.hidesSeconds()))
                }
            }
        case .music:
            NotchMusicCover(artwork: music.artwork, side: geometry.compactMusicArtworkSide,
                            radius: geometry.compactMusicArtworkRadius, source: music.playback?.track)
        case .timer:
            NotchTimerCompanionMark()
        case .keepAwake, .watch, .videoDownloader:
            EmptyView()
        }
    }

    static let timerSpacing: CGFloat = NotchCapsuleLayout.companionTimerSpacing

    private var downloadIndicator: some View {
        let fraction = downloads.items.first(where: { $0.active && !$0.completed })?.fraction
        return HStack(spacing: 5) {
            NotchDownloadRing(fraction: fraction, size: 14)
            if geometry.compactActivityWingWidth >= 80, let fraction {
                Text(fraction, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: 10, weight: .medium)).monospacedDigit()
            }
        }
        .lineLimit(1)
        .clipped()
    }

    private static var working: [AgentProvider] {
        let live = AgentUsageService.shared.snapshot.live
        return AgentProvider.allCases.filter { provider in live.contains { $0.provider == provider } }
    }

    private static func agentMarkSize(_ working: Int, _ geometry: NotchGeometry) -> CGFloat {
        NotchTimerSupport.stripAgentMarkSize(height: geometry.compactActivityContentHeight, working: working)
    }

    /// The mark's distance from the strip's end, as far from the curve as
    /// from the strip's top and bottom.
    static func inset(_ companion: NotchCompactActivity, geometry: NotchGeometry) -> CGFloat {
        switch companion {
        case .agents:
            let side = agentMarkSize(working.count, geometry)
            return geometry.compactActivityEdgeInset(boxHeight: side + 4, radius: (side + 4) / 2)
        case .music:
            return geometry.compactMusicArtworkInset
        case .calendar:
            return geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0)
        case .downloads, .timer, .keepAwake, .watch, .videoDownloader:
            let side = min(13, NotchTimerSupport.stripIconSize(height: geometry.compactActivityContentHeight))
            return geometry.compactActivityEdgeInset(boxHeight: side, radius: side / 2)
        }
    }

    static func label(_ companion: NotchCompactActivity, language: AppLanguage) -> String {
        switch companion {
        case .videoDownloader:
            return VideoDownloaderStrings.pageTitle
        case .downloads:
            return FeatureStrings.notchFiles(language).downloadsTitle
        case .agents:
            return working.map(\.displayName).joined(separator: ", ")
        case .calendar:
            let text = FeatureStrings.notchCalendar(language)
            guard let countdown = NotchCalendarService.shared.countdown else { return text.title }
            return "\(countdown.ongoing ? text.ongoing : text.next): "
                + NotchCalendarStrip.displayTitle(countdown.event, untitled: text.untitled)
        case .music:
            let playback = NotchMusicService.shared.playback
            let title = playback?.track.title ?? FeatureStrings.radialMenu(language).mediaNowPlaying
            return [title, playback?.track.artist].compactMap { $0 }.joined(separator: ", ")
        case .timer:
            let timer = NotchTimerService.shared
            return companion.title(language) + ", " + NotchTimerSupport.clockText(for: timer.session, at: timer.now)
        case .keepAwake, .watch:
            return companion.title(language)
        }
    }
}

/// A timer beside an event: its state mark and its reading.
struct NotchTimerCompanionMark: View {
    @ObservedObject private var timer = NotchTimerService.shared

    var body: some View {
        let session = timer.session
        let symbol = session.completed ? "checkmark.circle" : session.isPaused ? "pause.circle" : "timer"
        let tint: Color = session.completed ? .green
            : session.mode == .pomodoro && session.phase != .focus ? .blue : .orange
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: NotchCompanionMark.timerSpacing) {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                Text(NotchTimerSupport.compactText(for: session, at: timer.now,
                                                   locale: Locale(identifier: L10n.shared.language.rawValue)))
                    .font(.system(size: 13, weight: .medium)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(tint)
        }
    }
}
