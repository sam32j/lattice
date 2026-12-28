// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation
import SwiftUI

/// Pure workflow utilities hosted in Lattice Hub.
enum LatticeHubItem: String, PanelOrderItem, Identifiable {
    case screenshot, screenRecorder, recentCaptures, cleaner, appManager, clipboard, windowLayout,
         media, urlCleaner, scratchpad,
         videoDownloader, shelf,
         textSnippets, killProcess, wallpaper, deviceControls,
         aiUsage, system, watch

    var id: String { rawValue }

    func isAvailable(in defaults: UserDefaults = .standard) -> Bool {
        switch self {
        case .aiUsage:
            return AppFeature.notchAgents.isAvailable(in: defaults)
        case .watch:
            return AppFeature.notchWatch.isAvailable(in: defaults)
        case .recentCaptures:
            return AppFeature.screenshot.isAvailable(in: defaults)
                || AppFeature.screenRecorder.isAvailable(in: defaults)
        case .system:
            return ([.monitorCPU, .monitorGPU, .monitorMemory, .monitorNetwork,
                     .monitorDisk, .monitorPower, .fanControl, .connectedDevices] as [AppFeature]).contains {
                $0.isAvailable(in: defaults)
            }
        case .appManager:
            // The App Installer has no panel of its own: disk images are
            // dropped on the island or opened, so it alone shows no tile.
            return ([.appUpdates, .uninstaller, .homebrew] as [AppFeature]).contains {
                $0.isAvailable(in: defaults)
            }
        case .deviceControls:
            return ([.mixer, .brightness, .extraBrightness, .soundOutputSwitcher, .micMute, .audioPriority] as [AppFeature]).contains {
                $0.isAvailable(in: defaults)
            }
        default:
            return feature.isAvailable(in: defaults)
        }
    }

    /// The hub feature behind the tile; off in the hub removes it from the
    /// grid, the hidden list and edit mode until it returns.
    var feature: AppFeature {
        switch self {
        case .screenshot, .recentCaptures: return .screenshot
        case .cleaner: return .cleaner
        // The App Installer is on whenever any App Manager module is.
        case .appManager: return .diskImageInstaller
        case .clipboard: return .clipboardHistory
        case .windowLayout: return .windowLayout
        case .media: return .mediaTools
        case .urlCleaner: return .urlCleaner
        case .scratchpad: return .scratchpad
        case .screenRecorder: return .screenRecorder
        case .videoDownloader: return .videoDownloader
        case .shelf: return .shelf
        case .textSnippets: return .textSnippets
        case .killProcess: return .killProcess
        case .wallpaper: return .wallpaper
        case .deviceControls: return .mixer
        case .aiUsage: return .notchAgents
        case .watch: return .notchWatch
        case .system: return .monitorCPU
        }
    }

    func title(language: AppLanguage = L10n.shared.language) -> String {
        let s = Strings.localized(language)
        switch self {
        case .screenshot: return FeatureStrings.screenshot(language).pageTitle
        case .screenRecorder: return FeatureStrings.recorder(language).pageTitle
        case .clipboard: return FeatureStrings.clipboard(language).title
        case .windowLayout:
            switch language {
            case .enUS: return "Window Snapping"
            case .ptBR: return "Ajuste de janelas"
            case .tr: return "Pencere yapıştırma"
            case .ru: return "Привязка окон"
            case .es: return "Ajuste de ventanas"
            case .sk: return "Prichytávanie okien"
            case .de: return "Fenster-Snapping"
            case .fr: return "Ancrage des fenêtres"
            case .it: return "Aggancio finestre"
            case .ja: return "ウインドウスナップ"
            case .ko: return "윈도우 스냅"
            case .zhHans: return "窗口吸附"
            case .zhTW, .zhHK: return "視窗吸附"
            case .uk: return "Прив’язування вікон"
            }
        case .media: return s.mediaName
        case .urlCleaner: return s.detrackURLName
        case .appManager: return FeatureStrings.appManager(language).title
        case .cleaner: return s.cleanerName
        case .scratchpad: return FeatureStrings.scratchpad(language).pageTitle
        case .videoDownloader: return FeatureStrings.videoDownloader(language).pageTitle
        case .shelf: return s.fileCacheName
        case .textSnippets: return FeatureStrings.snippets(language).pageTitle
        case .killProcess: return FeatureStrings.processManager(language).pageTitle
        case .wallpaper: return FeatureStrings.wallpaper(language).pageTitle
        case .recentCaptures: return FeatureStrings.recentCaptures(language).title
        case .deviceControls:
            switch language {
            case .enUS: return "Device Controls"
            case .ptBR: return "Controles do dispositivo"
            case .tr: return "Aygıt Denetimleri"
            case .ru: return "Управление устройством"
            case .es: return "Controles del dispositivo"
            case .sk: return "Ovládanie zariadenia"
            case .de: return "Gerätesteuerung"
            case .fr: return "Commandes de l’appareil"
            case .it: return "Controlli dispositivo"
            case .ja: return "デバイスコントロール"
            case .ko: return "기기 제어"
            case .zhHans: return "设备控制"
            case .zhTW, .zhHK: return "裝置控制"
            case .uk: return "Керування пристроєм"
            }
        case .aiUsage: return FeatureStrings.notchAgents(language).title
        case .watch: return FeatureStrings.screenWatcher(language).title
        case .system: return FeatureStrings.notch(language).system
        }
    }

    /// Device Controls named short enough to sit beside the Island's back
    /// control on its App Volumes subpage.
    static func deviceControlsShortTitle(language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Controls"
        case .ptBR: return "Controles"
        case .tr: return "Denetimler"
        case .ru: return "Управление"
        case .es: return "Controles"
        case .sk: return "Ovládanie"
        case .de: return "Steuerung"
        case .fr: return "Commandes"
        case .it: return "Controlli"
        case .ja: return "コントロール"
        case .ko: return "제어"
        case .zhHans: return "控制"
        case .zhTW, .zhHK: return "控制"
        case .uk: return "Керування"
        }
    }
}
