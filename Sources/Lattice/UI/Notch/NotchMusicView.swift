// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct NotchMusicView: View {
    let size: CGSize
    /// Room lyrics or the queue may add below the player.
    let extrasHeight: CGFloat
    @ObservedObject private var service = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var shuffle = NotchShuffleService.shared
    @ObservedObject private var repeating = NotchRepeatService.shared
    @ObservedObject private var motion = MotionArtworkService.shared
    @AppStorage(DefaultsKey.floatingPlayerTearOut) private var tearsOut = true
    @AppStorage(DefaultsKey.notchLyricsEnabled) private var lyricsEnabled = true
    @AppStorage(DefaultsKey.notchQueueEnabled) private var queueEnabled = true
    @State private var extra: MusicExtra?
    /// Keeps the outgoing player visible (non-interactive) during the brief
    /// `awaitingPlayback` gap when switching sources so the UI transitions
    /// smoothly instead of blinking to an empty black frame.
    @State private var lastDisplayedPlayback: NotchPlayback?
    @State private var lastDisplayedArtwork: NSImage?
    @State private var lastDisplayedTint: NotchArtworkTint?
    private enum MusicExtra { case lyrics, queue }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchSettingsPreview) private var preview
    @Environment(\.notchBand) private var band
    private var text: RadialMenuFeatureStrings { FeatureStrings.radialMenu(l10n.language) }
    /// The cover's own colour, used for the moving parts that belong to this
    /// track. Neutral covers keep them white.
    private var accent: Color {
        (service.playback != nil ? service.artworkTint : lastDisplayedTint)?.color ?? .white
    }
    private var showsLyrics: Bool { lyricsEnabled && AppFeature.notchLyrics.isAvailable }
    private var showsQueue: Bool { queueEnabled && AppFeature.notchQueue.isAvailable }
    private var openExtra: MusicExtra? {
        guard service.playback != nil else { return nil }
        switch extra {
        case .lyrics: return showsLyrics ? .lyrics : nil
        case .queue: return showsQueue ? .queue : nil
        case nil: return nil
        }
    }
    /// The camera row belongs to the island chrome. No song artwork, titles,
    /// or accessories can occupy it; the player begins immediately below it.
    private var bandHeight: CGFloat { band.besideCamera ? band.height : 0 }

    private var artworkSize: CGFloat {
        // Preserve the island's width, but let the cover use approximately
        // a quarter of it, like the reference layout. Never enter the camera band.
        min(NotchLayout.musicHeroArtworkSize,
            max(NotchLayout.musicArtworkSize, size.width * 0.23))
    }

    var body: some View {
        let displayedPlayback = service.playback ?? (service.awaitingPlayback ? lastDisplayedPlayback : nil)
        let displayedArtwork = service.playback != nil ? service.artwork : lastDisplayedArtwork
        // Both presets grow for extra content while retaining the player.
        let split = NotchLayout.musicSplit(
            height: size.height, extras: extrasHeight,
            resting: NotchLayout.musicPlayerHeight(band: bandHeight),
            keepsPlayer: !preview, extraOpen: openExtra != nil)
        // With the player gone the list starts below the camera's row, which
        // keeps its toggles; without that row they come back in one of their
        // own above the list, to close it.
        let reserve = split.showsPlayer ? 0
            : band.besideCamera ? bandHeight + NotchLayout.spacing : 28 + NotchLayout.rowSpacing
        VStack(spacing: NotchLayout.rowSpacing) {
            if split.showsPlayer {
                // Keep `player(...)` in a single structural branch across
                // `awaitingPlayback` so `NotchMusicCrossfadingArtwork` stays
                // mounted and crossfades smoothly instead of tearing down.
                ZStack {
                    if let displayedPlayback {
                        player(displayedPlayback, artwork: displayedArtwork)
                            .allowsHitTesting(!service.awaitingPlayback)
                            .transition(.opacity)
                    } else {
                        idle
                            .allowsHitTesting(!service.awaitingPlayback)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: displayedPlayback == nil)
            } else if band.besideCamera {
                Color.clear.frame(height: reserve - NotchLayout.rowSpacing)
            } else {
                inlineHeader(displayedPlayback)
            }
            if let openExtra, let playback = service.playback {
                Group {
                    switch openExtra {
                    case .lyrics: NotchLyricsView(playback: playback)
                    case .queue: NotchQueueView(playback: playback)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .frame(height: max(0, min(split.extra, size.height - reserve)), alignment: .top)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The header contains only the existing back button (from NotchView),
        // the playing-app chooser, and the inherited pin. Music content and
        // animated color never enter the camera's reserved row.
        // Keep the playback app on the camera's trailing side. The temporary
        // volume/brightness feedback is positioned separately by NotchView.
        .notchBand(trailing: {
            if band.besideCamera,
               displayedPlayback != nil || !service.sources.isEmpty || !service.sourceIsAutomatic {
                if displayedPlayback != nil { popOutButton }
                sourceMenu(displayedPlayback)
            }
        })
        .onAppear {
            // A preview in Settings leaves the island's size and extras alone.
            guard !preview else { return }
            if let playback = service.playback {
                lastDisplayedPlayback = playback
                lastDisplayedArtwork = service.artwork
                lastDisplayedTint = service.artworkTint
            }
            syncExtras()
            motion.setVisible(true, for: "island")
            service.refreshAutomation()
            shuffle.refresh(for: service.playback)
            repeating.refresh(for: service.playback)
        }
        // The player may change Repeat without a track or permission event.
        // SwiftUI cancels this task as soon as the music page disappears.
        .task {
            guard !preview else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { break }
                guard !Task.isCancelled else { break }
                repeating.refresh(for: service.playback)
            }
        }
        .onChange(of: extra) { syncExtras() }
        .onChange(of: service.playback.map(NotchMusicIdentity.init)) {
            if let playback = service.playback {
                lastDisplayedPlayback = playback
                lastDisplayedArtwork = service.artwork
                lastDisplayedTint = service.artworkTint
            } else if !service.awaitingPlayback {
                lastDisplayedPlayback = nil
                lastDisplayedArtwork = nil
                lastDisplayedTint = nil
            }
            syncExtras()
            if !preview {
                shuffle.refresh(for: service.playback)
                repeating.refresh(for: service.playback)
            }
        }
        .onChange(of: service.artwork.map(ObjectIdentifier.init)) {
            if service.playback != nil {
                lastDisplayedArtwork = service.artwork
            }
        }
        .onChange(of: service.artworkTint) {
            if service.playback != nil {
                lastDisplayedTint = service.artworkTint
            }
        }
        .onChange(of: service.awaitingPlayback) { _, awaiting in
            if !awaiting, service.playback == nil {
                lastDisplayedPlayback = nil
                lastDisplayedArtwork = nil
                lastDisplayedTint = nil
            }
        }
        // Shuffle and the playback buttons share one consent, so a grant
        // through the playback buttons also shows on shuffle.
        .onChange(of: service.automationAvailability?.access) { old, new in
            if !preview, old != nil, new != nil {
                shuffle.refresh(for: service.playback)
                repeating.refresh(for: service.playback)
            }
        }
        .onChange(of: features.revision) { syncExtras() }
        .onChange(of: lyricsEnabled) { syncExtras() }
        .onChange(of: queueEnabled) { syncExtras() }
        .onDisappear {
            guard !preview else { return }
            NotchService.shared.setMusicDetailsVisible(false)
            NotchService.shared.setPageLayer(.music, close: nil)
            MusicPlayerDetails.shared.leave("island")
            motion.setVisible(false, for: "island")
            // The floating player's menu still reads them.
            guard !FloatingPlayerController.shared.isShown else { return }
            shuffle.stop()
            repeating.stop()
        }
    }

    private func syncExtras() {
        guard !preview else { return }
        NotchService.shared.setMusicDetailsVisible(openExtra != nil)
        // Escape closes lyrics or the queue before the island.
        NotchService.shared.setPageLayer(.music, close: openExtra == nil ? nil : { extra = nil })
        MusicPlayerDetails.shared.setLyrics(extra == .lyrics, playback: service.playback, for: "island")
        MusicPlayerDetails.shared.setQueue(extra == .queue, for: "island")
    }

    /// No notch / floating windows have no inherited camera-side header.
    /// Keep the same actions in a small local top row in that case.
    private func inlineHeader(_ playback: NotchPlayback?) -> some View {
        HStack(spacing: 6) {
            NotchBandBackButton(title: SettingsFollowupStrings.text(.allTools, l10n.language), showsTitle: true) {
                NotchService.shared.select(.hub)
            }
            Spacer(minLength: 0)
            if playback != nil { popOutButton }
            if playback != nil || !service.sources.isEmpty || !service.sourceIsAutomatic {
                sourceMenu(playback)
            }
            NotchIconButton(symbol: NotchService.shared.pinned ? "pin.fill" : "pin",
                            title: NotchService.shared.pinned ? FeatureStrings.notch(l10n.language).unpin : FeatureStrings.notch(l10n.language).pin,
                            selected: NotchService.shared.pinned,
                            hasBackdrop: false) {
                NotchService.shared.pinned.toggle()
                LatticeHubService.shared.isPinned = NotchService.shared.pinned
            }
        }
        .frame(height: NotchLayout.musicInlineHeaderHeight)
        .environment(\.notchHeaderIcons, true)
    }

    private var idle: some View {
        let player = preview ? nil : NotchPreferredPlayer.current()
        let opens = player != nil
        let openTitle = player.map { NotchPreferredPlayer.openTitle(for: $0) } ?? ""
        return VStack(spacing: 0) {
            if band.besideCamera {
                Color.clear.frame(height: bandHeight)
            } else {
                inlineHeader(nil)
            }
            Color.clear.frame(height: NotchLayout.musicHeroTopGap)
            HStack(alignment: .top, spacing: 12) {
                Button { NotchPreferredPlayer.open() } label: {
                    NotchArtwork(image: nil, size: artworkSize)
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: NotchLayout.innerRadius(size: artworkSize)))
                .disabled(!opens)
                .help(openTitle)
                .accessibilityLabel(opens ? openTitle : text.mediaNothingPlaying)

                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        Button { NotchPreferredPlayer.open() } label: {
                            Text(text.mediaNothingPlaying)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .buttonStyle(.plain)
                        .disabled(!opens)
                        .help(openTitle)
                        Text(FeatureStrings.notch(l10n.language).musicHint)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.top, 9)

                    Spacer(minLength: 0)

                    HStack(spacing: 5) {
                        if AppFeature.mixer.isAvailable {
                            NotchMusicOutputButton(compact: true)
                            NotchMusicVolumeControls()
                                .frame(width: max(72, min(122, size.width * 0.29)))
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 28)
                    .padding(.bottom, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: NotchLayout.musicHeroArtworkSize)
            }
            .frame(height: NotchLayout.musicHeroArtworkSize, alignment: .top)
            Color.clear.frame(height: NotchLayout.musicHeroTimelineGap)
            VStack(spacing: 3) {
                NotchMeter(value: 0, height: 6, tint: .white)
                HStack {
                    Text("--:--")
                    Spacer()
                    Text("--:--")
                }
            }
            .font(.system(size: 10, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(height: NotchLayout.musicHeroTimelineHeight)
            Color.clear.frame(height: NotchLayout.musicHeroTransportGap)
            Group {
                if opens {
                    transportRow(leading: { EmptyView() }) { slot in
                        NotchMusicIdleTransport(openTitle: openTitle, slot: slot)
                    }
                } else {
                    Text(FeatureStrings.notch(l10n.language).musicHint)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: NotchLayout.musicTransportHeight)
        }
        .accessibilityElement(children: .contain)
    }

    /// Lyrics and the queue are toggles, named by their glyphs as a player's own are.
    @ViewBuilder private var extraButtons: some View {
        if showsLyrics {
            extraButton(.lyrics, title: FeatureStrings.notchMusicExtras(l10n.language).lyrics, symbol: "quote.bubble")
        }
        if showsQueue {
            extraButton(.queue, title: FeatureStrings.notchMusicExtras(l10n.language).queue, symbol: "list.bullet")
        }
    }

    private func extraButton(_ target: MusicExtra, title: String, symbol: String) -> some View {
        NotchIconButton(symbol: symbol, title: title, selected: extra == target) {
            extra = extra == target ? nil : target
        }
    }

    /// The player's own shuffle switch. A player not yet allowed to be
    /// controlled asks for that first, as the playback buttons do.
    private var shuffleButton: some View {
        let strings = FeatureStrings.notchMusicExtras(l10n.language)
        let consent = shuffle.availability?.access == .consent
        return NotchMusicSideButton(symbol: "shuffle", title: strings.shuffle, hint: consent ? strings.allowPlayback : nil,
                                    active: shuffle.enabled == true, tint: accent) { shuffle.toggle() }
            .disabled(shuffle.requestingAccess || !shuffle.allowed)
    }

    /// The player's repeat state occupies the bottom-right transport slot.
    /// It changes the actual player's state, not a local preference.
    private var repeatButton: some View {
        let mode = repeating.mode ?? .off
        let hint = repeating.availability?.access == .consent
            ? FeatureStrings.notchMusicExtras(l10n.language).allowPlayback : nil
        return NotchMusicSideButton(symbol: mode.symbol, title: mode.localizedTitle(l10n.language),
                                    hint: hint, active: mode != .off, tint: accent) {
            repeating.cycle()
        }
        .disabled(repeating.pending || repeating.requestingAccess)
    }

    /// Five stable places across the island. A missing shuffle or repeat
    /// button never displaces the three central transport controls.
    private func transportRow<Leading: View, Middle: View>(
        @ViewBuilder leading: () -> Leading, @ViewBuilder middle: (CGFloat) -> Middle) -> some View {
        let slot = size.width / 5
        // An empty place keeps its width: a missing button must not pull the
        // transport off the island's middle.
        return HStack(spacing: 0) {
            Color.clear.frame(width: slot).overlay {
                leading()
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: shuffle.isOffered)
            middle(slot).frame(width: slot * 3)
            Color.clear.frame(width: slot).overlay {
                if !preview && repeating.isOffered {
                    repeatButton
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: repeating.isOffered)
        }
        .frame(height: NotchLayout.musicTransportHeight)
    }

    /// Artwork and all song content sit entirely below the camera row.
    /// The cover is larger than the old 56pt art, but we keep original widths
    /// and all the existing playback symbols and actions.
    private func redesignedHead(_ playback: NotchPlayback, artwork: NSImage?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { RadialNowPlayingApplication.open(playback.track) } label: {
                NotchMusicCrossfadingArtwork(image: artwork, size: artworkSize, source: nil)
                    .overlay {
                        if !preview {
                            MotionArtworkView(cover: motion.cover, isPlaying: playback.isPlaying)
                                .clipShape(RoundedRectangle(cornerRadius: NotchLayout.innerRadius(size: artworkSize), style: .continuous))
                        }
                    }
                    .scaleEffect(playback.isPlaying || reduceMotion ? 1 : 0.96)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: playback.isPlaying)
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: NotchLayout.innerRadius(size: artworkSize)))
            .help(text.mediaNowPlaying)
            .accessibilityLabel(text.mediaNowPlaying)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Button { RadialNowPlayingApplication.open(playback.track) } label: {
                        Text(playback.track.title ?? text.mediaNowPlaying)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .contentTransition(.opacity)
                    }
                    .buttonStyle(.plain)
                    .help(playback.track.title ?? text.mediaNowPlaying)
                    Text(service.commandFailed
                         ? FeatureStrings.notchMusicExtras(l10n.language).playbackFailed
                         : playback.track.artist ?? playback.track.album ?? text.mediaNowPlaying)
                        .font(.system(size: 14))
                        .foregroundStyle(service.commandFailed ? .orange : .secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .contentTransition(.opacity)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: playback.track)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: service.commandFailed)
                .padding(.top, 9)

                Spacer(minLength: 0)

                // One compact accessory group, in the reference order:
                // Lyrics / Queue / output device / mute and volume.
                // Unlike a trailing Spacer before Volume, this group stays
                // together directly under the artist and never jumps right.
                HStack(spacing: 5) {
                    extraButtons
                    if AppFeature.mixer.isAvailable {
                        NotchMusicOutputButton(compact: true)
                        NotchMusicVolumeControls()
                            .frame(width: max(72, min(122, size.width * 0.29)))
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 28)
                .padding(.bottom, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: NotchLayout.musicHeroArtworkSize)
        }
        .frame(height: NotchLayout.musicHeroArtworkSize, alignment: .top)
        // Pulled by its cover or its title, the player leaves the island and
        // follows the hand as a window. The row of controls beside the cover,
        // with the volume slider in it, keeps its own drags.
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 12, coordinateSpace: .local).onChanged { drag in
            let fromControls = drag.startLocation.x > artworkSize + 6
                && drag.startLocation.y > NotchLayout.musicHeroArtworkSize - 38
            guard !preview, tearsOut, !fromControls,
                  hypot(drag.translation.width, drag.translation.height) > 28 else { return }
            FloatingPlayerController.shared.tearOut()
        })
    }

    @ViewBuilder private var popOutButton: some View {
        if !preview, FloatingPlayerSupport.isEnabled() {
            NotchIconButton(symbol: "pip.exit", title: FeatureStrings.musicPlayer(l10n.language).showPlayer, hasBackdrop: false) {
                FloatingPlayerController.shared.show()
                NotchService.shared.collapse()
            }
        }
    }

    /// The header's original back/player/pin actions are separate from the
    /// content, so the cover and glow cannot overlap the physical camera.
    private func player(_ playback: NotchPlayback, artwork: NSImage?) -> some View {
        VStack(spacing: 0) {
            if band.besideCamera {
                Color.clear.frame(height: bandHeight)
            } else {
                inlineHeader(playback)
            }
            Color.clear.frame(height: NotchLayout.musicHeroTopGap)
            redesignedHead(playback, artwork: artwork)
            Color.clear.frame(height: NotchLayout.musicHeroTimelineGap)
            NotchMusicTimeline(playback: playback, service: service,
                               tint: .white, timesBeside: false)
            Color.clear.frame(height: NotchLayout.musicHeroTransportGap)
            transportRow {
                if !preview && shuffle.isOffered { shuffleButton }
            } middle: { slot in
                NotchMusicTransport(playback: playback, slot: slot)
            }
        }

        // The expanded Music glow lives in NotchWindowBackground, beneath
        // the controls and all the way to the island's animated silhouette.
        // Keeping it out of this inset player removes the dark interior rim.
    }

    /// The player the buttons drive, as its icon, opening the same choice.
    private func sourceMenu(_ playback: NotchPlayback?) -> some View {
        let extras = FeatureStrings.notchMusicExtras(l10n.language)
        let pid = playback?.track.appPID ?? service.selectedSourcePID
        let current = service.sources.first { $0.pid == pid }
        let app = pid.map { NotchPlayerApps.app(pid: $0, bundle: playback?.track.appBundleIdentifier ?? current?.bundleIdentifier) }
        let name = current?.displayName ?? app?.name ?? playback?.track.appBundleIdentifier ?? extras.playbackSource
        let icon = app?.icon
        var items = [NotchMenuItem(title: extras.automaticSource, checked: service.sourceIsAutomatic) { service.selectSource(nil) },
                     .separator]
        items += service.sources.map { source in
            let title = source.displayName ?? NotchPlayerApps.app(pid: source.pid, bundle: source.bundleIdentifier).name
                ?? source.bundleIdentifier
            // The chosen row, even while the automatic player fills its gap.
            return NotchMenuItem(title: title, checked: source.pid == service.selectedSourcePID) { service.selectSource(source.selection) }
        }
        return NotchMenuButton(title: extras.playbackSource, items: items, cornerRadius: 6) {
            ZStack {
                if let icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                        .id(pid)
                        .transition(.opacity)
                } else {
                    Image(systemName: "app").font(.system(size: 13)).foregroundStyle(.secondary)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: pid)
            .frame(width: 18, height: 18)
            // As large as the row's other glyphs beside a camera capsule,
            // so its hover circle matches theirs.
            .padding(NotchService.shared.expandedGeometry.roundsEnds ? 5 : 3)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .help("\(extras.playbackSource): \(name)")
        .accessibilityValue([service.sourceIsAutomatic ? extras.automaticSource : nil, name].compactMap { $0 }.joined(separator: ", "))
        .id("music-source-menu")
    }
}

/// Keep the outgoing cover until the incoming cover has faded in. This view
/// keys transitions to the decoded image object, not the once-a-second
/// playback reading. Rapid track changes cancel the previous cleanup task.
private struct NotchMusicCrossfadingArtwork: View {
    let image: NSImage?
    let size: CGFloat
    let source: RadialNowPlayingSnapshot?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayed: NSImage?
    @State private var outgoing: NSImage?
    @State private var blend = 1.0

    init(image: NSImage?, size: CGFloat, source: RadialNowPlayingSnapshot?) {
        self.image = image
        self.size = size
        self.source = source
        _displayed = State(initialValue: image)
    }

    var body: some View {
        ZStack {
            if let outgoing {
                NotchArtwork(image: outgoing, size: size, source: source)
                    .opacity(1 - blend)
            }
            NotchArtwork(image: displayed, size: size, source: source)
                .opacity(outgoing == nil ? 1 : blend)
        }
        .frame(width: size, height: size)
        .onChange(of: image.map(ObjectIdentifier.init)) { _, _ in
            guard displayed !== image else { return }
            if reduceMotion {
                displayed = image
                outgoing = nil
                blend = 1
                return
            }
            outgoing = displayed
            displayed = image
            blend = 0
            withAnimation(.easeInOut(duration: 0.62)) { blend = 1 }
        }
        .task(id: image.map(ObjectIdentifier.init)) {
            // SwiftUI cancels this cleanup if another cover arrives first.
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            outgoing = nil
            blend = 1
        }
    }
}

/// Shuffle and Repeat keep their selected-state tint without a permanent
/// plate. The shared button style supplies exactly one hover highlight;
/// layering another selected circle under it produced a double-ring effect.
private struct NotchMusicSideButton: View {
    let symbol: String
    let title: String
    /// What a press does first when that is not switching, as asking for consent.
    var hint: String?
    let active: Bool
    let tint: Color
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let height: CGFloat = 44
    private let plate: CGFloat = 32

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(active ? tint : .white.opacity(isEnabled ? 0.55 : 0.3))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: plate, height: plate)
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: active)
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: symbol)
                .frame(width: height, height: height)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: height / 2))
        .help(hint ?? title)
        .accessibilityLabel(title)
        .accessibilityHint(hint ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// A player's name and icon, looked up once per running process: the player
/// redraws every second while a song plays. A process number another app
/// took since is looked up again.
private enum NotchPlayerApps {
    private static var known: [Int32: (bundle: String?, name: String?, icon: NSImage?)] = [:]

    static func app(pid: Int32, bundle: String?) -> (name: String?, icon: NSImage?) {
        if let entry = known[pid], bundle == nil || entry.bundle == bundle { return (entry.name, entry.icon) }
        let resolved = resolve(pid: pid, bundle: bundle)
        if known.count >= 16 { known.removeAll() }
        known[pid] = (resolved.bundle ?? bundle, resolved.name, resolved.icon)
        return (resolved.name, resolved.icon)
    }

    /// Resolves the host `.app` bundle rather than a Chromium/Electron helper
    /// subprocess (whose `NSRunningApplication.icon` is a generic Lego block).
    private static func resolve(pid: Int32, bundle: String?) -> (bundle: String?, name: String?, icon: NSImage?) {
        if let bundle, !bundle.isEmpty {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
                .filter { !$0.isTerminated }
            if let regular = apps.first(where: { $0.activationPolicy == .regular }) ?? apps.first {
                if let host = enclosingAppURL(for: regular.bundleURL ?? regular.executableURL) {
                    let icon = NSWorkspace.shared.icon(forFile: host.path)
                    let name = regular.localizedName ?? FileManager.default.displayName(atPath: host.path)
                    return (regular.bundleIdentifier, name, icon)
                }
                return (regular.bundleIdentifier, regular.localizedName, regular.icon)
            }
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                let icon = NSWorkspace.shared.icon(forFile: appURL.path)
                let name = FileManager.default.displayName(atPath: appURL.path)
                return (bundle, name, icon)
            }
        }
        let running = NSRunningApplication(processIdentifier: pid)
        if let host = enclosingAppURL(for: running?.bundleURL ?? running?.executableURL) {
            let icon = NSWorkspace.shared.icon(forFile: host.path)
            let hostBundle = Bundle(url: host)
            let name = (hostBundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (hostBundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? FileManager.default.displayName(atPath: host.path)
            return (hostBundle?.bundleIdentifier ?? running?.bundleIdentifier, name, icon)
        }
        return (running?.bundleIdentifier, running?.localizedName, running?.icon)
    }

    /// Walks up from a nested helper bundle (e.g. `App.app/Contents/Frameworks/Helper.app`)
    /// to the outermost `.app` bundle so its real application icon is used.
    private static func enclosingAppURL(for url: URL?) -> URL? {
        guard var current = url?.standardizedFileURL else { return nil }
        var outermost: URL?
        while current.path != "/" {
            if current.pathExtension.caseInsensitiveCompare("app") == .orderedSame {
                outermost = current
            }
            current.deleteLastPathComponent()
        }
        return outermost
    }
}

/// Mute and native system-output level controls, in one compact group after
/// the output-device picker. Reuse the existing mixer automation and slider.
struct NotchMusicVolumeControls: View {
    @ObservedObject private var mixer = AppVolumeMixer.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.notchForeground) private var foreground

    private var level: Double? {
        mixer.systemOutputVolume.map { mixer.systemOutputMuted == true ? 0 : $0 }
    }
    /// An output can be muted without telling its volume.
    private var symbolLevel: Double { mixer.systemOutputMuted == true ? 0 : level ?? 0.5 }

    private func adjust(volume: Double? = nil, muted: Bool? = nil) {
        NotchService.shared.noteOwnLevelAdjustment(.volume)
        mixer.requestOutputAdjustment(volume: volume, muted: muted)
    }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                if let muted = mixer.systemOutputMuted { adjust(muted: !muted) }
            } label: {
                NotchLevelMark(name: NotchLevelSymbol.volume(symbolLevel))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(foreground.opacity(0.72))
                    .frame(width: 18, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(mixer.systemOutputMuted == nil)
            .accessibilityLabel(mixer.systemOutputMuted == true
                                ? l10n.s.actionUnmute : l10n.s.actionMute)

            if let level {
                NotchLevelSlider(
                    value: Binding(get: { level }, set: { adjust(volume: $0) }),
                    label: FeatureStrings.notch(l10n.language).volume,
                    tint: foreground, trackThickness: 6, easesChanges: true
                )
                .frame(height: 24)
            }

        }
        .frame(height: 28)
    }

}

struct NotchMusicOutputButton: View {
    var compact = false
    /// The device's name beside its glyph, where there is room for it.
    var showsName = false
    @Environment(\.notchForeground) private var foreground
    @ObservedObject private var notch = NotchService.shared
    @ObservedObject private var mixer = AppVolumeMixer.shared
    @ObservedObject private var l10n = L10n.shared

    private var deviceName: String {
        mixer.outputDevices.first(where: { $0.uid == mixer.currentOutputDeviceUID })?.name ?? l10n.s.mixerSystemOutputTitle
    }

    /// The kind of output playing now: this Mac, headphones or a speaker.
    private var symbol: String { Self.symbol(for: mixer.outputDevices.first { $0.uid == mixer.currentOutputDeviceUID }) }

    static func symbol(for device: MixerOutputDevice?) -> String {
        guard let device else { return "airplay.audio" }
        if device.isHeadphones { return NotchAccessorySupport.symbol(for: .audio, name: device.name) }
        switch device.priorityTier {
        case .builtIn: return PowerSampler.hasInternalBattery ? "laptopcomputer" : "desktopcomputer"
        case .hardware: return "hifispeaker"
        case .virtual: return "airplay.audio"
        }
    }

    var body: some View {
        NotchMenuButton(title: l10n.s.mixerSystemOutputTitle, items: items,
                        cornerRadius: compact ? 11 : 26) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 14 : 16, weight: .semibold))
                if showsName {
                    Text(deviceName).font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                }
            }
            .foregroundStyle(foreground.opacity(0.72))
            .padding(.horizontal, showsName ? 8 : 0)
            .frame(width: showsName ? nil : compact ? 28 : 44, height: compact ? 28 : 44)
            .contentShape(Capsule())
        }
        .help(mixer.outputSwitchError ?? deviceName)
        .accessibilityValue(deviceName)
    }

    private var items: [NotchMenuItem] {
        mixer.outputDevices.filter(\.canBeDefaultOutput).map { device in
            NotchMenuItem(title: device.name, checked: device.uid == mixer.currentOutputDeviceUID) {
                _ = mixer.setUniversalOutputDeviceUID(device.uid)
            }
        }
    }
}

/// The transport as it looks with nothing playing. Every button opens the
/// music app, since there is no player to send a command to yet.
struct NotchMusicIdleTransport: View {
    var compact = false
    let openTitle: String
    /// The player's row gives each button an equal place across the island.
    var slot: CGFloat? = nil
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.notchForeground) private var foreground
    private var text: RadialMenuFeatureStrings { FeatureStrings.radialMenu(l10n.language) }
    private var height: CGFloat { compact ? 36 : 44 }

    var body: some View {
        HStack(spacing: 0) {
            button("play.fill", title: text.mediaPlayPause, size: compact ? 22 : slot == nil ? 26 : 28).frame(width: slot)
        }
        .frame(height: height)
    }

    private func button(_ symbol: String, title: String, size: CGFloat) -> some View {
        Button { NotchPreferredPlayer.open() } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: height, height: height)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: height / 2))
        .accessibilityLabel(title)
        // VoiceOver says what the press does: it opens the app, not a skip.
        .accessibilityHint(openTitle)
        .help(openTitle)
    }
}

struct NotchMusicTimeline: View {
    let playback: NotchPlayback
    @ObservedObject var service: NotchMusicService
    var tint: Color = .white
    /// The island's player sets the times beside the bar, as a phone's
    /// island does, which leaves its short row room for the artist.
    var timesBeside = false
    /// The lock screen's full-screen player, read from further away.
    var large = false
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrubPosition: Double?
    @State private var scrubTrack: RadialNowPlayingSnapshot?
    @State private var scrubContext: NotchPlaybackContext?
    @State private var pendingSeek: UUID?

    var body: some View {
        let height = large ? 42 : timesBeside ? NotchLayout.musicTimelineHeight : NotchLayout.musicHeroTimelineHeight
        ZStack {
            if playback.duration > 0 {
                TimelineView(.animation(minimumInterval: 1, paused: !playback.isPlaying)) { context in
                    let position = scrubPosition ?? playback.position(at: context.date)
                    let elapsedText = timestamp(position)
                    let remainingText = "−" + timestamp(playback.duration - position)
                    Group {
                        if timesBeside {
                            HStack(spacing: 8) {
                                // The song's longest reading holds each side's
                                // width, so the bar keeps its length as it plays.
                                ZStack(alignment: .leading) {
                                    Text(timestamp(playback.duration)).hidden()
                                    Text(elapsedText)
                                }
                                bar(position)
                                ZStack(alignment: .trailing) {
                                    Text("−" + timestamp(playback.duration)).hidden()
                                    Text(remainingText)
                                }
                            }
                        } else {
                            VStack(spacing: large ? 6 : 3) {
                                bar(position)
                                HStack {
                                    Text(elapsedText)
                                    Spacer()
                                    Text(remainingText)
                                }
                            }
                        }
                    }
                    .font(.system(size: large ? 14 : 10, weight: large ? .semibold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(large ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                }
                .transition(.opacity)
            } else {
                Color.clear
                    .transition(.opacity)
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: playback.duration > 0)
        .onChange(of: playback.track) { clearScrub() }
        .onChange(of: playback.commandContext) { clearScrub() }
        .onChange(of: playback.sampledAt) {
            if pendingSeek != nil, let scrubPosition,
               abs(playback.position(at: Date()) - scrubPosition) <= 2 { clearScrub() }
        }
        .task(id: pendingSeek) {
            guard pendingSeek != nil else { return }
            // Keep the released thumb still while the player responds,
            // but always return to observed playback if it ignores seeking.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            clearScrub()
        }
    }

    @ViewBuilder private func bar(_ position: TimeInterval) -> some View {
        let progress = playback.duration > 0 ? position / playback.duration : 0
        if service.canSeek {
            NotchLevelSlider(
                value: Binding(get: { position }, set: {
                    if scrubTrack == nil {
                        scrubTrack = playback.track
                        scrubContext = playback.commandContext
                    }
                    scrubPosition = $0
                }),
                label: FeatureStrings.notch(l10n.language).playbackPosition,
                range: 0...playback.duration,
                tint: tint,
                trackThickness: large ? 8 : nil,
                valueLabel: timestamp(position),
                easesChanges: scrubPosition == nil,
                scrollable: false,
                onEditingChanged: { editing in
                    if editing {
                        pendingSeek = nil
                    } else if let scrubPosition, let scrubTrack {
                        service.seek(to: scrubPosition, in: scrubTrack, context: scrubContext)
                        pendingSeek = UUID()
                    }
                })
                .frame(height: large ? 18 : 10)
                .disabled(service.commandPending)
        } else {
            NotchMeter(value: progress, height: large ? 8 : 6, tint: tint)
                .animation(reduceMotion || scrubPosition != nil ? nil : .smooth(duration: 0.28), value: progress)
        }
    }

    private func clearScrub() {
        pendingSeek = nil
        scrubPosition = nil
        scrubTrack = nil
        scrubContext = nil
    }

    private func timestamp(_ interval: TimeInterval) -> String {
        let seconds = Int(min(604_800, max(0, interval)))
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

