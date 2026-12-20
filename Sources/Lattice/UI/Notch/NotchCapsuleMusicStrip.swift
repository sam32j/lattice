// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

private typealias CapsuleLayout = NotchCapsuleLayout

/// Playing music: the cover in the round end, concentric with it, the title
/// in the middle and the bars at the other end.
struct NotchCapsuleMusicStrip: View {
    @ObservedObject var service: NotchService
    var snapshot: NotchCompactMusicSnapshot? = nil
    /// The surface the strip fills; a departing strip keeps its own.
    var size: CGSize? = nil
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    /// The island's own capsule answers the pointer. A copy on another
    /// display or a strip on its way out only shows the song.
    var interactive = false
    var trackNotice: NotchNotice? = nil
    @ObservedObject private var swipe = NotchMusicSwipeState.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var geometry: NotchGeometry { snapshot?.geometry ?? displayGeometry ?? service.geometry }
    /// A new song stays off the strip until its notice has shown it, and a
    /// held song through a reading from its player without a name.
    private var shown: NotchCompactMusicSnapshot? {
        if let trackNotice { return snapshot ?? service.noticedMusic(for: trackNotice) }
        return snapshot ?? service.heldMusic ?? (interactive ? service.musicStripStandIn(for: music.playback) : nil)
    }
    private var playback: NotchPlayback? { shown?.playback ?? music.playback }
    private var artwork: NSImage? { shown == nil ? music.artwork : shown?.artwork }
    private var tint: NotchArtworkTint? { shown == nil ? music.artworkTint : shown?.tint }
    private var palette: [Color] { (shown == nil ? music.artworkGlowPalette : shown?.palette ?? []).map(\.color) }
    private var title: String { trackNotice?.title ?? playback?.track.title ?? FeatureStrings.radialMenu(l10n.language).mediaNowPlaying }
    private var artist: String? {
        let text = (trackNotice?.detail ?? playback?.track.artist)?.trimmingCharacters(in: .whitespaces)
        return text?.isEmpty == false ? text : nil
    }
    /// The song the strip shows, as its title and artist name it.
    private var song: String { title + "\u{1F}" + (artist ?? "") }
    private var live: Bool { interactive && snapshot == nil }
    private var showsControl: Bool { live && service.musicStripShowsControl }
    /// A click's request shows at once, before the player says so.
    private var playing: Bool { (live ? service.musicStripRequest : nil) ?? playback?.isPlaying == true }

    var body: some View {
        let side = CapsuleLayout.artworkSide(geometry)
        // A song is named as it starts and while the pointer rests on its
        // cover, and a strip on its way out leaves as it was. Otherwise the
        // cover and bars say enough.
        let named = !service.peeking && (trackNotice != nil || service.capsuleMusicTitleShown || (live ? service.musicStripNamesSong : snapshot?.namesSong == true))
        let restingSize = NotchMusicNoticeLayout.capsuleSize(title: named ? title : nil, artist: artist, geometry: geometry)
        let rowSize = size ?? restingSize
        // While hovered, the unnamed pill grows symmetrically by `rowSize.width - restingSize.width`
        // (including shoulder growth or full pulse width), widening the gap between cover and bars.
        // Keeping that exact extra gap when the left title wing opens prevents the cover from snapping
        // back to the right, while an unhovered track review leaves `hoveredGap = 0` so the art stays put.
        let hoveredGap = live && service.hoverEmphasized ? max(0, rowSize.width - restingSize.width) : 0
        NotchCapsuleRow(size: rowSize, geometry: geometry, leading: 0, trailing: 0) {
            HStack(spacing: 0) {
                if named {
                    Button { service.openDefault() } label: {
                        NotchSongTitleFade(song: song, title: title, artist: artist, alignment: .trailing) { labelTitle, labelArtist in
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(labelTitle).font(Font(NotchMusicStripLayout.titleFont as CTFont)).lineLimit(1)
                                if let labelArtist {
                                    Text(labelArtist).font(Font(NotchMusicStripLayout.artistFont as CTFont))
                                        .foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, CapsuleLayout.endPadding)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
                    .contentShape(Rectangle())
                    .onHover { if live { service.hoverMusicStrip(.cover, entered: $0) } }
                }
                Button { service.open(.music) } label: {
                    NotchSongCoverFlip(song: song, artwork: artwork, side: side, radius: side / 2, source: playback?.track)
                }
                .buttonStyle(.plain)
                .padding(.leading, named ? 0 : CapsuleLayout.artworkInset(geometry))
                .frame(maxHeight: .infinity)
                .layoutPriority(1)
                .contentShape(Rectangle())
                .onHover { if live { service.hoverMusicStrip(.cover, entered: $0) } }
                // As far from the bars as without the name: only the words come and go.
                if named { Color.clear.frame(width: CapsuleLayout.musicGap(geometry) + hoveredGap) }
                else {
                    Button { service.openDefault() } label: {
                        Spacer(minLength: CapsuleLayout.endPadding).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    if !service.toggleMusicStripSong() { service.open(.music) }
                } label: {
                    NotchMusicSwipeVisualizer(frame: live ? swipe.frame : .init(), height: CapsuleLayout.barsHeight(geometry)) {
                        ZStack {
                            NotchLiveEqualizerBars(isPlaying: playing && !showsControl,
                                                   bars: NotchLayout.compactMusicBarCount,
                                                   barWidth: NotchLayout.compactMusicBarWidth,
                                                   height: CapsuleLayout.barsHeight(geometry),
                                                   tint: tint?.color ?? palette.first ?? .white,
                                                   palette: palette)
                                .opacity(showsControl ? 0 : 1)
                            if showsControl {
                                NotchMusicStripButton(playing: playing, tint: tint?.color ?? palette.first ?? .white,
                                                      height: CapsuleLayout.barsHeight(geometry))
                                    .transition(.opacity)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: showsControl)
                .padding(.trailing, CapsuleLayout.endPadding)
                .frame(maxHeight: .infinity)
                .layoutPriority(1)
                .contentShape(Rectangle())
                .onHover { if live { service.hoverMusicStrip(.bars, entered: $0) } }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, artist].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAction(named: Text(FeatureStrings.radialMenu(l10n.language).mediaPlayPause)) {
            if !service.toggleMusicStripSong() { service.openActivity(.music) }
        }
    }
}

