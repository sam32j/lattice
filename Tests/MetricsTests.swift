// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

// The runner lists every independently selectable suite. A filtered run says
// exactly which suites ran; an unknown or empty selection is an error.
@main
struct MetricsTests {
    static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--pin-preview"]) {
            MainActor.assumeIsolated { ScreenshotPinPreview.run() }
            return
        }
        let suite = TestSuite()
        let groups: [(String, () -> Void)] = [
            ("harness", {
                TestHarnessTests.run(suite)
                PreferenceNamespaceTests.run(suite)
            }),
            ("metrics", {
                BluetoothPermissionLifecycleTests.run(suite)
                MetricsFeatureTests.run(suite)
                DiskCapacityTests.run(suite)
                ConnectedUSBDeviceTests.run(suite)
                MenuBarBatteryTests.run(suite)
                ProcessNameContract.run(suite)
                SystemMonitorCPUTests.run(suite)
                SystemMonitorPlanTests.run(suite)
            }),
            ("clipboard", {
                ClipboardFeatureTests.run(suite)
                PastePlainTests.run(suite)
            }),
            ("pointer-input", {
                PointerOnDisplayContract.run(suite)
                PointerInputFeatureTests.run(suite)
                SmoothScrollRoutingTests.run(suite)
                KeyboardDebounceTapTests.run(suite)
                PointerDisplayLookupContract.run(suite)
                SuperKeyTapContract.run(suite)
                PointerScreenContract.run(suite)
            }),
            ("scroll-modifier", { ScrollHorizontalModifierTests.run(suite) }),
            ("scroll-speed", { ScrollSpeedTests.run(suite) }),
            ("linear-scroll", { LinearScrollTapTests.run(suite) }),
            ("preferences", { PreferencesFeatureTests.run(suite) }),
            ("app-management", {
                AppManagementFeatureTests.run(suite)
                DiskImageHomebrewTests.run(suite)
            }),
            ("window-layout", { WindowLayoutFeatureTests.run(suite) }),
            ("window-gesture-fronting", { WindowGestureFrontingRuntimeTests.run(suite) }),
            ("media", { MediaFeatureTests.run(suite) }),
            ("video-downloader", { VideoDownloaderTests.run(suite); VideoBrowserCookiesTests.run(suite); VideoDownloaderSurfaceTests.run(suite) }),
            ("mixer", {
                MixerRenderContinuityTests.run(suite)
                MixerOutputAdjustmentContract.run(suite)
                MixerLevelCompensationContract.run(suite)
                MixerTapConfigurationTests.run(suite)
                MixerGainRampContract.run(suite)
                SoundOutputSwitchContract.run(suite)
                MixerUniversalRoutingContract.run(suite)
                AirPlayRingBufferContract.run(suite)
                AirPlayRouteContract.run(suite)
                AirPlayMixLimiterContract.run(suite)
                AirPlayStreamRegistryContract.run(suite)
                AirPlayFeedDriverContract.run(suite)
                AirPlayRateChangeContract.run(suite)
                AirPlayPrivateAPIContract.run(suite)
                AirPlayAvailabilityContract.run(suite)
                AirPlayConcurrentLanesContract.run(suite)
                AirPlayBacklogContract.run(suite)
                MixerInputVolumeContract.run(suite)
                MixerFeatureTests.run(suite)
            }),
            ("audio-priority", { AudioPriorityTests.run(suite); AudioPriorityToggleTests.run(suite) }),
            ("audio-settings", { AudioSettingsOwnershipTests.run(suite) }),
            ("shelf", { FileCacheFeatureTests.run(suite) }),
            ("overlays", { OverlayPanelTests.run(suite) }),
            ("updates", {
                UpdateSettingsPresentationTests.run { suite.expect($0, $1) }
                UpdateSettingsLayoutTests.run { suite.expect($0, $1) }
                UpdateCheckResponseTests.run { suite.expect($0, $1) }
                SettingsChangelogTests.run { suite.expect($0, $1) }
                UpdateFeatureTests.run(suite)
                DownstreamUpdateTests.run(suite)
                LaunchAtLoginSettingsTests.run(suite)
                PostUpdateStatusItemRecoveryTests.run(suite)
                UpdateAdminInstallContract.run(suite)
            }),
            ("repository", { RepositoryFeatureTests.run(suite) }),
            ("screenshot-pins", { ScreenshotPinGestureTests.run(suite) }),
            ("screenshots", {
                SettingsSidebarIdentityTests.run(suite)
                SettingsUpgradeTests.run(suite)
                BindingRecorderEventTests.run(suite)
                WindowLayoutShortcutEditorTests.run(suite)
                CompactShortcutValidationTests.run(suite)
                ScreenshotTextDraftTests.run(suite)
                FeatureAvailabilityTransitionTests.run(suite)
                CaptureRetentionTests.run(suite)
                CaptureSaveNamingTests.run(suite)
                CapturePresentationRoutingTests.run(suite)
                CapturePresentationGeneralPreferenceTests.run(suite)
                ScreenshotTextEditorTests.run(suite)
                ScreenTextCompletionTests.run(suite)
                ScreenshotOCRControlTests.run(suite)
                ScreenshotPreviewHoverTests.run(suite)
                ScreenshotWatermarkTests.run(suite)
                ScreenshotFeatureTests.run(suite)
                ScreenshotShareCompletionTests.run(suite)
                ScreenshotAutoFileCacheTests.run(suite)
                ScreenshotScrollingCaptureTests.run(suite)
                ScreenshotAttachedCaptureTests.run(suite)
            }),
            ("recorder", {
                RecorderOverlayTests.run(suite)
                RecorderGIFWriterTests.run(suite)
                RecorderFastGIFWriterTests.run(suite)
                RecorderFeatureTests.run(suite)
                RecorderZoomAimingTests.run(suite)
                RecorderExportSpeedTests.run(suite)
                RecorderExportControlsTests.run(suite)
                RecorderExportRenderingTests.run(suite)
                RecorderFastGIFExportTests.run(suite)
            }),
            ("command-bar", {
                CommandBarFeatureTests.run(suite)
                QuitAppsSupportTests.run(suite)
                ProcessManagerCatalogTests.run(suite)
                CommandBarSelectionTests.run(suite)
            }),
            ("transient-paste", { TransientPasteTests.run(suite) }),
            ("clipboard-notice", { NotchClipboardNoticeTests.run(suite) }),
            ("notch-music", { NotchMusicExtrasTests.run(suite) }),
            ("music-player", { MusicPlayerTests.run(suite) }),
            ("notch-input", { NotchMusicSwipeEngineTests.run(suite); NotchReviewInteractionTests.run(suite); NotchMissionControlRestorationTests.run(suite) }),
            ("notch-timer", { NotchTimerValidationTests.run(suite); NotchTimerAnnouncementTests.run(suite) }),
            ("notch", {
                NotchTests.run(suite)
                NotchCompactTests.run(suite)
                NotchCapsuleTests.run(suite)
                PlainTextLineMoverTests.run(suite)
                NotchVolumeKeyTests.run(suite)
            }),
            ("switcher-model", { SwitcherModelFeatureTests.run(suite) }),
            ("agents", { NotchAgentTests.run(suite) }),
            ("features", {
                RetiredSettingsFlowTests.run(suite)
                FeatureCatalogTests.run(suite)
                SettingsShortcutConsumerTests.run(suite)
                SettingsResetAvailabilityTests.run(suite)
                StartupGatingTests.run(suite)
            }),
            ("utilities", {
                UtilitySettingsTests.run { suite.expect($0, $1) }
                UtilitiesFeatureTests.run(suite)
                QuickTogglesAlertTests.run(suite)
            }),
            ("settings", {
                NotchModuleSettingsTests.run(suite)
                SettingsReviewRegressionTests.run(suite)
                RadialProfileSyncTests.run(suite)
                RadialMenuReleaseTests.run(suite)
                RadialMenuTriggerMigrationTests.run(suite)
                MiddleClickPrecedenceTests.run(suite)
                RadialProfileTabsTests.run(suite)
                RadialMenuStringsTests.run(suite)
                RadialMenuGradientTests.run(suite)
                SettingsFeatureTests.run(suite)
                SettingsSearchKeyboardTests.run(suite)
                RadialFilePickerTests.run(suite)
                SettingsWindowTests.run { suite.expect($0, $1) }
                PermissionDetailsSheetTests.run { suite.expect($0, $1) }
                NotchSettingsChoiceTests.run(suite)
                Upstream344SettingsTests.run(suite)
                Upstream345SettingsTests.run(suite)
            }),
            ("display-restoration", {
                DisplayRestorationTests.run(suite)
                BrightnessStepTests.run(suite)
                BrightnessKeyRoutingTests.run(suite)
            }),
            ("software-dimming", { SoftwareDimmingRouteTests.run { suite.expect($0, $1) } }),
            ("capture", {
                ScreenshotSelectionRefreshContract.run(suite)
                RecentCaptureClearConfirmationTests.run(suite)
            }),
            ("keyboard", {
                KeyCaptureBridgeTests.run { suite.expect($0, $1) }
                KeyboardFeatureTests.run(suite)
                AssistiveKeyboardTests.run(suite)
                ScreenshotToolShortcutTests.run(suite)
            }),
            ("storage", {
                RecordingStashTests.run(suite)
                RecordingImportTests.run(suite)
                RecentCaptureStoreTests.run(suite)
                RecorderPresetImageStoreTests.run(suite)
                StorageFeatureTests.run(suite)
                ScratchpadStoreContractTests.run(suite)
            }),
            ("quit-protection", { QuitProtectionRoutingContract.QuitProtectionService.routingChecks(suite); QuitProtectionHUD.progressChecks(suite) }),
            ("scratchpad", { ScratchpadMarkTests.run { suite.expect($0, $1) } }),
            ("recording", {
                RecorderSaveStateTests.run(suite)
                RecorderCloseSafetyTests.run(suite)
                RecorderDeliveryTests.run(suite)
                RecorderPreparationTests.run(suite)
                RecorderSampleTimingTests.run(suite)
                RecorderWriterTests.run(suite)
                RecorderExportChipTests.run { suite.expect($0, $1) }
            }),
            ("network", {
                NetworkFeatureTests.run(suite)
                SpeedTestTests.run(suite)
                NetworkAddressTests.run { suite.expect($0, $1) }
            }),
            ("app-updates", {
                AppUpdateScanProgressTests.run(suite)
                AppUpdateUtilityLayoutTests.run(suite)
                AppUpdatePresentationTests.run(suite)
                AppUpdateHandoffTests.run(suite)
                AppUpdatesContract.run(suite)
                AppUpdateRulesContract.run(suite)
            }),
            ("localization", {
                LocalizationTests.run(suite)
                LocalizationFeatureContractTests.run(suite)
            }),
            ("cleaner", {
                CleanerEligibilityTests.run(suite)
                CleanerPrivacyTests.run(suite)
                CleanerLastRunContract.run(suite)
                CleanerScanFlowTests.run(suite)
                CleanerLayoutTests.run(suite)
            }),
            ("uninstaller", {
                HomebrewOwnershipTests.run(suite)
                UninstallerFlowTests.run(suite)
                UninstallerBulkSelectionTests.run(suite)
                MixedStateCheckboxTests.run(suite)
                UninstallerCommandBarCleanupTests.run(suite)
                SelfUninstallContract.run(suite)
                InputEventTapTests.run(suite)
                PermissionResetHotkeyTests.run(suite)
                PermissionResetLoginTests.run(suite)
                PermissionResetStateTests.run(suite)
            }),
            ("force-quit", { ProcessForceQuitTests.run(suite) }),
            ("hub-editing", { HubEditingLayoutTests.run(suite); HubDragScrollingTests.run(suite) }),
            ("hub-page-turn", { HubPageTurnTests.run(suite) }),
            ("launcher", { LatticeHubContract.run(suite); HubControlActionTests.run(suite); HubStayAwakeTests.run(suite); DeviceControlsTests.run(suite) }),
            ("dock-autohide", {
                DockPreviewPositionTests.run(suite)
                DockPreviewScrollTests.run(suite)
                DockAutohideHoldTests.run(suite)
                DockPreviewFrameRestorationTests.run(suite)
            }),
            ("spaces-order", { SpacesOrderTests.run(suite) }),
            ("switcher", {
                AXWindowResolverTests.run(suite)
                SwitcherSearchLayoutTests.run(suite)
                SwitcherScrollContract.run(suite)
                SwitcherActivationTests.run(suite)
                AXHiddenSpaceLookupTests.run(suite)
                SwitcherWindowCloseTests.run(suite)
                WindowServerCaptureContract.run(suite)
            }),
            ("keep-awake", {
                StayAwakeAppearanceTests.run(suite)
                StayAwakePreferenceObserverTests.run(suite)
                StayAwakeAssertionTests.run(suite)
                StayAwakeCatalogContract.run(suite)
                StayAwakeLidSleepTests.run { suite.expect($0, $1) }
                StayAwakeTimerHandoffTests.run { suite.expect($0, $1) }
                StayAwakeSettingsTests.run(suite)
            }),
            ("wallpaper", {
                WallpaperContract.run(suite)
                WallpaperThumbnailTests.run(suite)
            }),
            ("emoji", { CommandBarEmojiContract.run(suite) }),
            ("capture-requirements", { DirectCaptureRequirementsComprehensiveTests.run(suite) }),
        ]
        var selected = Set<String>()
        var listOnly = false
        for argument in CommandLine.arguments.dropFirst() {
            if argument == "--list" {
                listOnly = true
                continue
            }
            guard argument.hasPrefix("--suite="),
                  groups.contains(where: { $0.0 == String(argument.dropFirst(8)) }) else {
                fputs("Unknown test selection: \(argument)\n", stderr)
                exit(2)
            }
            selected.insert(String(argument.dropFirst(8)))
        }
        if listOnly {
            groups.forEach { print($0.0) }
            exit(0)
        }
        // notch-music is a focused subset already executed by notch. Running it
        // twice in an unfiltered pass also repeats stateful adapter fixtures.
        for (name, body) in groups where (selected.isEmpty && name != "notch-music") || selected.contains(name) {
            suite.run(name, body)
        }
        suite.finish()
    }
}
