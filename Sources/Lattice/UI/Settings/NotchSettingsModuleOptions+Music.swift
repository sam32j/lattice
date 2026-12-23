import SwiftUI
import EventKit

extension NotchSettings {
    @ViewBuilder var musicPopoverContent: some View {
        let music = FeatureStrings.notchMusicExtras(l10n.language)
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        let player = FeatureStrings.musicPlayer(l10n.language)
        NotchSettingsPopoverContainer(symbol: "waveform", title: NotchModule.music.title(l10n.language)) {
            NotchPopoverSectionLabel(copy.liveActivitySection)
            SettingsToggleRow(title: copy.showLiveActivity, isOn: $showPlayingMusic)
            SettingsToggleRow(title: copy.showWhenNotPlaying, isOn: $showMusicWhenPaused)
                .disabled(!showPlayingMusic)
                .opacity(showPlayingMusic ? 1 : 0.45)
            Divider()
            SettingsToggleRow(title: player.tearOut, isOn: tearOutBinding)
            NotchAudioVisualizerToggle(
                copy.liveVisualizer,
                caption: NotchAudioLevelSupport.isSupported ? nil : music.liveEqualizerUnavailable,
                isOn: islandFeatureBinding(.notchLiveEqualizer, value: $liveEqualizer),
                contextEnabled: enabled && moduleBinding(.music).wrappedValue,
                showIcon: false
            )
            .disabled(!NotchAudioLevelSupport.isSupported)
            Divider()
            SettingsSubpageRow(title: player.moreSettings) {
                activePopover = nil
                SettingsRouter.shared.request(FeatureSettingsDestination(.music))
            }
        }
    }

    /// Dragging the player out needs a floating player to become, so turning
    /// this on turns that on too. It stays closed until it is dragged out.
    private var tearOutBinding: Binding<Bool> {
        Binding(get: { tearsOut && floatingPlayer && features.isAvailable(.notchFloatingPlayer) }, set: { on in
            tearsOut = on
            if on { features.setIslandFeature(.notchFloatingPlayer, enabled: true) }
        })
    }

    var musicLiveSummary: String {
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        guard isShown(.music) else { return copy.off }
        let activity = showPlayingMusic ? copy.liveActivitySection : copy.widgetOnly
        guard liveEqualizer, AppFeature.notchLiveEqualizer.isAvailable else { return activity }
        return "\(activity) · \(copy.summaryVisualizer)"
    }
}
