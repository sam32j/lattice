// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct NotchQueueView: View {
    let playback: NotchPlayback
    @ObservedObject private var service = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var hoveredItemID: String?
    private var text: NotchMusicExtrasStrings { FeatureStrings.notchMusicExtras(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if service.queueActionFailed {
                Text(text.actionFailed).font(.caption).foregroundStyle(.orange)
            }
            if let queue = service.upcoming, !service.upcomingRows.isEmpty {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            Text(text.queue).font(.callout.weight(.semibold))
                            Spacer()
                            if service.queueLoading || service.queueActionPending {
                                ProgressView().controlSize(.mini)
                            }
                        }
                        .padding(.bottom, 6)
                        ForEach(service.upcomingRows) { item in
                            let isHovered = hoveredItemID == item.id
                            HStack(spacing: 10) {
                                NotchArtwork(image: service.upcomingArtwork[item.id], size: 34)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title).font(.callout.weight(.medium)).lineLimit(1)
                                    if !item.artist.isEmpty { Text(item.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                                if queue.canPlay, isHovered {
                                    Button { service.playQueued(item) } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 9.5, weight: .semibold))
                                            Text(text.playNow)
                                                .font(.system(size: 11, weight: .semibold))
                                                .lineLimit(1)
                                        }
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .frame(height: 24)
                                        .background(Capsule().fill(Color.white.opacity(0.18)))
                                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(NotchButtonStyle(cornerRadius: 12, lifts: false))
                                    .disabled(service.queueActionPending || service.upcomingIsHeld)
                                    .help(text.playNow)
                                    .accessibilityLabel("\(text.playNow): \(item.title)")
                                    .transition(.opacity)
                                }
                            }
                            .padding(.vertical, 8)
                            .padding(.trailing, 6)
                            .contentShape(Rectangle())
                            .onHover { hovering in
                                hoveredItemID = hovering ? item.id : (hoveredItemID == item.id ? nil : hoveredItemID)
                            }
                            .modifier(NotchQueuePlayAccessibilityAction(
                                enabled: queue.canPlay && !service.queueActionPending && !service.upcomingIsHeld,
                                title: text.playNow,
                                action: { service.playQueued(item) }
                            ))
                        }
                    }
                    .padding(.bottom, 6)
                }
                .notchScrollEdgeFade()
                // The title sits as far below the player as the first verse would.
                .padding(.top, 6)
            } else if service.queueLoading {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Match NotchLyricsView's unavailable layout so switching
                // between unavailable Lyrics and Queue keeps the text on
                // the exact same baseline.
                VStack(spacing: 10) {
                    Text(service.upcoming == nil ? text.queueUnavailable : text.queueEmpty)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    NotchPillButton(title: text.retry, prominent: true) {}
                        .hidden()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { service.refreshQueueOnFocus() }
        .onReceive(NotchService.shared.$expanded.removeDuplicates().filter { $0 }) { _ in
            service.refreshQueueOnFocus()
        }
        .onReceive(NotchService.shared.$panelIsKey.removeDuplicates().filter { $0 }) { _ in
            service.refreshQueueOnFocus()
        }
    }
}

private struct NotchQueuePlayAccessibilityAction: ViewModifier {
    let enabled: Bool
    let title: String
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.accessibilityAction(named: title, action)
        } else {
            content
        }
    }
}
