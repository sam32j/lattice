// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// What the lock screen may show, settled when it appears: preferences cannot
/// change while the Mac is locked, so the views never read them again.
final class NotchLockScreenModel: ObservableObject {
    struct Gates: Equatable {
        var music = false
        var timer = false
        var agents = false
        var downloads = false
        var countdown = false
        var timeLeft = false
        var lyrics = false
        var queue = false
    }
    /// What the full-screen player shows beside its cover.
    enum Panel { case queue, lyrics }

    @Published var gates = Gates()
    /// Kept for the whole time the Mac stays locked, across the display
    /// sleeping and waking, and cleared once it unlocks.
    @Published var playedWhileLocked = false
    @Published var padlockOpen = false
    @Published var islandRevealed = false
    /// The player over the whole screen, kept for the next time the Mac
    /// locks, as are its lyrics. The queue is opened to look at once.
    @Published var artworkShown = UserDefaults.standard.bool(forKey: DefaultsKey.lockScreenArtwork) {
        didSet { saveSoon() }
    }
    @Published var panel: Panel? {
        didSet { saveSoon() }
    }

    init(lyrics: Bool = UserDefaults.standard.bool(forKey: DefaultsKey.lockScreenLyrics) && NotchLyricsSupport.isEnabled()) {
        panel = lyrics ? .lyrics : nil
    }

    private var saving: DispatchWorkItem?

    /// Much of the app looks again whenever a preference is written, which
    /// would hold up the very motion that a change here begins. The choice is
    /// written once the picture has come to rest.
    private func saveSoon() {
        saving?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    /// Writes a choice still waiting, before another model reads it.
    func save() {
        guard let saving else { return }
        saving.cancel()
        self.saving = nil
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: DefaultsKey.lockScreenArtwork) != artworkShown { defaults.set(artworkShown, forKey: DefaultsKey.lockScreenArtwork) }
        if defaults.bool(forKey: DefaultsKey.lockScreenLyrics) != (panel == .lyrics) { defaults.set(panel == .lyrics, forKey: DefaultsKey.lockScreenLyrics) }
    }

    deinit { save() }

    /// Without a cover there is nothing to fill the screen with.
    func fills(_ playback: NotchPlayback?, cover: NSImage?) -> Bool {
        artworkShown && cover != nil && showsMusic(playback)
    }

    func showsMusic(_ playback: NotchPlayback?) -> Bool {
        gates.music && playback.map {
            NotchLockScreenSupport.showsMusic(isPlaying: $0.isPlaying, playedWhileLocked: playedWhileLocked)
        } == true
    }
}

/// The island at rest with a padlock beside the camera, and the music's bars
/// on the other side while a song plays. The padlock closes as the Mac locks
/// and opens as it unlocks, before the island returns underneath.
struct NotchLockScreenIsland: View {
    @ObservedObject var model: NotchLockScreenModel
    let size: CGSize
    let cameraWidth: CGFloat
    var drawsBackground = true
    /// The music strip's own geometry: the padlock takes the cover's place and
    /// the bars keep theirs, so locking changes what shows, not where.
    let geometry: NotchGeometry
    /// The window on whole points around the island, and the island's top
    /// left corner inside it; the rest of the window stays clear.
    var window: CGSize? = nil
    var origin: CGPoint = .zero
    @ObservedObject private var music = NotchMusicService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let wing = max(0, (size.width - cameraWidth) / 2)
        let padlockSide = min(geometry.compactMusicArtworkSide, wing)
        let playing = model.showsMusic(music.playback) && music.playback?.isPlaying == true
        NotchShape(attached: true, radius: NotchLayout.surfaceRadius(height: size.height),
                   floatingGap: geometry.cameraCapsule ? 0 : nil, roundEnds: geometry.cameraCapsule,
                   cameraLift: geometry.cameraLift, liftCameraWidth: geometry.cameraWidth)
            .fill(drawsBackground ? Color.black : Color.clear)
            .overlay {
                HStack(spacing: 0) {
                    Image(systemName: model.padlockOpen ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: min(13, size.height * 0.42), weight: .semibold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, options: .speed(1.4), value: reduceMotion ? false : model.padlockOpen)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.padlockOpen)
                        .frame(width: padlockSide, height: padlockSide)
                        .padding(.leading, max(0, min(geometry.compactMusicArtworkInset, wing - padlockSide)))
                        .frame(width: wing, height: size.height, alignment: .leading)
                    Spacer(minLength: 0)
                    NotchEqualizerBars(isPlaying: playing, bars: NotchLayout.compactMusicBarCount,
                                       barWidth: NotchLayout.compactMusicBarWidth, height: geometry.compactMusicBarHeight,
                                       tint: music.artworkTint?.color ?? .white,
                                       palette: music.artworkGlowPalette.map(\.color))
                        .opacity(playing ? 1 : 0)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: playing)
                        .padding(.trailing, max(0, min(geometry.compactMusicBarsInset, wing - NotchLayout.compactMusicBarsWidth)))
                        .frame(width: wing, height: size.height, alignment: .trailing)
                }
            }
            .frame(width: size.width, height: size.height)
            // Keep the camera fixed while the wings retract behind it.
            .frame(width: model.islandRevealed ? size.width : cameraWidth, height: size.height)
            .clipShape(NotchShape(attached: true, radius: NotchLayout.surfaceRadius(height: size.height),
                   floatingGap: geometry.cameraCapsule ? 0 : nil, roundEnds: geometry.cameraCapsule,
                   cameraLift: geometry.cameraLift, liftCameraWidth: geometry.cameraWidth))
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: model.islandRevealed)
            .padding(.leading, origin.x + (model.islandRevealed ? 0 : (size.width - cameraWidth) / 2))
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: model.islandRevealed)
            .padding(.top, origin.y)
            .frame(width: window?.width ?? size.width, height: window?.height ?? size.height, alignment: .topLeading)
            .accessibilityHidden(true)
    }
}

/// The player's own Liquid Glass, clear so the wallpaper still reads through
/// it and bends at its edges, and smoked just enough for white type over any
/// photo: the glass the island itself takes when it is set to glass. Before
/// macOS 26 the frosted panel of the app's floating surfaces stands in, and
/// Reduce Transparency makes it solid.
struct NotchLockScreenGlass: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                if reduceTransparency {
                    shape.fill(Color(white: 0.12))
                } else {
                    ZStack {
                        glass(shape)
                        shape.fill(.black.opacity(contrast == .increased ? 0.5 : 0.24))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(.white.opacity(contrast == .increased ? 0.45 : 0), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
    }

    @ViewBuilder private func glass(_ shape: RoundedRectangle) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            Color.clear
                .glassEffect(.clear, in: shape)
                .environment(\.appearsActive, true)
                .materialActiveAppearance(.active)
        } else {
            NotchLockScreenMaterial(cornerRadius: cornerRadius)
        }
#else
        NotchLockScreenMaterial(cornerRadius: cornerRadius)
#endif
    }
}

/// The frosted material has to round its own layer: SwiftUI clips what it
/// draws, not a material blurring what lies behind the window.
private struct NotchLockScreenMaterial: NSViewRepresentable {
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.layer?.cornerRadius = cornerRadius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
    }
}

/// The song in the middle of the lock screen, on one pane of Liquid Glass:
/// the cover, its title, a timeline that seeks and the player's own buttons.
/// A smaller display takes a smaller cover, then lays it beside the title.
struct NotchLockScreenPlayer: View {
    @ObservedObject var model: NotchLockScreenModel
    let size: CGSize
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var motion = MotionArtworkService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var text: RadialMenuFeatureStrings { FeatureStrings.radialMenu(l10n.language) }
    private var accent: Color { music.artworkTint?.color ?? .white }

    var body: some View {
        // The full-screen player has controls of its own.
        let shown = model.showsMusic(music.playback) && !model.fills(music.playback, cover: music.artwork)
        ZStack {
            if shown, let playback = music.playback {
                ViewThatFits(in: .vertical) {
                    player(playback, artwork: 112)
                    player(playback, artwork: 84)
                    compact(playback)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: shown)
    }

    private func player(_ playback: NotchPlayback, artwork: CGFloat) -> some View {
        VStack(spacing: 0) {
            cover(size: artwork, playback: playback)
                .padding(.bottom, 14)
            Text(playback.track.title ?? text.mediaNowPlaying)
                .font(.system(size: 18, weight: .bold))
                .lineLimit(1)
            if let artist = playback.track.artist ?? playback.track.album {
                Text(artist)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                    .padding(.top, 2)
            }
            NotchMusicTimeline(playback: playback, service: music, tint: accent)
                .padding(.top, 16)
            NotchLockScreenTransport(playback: playback)
        }
        .pane()
    }

    /// A short display lays the cover beside the title, as the island's own
    /// player does.
    private func compact(_ playback: NotchPlayback) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                cover(size: 52, playback: playback)
                VStack(alignment: .leading, spacing: 2) {
                    Text(playback.track.title ?? text.mediaNowPlaying)
                        .font(.system(size: 16, weight: .bold))
                    if let artist = playback.track.artist ?? playback.track.album {
                        Text(artist).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.72))
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            NotchMusicTimeline(playback: playback, service: music, tint: accent)
                .padding(.top, 12)
            NotchLockScreenTransport(playback: playback)
        }
        .pane()
    }

    /// A press on the cover lets it fill the screen.
    private func cover(size: CGFloat, playback: NotchPlayback) -> some View {
        Button { model.artworkShown = true } label: { artwork(size: size, playback: playback) }
            .buttonStyle(.plain)
            .disabled(music.artwork == nil)
            .accessibilityLabel(FeatureStrings.musicPlayer(l10n.language).showArtwork)
    }

    private func artwork(size: CGFloat, playback: NotchPlayback) -> some View {
        NotchArtwork(image: music.artwork, size: size, source: playback.track)
            .overlay {
                MotionArtworkView(cover: motion.cover, isPlaying: playback.isPlaying, ignoresOcclusion: true)
                    .clipShape(RoundedRectangle(cornerRadius: NotchLayout.innerRadius(size: size), style: .continuous))
            }
            .contentShape(Rectangle())
            .shadow(color: (music.artworkTint?.color ?? .black).opacity(0.5), radius: size * 0.28, y: size * 0.1)
            .scaleEffect(playback.isPlaying || reduceMotion ? 1 : 0.92)
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: playback.isPlaying)
    }
}

/// The player's own buttons, never a permission prompt: a request made
/// here would open behind the lock screen, where no one can answer it.
struct NotchLockScreenTransport: View {
    let playback: NotchPlayback
    var scale: CGFloat = 1
    var spacing: CGFloat = 46
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What a tap on play or pause asked for, shown at once as the island's
    /// own player shows it, until the player says so.
    @State private var requestedPlaying: Bool?
    private var text: RadialMenuFeatureStrings { FeatureStrings.radialMenu(l10n.language) }

    var body: some View {
        HStack(spacing: spacing) {
            if !music.lacksTrackSkipping(.previous) {
                button("backward.fill", size: 22, title: text.mediaPrevious, command: .previous)
            }
            button((requestedPlaying ?? playback.isPlaying) ? "pause.fill" : "play.fill", size: 30,
                   title: text.mediaPlayPause, command: .toggle)
            if !music.lacksTrackSkipping(.next) {
                button("forward.fill", size: 22, title: text.mediaNext, command: .next)
            }
        }
        .frame(height: 46 * scale)
        // A second tap before the player answers asks for the state after it,
        // so only the player reaching what was asked ends the early word.
        .onChange(of: playback.isPlaying) { if playback.isPlaying == requestedPlaying { requestedPlaying = nil } }
        .onChange(of: playback.track) { requestedPlaying = nil }
        // A player that never answers leaves the button as it was.
        .task(id: requestedPlaying) {
            guard requestedPlaying != nil else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled { requestedPlaying = nil }
        }
    }

    private func button(_ symbol: String, size: CGFloat, title: String, command: NotchMusicService.Command) -> some View {
        Button {
            let playing = requestedPlaying ?? playback.isPlaying
            // Only a player the island writes to directly answers fast enough
            // to show its word early. A slower path waits for the player.
            if music.send(command, context: playback.commandContext), command == .toggle,
               playback.canSendCommandsDirectly { requestedPlaying = !playing }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size * scale, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: symbol)
                .frame(width: 48 * scale, height: 44 * scale)
                .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 14))
        .disabled(!music.canPerform(command))
        .accessibilityLabel(title)
    }
}

private extension View {
    /// The player's pane, as wide as the timeline needs and no wider.
    func pane() -> some View {
        foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .frame(width: NotchLockScreenLayout.paneWidth)
            .modifier(NotchLockScreenGlass(cornerRadius: 34))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The activities as one line under the clock, where a phone keeps the
/// widgets of its lock screen: a mark and a reading each, with no card. A
/// line too long for the display gives up its last activities first.
struct NotchLockScreenActivities: View {
    @ObservedObject var model: NotchLockScreenModel
    let size: CGSize
    /// Inside the full-screen player, which covers the line's own window.
    var embedded = false
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchAgentsReadout) private var readout = NotchAgentReadout.elapsed.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var display = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitFocus) private var focus = NotchAgentLimitFocus.mostUsed.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let items = available(at: context.date)
            ViewThatFits(in: .horizontal) {
                line(items, at: context.date)
                line(Array(items.prefix(3)), at: context.date)
                line(Array(items.prefix(2)), at: context.date)
                line(Array(items.prefix(1)), at: context.date)
            }
            .frame(width: size.width, height: size.height)
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: items)
        }
        .opacity(embedded || !model.fills(music.playback, cover: music.artwork) ? 1 : 0)
        .allowsHitTesting(false)
    }

    private func available(at date: Date) -> [NotchLockScreenActivity] {
        let gates = model.gates
        return NotchLockScreenSupport.activities(
            timer: gates.timer && timer.session.hasSession,
            calendar: calendar.countdown.map {
                ($0.ongoing ? gates.timeLeft : gates.countdown || calendar.isChosen($0.event)) && $0.isShown(at: date, leadTime: calendar.countdownLeadTime)
            } == true,
            agents: gates.agents && !usage.snapshot.live.isEmpty,
            downloads: gates.downloads && downloads.items.contains { $0.active && !$0.completed })
    }

    private func line(_ items: [NotchLockScreenActivity], at date: Date) -> some View {
        HStack(spacing: 26) {
            ForEach(items) { item in
                entry(item, at: date)
                    .transition(.opacity)
            }
        }
        .font(.system(size: 15, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.92))
        .lineLimit(1)
        .fixedSize()
        .legibleOnWallpaper()
    }

    @ViewBuilder private func entry(_ item: NotchLockScreenActivity, at date: Date) -> some View {
        switch item {
        case .timer:
            let session = timer.session
            let now = timer.now
            let finished = NotchLockScreenSupport.timerFinished(session, at: now)
            let text = FeatureStrings.notchActivities(l10n.language)
            let clock = finished ? text.finished : NotchTimerSupport.clockText(for: session, at: now)
            HStack(spacing: 7) {
                Image(systemName: finished ? "checkmark.circle.fill" : session.isPaused ? "pause.circle.fill"
                      : session.countsUp ? "stopwatch.fill" : "timer")
                    .foregroundStyle(.orange)
                Text(session.mode == .pomodoro && !finished ? text.phase(session.phase) + " " + clock : clock)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(text.phase(session.phase))
            .accessibilityValue(clock)
        case .calendar:
            if let countdown = calendar.countdown {
                let text = FeatureStrings.notchCalendar(l10n.language)
                HStack(spacing: 7) {
                    Image(systemName: "calendar").foregroundStyle(countdown.event.color.color)
                    Text(NotchCalendarStrip.displayTitle(countdown.event, untitled: text.untitled))
                        .frame(maxWidth: 240, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(NotchCalendarSupport.countdownText(until: countdown.target, now: date,
                                                            hideSeconds: NotchCalendarSupport.hidesSeconds()))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(countdown.ongoing ? text.ongoing : text.next)
            }
        case .agents:
            let working = AgentProvider.allCases.filter { provider in usage.snapshot.live.contains { $0.provider == provider } }
            let reading = NotchAgentSupport.stripReading(usage.snapshot, readout: NotchAgentReadout(rawValue: readout) ?? .elapsed,
                                                         display: NotchAgentLimitDisplay(rawValue: display) ?? .remaining,
                                                         focus: NotchAgentLimitFocus(rawValue: focus) ?? .mostUsed, now: date)
            // The agents and their reading only: a project's name stays off
            // a screen anyone can walk up to.
            HStack(spacing: 7) {
                HStack(spacing: 1) {
                    ForEach(working) { NotchAgentGlyph(provider: $0, size: 13) }
                }
                Text(working.map(\.displayName).joined(separator: " · ") + " " + reading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(working.map(\.displayName).joined(separator: ", ") + ", "
                                + FeatureStrings.notchLockScreen(l10n.language).working)
            .accessibilityValue(reading)
        case .downloads:
            // Progress without the file's name, which stays off the lock screen.
            let fraction = downloads.items.first(where: { $0.active && !$0.completed })?.fraction
            HStack(spacing: 7) {
                NotchDownloadRing(fraction: fraction, size: 15, tint: .blue)
                if let fraction {
                    Text(fraction, format: .percent.precision(.fractionLength(0)))
                } else {
                    Text(FeatureStrings.notchFiles(l10n.language).inProgress)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private extension View {
    /// White type over any wallpaper, the way the lock screen's own clock
    /// stays readable over a bright photo.
    func legibleOnWallpaper() -> some View {
        shadow(color: .black.opacity(0.3), radius: 8, y: 1)
    }
}
