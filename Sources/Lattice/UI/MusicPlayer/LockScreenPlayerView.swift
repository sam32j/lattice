// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The song over the whole lock screen: its cover as tall as the display and
/// carried on to both sides, the player's controls on it, and the queue or
/// the lyrics beside it. It covers the system's clock and login controls, so
/// it draws a clock of its own, and the handle under the camera or the small
/// button by the title brings them back. The panel never takes the keyboard:
/// a password can be typed, or a finger laid on Touch ID, at any time.
struct LockScreenPlayerView: View {
    @ObservedObject var model: NotchLockScreenModel
    let size: CGSize
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var artwork = MusicPlayerArtwork.shared
    @ObservedObject private var motion = MotionArtworkService.shared
    @ObservedObject private var mixer = AppVolumeMixer.shared
    @ObservedObject private var shuffle = NotchShuffleService.shared
    @ObservedObject private var repeating = NotchRepeatService.shared
    @ObservedObject private var favorite = MusicFavoriteService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var stage: LockScreenStage?
    @State private var ground: CGImage?
    @State private var choosingOutput = false
    @State private var leaving: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var extras: NotchMusicExtrasStrings { FeatureStrings.notchMusicExtras(l10n.language) }
    /// A moving cover, unless motion is to be kept down.
    private var moving: MotionArtworkService.Cover? {
        reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled ? nil : motion.cover
    }

    var body: some View {
        let playback = music.playback
        let shown = model.fills(playback, cover: music.artwork)
        ZStack {
            if shown, let playback {
                scene(playback).transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: shown)
        .environment(\.colorScheme, .dark)
        .onAppear { songChanged() }
        .onChange(of: music.playback.map(NotchMusicIdentity.init)) { songChanged() }
        .onChange(of: model.panel) {
            // Nothing the app has put off may land while the scene moves.
            InterfaceMotionHold.hold(for: 0.9)
            syncPanel()
        }
        .onChange(of: model.artworkShown) {
            choosingOutput = false
            songChanged()
        }
        .task(id: LockScreenStage.Source(cover: artwork.cover ?? music.artwork, motion: moving, size: size)) {
            let source = LockScreenStage.Source(cover: artwork.cover ?? music.artwork, motion: moving, size: size)
            guard let made = await LockScreenStage.make(source), !Task.isCancelled else { return }
            stage = made
        }
        .onChange(of: artwork.colors.map { ObjectIdentifier($0.image) }, initial: true) {
            ground = LockScreenStage.ground(artwork.colors, size: size)
        }
    }

    private func songChanged() {
        if model.artworkShown {
            shuffle.refresh(for: music.playback)
            repeating.refresh(for: music.playback)
            favorite.refresh(for: music.playback)
        }
        syncPanel()
    }

    private func syncPanel() {
        // Every scene goes by one name, so only the one shown may speak for it.
        guard NotchLockScreenService.shared.isShowing(model) else { return }
        let panel = model.artworkShown ? model.panel : nil
        let details = MusicPlayerDetails.shared, viewer = NotchLockScreenService.viewer
        if panel == .lyrics { details.setLyrics(true, playback: music.playback, for: viewer) }
        if panel == .queue { details.setQueue(true, for: viewer) }
        // A list on its way out is still seen, so it keeps its rows until it
        // has gone.
        leaving?.cancel()
        leaving = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled, NotchLockScreenService.shared.isShowing(model) else { return }
            if panel != .lyrics { details.setLyrics(false, playback: music.playback, for: viewer) }
            if panel != .queue { details.setQueue(false, for: viewer) }
        }
    }

    // MARK: Scene

    private func scene(_ playback: NotchPlayback) -> some View {
        let layout = LockScreenPlayerLayout(size: size, open: model.panel != nil)
        let unit = layout.unit
        return ZStack(alignment: .topLeading) {
            ambient
            cover(playback, layout: layout)
            shades(layout)
            clock(layout)
            handle.position(layout.handle)
            NotchLockScreenActivities(model: model, size: CGSize(width: layout.column.width, height: 30), embedded: true)
                .position(x: layout.column.midX, y: layout.activities)
            controls(playback, unit: unit)
                .frame(width: layout.column.width, height: layout.column.height, alignment: .top)
                // Moved as one: a part with a motion of its own would
                // otherwise arrive before the rest.
                .geometryGroup()
                .offset(x: layout.column.minX, y: layout.column.minY)
            if let panel = model.panel {
                Group {
                    switch panel {
                    case .queue: LockScreenQueueView(playback: playback, unit: unit)
                    case .lyrics: NotchLyricsView(playback: playback, textSize: 30 * unit)
                    }
                }
                .frame(width: layout.list.width, height: layout.list.height)
                .geometryGroup()
                .offset(x: layout.list.minX, y: layout.list.minY)
                .id(panel)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: 60)))
            }
            footer(layout)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .foregroundStyle(.white)
        .contentShape(Rectangle())
        .onTapGesture { choosingOutput = false }
        .animation(reduceMotion ? nil : LockScreenCover.animation, value: model.panel)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: choosingOutput)
    }

    /// The cover's own colours, behind the list and wherever the cover ends.
    private var ambient: some View {
        ZStack {
            Color(white: 0.1)
            if let colors = artwork.colors {
                ZStack {
                    Image(nsImage: colors.image).resizable().interpolation(.high)
                    Color.black.opacity(colors.shade * 0.8)
                }
                .id(ObjectIdentifier(colors.image))
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: artwork.colors.map { ObjectIdentifier($0.image) })
    }

    private func cover(_ playback: NotchPlayback, layout: LockScreenPlayerLayout) -> some View {
        LockScreenCover(stage: stage, ground: ground, shift: layout.shift, open: model.panel != nil,
                        isPlaying: playback.isPlaying, animates: !reduceMotion)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// White type has to read on any cover, so the picture darkens under it,
    /// more on a light one.
    private func shades(_ layout: LockScreenPlayerLayout) -> some View {
        let shade = artwork.colors?.shade ?? 0.4
        return ZStack {
            LinearGradient(stops: [.init(color: .black.opacity(0.12 + shade * 0.45), location: 0),
                                   .init(color: .clear, location: 0.24)], startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: LockScreenPlayerLayout.easedStops(from: 0.94, to: 0.42, opacity: 0.3 + shade * 0.75),
                           startPoint: .top, endPoint: .bottom)
            // A light cover's border would run along the bottom as a line.
            LinearGradient(stops: LockScreenPlayerLayout.easedStops(from: 0.935, to: 0.74, opacity: min(0.8, shade * 1.3)),
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }

    private func clock(_ layout: LockScreenPlayerLayout) -> some View {
        TimelineView(.everyMinute) { context in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(context.date, format: .dateTime.hour().minute()).fontWeight(.semibold).monospacedDigit()
                Text(context.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .fontWeight(.medium).opacity(0.78)
            }
            .font(.system(size: 34 * layout.unit))
            .lineLimit(1)
            .fixedSize()
            .shadow(color: .black.opacity(0.35), radius: 12, y: 1)
        }
        // One text at two sizes: a font that changes would redraw, not move.
        .scaleEffect(model.panel == nil ? 1 : 0.56, anchor: model.panel == nil ? .center : .trailing)
        .frame(width: layout.clock.width, height: layout.clock.height, alignment: model.panel == nil ? .center : .trailing)
        .offset(x: layout.clock.minX, y: layout.clock.minY)
        .allowsHitTesting(false)
    }

    private var handle: some View {
        Button { model.artworkShown = false } label: {
            Capsule().fill(.white.opacity(0.8))
                .frame(width: 50, height: 6)
                .shadow(color: .black.opacity(0.25), radius: 4)
                .frame(width: 130, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(FeatureStrings.musicPlayer(l10n.language).hideArtwork)
        .accessibilityLabel(FeatureStrings.musicPlayer(l10n.language).hideArtwork)
    }

    // MARK: Controls

    private func controls(_ playback: NotchPlayback, unit: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 3 * unit) {
                    Text(playback.track.title ?? FeatureStrings.radialMenu(l10n.language).mediaNowPlaying)
                        .font(.system(size: 23 * unit, weight: .bold))
                    if let artist = playback.track.artist ?? playback.track.album {
                        Text(artist).font(.system(size: 19 * unit, weight: .medium)).opacity(0.82)
                    }
                }
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: playback.track)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Only a mark already read: asking for it would open a
                // permission prompt no one can answer here.
                if favorite.isOffered, let favorited = favorite.favorited {
                    let text = FeatureStrings.musicPlayer(l10n.language)
                    glyph(favorited ? "star.fill" : "star", title: favorited ? text.unfavorite : text.favorite, unit: unit) { favorite.toggle() }
                        .disabled(favorite.pending)
                }
                glyph("arrow.down.right.and.arrow.up.left", title: FeatureStrings.musicPlayer(l10n.language).hideArtwork, unit: unit) {
                    model.artworkShown = false
                }
            }
            .frame(height: 58 * unit)
            NotchMusicTimeline(playback: playback, service: music, large: true)
                .padding(.top, 26 * unit)
            HStack(spacing: 0) {
                Color.clear.frame(width: 48).overlay {
                    if shuffles { modeButton("shuffle", title: extras.shuffle, active: shuffle.enabled == true) { shuffle.toggle() }
                        .disabled(!shuffle.allowed) }
                }
                Spacer(minLength: 0)
                NotchLockScreenTransport(playback: playback, scale: 1.45 * unit, spacing: 64 * unit)
                Spacer(minLength: 0)
                Color.clear.frame(width: 48).overlay {
                    if let mode = repeats {
                        modeButton(mode.symbol, title: mode.localizedTitle(l10n.language), active: mode != .off) { repeating.cycle() }
                            .disabled(repeating.pending)
                    }
                }
            }
            .frame(height: 66 * unit)
            .padding(.top, 14 * unit)
            if AppFeature.mixer.isAvailable, let volume = mixer.systemOutputVolume {
                volumeRow(volume).padding(.top, 22 * unit)
            }
        }
        .shadow(color: .black.opacity(0.28), radius: 8, y: 1)
    }

    /// Switches the player has answered for, never one still to be allowed.
    private var shuffles: Bool { shuffle.availability?.access == .granted && shuffle.enabled != nil }
    private var repeats: NotchMusicRepeatMode? { repeating.availability?.access == .granted ? repeating.mode : nil }

    private func glyph(_ symbol: String, title: String, unit: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20 * unit, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 22))
        .accessibilityLabel(title)
    }

    private func modeButton(_ symbol: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .opacity(active ? 1 : 0.72)
                .frame(width: 44, height: 44)
                .background(.white.opacity(active ? 0.26 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12))
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func volumeRow(_ volume: Double) -> some View {
        HStack(spacing: 14) {
            Button { if let muted = mixer.systemOutputMuted { mixer.requestOutputAdjustment(muted: !muted) } } label: {
                Image(systemName: mixer.systemOutputMuted == true ? "speaker.slash.fill" : "speaker.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 22, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(mixer.systemOutputMuted == nil)
            .accessibilityLabel(mixer.systemOutputMuted == true ? l10n.s.actionUnmute : l10n.s.actionMute)
            NotchLevelSlider(value: Binding(get: { mixer.systemOutputMuted == true ? 0 : volume },
                                            set: { mixer.requestOutputAdjustment(volume: $0) }),
                             label: FeatureStrings.notch(l10n.language).volume, trackThickness: 6, easesChanges: true)
                .frame(height: 28)
            Image(systemName: "speaker.wave.3.fill").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
        }
    }

    // MARK: Bottom row

    private func footer(_ layout: LockScreenPlayerLayout) -> some View {
        ZStack(alignment: .topLeading) {
            if AppFeature.mixer.isAvailable, !mixer.outputDevices.isEmpty {
                let current = mixer.outputDevices.first { $0.uid == mixer.currentOutputDeviceUID }
                VStack(alignment: .leading, spacing: 12) {
                    // Drawn here: a menu would open behind the lock screen.
                    if choosingOutput { outputs.transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottomLeading))) }
                    HStack(spacing: 12) {
                        circle(NotchMusicOutputButton.symbol(for: current), title: l10n.s.mixerSystemOutputTitle, active: choosingOutput) {
                            choosingOutput.toggle()
                        }
                        Text(current?.name ?? l10n.s.mixerSystemOutputTitle)
                            .font(.system(size: 15, weight: .semibold)).lineLimit(1)
                            .shadow(color: .black.opacity(0.35), radius: 6)
                    }
                }
                .frame(width: 340, height: 420, alignment: .bottomLeading)
                .offset(x: layout.margin, y: layout.footer + 22 - 420)
            }
            HStack(spacing: 12) {
                if model.gates.lyrics { panelButton(.lyrics, symbol: "quote.bubble", title: extras.lyrics) }
                if model.gates.queue { panelButton(.queue, symbol: "list.bullet", title: extras.queue) }
            }
            .frame(width: 120, height: 44, alignment: .trailing)
            .offset(x: size.width - layout.margin - 120, y: layout.footer - 22)
        }
    }

    private func panelButton(_ panel: NotchLockScreenModel.Panel, symbol: String, title: String) -> some View {
        circle(symbol, title: title, active: model.panel == panel) { model.panel = model.panel == panel ? nil : panel }
    }

    private func circle(_ symbol: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(active ? .black.opacity(0.8) : .white)
                .frame(width: 44, height: 44)
                .background(.white.opacity(active ? 0.9 : 0), in: Circle())
                .modifier(NotchLockScreenGlass(cornerRadius: 22))
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 22))
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var outputs: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(mixer.outputDevices.filter(\.canBeDefaultOutput).prefix(7)) { device in
                let current = device.uid == mixer.currentOutputDeviceUID
                Button {
                    _ = mixer.setUniversalOutputDeviceUID(device.uid)
                    choosingOutput = false
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: NotchMusicOutputButton.symbol(for: device)).frame(width: 24)
                        Text(device.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        if current { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .contentShape(Rectangle())
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 12, lifts: false))
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
        .padding(8)
        .frame(width: 290)
        .modifier(NotchLockScreenGlass(cornerRadius: 22))
    }
}

/// What plays next, at the size of a whole display. A press on a song plays
/// it, where the player allows that.
private struct LockScreenQueueView: View {
    let playback: NotchPlayback
    let unit: CGFloat
    @ObservedObject private var service = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared
    private var text: NotchMusicExtrasStrings { FeatureStrings.notchMusicExtras(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14 * unit) {
            HStack(spacing: 10) {
                Text(text.queue).font(.system(size: 26 * unit, weight: .bold))
                Spacer(minLength: 0)
                if service.queueLoading || service.queueActionPending { ProgressView().controlSize(.small) }
            }
            if service.queueActionFailed {
                Text(text.actionFailed).font(.system(size: 14, weight: .medium)).foregroundStyle(.orange)
            }
            if let queue = service.upcoming, !service.upcomingRows.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(service.upcomingRows) { item in
                            Button { service.playQueued(item) } label: { row(item) }
                                .buttonStyle(NotchButtonStyle(cornerRadius: 12, lifts: false))
                                .allowsHitTesting(queue.canPlay && !service.queueActionPending && !service.upcomingIsHeld)
                                .accessibilityLabel("\(text.playNow): \(item.title)")
                        }
                    }
                }
                .scrollIndicators(.never)
                .notchScrollEdgeFade(length: 30)
            } else if !service.queueLoading {
                Text(service.upcoming == nil ? text.queueUnavailable : text.queueEmpty)
                    .font(.system(size: 17 * unit, weight: .medium)).opacity(0.7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 6, y: 1)
    }

    private func row(_ item: NotchQueueItem) -> some View {
        HStack(spacing: 14 * unit) {
            NotchArtwork(image: service.upcomingArtwork[item.id], size: 58 * unit)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.system(size: 18 * unit, weight: .bold))
                if !item.artist.isEmpty { Text(item.artist).font(.system(size: 15 * unit, weight: .medium)).opacity(0.75) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 74 * unit)
            .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.2)).frame(height: 0.5) }
        }
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
    }
}

extension LockScreenPlayerLayout {
    /// Opaque at one place and gone at the other, eased at both ends: a
    /// straight fade shows where it begins.
    static func easedStops(from: CGFloat, to: CGFloat, opacity: Double = 1) -> [Gradient.Stop] {
        let stops = (0...8).map { step in
            let t = CGFloat(step) / 8
            return Gradient.Stop(color: .black.opacity(opacity * Double(1 - t * t * (3 - 2 * t))), location: from + (to - from) * t)
        }
        return from <= to ? stops : stops.reversed()
    }
}
