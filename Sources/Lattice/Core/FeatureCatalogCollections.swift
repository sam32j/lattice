// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import Foundation

extension AppFeature {
    static func features(in group: FeatureGroup) -> [AppFeature] {
        allCases.filter { $0.group == group }
    }

    /// The Dynamic Island's extensions: everything else in its group. They
    /// do nothing without the island, so uninstalling it offers to take them
    /// along.
    static var dynamicIslandExtensions: [AppFeature] {
        features(in: .dynamicIsland).filter { $0 != .notch }
    }

    /// Agents reads local session histories and requires a separate choice.
    static var dynamicIslandInitialExtensions: [AppFeature] {
        dynamicIslandExtensions.filter { $0 != .notchAgents }
    }

    var initialInstallGroup: [AppFeature] {
        if self == .notch { return [self] + Self.dynamicIslandInitialExtensions }
        if self == .screenshot { return [.screenshot, .colorPicker, .screenOCR] }
        return [self]
    }

    /// Whether a Mac that never chose this feature has it installed. Most
    /// people updating never saved an availability, so this list IS their
    /// install: moving a feature out of it uninstalls it for all of them,
    /// which is why a test pins it. The switch has no default on purpose, so
    /// every new feature is placed here by decision. New features belong on
    /// the opt-in side: an update should never grow the panel and Settings on
    /// its own, and the owning settings pages are where they get
    /// installed. A feature split out of an existing one needs a migration
    /// that copies its parent's availability instead.
    var installedByDefault: Bool {
        switch self {
        case .switcher, .dockPreview, .dockClick, .windowMaximizer, .windowLayout, .autoQuit,
             .scrollInverter, .smoothScroll, .mouseAcceleration, .mouseNavigation, .mouseButtonShortcuts,
             .middleClick, .mouseClickDebounce, .keyboardDebounce, .textSnippets, .superKey,
             .quitWindowProtection,
             .clipboardHistory, .pastePlain, .shelf, .urlCleaner,
             .mixer, .soundOutputSwitcher, .micMute, .musicBlock,
             .keepAwake, .brightness, .extraBrightness, .bluetoothSleep,
             .quickLauncher, .colorPicker, .screenOCR, .cleaningMode, .mediaTools,
             .cleaner, .uninstaller, .homebrew, .appUpdates, .screenshot, .cameraPreview, .radialMenu,
             .scratchpad, .commandBar, .screenRecorder,
             .notch, .notchCalendar, .notchNotifications, .notchGestures, .notchTimer, .notchAccessories,
             .notchLyrics, .notchQueue, .notchLiveEqualizer, .notchDownloads, .notchAgents, .notchWatch,
             .monitorCPU, .monitorGPU, .monitorMemory, .monitorNetwork, .monitorDisk, .monitorPower,
             .connectedDevices:
            return true
        case .focusFollowsMouse, .scrollHorizontal, .linearScroll, .scrollSpeed, .diskImageInstaller, .audioPriority,
             .wallpaper, .killProcess, .videoDownloader, .fanControl, .notchFloatingPlayer,
             .spacesOrder:
            return false
        }
    }

    /// Registered defaults keep every feature an update already had and leave
    /// opt-in features and explicit betas uninstalled.
    static var availabilityDefaults: [String: Any] {
        Dictionary(uniqueKeysWithValues: allCases.map { ($0.availabilityKey, $0.installedByDefault) })
    }

}
