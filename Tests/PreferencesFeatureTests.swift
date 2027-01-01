// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import VMStatisticsCompat

enum PreferencesFeatureTests {
    static func run(_ suite: TestSuite) {
        // MARK: Registered defaults

        let registeredDefaults = Defaults.registeredDefaults
        suite.expect(SettingsBackupSupport.exportKeys().isSuperset(of: [DefaultsKey.fanControlCoolingLevel,
                                                                          DefaultsKey.fanControlCurves])
                && Defaults.registeredDefaults[DefaultsKey.fanControlCoolingLevel] == nil,
               "a chosen fan speed and curves travel with the setup, and no speed stays no speed")
        suite.expect(SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCoolingLevel, 60)
                && [0, 100].allSatisfy { SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCoolingLevel, $0) }
                && [-1, 101, Int.max].allSatisfy { !SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCoolingLevel, $0) }
                && !SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCoolingLevel, UInt64.max)
                && !SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCoolingLevel, "60")
                && SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCurves, "{}")
                && !SettingsBackupSupport.valueLooksRight(DefaultsKey.fanControlCurves, 60),
               "a restored fan speed is a percentage and its curves are text")
        suite.expect(!SettingsBackupSupport.exportKeys().contains(DefaultsKey.recorderSaveFolder),
               "a chosen recording save folder is authority on one Mac and must not travel in a settings backup")
        suite.expect(!SettingsBackupSupport.exportKeys().contains(DefaultsKey.screenshotSaveFolder),
               "a chosen screenshot save folder is authority on one Mac and must not travel in a settings backup")
        suite.expect(!SettingsBackupSupport.exportKeys().contains(DefaultsKey.musicBlockReplacementPath),
               "a chosen replacement app bundle path is authority on one Mac and must not travel in a settings backup")
        suite.expect(!SettingsBackupSupport.exportKeys().contains(DefaultsKey.commandBarFileScopes)
            && !SettingsBackupSupport.exportKeys().contains(DefaultsKey.notchDownloadsFolderBookmark)
            && !SettingsBackupSupport.exportKeys().contains(DefaultsKey.wallpaperOwnBookmarks)
            && !SettingsBackupSupport.exportKeys().contains(DefaultsKey.mediaImageWatermarkLogoPath),
               "every chosen folder already excluded from backups stays excluded")
        suite.expect(!SettingsBackupSupport.keysToClear(whenImporting: [:]).contains(DefaultsKey.recorderSaveFolder)
            && !SettingsBackupSupport.keysToClear(whenImporting: [:]).contains(DefaultsKey.screenshotSaveFolder)
            && !SettingsBackupSupport.keysToClear(whenImporting: [:]).contains(DefaultsKey.musicBlockReplacementPath),
               "importing a backup never clears the Mac's own chosen save folders, because the clear set follows the export set")
        suite.expect(registeredDefaults[DefaultsKey.appearance] as? String == AppAppearance.system.rawValue,
               "the app follows the system appearance until the user picks a side")
        suite.expect(!SettingsBackupSupport.exportKeys().contains("liquidGlassEnabled")
            && !SettingsBackupSupport.exportKeys().contains("notchLiquidGlassEnabled")
            && !SettingsBackupSupport.exportKeys().contains("notchTranslucentBackground"),
            "automatic appearance does not export obsolete user overrides")
        suite.expect(AppAppearance.sanitized(nil) == .system
                && AppAppearance.sanitized("nonsense") == .system,
               "an unknown stored appearance falls back to the system one")
        suite.expect(AppAppearance.sanitized("dark") == .dark && AppAppearance.sanitized("light") == .light,
               "stored appearance values survive a relaunch")
        suite.expect(AppAppearance.allCases.map(\.rawValue) == ["system", "light", "dark"],
               "appearance raw values are persisted keys and their order is the picker order")
        let retiredKeepAwakeKeys = ["keepAwakeAutoStart", "keepAwakeRightClickToggle",
                                    "keepAwakeSwitchUsesUntil", "keepAwakeUntilTime"]
        suite.expect(retiredKeepAwakeKeys.allSatisfy { registeredDefaults[$0] == nil
                        && !SettingsBackupSupport.exportKeys().contains($0) },
               "Stay Awake's retired launch, right-click and last-pick settings are neither registered nor exported")
        let retiredDomain = "io.github.sam32j.lattice.tests.keep-awake-retired.\(UUID().uuidString)"
        let retiredDefaults = UserDefaults(suiteName: retiredDomain)!
        defer { retiredDefaults.removePersistentDomain(forName: retiredDomain) }
        for key in retiredKeepAwakeKeys { retiredDefaults.set(true, forKey: key) }
        Defaults.retireKeepAwakeLaunchAndRightClick(in: retiredDefaults)
        Defaults.retireKeepAwakeLastPick(in: retiredDefaults)
        suite.expect(retiredKeepAwakeKeys.allSatisfy { retiredDefaults.object(forKey: $0) == nil },
               "launch clears Stay Awake's retired saved settings")
        let oldKeepAwakeBackup: [String: Any] = [
            SettingsBackupSupport.formatVersionKey: SettingsBackupSupport.formatVersion,
            SettingsBackupSupport.settingsKey: ["keepAwakeAutoStart": true, "keepAwakeRightClickToggle": true,
                                                DefaultsKey.keepAwakeAllowDisplaySleep: true] as [String: Any],
        ]
        let restoredKeepAwake = SettingsBackupSupport.sanitizedSettings(from: oldKeepAwakeBackup)
        suite.expect(restoredKeepAwake?["keepAwakeAutoStart"] == nil
                        && restoredKeepAwake?["keepAwakeRightClickToggle"] == nil
                        && restoredKeepAwake?[DefaultsKey.keepAwakeAllowDisplaySleep] as? Bool == true,
               "an older backup restores Stay Awake's settings but not the retired launch and right-click ones")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeAllowDisplaySleep] as? Bool == false,
               "Stay Awake keeps the display on by default")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.keepAwakeAllowDisplaySleep),
               "display sleep preference follows settings backups")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeExternalDisplay] as? Bool == false,
               "external-display Stay Awake is opt-in")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeConnectedToPower] as? Bool == false,
               "power-connected Stay Awake is opt-in")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakePowerDisconnectDelay] as? Int == 0,
               "power-connected Stay Awake ends without delay by default")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.keepAwakePowerDisconnectDelay),
               "the power disconnect delay follows settings backups")
        suite.expect(Defaults.sanitizedKeepAwakePowerDisconnectDelay(15) == 15
                && Defaults.sanitizedKeepAwakePowerDisconnectDelay(60) == 60
                && Defaults.sanitizedKeepAwakePowerDisconnectDelay(-5) == 0
                && Defaults.sanitizedKeepAwakePowerDisconnectDelay(7) == 0
                && Defaults.sanitizedKeepAwakePowerDisconnectDelay(65) == 0,
               "the power disconnect delay accepts only the offered five-second steps")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeRunningApps] as? Bool == false,
               "running-apps Stay Awake is opt-in")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeRunningAppBundleIDs] as? [String] == [],
               "running-apps Stay Awake starts with an empty app list")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeAutomationRequireAll] as? Bool == false,
               "matching every selected automation condition is opt-in")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.keepAwakeAutomationRequireAll),
               "the automation match mode follows settings backups")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.keepAwakeRunningApps),
               "running-apps Stay Awake preference follows settings backups")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.keepAwakeRunningAppBundleIDs),
               "running-apps Stay Awake app list follows settings backups")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakePauseWhenLocked] as? Bool == false,
               "pausing Stay Awake on screen lock is opt-in")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.keepAwakePauseWhenLocked),
               "the Stay Awake screen-lock preference follows settings backups")
        suite.expect(registeredDefaults[DefaultsKey.hotkeyEnabled] as? Bool == true,
               "global hotkey is on for clean installs")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeShortcut] as? String == "control+option+command:40",
               "keep awake shortcut defaults to Ctrl+Opt+Cmd+K")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeMouseJiggleEnabled] as? Bool == false,
               "Stay Awake mouse movement is opt-in")
        suite.expect(registeredDefaults[DefaultsKey.keepAwakeMouseJiggleInterval] as? Int == 5,
               "Stay Awake mouse movement defaults to five minutes")
        suite.expect(Defaults.sanitizedKeepAwakeMouseJiggleInterval(10) == 10,
               "valid Stay Awake mouse movement interval is preserved")
        suite.expect(Defaults.sanitizedKeepAwakeMouseJiggleInterval(3) == 5,
               "invalid Stay Awake mouse movement interval falls back to five minutes")
        suite.expect(registeredDefaults[DefaultsKey.menuBarIconSymbol] as? String == "",
               "the menu bar shows the Lattice glyph until a symbol is chosen")
        suite.expect(Defaults.sanitizedMenuBarIconSymbol("  bolt.fill\n") == "bolt.fill"
                     && Defaults.sanitizedMenuBarIconSymbol(" ") == ""
                     && Defaults.sanitizedMenuBarIconSymbol(nil) == "",
               "a typed menu bar symbol name loses its surrounding spaces, and blank keeps the glyph")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.menuBarIconSymbol),
               "the chosen menu bar symbol follows settings backups")
        let symbolExists: (String) -> Bool = { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
        let gallery = Defaults.menuBarIconGallery
        suite.expect(gallery.count >= 30 && Set(gallery).count == gallery.count
                     && gallery.allSatisfy { !$0.isEmpty && Defaults.sanitizedMenuBarIconSymbol($0) == $0 },
               "the menu bar icon gallery offers many distinct symbol names")
        suite.expect(gallery.allSatisfy(symbolExists),
               "every symbol in the menu bar icon gallery exists on this Mac")
        suite.expect(gallery.contains("bolt.fill"),
               "the general menu bar gallery continues to offer bolt independently of the active-session indicator")
        suite.expect(!StayAwakeAutomationSupport.hasExternalDisplay(builtInFlags: []),
               "no online display does not count as an external display")
        suite.expect(!StayAwakeAutomationSupport.hasExternalDisplay(builtInFlags: [true]),
               "the built-in screen does not count as an external display")
        suite.expect(StayAwakeAutomationSupport.hasExternalDisplay(builtInFlags: [true, false]),
               "an online non-built-in screen counts as an external display")
        suite.expect(!StayAwakeAutomationSupport.selectedAppsAreRunning(
            selectedBundleIDs: [],
            runningBundleIDs: ["com.example.app"]
        ), "an empty selected-app list never matches a running app")
        suite.expect(!StayAwakeAutomationSupport.selectedAppsAreRunning(
            selectedBundleIDs: ["com.example.app"],
            runningBundleIDs: ["com.other.app"]
        ), "a selected app that is not running does not match")
        suite.expect(StayAwakeAutomationSupport.selectedAppsAreRunning(
            selectedBundleIDs: ["com.example.app", "com.other.app"],
            runningBundleIDs: ["com.helper", "com.example.app"]
        ), "any selected app that is running matches, focused or not")
        let combinedKeepAwakeConditions = StayAwakeAutomationSupport.matchingConditions(
            externalDisplayEnabled: true,
            externalDisplayConnected: true,
            powerEnabled: true,
            connectedToPower: true,
            runningAppsEnabled: true,
            selectedAppsRunning: true
        )
        suite.expect(combinedKeepAwakeConditions == [.externalDisplay, .power, .runningApps],
               "enabled Stay Awake conditions combine with OR behavior")
        suite.expect(StayAwakeAutomationSupport.matchingConditions(
            externalDisplayEnabled: false,
            externalDisplayConnected: false,
            powerEnabled: false,
            connectedToPower: false,
            runningAppsEnabled: true,
            selectedAppsRunning: true
        ) == [.runningApps], "a running selected app matches the running-apps condition")
        suite.expect(StayAwakeAutomationSupport.matchingConditions(
            externalDisplayEnabled: false,
            externalDisplayConnected: false,
            powerEnabled: false,
            connectedToPower: false,
            runningAppsEnabled: true,
            selectedAppsRunning: false
        ).isEmpty, "running-apps stays off when none of the selected apps are open")
        suite.expect(StayAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: [.externalDisplay],
            sessionActive: false,
            automaticSessionActive: false
        ) == .activate, "an external display starts the automatic session")
        suite.expect(StayAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: [],
            sessionActive: true,
            automaticSessionActive: true
        ) == .deactivate, "clearing every matching condition ends the automatic session")
        suite.expect(StayAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: [],
            sessionActive: true,
            automaticSessionActive: false
        ) == .none, "clearing automatic conditions does not end a manual session")
        let bothDockConditions = StayAwakeAutomationSupport.enabledConditions(
            externalDisplayEnabled: true, powerEnabled: true, runningAppsEnabled: false)
        suite.expect(bothDockConditions == [.externalDisplay, .power],
               "enabled conditions are collected whether or not they hold")
        suite.expect(StayAwakeAutomationSupport.conditionsSatisfied(
            matching: [.externalDisplay], enabled: bothDockConditions, requireAll: false
        ), "Any keeps today's behavior: one matching condition is enough")
        suite.expect(!StayAwakeAutomationSupport.conditionsSatisfied(
            matching: [.externalDisplay], enabled: bothDockConditions, requireAll: true
        ), "All refuses a session while one enabled condition is unmet")
        suite.expect(StayAwakeAutomationSupport.conditionsSatisfied(
            matching: bothDockConditions, enabled: bothDockConditions, requireAll: true
        ), "All starts a session once every enabled condition is met")
        suite.expect(!StayAwakeAutomationSupport.conditionsSatisfied(
            matching: [], enabled: [], requireAll: true
        ), "All never treats an empty selection as satisfied")
        let powerPlusUnnamedApps = StayAwakeAutomationSupport.enabledConditions(
            externalDisplayEnabled: false, powerEnabled: true,
            runningAppsEnabled: true, hasSelectedApps: false)
        suite.expect(powerPlusUnnamedApps == [.power],
               "an app condition with no app named is not a condition All has to satisfy")
        suite.expect(StayAwakeAutomationSupport.conditionsSatisfied(
            matching: [.power], enabled: powerPlusUnnamedApps, requireAll: true
        ), "All stays usable while the app list is still empty")
        suite.expect(StayAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: [.externalDisplay],
            enabledConditions: bothDockConditions,
            requireAll: true,
            sessionActive: false,
            automaticSessionActive: false
        ) == .none, "a monitor on battery does not start an All session")
        suite.expect(StayAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: [.runningApps],
            enabledConditions: StayAwakeAutomationSupport.enabledConditions(
                externalDisplayEnabled: false, powerEnabled: true, runningAppsEnabled: true),
            requireAll: true,
            sessionActive: true,
            automaticSessionActive: true
        ) == .deactivate, "unplugging power ends an All session the running app alone would hold open")
        suite.expect(StayAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: [.runningApps],
            enabledConditions: StayAwakeAutomationSupport.enabledConditions(
                externalDisplayEnabled: false, powerEnabled: true, runningAppsEnabled: true),
            requireAll: false,
            sessionActive: true,
            automaticSessionActive: true
        ) == .none, "the same unplug leaves an Any session running, which is why All exists")
        let stayAwakePage = (try? String(
            contentsOfFile: "Sources/Lattice/UI/Settings/StayAwakeSettings.swift",
            encoding: .utf8)) ?? ""
        suite.expect(stayAwakePage.contains(".pickerStyle(.segmented)")
                && stayAwakePage.contains("if selectedConditionCount > 1 {"),
               "the match mode picker sits in the Start automatically header only while two conditions can combine")
        let matchModeWidth = 308.0 - 20 - 19 - 22
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.stayAwakeAutomation(language)
            suite.expect(strings.activeStatus(for: [], waitingForPower: true) == strings.waitingForPower
                   && strings.activeStatus(for: [.externalDisplay], waitingForPower: true) == strings.waitingForPower
                   && strings.activeStatus(for: [.externalDisplay], waitingForPower: false) == strings.externalDisplayActive
                   && strings.activeStatus(for: [], waitingForPower: false) == strings.automationActive,
                   "\(language.rawValue): only a session waiting for power shows the waiting message")
            if language != .enUS {
                suite.expect(strings.powerDisconnectDelay != StayAwakeAutomationStrings.enUS.powerDisconnectDelay
                       && strings.waitingForPower != StayAwakeAutomationStrings.enUS.waitingForPower,
                       "\(language.rawValue): the power disconnect delay and waiting message are translated")
            }
            let control = NSSegmentedControl(labels: [strings.matchAny, strings.matchAll],
                                             trackingMode: .selectOne, target: nil, action: nil)
            control.controlSize = .small
            control.font = NSFont.systemFont(ofSize: 10, weight: .medium)
            control.sizeToFit()
            let width = Double(control.fittingSize.width)
            suite.expect(width > 0 && width <= matchModeWidth,
                   "\(language.rawValue): the match mode labels fit the panel card "
                   + "(\(Int(width))pt of \(Int(matchModeWidth))pt)")
        }
        suite.expect(!StayAwakeAutomationSupport.conditionsSatisfied(
            matching: [.externalDisplay], enabled: bothDockConditions, requireAll: true
        ), "a timer running out on battery hands nothing over to an All automation")
        suite.expect(StayAwakeAutomationSupport.conditionsSatisfied(
            matching: [.externalDisplay], enabled: bothDockConditions, requireAll: false
        ), "the same timer still hands over under Any")
        suite.expect(StayAwakeAutomationSupport.isScreenLocked(
            sessionDictionary: ["CGSSessionScreenIsLocked": true]
        ), "the Stay Awake lock guard reads a locked session")
        suite.expect(!StayAwakeAutomationSupport.isScreenLocked(
            sessionDictionary: ["CGSSessionScreenIsLocked": false]
        ), "the Stay Awake lock guard reads an unlocked session")
        suite.expect(StayAwakeAutomationSupport.isScreenLocked(
            sessionDictionary: ["CGSSessionScreenIsLocked": NSNumber(value: true)]
        ), "the Stay Awake lock guard accepts the session dictionary's numeric bridge")
        suite.expect(!StayAwakeAutomationSupport.isScreenLocked(sessionDictionary: nil),
               "an unreadable lock state does not strand Stay Awake in a pause")
        let cal = Calendar.current
        let now10 = cal.date(from: DateComponents(
            year: 2026, month: 1, day: 15, hour: 10, minute: 0))!
        let pick14 = cal.date(from: DateComponents(
            year: 2026, month: 1, day: 15, hour: 14, minute: 30))!
        let resolved1 = StayAwakeAutomationSupport.resolvedUntilDate(picked: pick14, now: now10)
        suite.expect(cal.component(.hour, from: resolved1) == 14
                && cal.component(.day, from: resolved1) == 15,
               "resolvedUntilDate keeps a time still ahead today on today")
        let now22 = cal.date(from: DateComponents(
            year: 2026, month: 1, day: 15, hour: 22, minute: 0))!
        let pick7 = cal.date(from: DateComponents(
            year: 2026, month: 1, day: 15, hour: 7, minute: 0))!
        let resolved2 = StayAwakeAutomationSupport.resolvedUntilDate(picked: pick7, now: now22)
        suite.expect(cal.component(.hour, from: resolved2) == 7
                && cal.component(.day, from: resolved2) == 16,
               "resolvedUntilDate rolls a time already past today to tomorrow")
        let sleepDisabledReport = """
        System-wide power settings:
         SleepDisabled\t\t1
        Currently in use:
         standby              1
        """
        let sleepEnabledReport = """
        System-wide power settings:
         SleepDisabled\t\t0
        Currently in use:
         standby              1
        """
        suite.expect(SudoersSupport.sleepDisabled(inPmsetOutput: sleepDisabledReport),
               "a pmset report with SleepDisabled 1 reads as lid sleep disabled")
        suite.expect(!SudoersSupport.sleepDisabled(inPmsetOutput: sleepEnabledReport),
               "a pmset report with SleepDisabled 0 reads as lid sleep enabled")
        suite.expect(!SudoersSupport.sleepDisabled(inPmsetOutput: ""),
               "an empty pmset report reads as lid sleep enabled")
        // The rule is granted by uid so every short name works, including the
        // email-style ones SSO enrollment produces (#915). The uid renders as
        // bare digits and the rest is a fixed literal, so the whole line must
        // stay inside a character set that neither sudoers nor a single-quoted
        // shell string can read as anything but itself.
        suite.expect(SudoersSupport.clamshellRule(uid: 501)
               == "#501 ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0",
               "the closed-lid sudoers rule grants pmset disablesleep to the uid")
        suite.expect(SudoersSupport.clamshellRule(uid: uid_t.max)
               .range(of: #"^#[0-9]+ [A-Za-z0-9()=:,./ ]+$"#, options: .regularExpression) != nil,
               "the closed-lid sudoers rule never contains shell or sudoers metacharacters")
    }
}
