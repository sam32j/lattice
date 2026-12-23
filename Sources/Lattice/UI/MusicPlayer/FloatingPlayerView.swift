// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The floating player at any point between its three forms. Every frame,
/// size and opacity comes from `FloatingPlayerLayout`, so this view holds no
/// layout of its own that could disagree with the hand moving it.
struct FloatingPlayerView: View {
    @ObservedObject var model: FloatingPlayerModel
    let controller: FloatingPlayerController
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var artwork = MusicPlayerArtwork.shared
    @ObservedObject private var motion = MotionArtworkService.shared
    @ObservedObject private var l10n = L10n.shared
    /// The song before, while the player answers for the next one.
    @State private var last: NotchPlayback?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var playback: NotchPlayback? { music.playback ?? (music.awaitingPlayback ? last : nil) }
    private var tall: Bool { motion.cover?.shape == .tall && !reduceMotion }

    var body: some View {
        let layout = model.layout
        surface(layout)
            .frame(width: layout.size.width, height: layout.size.height)
            .scaleEffect(0.82 + 0.18 * model.presence)
            .opacity(min(1, max(0, model.presence * 1.6)))
            .scaleEffect(model.dragging ? 1.015 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: model.dragging)
            .offset(x: model.origin.x, y: model.origin.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
            .onAppear { songChanged() }
            .onChange(of: music.playback.map(NotchMusicIdentity.init)) { songChanged() }
            .onChange(of: music.automationAvailability?.access) { refreshModes() }
    }

    private func songChanged() {
        if let playback = music.playback { last = playback } else if !music.awaitingPlayback { last = nil }
        refreshModes()
    }

    private func refreshModes() {
        NotchShuffleService.shared.refresh(for: music.playback)
        NotchRepeatService.shared.refresh(for: music.playback)
        MusicFavoriteService.shared.refresh(for: music.playback)
    }

    private func surface(_ layout: FloatingPlayerLayout) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.cornerRadius, style: .continuous)
        return ZStack(alignment: .topLeading) {
            FloatingPlayerBackdrop(cornerRadius: layout.cornerRadius)
            colors.opacity(layout.ambientOpacity).allowsHitTesting(false)
            // Everything that is not a control moves the player, and a click
            // on it opens the next form.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { controller.surfaceClicked() }
                .gesture(DragGesture(minimumDistance: 3).onChanged { _ in controller.beginDrag() })
                .accessibilityHidden(true)
            halo(layout)
            cover(layout)
            compactTitle(layout)
            // Both forms' controls stay in place, unseen: building either in
            // the middle of a gesture would cost it a few frames.
            ZStack(alignment: .topLeading) {
                compactControls(layout).accessibilityHidden(layout.playerControlsOpacity < 0.5)
                expanded(layout).accessibilityHidden(layout.expandedOpacity < 0.5)
            }
            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
            .mask { FloatingPlayerBottomFade(length: layout.bottomFade) }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(.white.opacity(0.16), lineWidth: 0.5).allowsHitTesting(false)
        }
        .background { FloatingPlayerShadow(cornerRadius: layout.cornerRadius).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(FeatureStrings.musicPlayer(l10n.language).title)
    }

    // MARK: Cover

    @ViewBuilder private var colors: some View {
        ZStack {
            Color(white: 0.13)
            if let colors = artwork.colors {
                ZStack {
                    Image(nsImage: colors.image).resizable().interpolation(.high)
                    Color.black.opacity(colors.shade)
                }
                .id(ObjectIdentifier(colors.image))
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: artwork.colors.map { ObjectIdentifier($0.image) })
    }

    /// The cover's own colours carried on around it while it is on its way
    /// to the surface's edges. However light or dark it is, there is nothing
    /// for its outline to stand out against.
    @ViewBuilder private func halo(_ layout: FloatingPlayerLayout) -> some View {
        if let colors = artwork.colors {
            let frame = layout.coverFrame(tall: tall)
            let width = frame.maxX * 2, height = frame.maxY * 2
            Image(nsImage: colors.halo).resizable().interpolation(.high)
                .frame(width: width, height: height)
                .mask {
                    LinearGradient(stops: LockScreenPlayerLayout.easedStops(from: 0.5, to: 0.92), startPoint: .leading, endPoint: .trailing)
                }
                .mask {
                    LinearGradient(stops: LockScreenPlayerLayout.easedStops(from: 0.36, to: min(0.98, layout.size.height / height)),
                                   startPoint: .top, endPoint: .bottom)
                }
                .opacity(layout.haloOpacity)
                .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
                .allowsHitTesting(false)
        }
    }

    private func cover(_ layout: FloatingPlayerLayout) -> some View {
        let frame = layout.coverFrame(tall: tall)
        let melt = layout.coverMelt
        // Its lower edge melts away, and a corner there would show in the melt.
        let top = layout.coverRadius, bottom = top * CGFloat(1 - melt)
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                           bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
        return ZStack {
            FloatingPlayerCover(image: artwork.cover ?? music.artwork, track: playback?.track, side: min(frame.width, frame.height))
            if model.onScreen {
                MotionArtworkView(cover: motion.cover, isPlaying: playback?.isPlaying == true && layout.motionOpacity > 0.01)
                    .opacity(layout.motionOpacity)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.14 * (1 - melt)), lineWidth: 0.5) }
        .mask { FloatingPlayerCoverMelt(melt: melt) }
        .mask { FloatingPlayerEdgeFade(edges: layout.coverEdges(tall: tall), axis: .horizontal, length: frame.width) }
        .mask { FloatingPlayerEdgeFade(edges: layout.coverEdges(tall: tall), axis: .vertical, length: frame.height) }
        .overlay(alignment: .bottomTrailing) { badge.opacity(layout.badgeOpacity).offset(x: 5, y: 5) }
        .offset(x: frame.minX, y: frame.minY)
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: tall)
    }

    /// The app playing, on the corner of its cover.
    @ViewBuilder private var badge: some View {
        if music.artwork != nil, let icon = playback.flatMap({ RadialNowPlayingApplication.icon(for: $0.track) }) {
            Image(nsImage: icon).resizable().interpolation(.high)
                .frame(width: 20, height: 20)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
    }

    // MARK: Compact forms

    private var title: String {
        playback?.track.title ?? (playback == nil ? FeatureStrings.radialMenu(l10n.language).mediaNothingPlaying
                                  : FeatureStrings.radialMenu(l10n.language).mediaNowPlaying)
    }
    private var subtitle: String? {
        if music.commandFailed { return FeatureStrings.notchMusicExtras(l10n.language).playbackFailed }
        guard let playback else { return NotchPreferredPlayer.current().map(NotchPreferredPlayer.openTitle(for:)) }
        return playback.track.artist ?? playback.track.album
    }

    private func compactTitle(_ layout: FloatingPlayerLayout) -> some View {
        let frame = layout.compactTitleFrame
        return ZStack(alignment: .topLeading) {
            FloatingPlayerTitle(title: title, subtitle: subtitle, titleSize: 13.5, subtitleSize: 12)
                .frame(width: max(0, frame.width), height: frame.height, alignment: .leading)
                .offset(x: frame.minX, y: frame.minY)
            NotchLiveEqualizerBars(isPlaying: playback?.isPlaying == true, bars: 6, barWidth: 2.6, height: 20,
                                   tint: music.artworkTint?.color ?? .primary, palette: music.artworkGlowPalette.map(\.color))
                .opacity(playback == nil ? 0 : 1)
                .position(layout.compactBarsCenter)
        }
        .opacity(layout.compactOpacity)
        .blur(radius: CGFloat(1 - layout.compactOpacity) * 6)
        .allowsHitTesting(false)
    }

    private func compactControls(_ layout: FloatingPlayerLayout) -> some View {
        let timeline = layout.compactTimelineFrame, transport = layout.compactTransportFrame
        let slot = transport.width / 5
        return ZStack(alignment: .topLeading) {
            if let playback {
                NotchMusicTimeline(playback: playback, service: music, tint: music.artworkTint?.color ?? .primary, timesBeside: true)
                    .frame(width: max(0, timeline.width), height: timeline.height)
                    .offset(x: timeline.minX, y: timeline.minY)
            }
            HStack(spacing: 0) {
                Group {
                    if NotchQueueSupport.isEnabled(), playback != nil { listButton(.queue) }
                }
                .frame(width: slot)
                Group {
                    if let playback {
                        NotchMusicTransport(playback: playback, slot: slot)
                    } else {
                        NotchMusicIdleTransport(openTitle: subtitle ?? title, slot: slot * 3)
                    }
                }
                .frame(width: slot * 3)
                Group {
                    if AppFeature.mixer.isAvailable { NotchMusicOutputButton(compact: true) }
                }
                .frame(width: slot)
            }
            .frame(width: transport.width, height: transport.height)
            .offset(x: transport.minX, y: transport.minY)
        }
        .environment(\.notchForeground, .primary)
        .opacity(layout.playerControlsOpacity)
        .blur(radius: CGFloat(1 - layout.playerControlsOpacity) * 6)
        .offset(y: layout.playerControlsOffset)
        .allowsHitTesting(layout.playerControlsOpacity > 0.6)
    }

    private func listButton(_ list: FloatingPlayerModel.List) -> some View {
        let extras = FeatureStrings.notchMusicExtras(l10n.language)
        return NotchIconButton(symbol: list == .queue ? "list.bullet" : "quote.bubble",
                               title: list == .queue ? extras.queue : extras.lyrics,
                               selected: model.list == list) { controller.toggleList(list) }
            .environment(\.notchRoundControls, true)
    }

    // MARK: Tall form

    private func expanded(_ layout: FloatingPlayerLayout) -> some View {
        let title = layout.expandedTitleFrame
        return ZStack(alignment: .topLeading) {
            FloatingPlayerTitle(title: self.title, subtitle: subtitle, titleSize: 17, subtitleSize: 14)
                .frame(width: max(0, title.width), height: title.height, alignment: .leading)
                .offset(x: title.minX, y: title.minY)
                .allowsHitTesting(false)
            HStack(spacing: 8) {
                FloatingPlayerFavoriteButton()
                FloatingPlayerRoundButton(symbol: "ellipsis", title: FeatureStrings.musicPlayer(l10n.language).more) {
                    controller.popUpMenu()
                }
            }
            .frame(width: 66, alignment: .trailing)
            .position(layout.expandedButtonsCenter)
            if let list = model.list, let playback, layout.panelOpacity > 0.01 {
                Group {
                    switch list {
                    case .queue: NotchQueueView(playback: playback)
                    case .lyrics: NotchLyricsView(playback: playback)
                    }
                }
                .id(list)
                .frame(width: layout.panelFrame.width, height: layout.panelFrame.height)
                .opacity(layout.panelOpacity)
                .offset(x: layout.panelFrame.minX, y: layout.panelFrame.minY + CGFloat(1 - layout.panel) * 40)
            }
            if let playback {
                NotchMusicTimeline(playback: playback, service: music, tint: .white)
                    .placed(layout.expandedTimelineFrame)
                NotchMusicTransport(playback: playback, slot: layout.expandedTransportFrame.width / 3, large: true)
                    .placed(layout.expandedTransportFrame)
            } else {
                NotchMusicIdleTransport(openTitle: subtitle ?? self.title)
                    .placed(layout.expandedTransportFrame)
            }
            if AppFeature.mixer.isAvailable {
                HStack(spacing: 8) {
                    NotchMusicVolumeControls()
                    Image(systemName: "speaker.wave.3.fill").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .accessibilityHidden(true)
                }
                .placed(layout.expandedVolumeFrame)
            }
            footer.placed(layout.expandedFooterFrame)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .opacity(layout.expandedOpacity)
        .blur(radius: CGFloat(1 - layout.expandedOpacity) * 8)
        .offset(y: layout.expandedOffset)
        .allowsHitTesting(layout.expandedOpacity > 0.6)
    }

    private var footer: some View {
        HStack(spacing: 0) {
            Group {
                if NotchQueueSupport.isEnabled(), playback != nil { listButton(.queue) } else { Color.clear }
            }
            .frame(width: 34)
            Spacer(minLength: 4)
            if AppFeature.mixer.isAvailable { NotchMusicOutputButton(compact: true, showsName: true) }
            Spacer(minLength: 4)
            Group {
                if NotchLyricsSupport.isEnabled(), playback != nil { listButton(.lyrics) } else { Color.clear }
            }
            .frame(width: 34)
        }
    }
}

/// Lets the cover's lower part go into the colours behind it. It is gone a
/// little before the picture ends, so the end itself never shows as a line.
private struct FloatingPlayerCoverMelt: View {
    let melt: Double

    var body: some View {
        LinearGradient(stops: (0...8).map { step in
            let t = Double(step) / 8
            return .init(color: .black.opacity(1 - melt * t * t * (3 - 2 * t)), location: 0.5 + 0.44 * t)
        }, startPoint: .top, endPoint: .bottom)
    }
}

/// Contents the surface has no room for yet fade toward its lower edge
/// instead of being cut by it.
private struct FloatingPlayerBottomFade: View {
    let length: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(stops: LockScreenPlayerLayout.easedStops(from: 0, to: 0.9), startPoint: .top, endPoint: .bottom)
                .frame(height: length)
        }
    }
}

/// Lets the cover's edges go into the colours behind them.
private struct FloatingPlayerEdgeFade: View {
    let edges: FloatingPlayerLayout.Melt
    let axis: Axis
    let length: CGFloat

    var body: some View {
        let near = axis == .horizontal ? edges.leading : edges.top, far = axis == .horizontal ? edges.trailing : 0
        let steps = (0...4).map { CGFloat($0) / 4 }
        func color(_ t: CGFloat, _ room: CGFloat) -> Color {
            // The last points of room take the melt with them.
            .black.opacity(1 - edges.strength * Double(min(1, room / 4)) * Double(1 - t * t * (3 - 2 * t)))
        }
        let total = max(1, length)
        return LinearGradient(stops: steps.map { .init(color: color($0, near), location: near * $0 / total) }
                              + steps.reversed().map { .init(color: color($0, far), location: 1 - far * $0 / total) },
                              startPoint: axis == .horizontal ? .leading : .top, endPoint: axis == .horizontal ? .trailing : .bottom)
    }
}

private extension View {
    func placed(_ frame: CGRect) -> some View {
        self.frame(width: max(0, frame.width), height: frame.height).offset(x: frame.minX, y: frame.minY)
    }
}

private struct FloatingPlayerTitle: View {
    let title: String
    let subtitle: String?
    let titleSize: CGFloat
    let subtitleSize: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: subtitleSize, weight: .medium))
                    .opacity(0.65)
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .contentTransition(.opacity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: title)
    }
}

/// The still cover, which fades from one song to the next.
private struct FloatingPlayerCover: View {
    let image: NSImage?
    let track: RadialNowPlayingSnapshot?
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let image {
                // Laid over a clear plate: a picture that fills must not
                // push its frame wider than the cover.
                Color.clear.overlay { Image(nsImage: image).resizable().interpolation(.high).scaledToFill() }
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
            } else {
                Color(white: 0.1).overlay {
                    if let icon = track.flatMap(RadialNowPlayingApplication.icon(for:)) {
                        Image(nsImage: icon).resizable().interpolation(.high).scaledToFit().padding(side * 0.16)
                    } else {
                        Image(systemName: "music.note").resizable().scaledToFit()
                            .foregroundStyle(.white.opacity(0.45))
                            .frame(width: side * 0.32, height: side * 0.32)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: image.map(ObjectIdentifier.init))
        .accessibilityHidden(true)
    }
}

private struct FloatingPlayerRoundButton: View {
    let symbol: String
    let title: String
    var tint: Color = .white
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: symbol)
                .frame(width: 29, height: 29)
                .background(.white.opacity(0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 15))
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct FloatingPlayerFavoriteButton: View {
    @ObservedObject private var favorite = MusicFavoriteService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        if favorite.isOffered {
            let text = FeatureStrings.musicPlayer(l10n.language)
            FloatingPlayerRoundButton(symbol: favorite.favorited == true ? "star.fill" : "star",
                                      title: favorite.favorited == true ? text.unfavorite : text.favorite) { favorite.toggle() }
                .disabled(favorite.pending)
                .accessibilityAddTraits(favorite.favorited == true ? .isSelected : [])
        }
    }
}

/// What the compact forms stand on: the system's own glass, or its frosted
/// material before macOS 26.
private struct FloatingPlayerBackdrop: View {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            FloatingPlayerMaterial(cornerRadius: cornerRadius)
        }
    }
}

private struct FloatingPlayerMaterial: NSViewRepresentable {
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSView {
#if compiler(>=6.2)
        if #available(macOS 26, *), LiquidGlassSupport.isSupported {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = cornerRadius
            return glass
        }
#endif
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        view.layer?.cornerRadius = cornerRadius
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
#if compiler(>=6.2)
        if #available(macOS 26, *), let glass = view as? NSGlassEffectView {
            if glass.cornerRadius != cornerRadius { glass.cornerRadius = cornerRadius }
            return
        }
#endif
        view.layer?.cornerRadius = cornerRadius
    }
}

/// The surface's shadow alone, cut out under the glass, which would show it.
private struct FloatingPlayerShadow: NSViewRepresentable {
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> ShadowView { ShadowView() }
    func updateNSView(_ view: ShadowView, context: Context) { view.radius = cornerRadius }

    final class ShadowView: NSView {
        private let shade = CALayer()
        private let hole = CAShapeLayer()
        var radius: CGFloat = 0 { didSet { if radius != oldValue { needsLayout = true } } }

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = false
            shade.shadowColor = NSColor.black.cgColor
            shade.shadowOpacity = 0.32
            shade.shadowRadius = 17
            shade.shadowOffset = CGSize(width: 0, height: -7)
            hole.fillRule = .evenOdd
            shade.mask = hole
            layer?.addSublayer(shade)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shade.frame = bounds
            let outline = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: bounds).cgPath
            shade.shadowPath = outline
            let mask = CGMutablePath()
            mask.addRect(bounds.insetBy(dx: -60, dy: -60))
            mask.addPath(outline)
            hole.path = mask
            CATransaction.commit()
        }
    }
}
