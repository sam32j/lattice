import SwiftUI
import EventKit

extension NotchSettings {
    func islandFeatureBinding(_ feature: AppFeature, value: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { feature.isAvailable && value.wrappedValue }, set: { enabled in
            if feature == .notch && !enabled {
                let menuIconHidden = UserDefaults.standard.bool(forKey: DefaultsKey.notchHidesMenuBarIcon)
                if menuIconHidden {
                    guard LatticeInterfaceConfirmation.confirmHideLattice(over: dialogWindow.window) else { return }
                }
            }
            value.wrappedValue = enabled
            features.setIslandFeature(feature, enabled: enabled)
        })
    }

    var hidesWhenIdle: Bool { hover && hideUntilHover }

    /// Something the island rests with in sight.
    func idleChoice(_ title: String, island: NotchIdleChoiceCard.Island, content: NotchIdleContent) -> some View {
        idleChoice(title, island: island, selected: !hidesWhenIdle && restingChoice == content) {
            hideUntilHover = false
            idle = content.rawValue
        }
    }

    func destination(_ title: String, symbol: String, value: Binding<Bool>, available: Bool = true) -> some View {
        SettingsChoiceRow(symbol: symbol, title: title, selection: value) {
            Text(text.title).tag(true)
            Text(editor.separate).tag(false)
        }.disabled(!available)
    }

    func idleChoice(_ title: String, island: NotchIdleChoiceCard.Island, selected: Bool,
                    choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            NotchIdleChoiceCard(title: title, island: island, marked: selected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// An option with its icon, one line and a switch, like every other page.
    func switchRow(_ symbol: String, _ title: String, caption: String? = nil, isOn: Binding<Bool>) -> some View {
        SettingsRow(symbol: symbol, title: title, caption: caption) {
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch)
        }
    }

    func moduleBinding(_ module: NotchModule) -> Binding<Bool> {
        Binding {
            (module != .timer || timerEnabled) && (module != .camera || cameraEnabled)
                && (module != .calendar || calendarEnabled) && (module != .notifications || notificationsEnabled)
                && (module != .agents || agentsEnabled) && (module != .watch || watchEnabled)
                && (module != .videoDownloader || (UserDefaults.standard.bool(forKey: DefaultsKey.videoDownloaderEnabled) && (UserDefaults.standard.object(forKey: DefaultsKey.notchVideoDownloader) as? Bool ?? true)))
                && (module != .snippets || (UserDefaults.standard.object(forKey: DefaultsKey.notchSnippetsWindow) as? Bool ?? true))
                && !hidden.split(separator: ",").contains { $0 == module.rawValue || (module == .hub && $0 == "tools") }
        } set: { shown in
            if module == .timer { timerEnabled = shown }
            if module == .camera { cameraEnabled = shown }
            if module == .calendar { calendarEnabled = shown }
            if module == .notifications { notificationsEnabled = shown }
            if module == .agents { agentsEnabled = shown }
            if module == .watch { watchEnabled = shown }
            if module == .videoDownloader {
                UserDefaults.standard.set(shown, forKey: DefaultsKey.notchVideoDownloader)
            }
            if module == .snippets {
                UserDefaults.standard.set(shown, forKey: DefaultsKey.notchSnippetsWindow)
            }
            var values = Set(hidden.split(separator: ",").map(String.init))
            if shown {
                values = values.filter { NotchModule(rawValue: $0) != module && !(module == .hub && $0 == "tools") }
            } else { values.insert(module.rawValue) }
            hidden = values.sorted().joined(separator: ",")
        }
    }

    var configuration: [String] {
        [String(enabled), String(calendarEnabled), String(calendarCountdown), String(calendarCountdownLead),
         String(calendarTimeLeft), String(calendarHideSeconds),
         String(notificationsEnabled), String(dismissNativeNotifications), String(gesturesEnabled),
         String(liveEqualizer),
         String(showPlayingMusic), String(showMusicWhenPaused), idle, size,
         String(timerEnabled), String(timerSoundEnabled), String(hideTimerCountdown),
         String(cameraEnabled), String(accessoriesEnabled), String(hapticFeedback),
         String(shelfWindow), String(dragReveal),
         String(hideUntilHover), String(showActivityInFullscreen), String(coversMenus),
         display, String(hover), hidden, order, String(volume), String(inputSource), String(capsLock),
         String(brightness), String(keyboardLight),
         String(microphone), String(battery), String(clipboard), String(clipboardWindow), String(snippetsWindow), clipboardCardSize,
         String(trackChange), String(captureOpenEditor), String(showInCaptures),
         String(returnHome), homeModule, String(opensActivity), String(scratchpad),
         String(agentsEnabled), String(downloadsEnabled), String(watchEnabled), String(keepAwakeActivity), String(shortcutEnabled)]
    }
}
