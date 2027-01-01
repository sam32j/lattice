// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

enum SettingsReviewRegressionTests {
    static func run(_ suite: TestSuite) {
        PermissionRowActionPolicyTests.run(suite)
        DataPermissionsLayoutTests.run(suite)
        GlassIconTests.run(suite)
        SettingsFollowupBehaviorTests.run(suite)
        DockClickModeTests.run(suite)
        TextRecognitionRecoveryTests.run(suite)
        VisionTextRecognitionTests.run(suite)
        ScreenTextOutcomeTests.run(suite)
        PermissionActivationTests.run(suite)
        DeferredPermissionActivationTests.run(suite)
        LockSoundServiceTests.run(suite)
        NotchVisualizerActivationTests.run(suite)
        PermissionRevocationTests.run(suite)
        CameraPermissionRevocationTests.run(suite)
        PermissionRevocationRuntimeTests.run(suite)
        PermissionRevocationTrackerTests.run(suite)
        SnippetDelayedInsertionTests.run(suite)
        BluetoothRevocationTests.run(suite)
        BluetoothPermissionTests.run(suite)
        KeyboardPermissionLifecycleTests.run(suite)
        FeaturePageOwnershipTests.run(suite)
        PageOwnedServiceLifecycleTests.run(suite)
        RemainingPageLifecycleTests.run(suite)
        FeatureOwnedWorkTests.run(suite)
        PageScheduleLifecycleTests.run(suite)
        PageCommandDiscoveryTests.run(suite)
        SettingsDestinationOwnershipTests.run(suite)
        ShortcutSettingsRefreshTests.run(suite)
        PR12DestinationTests.run(suite)
        InputSettingsControlTests.run(suite)
        KeyboardOverrideOrderTests.run(suite)
        StayAwakePointerPermissionTests.run(suite)
        KeyboardLightShortcutAvailabilityTests.run(suite)
        MouseShortcutBackupTests.run(suite)
        CleaningModeManualAvailabilityTests.run(suite)
        AudioPriorityPresentationTests.run(suite)
        FeedbackDraftTests.run(suite)
        FeedbackWindowPresentationTests.run(suite)
        UpdateInitializationTests.run(suite)
        WindowLayoutFeedbackTests.run(suite)
        ReviewTimingTests.run(suite)
        let pages = SettingsSidebarIdentityTests.Directory.sections(.enUS, language: .enUS).flatMap(\.items)
        suite.expect(Set(pages.map(\.page)).count == pages.count,
                     "the search directory contains each page exactly once")
        let searchItems = SettingsSidebarIdentityTests.Directory.searchItems(.enUS, language: .enUS)

        // Problem #4 + Task 74-8: Stay Awake has its own search group (not Display)
        let awakeGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "Stay Awake", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(awakeGroups.contains { $0.pageItem.id == .feature(.keepAwake) }
                     && !awakeGroups.contains { $0.pageItem.id == .page(.energy) },
                     "searching 'Stay Awake' heads its own Stay Awake group instead of Display")

        let pointerGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "pointer", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        let pointerKeepAwake = pointerGroups.first { $0.pageItem.id == .feature(.keepAwake) }
        suite.expect(pointerKeepAwake?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.energy, sectionAnchor: .keepAwakeWhileAwake)
        } == true, "searching 'pointer' lands on Stay Awake's While awake card")

        let lidOnBattery = SettingsSearchSupport.groupedMatchingItems(
            query: "clamshell", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { $0 == .hasInternalBattery })
        let lidNoBattery = SettingsSearchSupport.groupedMatchingItems(
            query: "clamshell", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { $0 != .hasInternalBattery })
        suite.expect(lidOnBattery.first { $0.pageItem.id == .feature(.keepAwake) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.energy, sectionAnchor: .keepAwakeLidBattery)
        } == true && lidNoBattery.isEmpty,
        "Stay Awake lid & battery card appears only on Macs with an internal battery")

        // Problem #1: "sound" finds Audio cards
        let soundGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "sound", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        let audioSoundGroup = soundGroups.first { $0.pageItem.id == .page(.audio) }
        suite.expect(audioSoundGroup != nil
                     && (audioSoundGroup?.suggestions.contains { $0.item.destination.sectionAnchor == .mixer } == true)
                     && (audioSoundGroup?.suggestions.contains { $0.item.destination.sectionAnchor == .micMute } == true),
                     "searching 'sound' finds Audio output and input cards")

        // Problem #2: General -> Connections lands on .generalConnections
        let connGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "Connections", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(connGroups.first { $0.pageItem.id == .page(.general) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.general, sectionAnchor: .generalConnections)
        } == true, "searching 'Connections' lands on the Connections card on General")

        // Problem #3 & #5: Clear all permissions & Uninstall Lattice have distinct anchors
        let clearGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "Clear all permissions", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(clearGroups.first { $0.pageItem.id == .page(.dataPermissions) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.dataPermissions, sectionAnchor: .clearPermissions)
        } == true, "searching 'Clear all permissions' lands on its own anchor on Data & Permissions")

        let uninstallGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "Uninstall Lattice", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(uninstallGroups.first { $0.pageItem.id == .page(.dataPermissions) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.dataPermissions, sectionAnchor: .uninstallLattice)
        } == true, "searching 'Uninstall Lattice' lands on its own anchor on Data & Permissions")

        // Problem #6: Screen Recording finds recorder card on .screenshot AND Permissions on .dataPermissions
        let recGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "Screen Recording", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(recGroups.first { $0.pageItem.id == .page(.screenshot) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.screenshot, sectionAnchor: .captureRecording)
        } == true && recGroups.first { $0.pageItem.id == .page(.dataPermissions) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.dataPermissions, sectionAnchor: .permissions)
        } == true, "searching 'Screen Recording' returns both the Screen Captures card and the Data & Permissions card")

        // Problem #8 + Task 74-5: Screen Watcher hidden when screenshots are off
        let watcherOn = SettingsSearchSupport.groupedMatchingItems(
            query: "Screen Watcher", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { $0 == DefaultsKey.screenshotEnabled }, isConditionMet: { _ in true })
        let watcherOff = SettingsSearchSupport.groupedMatchingItems(
            query: "Screen Watcher", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in false }, isConditionMet: { _ in true })
        suite.expect(watcherOn.first { $0.pageItem.id == .page(.screenshot) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.screenshot, sectionAnchor: .screenWatcher)
        } == true && watcherOff.isEmpty,
        "Screen Watcher appears in search only while screenshots are enabled")

        // Problem #8 + Task 74-6: Keyboard light hidden on unsupported Macs
        let kbLightOn = SettingsSearchSupport.groupedMatchingItems(
            query: "keyboard backlight", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { $0 == .keyboardLightSupported })
        let kbLightOff = SettingsSearchSupport.groupedMatchingItems(
            query: "keyboard backlight", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { $0 != .keyboardLightSupported })
        suite.expect(kbLightOn.first { $0.pageItem.id == .page(.keyboard) }?.suggestions.contains {
            $0.item.destination == FeatureSettingsDestination(.keyboard, sectionAnchor: .keyboardBrightnessShortcuts)
        } == true && !(kbLightOff.first { $0.pageItem.id == .page(.keyboard) }?.suggestions.contains {
            $0.item.destination.sectionAnchor == .keyboardBrightnessShortcuts
        } ?? false), "Keyboard light appears in search only on supported Macs")

        // Problem #8 + Task 74-7: Detrack URL, Video Downloader, Media aliases preserved via view tags
        for (query, expectedPage) in [
            ("trackers", SettingsPage.urlCleaner),
            ("Clean URL", SettingsPage.urlCleaner),
            ("yt-dlp", SettingsPage.videoDownloader),
            ("ffmpeg", SettingsPage.videoDownloader),
            ("watermark", SettingsPage.media),
        ] {
            let aliasGroups = SettingsSearchSupport.groupedMatchingItems(
                query: query, items: searchItems, isAvailable: { _ in true },
                isSettingOn: { _ in true }, isConditionMet: { _ in true })
            suite.expect(aliasGroups.contains { $0.pageItem.id == .page(expectedPage) },
                         "searching '\(query)' finds \(expectedPage) via view-tag aliases")
        }

        for feature in AppFeature.allCases where feature.isManagedOnDedicatedPage {
            let item = SettingsSearchItem(id: .feature(feature), destination: feature.settingsDestination,
                                          title: feature.rawValue, icon: feature.symbolName, feature: feature)
            suite.expect(item.destination == feature.settingsDestination,
                         "uninstalled \(feature) search opens its owning install control")
        }
        let page = SettingsSearchItem(id: .page(.dock), destination: FeatureSettingsDestination(.dock),
                                      title: "Dock", icon: "dock.rectangle",
                                      keywords: ["Preview delay"], keywordFeatures: [.dockPreview])
        let groups = SettingsSearchSupport.groupedMatchingItems(
            query: "Preview delay", items: [page], isAvailable: { _ in false })
        suite.expect(groups.first?.suggestions.first.map {
            $0.item.destination
        } == AppFeature.dockPreview.settingsDestination,
        "an off dedicated feature remains searchable by its settings keywords")

        let processGroups = SettingsSearchSupport.groupedMatchingItems(query: "Process", items: searchItems, isAvailable: { _ in true })
        let processGroup = processGroups.first { $0.id == SettingsPage.killProcess }
        suite.expect(processGroup != nil && (processGroup?.suggestions.isEmpty ?? false),
                     "searching 'Process' matches Process Manager without redundant child suggestions")

        let portGroups = SettingsSearchSupport.groupedMatchingItems(query: "Port", items: searchItems, isAvailable: { _ in true })
        let portGroup = portGroups.first { $0.id == SettingsPage.killProcess }
        suite.expect(portGroup != nil,
                     "searching 'Port' matches Process Manager via view-tag aliases")

        let bluetoothGroups = SettingsSearchSupport.groupedMatchingItems(query: "Bluetooth", items: searchItems, isAvailable: { _ in true })
        let bluetoothGroup = bluetoothGroups.first { group in
            group.suggestions.contains { $0.title == FeatureStrings.bluetoothSleep(.enUS).enable }
        }
        let sleepRow = bluetoothGroup?.suggestions.first { $0.title == FeatureStrings.bluetoothSleep(.enUS).enable }
        suite.expect(sleepRow != nil && bluetoothGroup?.pageItem.destination.page == .energy,
                     "searching 'Bluetooth' lists the sleep switch under Display")
        suite.expect(!bluetoothGroups.contains { $0.pageItem.id == .feature(.bluetoothSleep) },
                     "Bluetooth no longer heads a search group of its own")
        suite.expect(sleepRow?.icon == "dot.radiowaves.left.and.right",
                     "Bluetooth sleep keyword suggestion uses Bluetooth symbol, not display icon")

        // Round 2 A1: localized row labels in aliases match in non-English languages
        let esStrings = Strings.localized(.es)
        let esItems = SettingsSidebarIdentityTests.Directory.searchItems(esStrings, language: .es)
        let esAwakeCopy = FeatureStrings.stayAwakeSettings(.es)
        let esPointerGroups = SettingsSearchSupport.groupedMatchingItems(
            query: esAwakeCopy.pointerTitle, items: esItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(esPointerGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .keepAwakeWhileAwake },
                     "searching localized Spanish Stay Awake pointer row label lands on .keepAwakeWhileAwake")
        let esPauseGroups = SettingsSearchSupport.groupedMatchingItems(
            query: esAwakeCopy.pauseLockedTitle, items: esItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(esPauseGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .keepAwakeWhileAwake },
                     "searching localized Spanish Stay Awake pause-when-locked row label lands on .keepAwakeWhileAwake")

        // Round 2 A2: shownSearchTerms includes visible keyword aliases and omits hidden ones
        if let keepAwakeItem = searchItems.first(where: { $0.id == .feature(.keepAwake) }) {
            let withBatteryTerms = keepAwakeItem.shownSearchTerms(
                isSettingOn: { _ in true },
                isConditionMet: { $0 == .hasInternalBattery })
            let desktopTerms = keepAwakeItem.shownSearchTerms(
                isSettingOn: { _ in true },
                isConditionMet: { $0 != .hasInternalBattery })
            suite.expect(withBatteryTerms.contains("clamshell"),
                         "shownSearchTerms includes 'clamshell' alias when internal battery is present")
            suite.expect(!desktopTerms.contains("clamshell"),
                         "shownSearchTerms omits 'clamshell' alias when internal battery is absent")
        }

        // Round 2 A3: Capture Sharing visibility predicate and .captureSharingVisible condition
        suite.expect(SettingsSearchCondition.isCaptureSharingVisible(
            screenshotEnabled: false, recorderEnabled: false, activeCreatedLinksCount: 1),
                     "Capture Sharing stays visible when active created links exist even if capture toggles are off")
        suite.expect(!SettingsSearchCondition.isCaptureSharingVisible(
            screenshotEnabled: false, recorderEnabled: false, activeCreatedLinksCount: 0),
                     "Capture Sharing hides when screenshot, recorder, and active links are all off/empty")
        let sharingVisibleGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "quick links", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true },
            isConditionMet: { $0 == .captureSharingVisible })
        let sharingHiddenGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "quick links", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true },
            isConditionMet: { $0 != .captureSharingVisible })
        suite.expect(sharingVisibleGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .captureSharing },
                     "searching 'quick links' returns .captureSharing when .captureSharingVisible holds")
        suite.expect(!sharingHiddenGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .captureSharing },
                     "searching 'quick links' omits .captureSharing when .captureSharingVisible is false")

        // Fan Control has no sidebar page of its own; System Monitor lists it.
        for hasFans in [true, false] {
            FeatureHardwareBoundary.unsupported = hasFans ? [] : [.fanControl]
            let found = SettingsSearchSupport.groupedMatchingItems(
                query: "fan curve", items: searchItems, isAvailable: { _ in true },
                isSettingOn: { _ in true }, isConditionMet: { _ in true })
            suite.expect(found.flatMap(\.suggestions).contains { $0.item.destination.page == .fanControl } == hasFans,
                         "searching 'fan curve' opens Fan Control, only on a Mac with fans")
        }
        FeatureHardwareBoundary.unsupported = []

        // Round 2 A4: Monitor Menu Bar readings respects .menuBarReadingsAvailable
        let readingsVisible = SettingsSearchSupport.groupedMatchingItems(
            query: "Readings", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true },
            isConditionMet: { $0 == .menuBarReadingsAvailable })
        let readingsHidden = SettingsSearchSupport.groupedMatchingItems(
            query: "Readings", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true },
            isConditionMet: { $0 != .menuBarReadingsAvailable })
        suite.expect(readingsVisible.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .monitorMenuBarReadings },
                     "searching 'Readings' includes .monitorMenuBarReadings when readings are available")
        suite.expect(!readingsHidden.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .monitorMenuBarReadings },
                     "searching 'Readings' omits .monitorMenuBarReadings when no readings are available")

        // Round 2 A5: Keyword suggestion IDs are unique across .energy and .feature(.keepAwake)
        let syntheticEnergy = SettingsSearchItem(
            id: .page(.energy), destination: .init(.energy), title: "Displays & Energy", icon: "display.2",
            keywords: ["Display Sleep Rule"], keywordFeatures: [nil], keywordAnchors: [.brightness])
        let syntheticAwake = SettingsSearchItem(
            id: .feature(.keepAwake), destination: AppFeature.keepAwake.settingsDestination,
            title: "Stay Awake", icon: AppFeature.keepAwake.symbolName,
            keywords: ["Display Sleep Awake"], keywordFeatures: [.keepAwake], keywordAnchors: [.keepAwakeWhileAwake],
            feature: .keepAwake)
        let splitGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "Display Sleep", items: [syntheticEnergy, syntheticAwake],
            isAvailable: { _ in true }, isSettingOn: { _ in true }, isConditionMet: { _ in true })
        let splitSuggestionIDs = splitGroups.flatMap(\.suggestions).map(\.id)
        suite.expect(splitSuggestionIDs.count == 2 && Set(splitSuggestionIDs).count == 2,
                     "index-0 keyword suggestions on .energy and .feature(.keepAwake) have distinct IDs")

        // Round 2 A6: File Cache and Text Snippets aliases route to their owning section anchors
        let clearOnCloseGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "clear on close", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(clearOnCloseGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .shelfGestures },
                     "searching 'clear on close' routes to File Cache's .shelfGestures section")
        let dropZoneGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "edge drag", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(dropZoneGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .shelfGestures },
                     "searching 'edge drag' routes to File Cache's .shelfGestures section")
        let snippetSoundGroups = SettingsSearchSupport.groupedMatchingItems(
            query: "expansion sound", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { _ in true }, isConditionMet: { _ in true })
        suite.expect(snippetSoundGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .snippetsGeneral }
                     && !snippetSoundGroups.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .snippetsLibrary },
                     "searching 'expansion sound' routes to .snippetsGeneral, not .snippetsLibrary")

        // Agents Live Activity requires both notchAgentsEnabled and .agentsEnabled availability
        let liveVisible = SettingsSearchSupport.groupedMatchingItems(
            query: "live activity", items: searchItems, isAvailable: { _ in true },
            isSettingOn: { $0 == DefaultsKey.notchAgentsEnabled },
            isConditionMet: { $0 == .agentsEnabled })
        let liveUnavailable = SettingsSearchSupport.groupedMatchingItems(
            query: "live activity", items: searchItems, isAvailable: { $0 != .notchAgents },
            isSettingOn: { $0 == DefaultsKey.notchAgentsEnabled },
            isConditionMet: { $0 != .agentsEnabled })
        suite.expect(liveVisible.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .agentsLiveActivity },
                     "searching 'live activity' includes .agentsLiveActivity when Agents is enabled and available")
        suite.expect(!liveUnavailable.flatMap(\.suggestions).contains { $0.item.destination.sectionAnchor == .agentsLiveActivity },
                     "searching 'live activity' omits .agentsLiveActivity when .notchAgents is unavailable even if notchAgentsEnabled is true")
    }
}
