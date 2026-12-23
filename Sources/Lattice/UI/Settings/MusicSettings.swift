// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// The Music page: the floating player, and what every player follows,
/// wherever it is shown. What only the Dynamic Island does with music stays
/// with its Music widget.
struct MusicSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var musicBlocker = MusicLaunchBlocker.shared

    @AppStorage(DefaultsKey.floatingPlayerEnabled) private var playerEnabled = true
    @AppStorage(DefaultsKey.floatingPlayerSize) private var size = FloatingPlayerSize.player.rawValue
    @AppStorage(DefaultsKey.floatingPlayerLevel) private var level = FloatingPlayerLevel.above.rawValue
    @AppStorage(DefaultsKey.floatingPlayerShows) private var shows = FloatingPlayerShows.manual.rawValue
    @AppStorage(DefaultsKey.floatingPlayerHidesInFullscreen) private var hidesInFullscreen = false
    @AppStorage(DefaultsKey.floatingPlayerHaptics) private var haptics = true

    @AppStorage(DefaultsKey.notchPreferredPlayer) private var preferredPlayer = NotchPreferredPlayer.automatic
    @AppStorage(DefaultsKey.notchIncludeOtherPlayers) private var includeOtherPlayers = true
    @State private var installedPlayers: [NotchPreferredPlayer.Choice] = []

    @AppStorage(DefaultsKey.musicMotionArtwork) private var motionArtwork = false
    @AppStorage(DefaultsKey.notchLyricsEnabled) private var lyricsEnabled = true
    @AppStorage(DefaultsKey.notchQueueEnabled) private var queueEnabled = true

    @AppStorage(DefaultsKey.musicMenuBarItem) private var menuBarItem = false
    @AppStorage(DefaultsKey.musicMenuBarTitle) private var menuBarTitle = true
    @AppStorage(DefaultsKey.musicBlockEnabled) private var blocksMusicApp = false

    private var text: MusicPlayerStrings { FeatureStrings.musicPlayer(l10n.language) }
    private var copy: NotchModernSettingsStrings { FeatureStrings.notchModernSettings(l10n.language) }

    private var playerIsOn: Bool { features.isAvailable(.notchFloatingPlayer) && playerEnabled }

    private var onDesktop: Bool { level == FloatingPlayerLevel.desktop.rawValue }
    private var opensByHand: Bool { shows == FloatingPlayerShows.manual.rawValue }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                playerCard
                playbackCard
                lookCard
                menuBarCard

                SettingsCard(symbol: AppFeature.musicBlock.symbolName, title: l10n.s.musicBlockTitle) {
                    MusicBlockingSettings().padding(.leading, settingsRowTextInset)
                }
                .settingsSectionAnchor(.musicBlocking, cornerRadius: 16)
                .settingsSearchable(l10n.s.musicBlockSection, anchor: .musicBlocking, feature: .musicBlock,
                                    aliases: ["media keys", "play key", "music app blocker"])

                if blocksMusicApp && !permissions.accessibility {
                    SettingsCard(title: l10n.s.permissionRequired) {
                        PermissionRow(kind: .accessibility)
                    }
                    .transition(.settingsReveal)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .onAppear { musicBlocker.syncWithPreferences() }
        .task {
            if let choices = await NotchPreferredPlayer.loadInstalled() { installedPlayers = choices }
        }
        .settingsExpansionAnimation(value: [playerIsOn, onDesktop, opensByHand, menuBarItem, blocksMusicApp, musicBlocker.monitoringFailed, permissions.accessibility])
    }

    // MARK: Floating player

    private var playerCard: some View {
        SettingsCard(symbol: AppFeature.notchFloatingPlayer.symbolName, title: text.title, caption: text.description,
                     headerAccessory: {
            Toggle(text.title, isOn: Binding(get: { playerIsOn }, set: setPlayer)).labelsHidden()
        }) {
            if playerIsOn {
                VStack(alignment: .leading, spacing: 13) {
                    SettingsControlRow(title: text.shows, caption: opensByHand ? text.showsManualHint : nil) {
                        Picker(text.shows, selection: Binding(get: { shows }, set: {
                            FloatingPlayerController.shared.setShows(FloatingPlayerShows(rawValue: $0) ?? .manual)
                        })) {
                            Text(text.showsManual).tag(FloatingPlayerShows.manual.rawValue)
                            Text(text.showsPlayback).tag(FloatingPlayerShows.playback.rawValue)
                            Text(text.showsAlways).tag(FloatingPlayerShows.always.rawValue)
                        }
                        .pickerStyle(.menu).labelsHidden().fixedSize()
                    }
                    SettingsControlRow(title: text.size) {
                        Picker(text.size, selection: $size) {
                            ForEach(FloatingPlayerSize.allCases, id: \.rawValue) { Text(text.name(of: $0)).tag($0.rawValue) }
                        }
                        .pickerStyle(.menu).labelsHidden().fixedSize()
                    }
                    SettingsControlRow(title: text.position) {
                        Picker(text.position, selection: $level) {
                            Text(text.above).tag(FloatingPlayerLevel.above.rawValue)
                            Text(text.desktop).tag(FloatingPlayerLevel.desktop.rawValue)
                        }
                        .pickerStyle(.menu).labelsHidden().fixedSize()
                    }
                    // On the desktop it is never over a full-screen app.
                    if !onDesktop {
                        SettingsToggleRow(title: text.hidesInFullscreen, isOn: $hidesInFullscreen)
                            .transition(.settingsReveal)
                    }
                    SettingsToggleRow(title: FeatureStrings.notch(l10n.language).hapticFeedback, isOn: $haptics)
                }
                .padding(.leading, settingsRowTextInset)
                .transition(.settingsReveal)
            }
        }
        .settingsSectionAnchor(.musicPlayer, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.musicPlayer(l10n.language).title,
                            anchor: .musicPlayer, feature: .notchFloatingPlayer,
                            aliases: ["mini player", "now playing", "music window"])
    }

    /// Turning it on opens it: there may be no island to open it from.
    private func setPlayer(_ on: Bool) {
        playerEnabled = on
        features.setIslandFeature(.notchFloatingPlayer, enabled: on)
        if on { FloatingPlayerController.shared.show() }
    }

    // MARK: Playback

    private var playbackCard: some View {
        SettingsCard(symbol: "play.fill", title: text.playback) {
            VStack(alignment: .leading, spacing: 13) {
                SettingsControlRow(title: copy.defaultPlayer, caption: text.defaultPlayerHint) {
                    Picker(copy.defaultPlayer, selection: $preferredPlayer) {
                        Text(copy.lastUsed).tag(NotchPreferredPlayer.automatic)
                        ForEach(NotchPreferredPlayer.choices(in: installedPlayers, including: preferredPlayer), id: \.bundleID) { app in
                            Text(app.name).tag(app.bundleID)
                        }
                    }
                    .pickerStyle(.menu).labelsHidden().fixedSize()
                }
                SettingsControlRow(title: copy.autoDetect) {
                    Picker(copy.autoDetect, selection: $includeOtherPlayers) {
                        Text(copy.musicAppsOnly).tag(false)
                        Text(copy.allMedia).tag(true)
                    }
                    .pickerStyle(.menu).labelsHidden().fixedSize()
                }
            }
            .padding(.leading, settingsRowTextInset)
        }
        .settingsSectionAnchor(.musicPlayback, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.notchModernSettings(l10n.language).defaultPlayer,
                            anchor: .musicPlayback,
                            aliases: ["default player", "Spotify", "Apple Music", "all media"])
    }

    // MARK: Look and extras

    private var lookCard: some View {
        SettingsCard(symbol: "sparkles", title: text.look) {
            VStack(alignment: .leading, spacing: 13) {
                SettingsToggleRow(title: text.motionArtwork, caption: text.motionArtworkHint, isOn: Binding(get: { motionArtwork }, set: {
                    motionArtwork = $0
                    MotionArtworkService.shared.syncWithPreferences()
                }))
                .settingsSearchable(FeatureStrings.musicPlayer(l10n.language).motionArtwork, anchor: .musicLook,
                                    aliases: ["animated cover", "moving", "album art", "artwork"])
                SettingsToggleRow(title: copy.showLyrics, caption: copy.usesLrclib,
                                  isOn: extraBinding(.notchLyrics, value: $lyricsEnabled))
                    .settingsSearchable(FeatureStrings.notchModernSettings(l10n.language).showLyrics,
                                        anchor: .musicLook, feature: .notchLyrics, aliases: ["karaoke"])
                SettingsToggleRow(title: copy.showPlayingNext, isOn: extraBinding(.notchQueue, value: $queueEnabled))
                    .settingsSearchable(FeatureStrings.notchModernSettings(l10n.language).showPlayingNext,
                                        anchor: .musicLook, feature: .notchQueue, aliases: ["queue", "up next", "playing next"])
            }
            .padding(.leading, settingsRowTextInset)
        }
        .settingsSectionAnchor(.musicLook, cornerRadius: 16)
    }

    private func extraBinding(_ feature: AppFeature, value: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { features.isAvailable(feature) && value.wrappedValue }, set: { on in
            value.wrappedValue = on
            features.setIslandFeature(feature, enabled: on)
        })
    }

    // MARK: Menu bar

    private var menuBarCard: some View {
        SettingsCard(symbol: "menubar.rectangle", title: text.menuBarSection) {
            VStack(alignment: .leading, spacing: 13) {
                SettingsToggleRow(title: text.menuBar, isOn: $menuBarItem)
                if menuBarItem {
                    SettingsToggleRow(title: text.menuBarTitle, isOn: $menuBarTitle)
                        .transition(.settingsReveal)
                }
            }
            .padding(.leading, settingsRowTextInset)
        }
        .settingsSectionAnchor(.musicMenuBar, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.musicPlayer(l10n.language).menuBar, anchor: .musicMenuBar,
                            aliases: ["song title", "now playing"])
    }
}
