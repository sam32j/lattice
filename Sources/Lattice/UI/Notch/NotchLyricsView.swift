// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct NotchLyricsView: View {
    let playback: NotchPlayback
    /// The lock screen reads from across a room.
    var textSize: CGFloat = 17
    @ObservedObject private var service = NotchLyricsService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchLyricsOnline) private var online = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var text: NotchMusicExtrasStrings { FeatureStrings.notchMusicExtras(l10n.language) }

    // The verses sit on the island itself, as a player's own lyrics do, and
    // a song without them says so like the island's other empty pages.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let lyrics = service.lyrics {
                if lyrics.instrumental {
                    NotchEmptyView(symbol: "music.note", message: text.instrumental)
                } else if !lyrics.lines.isEmpty, playback.hasPosition {
                    synced(lyrics)
                } else {
                    if !playback.hasPosition { Text(text.noPosition).font(.caption).foregroundStyle(.secondary) }
                    ScrollView {
                        Text(lyrics.plain.isEmpty ? lyrics.lines.map(\.text).joined(separator: "\n") : lyrics.plain)
                            .font(.system(size: textSize - 2, weight: .medium)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .notchScrollEdgeFade()
                }
            } else if service.state == .loading {
                VStack(spacing: 12) {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(text.loading) }
                        .font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 10) {
                    Text(emptyMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    nextStep
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: online) { update() }
    }

    private func update() { service.update(playback: playback, visible: true) }

    private var emptyMessage: String {
        service.state == .failed ? text.failed : text.unavailable
    }

    @ViewBuilder private var nextStep: some View {
        NotchPillButton(title: text.retry, prominent: true, action: service.retry)
    }

    private func synced(_ lyrics: NotchLyrics) -> some View {
        TimelineView(.explicit(lyrics.changeDates(for: playback, from: .now))) { context in
            NotchLyricsVerses(lyrics: lyrics, position: playback.position(at: context.date),
                              textSize: textSize, waiting: text.waiting)
        }
    }
}

/// The verses in time with the song. The page follows the sung one, and is
/// left alone while a hand moves it and for a moment after.
private struct NotchLyricsVerses: View {
    let lyrics: NotchLyrics
    let position: Double
    let textSize: CGFloat
    let waiting: String
    private struct Moment: Equatable {
        let verse: Int?
        let position: Double
    }
    @State private var active: Int?
    @State private var handled = false
    @State private var settled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A page this long is drawn as it is reached. A song's is drawn whole:
    /// rows not drawn yet have guessed heights, and a page whose height keeps
    /// changing jumps while it scrolls.
    private static let longest = 400

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Group {
                    if lyrics.lines.count <= Self.longest {
                        VStack(alignment: .leading, spacing: textSize * 0.7) { rows }
                    } else {
                        LazyVStack(alignment: .leading, spacing: textSize * 0.7) { rows }
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.never)
            // Large type needs a longer way out, or a line is cut in half.
            .notchScrollEdgeFade(length: max(24, textSize * 2.4))
            .modifier(NotchLyricsHandScroll(handled: $handled))
            // Asked at every reading, not only as the verse changes: one held
            // through a small step back is let go by the next, longer one.
            .onChange(of: Moment(verse: lyrics.activeIndex(at: position), position: position), initial: true) { _, next in
                active = lyrics.steadyIndex(next.verse, after: active, at: next.position)
            }
            .onChange(of: active) { follow(proxy, animated: settled) }
            .onChange(of: handled) { follow(proxy, animated: true) }
            .onAppear {
                active = lyrics.activeIndex(at: position)
                follow(proxy, animated: false)
                // The page opens at the verse. Only from the next one on does
                // it travel, once its first layout has its real heights.
                DispatchQueue.main.async {
                    follow(proxy, animated: false)
                    settled = true
                }
            }
        }
    }

    private func follow(_ proxy: ScrollViewProxy, animated: Bool) {
        guard !handled else { return }
        withAnimation(animated && !reduceMotion ? .smooth(duration: 0.5) : nil) {
            if let active { proxy.scrollTo(active, anchor: .center) } else { proxy.scrollTo(-1, anchor: .top) }
        }
    }

    @ViewBuilder private var rows: some View {
        // It keeps its room once the singing starts, so the page stays put.
        Text(waiting).font(.caption).foregroundStyle(.secondary)
            .opacity(active == nil ? 1 : 0)
            .accessibilityHidden(active != nil)
            .id(-1)
        // Every verse keeps one size, so the lines never rewrap as the song
        // moves. The sung one lights up. Two verses may share one time, so a
        // verse goes by its place.
        ForEach(lyrics.lines.indices, id: \.self) { index in
            let line = lyrics.lines[index].text
            Text(line.isEmpty ? "♪" : line)
                .font(.system(size: textSize, weight: .bold))
                .foregroundStyle(.white)
                .opacity(index == active ? 1 : 0.35)
                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: index == active)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .id(index)
        }
    }
}

/// Whether a hand is moving the page, or did a moment ago. Earlier systems
/// cannot tell, and there the page always follows the song.
private struct NotchLyricsHandScroll: ViewModifier {
    @Binding var handled: Bool
    @State private var resting: Task<Void, Never>?

    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content
                .onScrollPhaseChange { _, phase in
                    switch phase {
                    case .tracking, .interacting, .decelerating:
                        resting?.cancel()
                        resting = nil
                        handled = true
                    case .idle where handled:
                        resting?.cancel()
                        resting = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(2.5))
                            if !Task.isCancelled { handled = false }
                        }
                    default: break
                    }
                }
                .onDisappear { resting?.cancel() }
        } else {
            content
        }
    }
}
