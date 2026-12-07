import SwiftUI
import EventKit

extension NotchSettings {
    @ViewBuilder var musicPopoverContent: some View {
        let music = FeatureStrings.notchMusicExtras(l10n.language)
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        NotchSettingsPopoverContainer(symbol: "waveform", title: NotchModule.music.title(l10n.language)) {
            NotchPopoverSectionLabel(copy.liveActivitySection)
            SettingsToggleRow(title: copy.showLiveActivity, isOn: $showPlayingMusic)
            SettingsToggleRow(title: copy.showWhenNotPlaying, isOn: $showMusicWhenPaused)
                .disabled(!showPlayingMusic)
                .opacity(showPlayingMusic ? 1 : 0.45)
            Divider()
            SettingsControlRow(title: copy.defaultPlayer) {
                Picker(copy.defaultPlayer, selection: $preferredPlayer) {
                    Text(copy.lastUsed).tag(NotchPreferredPlayer.automatic)
                    ForEach(NotchPreferredPlayer.choices(in: preferredPlayers ?? [], including: preferredPlayer), id: \.bundleID) { app in
                        Text(app.name).tag(app.bundleID)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }
            SettingsControlRow(title: copy.autoDetect) {
                Picker(copy.autoDetect, selection: $includeOtherPlayers) {
                    Text(copy.musicAppsOnly).tag(false)
                    Text(copy.allMedia).tag(true)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }
            SettingsToggleRow(
                title: copy.showLyrics,
                caption: copy.usesLrclib,
                isOn: islandFeatureBinding(.notchLyrics, value: Binding(
                    get: { lyricsEnabled },
                    set: { enabled in
                        lyricsEnabled = enabled
                        lyricsOnline = enabled
                        UserDefaults.standard.set(enabled, forKey: DefaultsKey.notchLyricsOnline)
                    }
                ))
            )
            SettingsToggleRow(
                title: copy.showPlayingNext,
                isOn: islandFeatureBinding(.notchQueue, value: $queueEnabled)
            )
            NotchAudioVisualizerToggle(
                copy.liveVisualizer,
                caption: NotchAudioLevelSupport.isSupported ? nil : music.liveEqualizerUnavailable,
                isOn: islandFeatureBinding(.notchLiveEqualizer, value: $liveEqualizer),
                contextEnabled: enabled && moduleBinding(.music).wrappedValue,
                showIcon: false
            )
            .disabled(!NotchAudioLevelSupport.isSupported)
        }
    }

    var musicLiveSummary: String {
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        guard isShown(.music) else { return copy.off }
        let prefix = showPlayingMusic ? (includeOtherPlayers ? copy.allMedia : copy.musicAppsOnly) : copy.widgetOnly
        let playerName: String
        if preferredPlayer == NotchPreferredPlayer.automatic {
            playerName = copy.lastUsed
        } else if let match = NotchPreferredPlayer.choices(in: preferredPlayers ?? [], including: preferredPlayer)
            .first(where: { $0.bundleID == preferredPlayer }) {
            playerName = match.name
        } else {
            playerName = copy.lastUsed
        }
        var extras: [String] = []
        if lyricsEnabled && AppFeature.notchLyrics.isAvailable { extras.append(copy.summaryLyrics) }
        if queueEnabled && AppFeature.notchQueue.isAvailable { extras.append(copy.summaryPlayingNext) }
        if liveEqualizer && AppFeature.notchLiveEqualizer.isAvailable { extras.append(copy.summaryVisualizer) }
        let suffix = extras.isEmpty ? "" : " · " + extras.joined(separator: ", ")
        return "\(prefix) · \(playerName)\(suffix)"
    }
}
