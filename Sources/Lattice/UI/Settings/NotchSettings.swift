// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import EventKit

struct NotchSettings: View {
    @ObservedObject var l10n = L10n.shared
    @ObservedObject var features = FeatureRuntime.shared
    @ObservedObject var permissions = Permissions.shared
    @ObservedObject var notch = NotchService.shared
    @ObservedObject var router = SettingsRouter.shared
    @AppStorage(DefaultsKey.notchGesturesEnabled) var gesturesEnabled = true
    @AppStorage(DefaultsKey.notchKeyboardLight) var keyboardLight = true
    @AppStorage(DefaultsKey.notchNotificationsEnabled) var notificationsEnabled = true
    @AppStorage(DefaultsKey.notchDismissNativeNotifications) var dismissNativeNotifications = false
    @AppStorage(DefaultsKey.notchTimerEnabled) var timerEnabled = true
    @AppStorage(DefaultsKey.notchTimerSoundEnabled) var timerSoundEnabled = true
    @AppStorage(DefaultsKey.notchHideTimerCountdown) var hideTimerCountdown = false
    @AppStorage(DefaultsKey.notchCameraEnabled) var cameraEnabled = true
    @AppStorage(DefaultsKey.notchAccessoriesEnabled) var accessoriesEnabled = true
    @AppStorage(DefaultsKey.notchCalendarEnabled) var calendarEnabled = true
    @AppStorage(DefaultsKey.notchCalendarCountdown) var calendarCountdown = false
    @AppStorage(DefaultsKey.notchCalendarCountdownLead) var calendarCountdownLead = NotchCalendarSupport.defaultCountdownLeadMinutes
    @AppStorage(DefaultsKey.notchCalendarTimeLeft) var calendarTimeLeft = false
    @AppStorage(DefaultsKey.notchCalendarHideSeconds) var calendarHideSeconds = false
    @AppStorage(DefaultsKey.notchCalendarWeekNumbers) var calendarWeekNumbers = false
    @AppStorage(DefaultsKey.notchAgentsEnabled) var agentsEnabled = false
    @AppStorage(DefaultsKey.notchDownloadsEnabled) var downloadsEnabled = true
    @AppStorage(DefaultsKey.notchWatchEnabled) var watchEnabled = true
    @AppStorage(DefaultsKey.floatingPlayerEnabled) var floatingPlayer = true
    @AppStorage(DefaultsKey.floatingPlayerTearOut) var tearsOut = true
    @AppStorage(DefaultsKey.notchLiveEqualizer) var liveEqualizer = false
    @AppStorage(DefaultsKey.notchEnabled) var enabled = false
    @State var dialogWindow = PermissionDialogWindowReference()
    @AppStorage(DefaultsKey.notchDisplay) var display = NotchDisplay.automatic.rawValue
    @AppStorage(DefaultsKey.notchOpenOnHover) var hover = false
    @AppStorage(DefaultsKey.notchShortcutEnabled) var shortcutEnabled = false
    @AppStorage(DefaultsKey.notchShowActivityInFullscreen) var showActivityInFullscreen = false
    @AppStorage(DefaultsKey.notchHideUntilHover) var hideUntilHover = false
    @AppStorage(DefaultsKey.notchCoversMenus) var coversMenus = true
    @AppStorage(DefaultsKey.notchHoverDelay) var hoverDelay = NotchSupport.defaultHoverDelay
    @AppStorage(DefaultsKey.notchCloseDelay) var closeDelay = NotchSupport.defaultCloseDelay
    @AppStorage(DefaultsKey.notchReturnHome) var returnHome = false
    @AppStorage(DefaultsKey.notchHomeModule) var homeModule = NotchModule.hub.rawValue
    @AppStorage(DefaultsKey.notchOpensActivity) var opensActivity = true
    @AppStorage(DefaultsKey.notchHiddenModules) var hidden = ""
    @AppStorage(DefaultsKey.notchModuleOrder) var order = ""
    @AppStorage(DefaultsKey.notchVolume) var volume = true
    @AppStorage(DefaultsKey.notchInputSource) var inputSource = true
    @AppStorage(DefaultsKey.notchCapsLock) var capsLock = true
    @AppStorage(DefaultsKey.notchMicrophone) var microphone = true
    @AppStorage(DefaultsKey.notchBrightness) var brightness = true
    @AppStorage(DefaultsKey.notchBattery) var battery = true
    @AppStorage(DefaultsKey.notchClipboard) var clipboard = true
    @AppStorage(DefaultsKey.notchClipboardWindow) var clipboardWindow = true
    @AppStorage(DefaultsKey.notchSnippetsWindow) var snippetsWindow = true
    @AppStorage(DefaultsKey.notchClipboardCardSize) var clipboardCardSize = NotchClipboardCardSize.comfortable.rawValue
    @AppStorage(DefaultsKey.screenshotOpenEditorAfterCapture) var captureOpenEditor = false
    @AppStorage(DefaultsKey.notchTrackChange) var trackChange = true
    @AppStorage(DefaultsKey.notchShowPlayingMusic) var showPlayingMusic = true
    @AppStorage(DefaultsKey.notchShowMusicWhenPaused) var showMusicWhenPaused = false
    @AppStorage(DefaultsKey.notchIdleContent) var idle = NotchIdleContent.music.rawValue
    @AppStorage(DefaultsKey.notchShowInCaptures) var showInCaptures = true
    @AppStorage(DefaultsKey.notchLockScreen) var lockScreen = false
    @AppStorage(DefaultsKey.notchSize) var size = NotchSize.spacious.rawValue
    @AppStorage(DefaultsKey.notchHapticFeedback) var hapticFeedback = true
    @AppStorage(DefaultsKey.notchShelf) var shelfWindow = true
    @AppStorage(DefaultsKey.notchDragReveal) var dragReveal = true
    @AppStorage(DefaultsKey.notchKeepAwakeActivity) var keepAwakeActivity = false
    @AppStorage(DefaultsKey.notchScratchpad) var scratchpad = true
    @AppStorage(DefaultsKey.brightnessControlEnabled) var brightnessControlEnabled = false
    @AppStorage(DefaultsKey.clipboardHistoryEnabled) var clipboardHistoryEnabled = false
    @AppStorage(DefaultsKey.notchQuickAccessLayout) var accessData = Data()
    @State var tab = NotchSettingsTab.layout
    @State var selectedModule = NotchModule.hub
    @State var contentSelection: NotchModule?
    @State var draggingModule: NotchModule?
    @State var scrollTarget: String?
    @State var activePopover: NotchSettingsPopover?
    @State var calendarChoices: [NotchCalendarChoice] = []
    @State var calendarExcluded = NotchCalendarSupport.excludedCalendars()
    @State var calendarPermissionFailed = false
    @State var pendingCalendarEnable = false
    @State var notificationsPermissionFailed = false
    @State var pendingNotificationsEnable = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    var text: NotchStrings { FeatureStrings.notch(l10n.language) }
    var editor: NotchEditorStrings { FeatureStrings.notchEditor(l10n.language) }

    init(initialTab: NotchSettingsTab = .layout, initialContent: NotchModule? = nil) {
        _tab = State(initialValue: initialTab)
        _contentSelection = State(initialValue: initialContent)
        if let module = initialContent { _selectedModule = State(initialValue: module) }
    }

    @ViewBuilder
    var body: some View {
        observedPageView
            .settingsExpansionAnimation(value: [hover, hideUntilHover, shortcutEnabled,
                shelfWindow, clipboardWindow, snippetsWindow, accessoriesEnabled,
                permissions.accessibility])
            .settingsExpansionAnimation(value: [idle, size, display])
            .settingsExpansionAnimation(value: [enabled, gesturesEnabled, notificationsEnabled,
                                                volume, brightness, keyboardLight, watchEnabled])
            .settingsExpansionAnimation(value: permissions.calendarAccess == .fullAccess)
            .settingsExpansionAnimation(value: permissions.camera == .granted)
    }

    private var observedPageView: some View {
        permissionObservedPageView
            .onAppear {
                renewHomeModule()
                if let module = contentSelection {
                    switch module {
                    case .music: activePopover = .music
                    case .calendar: activePopover = .calendar
                    case .timer: activePopover = .timer
                    default: break
                    }
                    contentSelection = nil
                }
            }
            .onAppear(perform: consumeTabHint)
            .onChange(of: router.notchSettingsTab) { _, _ in consumeTabHint() }
            .onAppear(perform: consumeModuleHint)
            .onChange(of: router.notchModule) { _, _ in consumeModuleHint() }
    }

    private var permissionObservedPageView: some View {
        combinedPageView
            .background(PermissionDialogWindowReader(reference: dialogWindow))
            .onChange(of: configuration) { _, _ in sync() }
            .onChange(of: accessData) { _, _ in NotchService.shared.syncWithPreferences() }
            .task(id: permissions.calendarAccess == .fullAccess) {
                await reloadCalendarChoices()
            }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
                Task { await reloadCalendarChoices() }
            }
            .onChange(of: permissions.requestingCalendar) { wasRequesting, isRequesting in
                if wasRequesting && !isRequesting {
                    handleCalendarPermissionResolution()
                }
            }
            .onChange(of: permissions.calendarAccess) { _, status in
                handleCalendarAccessChange(status)
            }
            .onChange(of: permissions.accessibility) { _, granted in
                handleAccessibilityChange(granted)
            }
    }

    private func handleCalendarPermissionResolution() {
        guard pendingCalendarEnable else { return }
        pendingCalendarEnable = false
        if permissions.calendarAccess == .fullAccess {
            calendarPermissionFailed = false
            setCalendarEnabled(true)
        } else {
            calendarPermissionFailed = true
            setCalendarEnabled(false)
        }
    }

    private func handleCalendarAccessChange(_ status: EKAuthorizationStatus) {
        if status == .fullAccess {
            calendarPermissionFailed = false
            if pendingCalendarEnable {
                pendingCalendarEnable = false
                setCalendarEnabled(true)
            }
        } else if activePopover == .calendar {
            activePopover = nil
        }
    }

    private func handleAccessibilityChange(_ granted: Bool) {
        if granted {
            notificationsPermissionFailed = false
            if pendingNotificationsEnable {
                pendingNotificationsEnable = false
                setNotificationsCoupled(true)
            }
        }
    }

    func consumeTabHint() {
        guard let requested = router.notchSettingsTab else { return }
        router.notchSettingsTab = nil
        tab = requested == "behavior" ? .behavior : .activity
        contentSelection = nil
        scrollTarget = requested
    }

    @ViewBuilder
    var combinedPageView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SettingsCard {
                        SettingsRow(symbol: AppFeature.notch.symbolName, title: text.enable) {
                            PermissionGatedToggle(text.enable, isOn: islandFeatureBinding(.notch, value: $enabled))
                                .labelsHidden().toggleStyle(.switch)
                        }
                        .settingsSearchable(FeatureStrings.notchAgents(l10n.language).title,
                                            page: .notchWidget(.agents), feature: .notchAgents)
                        .settingsSearchable(FeatureStrings.notchActivities(l10n.language).timer,
                                            page: .notchWidget(.timer), feature: .notchTimer)
                        .settingsSearchable(FeatureStrings.notchCalendar(l10n.language).title,
                                            page: .notchWidget(.calendar), feature: .notchCalendar)
                        .settingsSearchable(FeatureStrings.notchNotifications(l10n.language).title,
                                            page: .notchWidget(.notifications), feature: .notchNotifications)
                        .settingsSearchable(FeatureStrings.notchFiles(l10n.language).downloadsTitle,
                                            page: .notchWidget(.downloads), feature: .notchDownloads)
                        .settingsSearchAliases(["notch", "dynamic island", "island", "Claude", "Codex", "OpenCode", "GitHub Copilot", "Cursor", "AI", "tokens"])
                        if enabled {
                            VStack(alignment: .leading, spacing: 13) {
                                let labels = FeatureStrings.notchLiveActivitySettings(l10n.language)
                                IslandShortcutRow(title: labels.openWithShortcut)
                                    .padding(.leading, settingsRowTextInset)
                                    .disabled(!enabled)
                                SettingsControlRow(title: labels.showOn) {
                                    Picker(labels.showOn, selection: $display) {
                                        Text(text.automatic).tag(NotchDisplay.automatic.rawValue)
                                        if PowerSampler.hasInternalBattery {
                                            Text(text.builtIn).tag(NotchDisplay.builtIn.rawValue)
                                        }
                                        Text(text.mainDisplay).tag(NotchDisplay.main.rawValue)
                                        Text(text.followPointer).tag(NotchDisplay.pointer.rawValue)
                                        Text(text.allDisplays).tag(NotchDisplay.all.rawValue)
                                    }
                                    .pickerStyle(.menu)
                                    .labelsHidden()
                                }
                                .padding(.leading, settingsRowTextInset)
                                .disabled(!enabled)
                                let opening = FeatureStrings.notchOpening(l10n.language)
                                SettingsControlRow(title: opening.defaultPage) {
                                    NotchDefaultPagePicker(
                                        title: opening.defaultPage,
                                        selection: defaultPageBinding,
                                        lastPageTitle: editor.lastPage,
                                        hubTitle: SettingsFollowupStrings.text(.allTools, l10n.language),
                                        modules: defaultPageModules.map { (id: $0.rawValue, title: $0.title(l10n.language)) }
                                    )
                                }
                                .padding(.leading, settingsRowTextInset)
                                .disabled(!enabled)
                                SettingsRow(symbol: "arrow.down.backward.and.arrow.up.forward.rectangle", title: labels.dynamicIslandSize) {
                                    Picker(labels.dynamicIslandSize, selection: Binding(get: {
                                        size == NotchSize.compact.rawValue ? NotchSize.compact.rawValue : NotchSize.spacious.rawValue
                                    }, set: { size = $0 })) {
                                        Text(text.compact).tag(NotchSize.compact.rawValue)
                                        Text(text.spacious).tag(NotchSize.spacious.rawValue)
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.menu)
                                    .fixedSize()
                                }
                                .disabled(!enabled)
                                switchRow("hand.draw", labels.useScrollGestures,
                                          isOn: islandFeatureBinding(.notchGestures, value: $gesturesEnabled))
                                    .disabled(!enabled)
                                if gesturesEnabled {
                                    SettingsToggleRow(title: labels.turnOnHapticFeedback, isOn: $hapticFeedback)
                                        .padding(.leading, settingsRowTextInset)
                                        .disabled(!enabled)
                                        .transition(.settingsReveal)
                                }
                                switchRow("camera.viewfinder", labels.showInScreenshots, isOn: $showInCaptures)
                                    .disabled(!enabled)
                            }
                            .transition(.settingsReveal)
                        }
                    }
                    if enabled {
                        VStack(alignment: .leading, spacing: 20) {
                            if AppFeature.notch.isAvailable, !notch.geometry.isNotched, !permissions.accessibility {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(text.menuBarAccessHint)
                                        .font(.callout).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    PermissionRow(kind: .accessibility)
                                }
                                .transition(.settingsReveal)
                            }

                            openingCard
                                .id("behavior")
                                .settingsSectionAnchor(.notchBehavior, cornerRadius: 16)
                                .settingsSearchable(FeatureStrings.notchOpening(l10n.language).opening,
                                                    anchor: .notchBehavior, feature: .notch,
                                                    shownWhen: DefaultsKey.notchEnabled,
                                                    aliases: ["hover", "click to open", "capsule"])
                                .disabled(!enabled)
                                .opacity(enabled ? 1.0 : 0.5)

                            idleCard
                                .id("idle")
                                .settingsSectionAnchor(.notchIdle, cornerRadius: 16)
                                .settingsSearchable(FeatureStrings.notch(l10n.language).idleContent,
                                                    anchor: .notchIdle, feature: .notch,
                                                    shownWhen: DefaultsKey.notchEnabled,
                                                    aliases: ["widgets", "hide dynamic island", "hidden", "idle", "battery"])
                                .disabled(!enabled)
                                .opacity(enabled ? 1.0 : 0.5)

                            liveActivitiesCard
                                .id("content")
                                .settingsSectionAnchor(.notchContent, cornerRadius: 16)
                                .settingsSearchable(FeatureStrings.notchModernSettings(l10n.language).liveActivities,
                                                    anchor: .notchContent, feature: .notch,
                                                    shownWhen: DefaultsKey.notchEnabled,
                                                    aliases: ["modules", "music", "calendar", "timer", "downloads", "live activity"])
                                .disabled(!enabled)
                                .opacity(enabled ? 1.0 : 0.5)

                            indicatorsCard
                                .id("activity")
                                .disabled(!enabled)
                                .opacity(enabled ? 1.0 : 0.5)
                        }
                        .transition(.settingsReveal)
                    }
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(22)
            }
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                scrollTarget = nil
                withAnimation {
                    proxy.scrollTo(target, anchor: .top)
                }
            }
        }
    }

    /// A section of the island can ask for its own options; the hint is one-shot.
    func consumeModuleHint() {
        guard let module = router.notchModule else { return }
        router.notchModule = nil
        router.request(FeatureSettingsDestination(.notchWidget(module)))
    }

    /// Reloads the user's calendars for the live summary and Calendar popover.
    func reloadCalendarChoices() async {
        guard permissions.calendarAccess == .fullAccess else {
            calendarChoices = []
            return
        }
        calendarExcluded = NotchCalendarSupport.excludedCalendars()
        calendarChoices = await NotchCalendarService.shared.calendarChoices()
    }

    func setCalendarEnabled(_ on: Bool) {
        if on {
            FeatureRuntime.shared.setIslandFeature(.notchCalendar, enabled: true)
            moduleBinding(.calendar).wrappedValue = true
        } else {
            if activePopover == .calendar { activePopover = nil }
            moduleBinding(.calendar).wrappedValue = false
            FeatureRuntime.shared.setIslandFeature(.notchCalendar, enabled: false)
        }
        sync()
    }

    func setNotificationsCoupled(_ on: Bool) {
        if on {
            FeatureRuntime.shared.setIslandFeature(.notchNotifications, enabled: true)
            dismissNativeNotifications = true
            moduleBinding(.notifications).wrappedValue = true
        } else {
            dismissNativeNotifications = false
            moduleBinding(.notifications).wrappedValue = false
            FeatureRuntime.shared.setIslandFeature(.notchNotifications, enabled: false)
        }
        sync()
    }

    func sync() {
        NotchService.shared.syncWithPreferences()
        if !NotchLyricsSupport.isEnabled() { NotchLyricsService.shared.stop() }
        NotchMusicService.shared.syncQueuePreference()
        if AppFeature.brightness.isAvailable { BrightnessService.shared.syncWithPreferences() }
    }

    /// Pages that became part of the Hub open it.
    func renewHomeModule() {
        if homeModule == NotchReopeningDestination.explore.rawValue
            || homeModule == NotchModule.controls.rawValue
            || homeModule == NotchModule.mixer.rawValue
            || homeModule == "system" {
            homeModule = NotchModule.hub.rawValue
        }
    }
}

/// The island's own shortcut or, while the Lattice shortcut opens the island,
/// that shortcut and the way to where it is set.
private struct IslandShortcutRow: View {
    let title: String
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var notch = NotchService.shared
    @ObservedObject private var launcher = LatticeHubService.shared
    /// The Lattice shortcut and where Lattice opens are set on other pages.
    @ObservedObject private var shortcutChanges = ShortcutSettingsObserver.shared

    var body: some View {
        if GlobalShortcutRole.notch.isReplacedByOpenLattice() {
            openLatticeLink
        } else {
            VStack(alignment: .leading, spacing: 13) {
                ShortcutPreferenceRow(role: .notch, label: title, symbolName: nil) {
                    NotchService.shared.syncWithPreferences()
                }
                if notch.shortcutRegistrationFailed {
                    Text(l10n.s.shortcutUnavailable)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .transition(.settingsReveal)
                }
            }
        }
    }

    private var openLatticeLink: some View {
        Button {
            SettingsRouter.shared.request(FeatureSettingsDestination(.general, sectionAnchor: .generalShortcut))
        } label: {
            SettingsControlRow(title: title,
                               caption: SettingsFollowupStrings.text(.islandUsesOpenLattice, l10n.language)) {
                HStack(spacing: 8) {
                    Text(GlobalShortcutRole.quickLauncher.savedShortcut.displayString)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
