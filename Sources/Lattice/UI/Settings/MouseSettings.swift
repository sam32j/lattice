// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Mouse and trackpad controls grouped by scrolling, pointer and buttons.
struct MouseSettings: View {
    @ObservedObject var l10n = L10n.shared
    @ObservedObject var features = FeatureRuntime.shared
    @ObservedObject var permissions = Permissions.shared
    @ObservedObject var inverter = ScrollInverter.shared
    @ObservedObject var smoothScroll = SmoothScrollService.shared
    @ObservedObject var mouseNavigation = MouseNavigationService.shared
    @ObservedObject var middleClick = MiddleClickService.shared
    @Environment(\.colorScheme) var colorScheme
    @AppStorage(DefaultsKey.scrollInverterEnabled) var invertVertical = false
    @AppStorage(DefaultsKey.scrollInverterHorizontalEnabled) var invertHorizontal = false
    @AppStorage(DefaultsKey.scrollHorizontalEnabled) var horizontalScrollEnabled = false
    @AppStorage(DefaultsKey.scrollHorizontalModifier) var horizontalScrollModifier =
        ScrollHorizontalModifier.shift
    @AppStorage(DefaultsKey.focusFollowsMouseEnabled) var focusFollowsMouseEnabled = false
    @AppStorage(DefaultsKey.focusFollowsMouseRaise) var focusFollowsMouseRaise = true
    @AppStorage(DefaultsKey.focusFollowsMouseWaitForStop) var focusFollowsMouseWaitForStop = true
    @AppStorage(DefaultsKey.focusFollowsMouseDelay) var focusFollowsMouseDelay =
        FocusFollowsMouseSupport.defaultDelayMilliseconds
    @AppStorage(DefaultsKey.smoothScrollEnabled) var smoothScrollEnabled = false
    @AppStorage(DefaultsKey.smoothScrollStep) var smoothScrollStep = SmoothScrollSupport.defaultStep
    @AppStorage(DefaultsKey.mouseAccelerationDisabled) var mouseAccelerationDisabled = false
    @AppStorage(DefaultsKey.linearScrollEnabled) var linearScrollEnabled = false
    @AppStorage(DefaultsKey.scrollSpeedEnabled) var scrollSpeedEnabled = false
    @AppStorage(DefaultsKey.scrollSpeedModifier) var scrollSpeedModifier = ScrollHorizontalModifier.option
    @AppStorage(DefaultsKey.scrollSpeedMultiplier) var scrollSpeedMultiplier =
        ScrollWheelSupport.defaultSpeedMultiplier
    @AppStorage(DefaultsKey.linearScrollLines) var linearScrollLines =
        ScrollWheelSupport.defaultLinesPerNotch
    @AppStorage(DefaultsKey.smoothScrollResponse) var smoothScrollResponse =
        SmoothScrollSupport.defaultResponse
    @AppStorage(DefaultsKey.smoothScrollCoast) var smoothScrollCoast =
        SmoothScrollSupport.defaultCoast
    @AppStorage(DefaultsKey.mouseNavigationEnabled) var mouseNavigationEnabled = false
    @AppStorage(DefaultsKey.mouseButtonShortcutsEnabled) var mouseButtonShortcutsEnabled = false
    @AppStorage(DefaultsKey.mouseSpacesGestureEnabled) var spacesEnabled = false
    @AppStorage(DefaultsKey.middleClickEnabled) var middleClickEnabled = false
    @AppStorage(DefaultsKey.middleClickTapFingers) var middleClickTapFingers = 0
    @AppStorage(DefaultsKey.middleClickClickFingers) var middleClickClickFingers = 3
    // Read so the Middle Click rows follow the Radial Menu's gesture.
    @AppStorage(DefaultsKey.radialMenuTrackpadGesture) var radialMenuTrackpadGesture = RadialMenuTrackpadGesture.off.rawValue
    @AppStorage(DefaultsKey.radialMenuEnabled) var radialMenuEnabled = false
    @AppStorage(DefaultsKey.mouseClickDebounceEnabled) var mouseClickDebounceEnabled = false
    @AppStorage(DefaultsKey.mouseClickDebounceWindowMs) var mouseClickDebounceWindow =
        Defaults.defaultMouseClickDebounceWindowMs

    var mouseClickDebounceText: MouseClickDebounceStrings {
        FeatureStrings.mouseClickDebounce(l10n.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                mouseScrollingCard
                mouseClicksCard
                mouseButtonsCard
                middleClickCard
                    .settingsSectionAnchor(.middleClick, cornerRadius: 16)
                    .settingsSearchable(l10n.s.middleClickSection, anchor: .middleClick, feature: .middleClick)
                if accessibilityNoteVisible {
                    SettingsCard(title: l10n.s.permissionRequired) {
                        PermissionRow(kind: .accessibility)
                    }
                    .transition(.settingsReveal)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
            .settingsSearchAliases(["scroll faster", "scroll speed", "debounce"])
        }
        .toggleStyle(.switch)
        .onAppear {
            MiddleClickService.shared.refreshDragGestureConflict()
        }
        .settingsExpansionAnimation(value: [horizontalScrollEnabled, scrollSpeedEnabled, smoothScrollEnabled, linearScrollEnabled,
            focusFollowsMouseEnabled, focusFollowsMouseRaise, mouseNavigationEnabled, mouseButtonShortcutsEnabled,
            spacesEnabled, mouseClickDebounceEnabled, middleClickEnabled, accessibilityNoteVisible])
    }



    var mouseScrollingCard: some View {
        SettingsCard(symbol: "pointer.arrow.motionlines", title: InputSettingsStrings.text(.mouseScrolling, l10n.language)) {
            VStack(alignment: .leading, spacing: 13) {
                scrollControls
                    .settingsSectionAnchor(.scrollDirection, cornerRadius: 12)
                    .settingsSearchable(l10n.s.invertMouseScroll, anchor: .scrollDirection, feature: .scrollInverter)
                    .settingsSearchable(l10n.s.scrollHorizontalName, anchor: .scrollDirection, feature: .scrollHorizontal)
                Divider()
                scrollSpeedControls.settingsSectionAnchor(.scrollSpeed, cornerRadius: 12)
                    .settingsSearchable(l10n.s.scrollSpeedName, anchor: .scrollSpeed, feature: .scrollSpeed)
                Divider()
                smoothScrollControls
                    .settingsSectionAnchor(.smoothScroll, cornerRadius: 12)
                    .settingsSearchable(l10n.s.smoothScrollName, anchor: .smoothScroll, feature: .smoothScroll)
                Divider()
                linearScrollControls
                    .settingsSectionAnchor(.linearScroll, cornerRadius: 12)
                    .settingsSearchable(l10n.s.linearScrollName, anchor: .linearScroll, feature: .linearScroll)
                Divider()
                accelerationControls
                    .settingsSectionAnchor(.mouseAcceleration, cornerRadius: 12)
                    .settingsSearchable(l10n.s.mouseAccelerationName, anchor: .mouseAcceleration, feature: .mouseAcceleration)
            }
            .padding(.leading, settingsRowTextInset)
        }
    }

    var mouseClicksCard: some View {
        SettingsCard(symbol: "pointer.arrow.click.2", title: InputSettingsStrings.text(.mouseClicks, l10n.language)) {
            VStack(alignment: .leading, spacing: 13) {
                focusFollowsMouseControls
                    .settingsSectionAnchor(.focusFollowsMouse, cornerRadius: 12)
                    .settingsSearchable(l10n.s.focusFollowsMouseName, anchor: .focusFollowsMouse, feature: .focusFollowsMouse)
                Divider()
                clickFilterControls
                    .settingsSectionAnchor(.mouseClickDebounce, cornerRadius: 12)
                    .settingsSearchable(FeatureStrings.mouseClickDebounce(l10n.language).title,
                                        anchor: .mouseClickDebounce, feature: .mouseClickDebounce)
            }
            .padding(.leading, settingsRowTextInset)
        }
    }

    var mouseButtonsCard: some View {
        SettingsCard(symbol: "button.vertical.left.press", title: InputSettingsStrings.text(.mouseButtons, l10n.language)) {
            VStack(alignment: .leading, spacing: 13) {
                navigationControls
                    .settingsSectionAnchor(.mouseNavigation, cornerRadius: 12)
                    .settingsSearchable(l10n.s.mouseNavigationEnable, anchor: .mouseNavigation, feature: .mouseNavigation)
                Divider()
                MouseButtonShortcutsSection()
                    .settingsSearchable(FeatureStrings.mouseButtons(l10n.language).pageTitle,
                                        anchor: .mouseButtonShortcuts, feature: .mouseButtonShortcuts)
            }
            .padding(.leading, settingsRowTextInset)
        }
    }

    // MARK: - State

    var accessibilityNoteVisible: Bool {
        let anyEngaged = scrollDirectionEnabled
            || focusFollowsMouseEnabled
            || smoothScrollEnabled
            || linearScrollEnabled
            || scrollSpeedEnabled
            || mouseNavigationEnabled
            || ((mouseButtonShortcutsEnabled || spacesEnabled)
                && AppFeature.mouseButtonShortcuts.isAvailable)
            || mouseClickDebounceEnabled
            || middleClickEnabled
        return anyEngaged && !permissions.accessibility
    }

    var scrollInversionEnabled: Bool {
        invertVertical || invertHorizontal
    }

    var scrollDirectionEnabled: Bool {
        scrollInversionEnabled || horizontalScrollEnabled
    }

    var focusFollowsMouseDelayPresetBinding: Binding<FocusFollowsMouseSupport.DelayPreset> {
        Binding(
            get: { .nearest(to: FocusFollowsMouseSupport.sanitizedDelay(focusFollowsMouseDelay)) },
            set: {
                focusFollowsMouseDelay = $0.rawValue
                FocusFollowsMouseService.shared.preferencesDidChange()
            }
        )
    }

    var mouseClickDebounceWindowBinding: Binding<Int> {
        Binding(
            get: { Defaults.sanitizedMouseClickDebounceWindow(mouseClickDebounceWindow) },
            set: {
                mouseClickDebounceWindow = Defaults.sanitizedMouseClickDebounceWindow($0)
                MouseClickDebounceService.shared.syncWithPreferences()
            }
        )
    }}
