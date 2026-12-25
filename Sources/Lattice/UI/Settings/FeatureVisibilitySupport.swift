// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// The Settings pages. Lives here (without SwiftUI) so the visibility rules
/// below and the unit tests can reason about pages without pulling UI in.
enum SettingsPage: Hashable {
    case general, features, energy, monitor, cameraPreview, appManager, launcherGrid
    case mouse, keyboard, dock, wallpaper, cleaner, urlCleaner, media, clipboard, windowLayout, shelf, audio, music, scratchpad, textSnippets, screenshot, screenRecorder, radialMenu, commandBar, killProcess, notch, notchMascot, notchWidget(NotchModule), notchCompanion
    case shortcuts, dataPermissions, about, videoDownloader
    case captureScreenshotOptions, windowLayoutShortcuts, monitorMenuBar, quickStatus
    case agents, agentsDashboard, notchAgentsLiveActivity
}

/// Stable, non-localized identities for destinations inside shared Settings
/// pages. Raw values may be persisted or used by UI identifiers, so cases can
/// be added but never renamed.
enum SettingsSectionAnchor: String, CaseIterable, Hashable {
    case mixer
    case audioPriority
    case audioOutputPriority
    case musicBlocking
    case musicPlayer
    case musicPlayback
    case musicLook
    case musicMenuBar
    case keepAwake
    case keepAwakeAutomation
    case keepAwakeWhileAwake
    case keepAwakeLiveActivity
    case keepAwakeLidBattery
    case brightness
    case extraBrightness
    case bluetoothSleep
    case scrollDirection
    case focusFollowsMouse
    case smoothScroll
    case linearScroll
    case scrollSpeed
    case mouseAcceleration
    case mouseNavigation
    case mouseButtonShortcuts
    case middleClick
    case mouseClickDebounce
    case switcher
    case dock
    case dockClick
    case autoQuit
    case spacesOrder
    case clipboardHistory
    case pastePlain
    case quickLauncher
    case screenshot
    case screenWatcher
    case screenRecorder
    case micMute
    case cameraPreview
    case wallpaper
    case scratchpad
    case scratchpadNotes
    case cleaningMode
    case soundOutputSwitcher
    case keyboardBrightnessShortcuts
    case windowMaximizer
    case quitProtection
    case closeProtection
    case keyboardDebounce
    case superKey
    // The App Manager's tabs.
    case appInstaller
    case appUpdates
    case appUninstaller
    case homebrew
    // General
    case generalLogin
    case generalLanguage
    case generalMenuBar
    case generalShortcut
    case generalAppearance
    case generalQuickStatus
    case generalSound
    case generalConnections
    // Quick Status subpage
    case quickStatusIcon
    case quickStatusPanel
    // Data & Permissions
    case dataBackup
    case permissions
    case clearPermissions
    case uninstallLattice
    // Screen Captures & subpages
    case captureRecording
    case captureSave
    case capturePreview
    case captureSharing
    case screenshotBehavior
    case screenshotZoom
    case screenshotAfterCapture
    case screenshotExport
    case screenshotShortcuts
    case screenshotTools
    case recorderAfterRecording
    case recorderExport
    // Utilities & remaining pages
    case urlCleanerTest
    case urlCleanerSites
    case urlCleanerRecent
    case videoDownloaderLink
    case videoDownloaderRecent
    case aboutUpdates
    case monitorRefresh
    case monitorAlerts
    case monitorMenuBarReadings
    case monitorMenuBarStyle
    case windowSnapping
    case radialMenuTriggers
    case radialMenuProfiles
    case shelfOptions
    case shelfGestures
    case shelfBehavior
    case snippetsGeneral
    case snippetsLibrary
    case snippetsList
    case commandBarGeneral
    case notchBehavior
    case notchContent
    case agentsProviders
    case agentsAlerts
    case agentsDashboardWidgets
    case agentsLiveActivity

    var page: SettingsPage {
        switch self {
        case .appInstaller, .appUpdates, .appUninstaller, .homebrew: return .appManager
        // Input and Output are the two segments of one Audio page.
        case .mixer, .soundOutputSwitcher, .audioOutputPriority, .audioPriority, .micMute:
            return .audio
        case .keepAwake, .keepAwakeAutomation, .keepAwakeWhileAwake, .keepAwakeLiveActivity, .keepAwakeLidBattery,
             .brightness, .extraBrightness, .bluetoothSleep, .wallpaper:
            return .energy
        case .scrollDirection, .focusFollowsMouse, .smoothScroll, .linearScroll, .scrollSpeed, .mouseAcceleration, .mouseNavigation, .mouseButtonShortcuts,
             .middleClick, .mouseClickDebounce:
            return .mouse
        case .quitProtection, .closeProtection, .keyboardDebounce, .superKey, .cleaningMode, .keyboardBrightnessShortcuts:
            return .keyboard
        case .musicPlayer, .musicPlayback, .musicLook, .musicMenuBar, .musicBlocking:
            return .music
        case .scratchpad, .scratchpadNotes:
            return .scratchpad
        // The App Switcher is a section of the Dock & Applications page.
        case .switcher, .dock, .dockClick: return .dock
        case .autoQuit: return .windowLayout
        case .clipboardHistory, .pastePlain: return .clipboard
        case .quickLauncher, .cameraPreview,
             .generalLogin, .generalLanguage, .generalMenuBar, .generalShortcut,
             .generalAppearance, .generalQuickStatus, .generalSound, .generalConnections:
            return .general
        case .quickStatusIcon, .quickStatusPanel:
            return .quickStatus
        case .dataBackup, .permissions, .clearPermissions, .uninstallLattice:
            return .dataPermissions
        case .screenshot, .screenWatcher, .captureRecording, .captureSave, .capturePreview, .captureSharing:
            return .screenshot
        case .screenshotBehavior, .screenshotZoom, .screenshotAfterCapture,
             .screenshotExport, .screenshotShortcuts, .screenshotTools:
            return .captureScreenshotOptions
        case .screenRecorder, .recorderAfterRecording, .recorderExport:
            return .screenRecorder
        case .windowMaximizer, .spacesOrder, .windowSnapping: return .windowLayout
        case .urlCleanerTest, .urlCleanerSites, .urlCleanerRecent: return .urlCleaner
        case .videoDownloaderLink, .videoDownloaderRecent: return .videoDownloader
        case .aboutUpdates: return .about
        case .monitorRefresh, .monitorAlerts: return .monitor
        case .monitorMenuBarReadings, .monitorMenuBarStyle: return .monitorMenuBar
        case .radialMenuTriggers, .radialMenuProfiles: return .radialMenu
        case .shelfOptions, .shelfGestures, .shelfBehavior: return .shelf
        case .snippetsGeneral, .snippetsLibrary, .snippetsList: return .textSnippets
        case .commandBarGeneral: return .commandBar
        case .notchBehavior, .notchContent: return .notch
        case .agentsProviders, .agentsAlerts: return .agents
        case .agentsDashboardWidgets: return .agentsDashboard
        case .agentsLiveActivity: return .notchAgentsLiveActivity
        }
    }

    var isKeepAwakeSection: Bool {
        switch self {
        case .keepAwake, .keepAwakeAutomation, .keepAwakeWhileAwake, .keepAwakeLiveActivity, .keepAwakeLidBattery:
            return true
        default:
            return false
        }
    }
}

/// The two segments of the Audio page. A deep link into a section picks the
/// segment that holds it, so routing needs no extra state.
enum AudioSettingsSide: Hashable, CaseIterable {
    case input, output

    /// The segment holding `anchor`; nil when the anchor names no audio section.
    init?(anchor: SettingsSectionAnchor?) {
        switch anchor {
        case .micMute?, .audioPriority?: self = .input
        case .mixer?, .soundOutputSwitcher?, .audioOutputPriority?: self = .output
        default: return nil
        }
    }
}

/// A feature's nearest configuration surface. The optional anchor distinguishes
/// a feature section on a shared page; nil means the page itself is the target.
struct FeatureSettingsDestination: Hashable {
    let page: SettingsPage
    let sectionAnchor: SettingsSectionAnchor?

    init(_ page: SettingsPage, sectionAnchor: SettingsSectionAnchor? = nil) {
        self.page = page
        self.sectionAnchor = sectionAnchor
    }

    var hasValidSectionAnchor: Bool {
        sectionAnchor == nil || sectionAnchor?.page == page
    }
}

struct SettingsDestinationRequest: Equatable {
    let id: UUID
    let destination: FeatureSettingsDestination
    var highlight: Bool = true
}

/// A one-shot request to reveal a specific feature's row inside the Features
/// hub, correlated with the destination request that carries it by sharing
/// the same request id.
struct SettingsFeatureTargetRequest: Equatable {
    let id: UUID
    let feature: AppFeature
}


extension AppFeature {
    /// The hub itself is the honest fallback for features without a separate
    /// configuration surface, but linking a row back to its current page would
    /// present a chevron that appears to do nothing.
    var hasNavigableSettingsDestination: Bool {
        settingsDestination.page != .features
    }

    /// Exhaustive by design: adding an AppFeature requires choosing its
    /// Settings destination before the project compiles.
    var settingsDestination: FeatureSettingsDestination {
        switch self {
        case .switcher: return FeatureSettingsDestination(.dock, sectionAnchor: .switcher)
        case .dockPreview: return FeatureSettingsDestination(.dock, sectionAnchor: .dock)
        case .dockClick: return FeatureSettingsDestination(.dock, sectionAnchor: .dockClick)
        case .spacesOrder: return FeatureSettingsDestination(.windowLayout, sectionAnchor: .spacesOrder)
        case .windowMaximizer:
            return FeatureSettingsDestination(.windowLayout, sectionAnchor: .windowMaximizer)
        case .windowLayout: return FeatureSettingsDestination(.windowLayout)
        case .autoQuit: return FeatureSettingsDestination(.windowLayout, sectionAnchor: .autoQuit)
        case .quitWindowProtection:
            return FeatureSettingsDestination(.keyboard, sectionAnchor: .quitProtection)

        case .scrollInverter, .scrollHorizontal:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .scrollDirection)
        case .focusFollowsMouse:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .focusFollowsMouse)
        case .smoothScroll:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .smoothScroll)
        case .linearScroll:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .linearScroll)
        case .scrollSpeed:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .scrollSpeed)
        case .mouseAcceleration:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .mouseAcceleration)
        case .mouseNavigation:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .mouseNavigation)
        case .mouseButtonShortcuts:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .mouseButtonShortcuts)
        case .middleClick:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .middleClick)
        case .mouseClickDebounce:
            return FeatureSettingsDestination(.mouse, sectionAnchor: .mouseClickDebounce)
        case .keyboardDebounce:
            return FeatureSettingsDestination(.keyboard, sectionAnchor: .keyboardDebounce)
        case .textSnippets: return FeatureSettingsDestination(.textSnippets)
        case .superKey:
            return FeatureSettingsDestination(.keyboard, sectionAnchor: .superKey)

        case .clipboardHistory:
            return FeatureSettingsDestination(.clipboard, sectionAnchor: .clipboardHistory)
        case .pastePlain:
            return FeatureSettingsDestination(.clipboard, sectionAnchor: .pastePlain)
        case .shelf: return FeatureSettingsDestination(.shelf)
        case .urlCleaner: return FeatureSettingsDestination(.urlCleaner)
        case .diskImageInstaller: return FeatureSettingsDestination(.appManager, sectionAnchor: .appInstaller)

        case .mixer:
            return FeatureSettingsDestination(.audio, sectionAnchor: .mixer)
        case .soundOutputSwitcher:
            return FeatureSettingsDestination(.audio, sectionAnchor: .soundOutputSwitcher)
        case .audioPriority:
            return FeatureSettingsDestination(.audio, sectionAnchor: .audioPriority)
        case .micMute:
            return FeatureSettingsDestination(.audio, sectionAnchor: .micMute)
        case .musicBlock:
            return FeatureSettingsDestination(.music, sectionAnchor: .musicBlocking)
        case .notchFloatingPlayer:
            return FeatureSettingsDestination(.music, sectionAnchor: .musicPlayer)
        case .notchLyrics, .notchQueue:
            return FeatureSettingsDestination(.music, sectionAnchor: .musicLook)

        case .keepAwake:
            return FeatureSettingsDestination(.energy, sectionAnchor: .keepAwake)
        case .brightness:
            return FeatureSettingsDestination(.energy, sectionAnchor: .brightness)
        case .extraBrightness:
            return FeatureSettingsDestination(.energy, sectionAnchor: .extraBrightness)
        case .bluetoothSleep:
            return FeatureSettingsDestination(.energy, sectionAnchor: .bluetoothSleep)

        case .quickLauncher:
            return FeatureSettingsDestination(.general)
        case .colorPicker, .screenOCR:
            return FeatureSettingsDestination(.screenshot)
        case .cleaningMode:
            return FeatureSettingsDestination(.keyboard, sectionAnchor: .cleaningMode)
        case .mediaTools: return FeatureSettingsDestination(.media)
        case .cleaner: return FeatureSettingsDestination(.cleaner)
        case .uninstaller: return FeatureSettingsDestination(.appManager, sectionAnchor: .appUninstaller)
        case .killProcess: return FeatureSettingsDestination(.killProcess)
        case .homebrew: return FeatureSettingsDestination(.appManager, sectionAnchor: .homebrew)
        case .appUpdates: return FeatureSettingsDestination(.appManager, sectionAnchor: .appUpdates)
        case .screenshot:
            return FeatureSettingsDestination(.screenshot, sectionAnchor: .screenshot)
        case .cameraPreview:
            return FeatureSettingsDestination(.general, sectionAnchor: .cameraPreview)
        case .videoDownloader:
            return FeatureSettingsDestination(.videoDownloader)
        case .wallpaper:
            return FeatureSettingsDestination(.energy, sectionAnchor: .wallpaper)
        case .notchWatch: return FeatureSettingsDestination(.screenshot, sectionAnchor: .screenWatcher)
        case .notchAgents: return FeatureSettingsDestination(.agents)
        case .notch, .notchCalendar, .notchNotifications, .notchGestures, .notchTimer, .notchAccessories, .notchLiveEqualizer, .notchDownloads: return FeatureSettingsDestination(.notch)
        case .notchMascot: return FeatureSettingsDestination(.notchMascot)
        case .radialMenu: return FeatureSettingsDestination(.radialMenu)
        case .scratchpad:
            return FeatureSettingsDestination(.scratchpad, sectionAnchor: .scratchpad)
        case .commandBar: return FeatureSettingsDestination(.commandBar)
        case .screenRecorder:
            return FeatureSettingsDestination(.screenRecorder, sectionAnchor: .screenRecorder)

        // Every module is a switch in the page's title bar menu.
        case .monitorCPU, .monitorGPU, .monitorMemory, .monitorNetwork, .monitorDisk, .monitorPower,
             .connectedDevices, .fanControl:
            return FeatureSettingsDestination(.monitor)
        }
    }
}

/// Feature ownership for Settings navigation and permission requirements.
/// Ownership is independent of activation: disabled pages stay reachable.
enum FeatureVisibilitySupport {
    static let monitorFeatures: [AppFeature] = [
        .monitorCPU, .monitorGPU, .monitorMemory, .monitorNetwork, .monitorDisk, .monitorPower,
        .connectedDevices, .fanControl,
    ]

    /// Features configured by a page; empty means an app-level destination.
    static func features(for page: SettingsPage) -> [AppFeature] {
        switch page {
        case .energy: return [.keepAwake, .brightness, .extraBrightness, .bluetoothSleep, .wallpaper]
        case .monitor, .monitorMenuBar: return monitorFeatures
        case .dock: return [.dockPreview, .dockClick, .switcher]
        case .windowLayout: return [.windowLayout, .windowMaximizer, .autoQuit, .spacesOrder]
        case .windowLayoutShortcuts: return [.windowLayout]
        case .wallpaper: return [.wallpaper]
        case .clipboard: return [.clipboardHistory, .pastePlain]
        case .shelf: return [.shelf]
        case .media: return [.mediaTools]
        case .scratchpad: return [.scratchpad]
        case .urlCleaner: return [.urlCleaner]
        case .cleaner: return [.cleaner]
        case .appManager: return [.diskImageInstaller, .appUpdates, .uninstaller, .homebrew]
        case .killProcess: return [.killProcess]
        case .textSnippets: return [.textSnippets]
        case .notch, .notchCompanion: return [.notch, .notchCalendar, .notchNotifications, .notchGestures, .notchTimer, .notchAccessories, .notchLiveEqualizer, .notchDownloads, .notchMascot]
        case .music: return [.notchFloatingPlayer, .notchLyrics, .notchQueue, .musicBlock]
        case .agents, .agentsDashboard: return [.notchAgents]
        case .notchAgentsLiveActivity: return [.notch, .notchAgents]
        case .notchMascot: return [.notchMascot]
        case .notchWidget: return [.notch]
        case .radialMenu: return [.radialMenu]
        case .commandBar: return [.commandBar]
        case .screenshot: return [.screenshot, .notchWatch, .screenRecorder, .screenOCR, .colorPicker]
        case .captureScreenshotOptions: return [.screenshot]
        case .screenRecorder: return [.screenRecorder]
        case .cameraPreview: return [.cameraPreview]
        case .videoDownloader: return [.videoDownloader]
        case .general, .quickStatus, .features, .shortcuts, .dataPermissions, .about, .mouse, .keyboard, .audio, .launcherGrid:
            return []
        }
    }

    static func isPageVisible(_ page: SettingsPage,
                              isAvailable: (AppFeature) -> Bool) -> Bool {
        // Every feature owns activation on a reachable page. The retired hub
        // is retained only as a legacy routing identity.
        page != .features
    }

    /// Whether one of `page`'s features is among `activeFeatures`, the live
    /// users of a permission from `AppFeature.activeFeatures(using:)`. A page
    /// that several features share asks for the grant while any of them uses it.
    static func isPermissionNeeded(on page: SettingsPage,
                                   activeFeatures: [AppFeature]) -> Bool {
        features(for: page).contains(where: activeFeatures.contains)
    }
}
