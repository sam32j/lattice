// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The portable part of the app's settings: what a backup file carries and
/// how an incoming file is validated. Pure logic so the harness can pin down
/// exactly which keys travel (and, more importantly, which never do).
enum SettingsBackupSupport {
    static let formatVersionKey = "vorssaintBackupVersion"
    static let appVersionKey = "vorssaintBackupAppVersion"
    static let settingsKey = "settings"
    static let formatVersion = 1

    /// `Lattice --export-settings FILE` and `Lattice --import-settings FILE`
    /// write and apply the same file as the buttons in Advanced settings.
    enum Command: Equatable {
        case export(path: String)
        case `import`(path: String)
        case missingFile(flag: String)
        case conflictingFlags
    }

    static let exportFlag = "--export-settings"
    static let importFlag = "--import-settings"

    /// nil when neither flag is given. A flag followed by another option or by
    /// nothing has no file to work on.
    static func command(in arguments: [String]) -> Command? {
        let flags = arguments.filter { $0 == exportFlag || $0 == importFlag }
        guard !flags.isEmpty else { return nil }
        guard flags.count == 1 else { return .conflictingFlags }
        for (flag, command) in [(exportFlag, Command.export), (importFlag, Command.import)] {
            guard let index = arguments.firstIndex(of: flag) else { continue }
            guard let path = arguments.dropFirst(index + 1).first, !path.hasPrefix("-") else {
                return .missingFile(flag: flag)
            }
            return command(path)
        }
        return nil
    }

    /// Keys the backup carries: every registered preference, the availability
    /// layer, and the deliberately unregistered selection/layout keys — minus
    /// state that belongs to one machine or one moment.
    static func exportKeys() -> Set<String> {
        var keys = Set(Defaults.registeredDefaults.keys)
        keys.formUnion(AppFeature.availabilityDefaults.keys)
        keys.formUnion(unregisteredPreferenceKeys)
        keys.subtract(machineStateKeys)
        return keys
    }

    /// Backups written before Dynamic Island existed have no island keys.
    /// Importing one must not erase the receiving Mac's island preferences.
    static func omitsDynamicIslandSettings(_ settings: [String: Any]) -> Bool {
        dynamicIslandKeys(in: exportKeys()).isDisjoint(with: settings.keys)
    }

    static func keysToClear(whenImporting settings: [String: Any]) -> Set<String> {
        let keys = exportKeys()
        guard omitsDynamicIslandSettings(settings) else { return keys }
        return keys.subtracting(dynamicIslandKeys(in: keys))
    }

    private static func dynamicIslandKeys(in keys: Set<String>) -> Set<String> {
        let availability = Set(AppFeature.features(in: .dynamicIsland).map(\.availabilityKey))
        return keys.filter {
            $0.hasPrefix("notch") || availability.contains($0)
        }
    }

    /// What the fans were last set to in Settings. Control resumed from before
    /// a restore must not run over it.
    static let fanChoiceKeys: Set<String> = [
        DefaultsKey.fanControlMode, DefaultsKey.fanControlCoolingLevel, DefaultsKey.fanControlCurves,
    ]

    /// Preferences stored without a registered default (absence means "use
    /// the built-in behavior"), still part of how the user set the app up.
    static let unregisteredPreferenceKeys: Set<String> = [
        Defaults.permanentInputControlsMigrationKey,
        Defaults.cleaningModeShortcutMigrationKey,
        // Accepted only to preserve opt-outs when restoring an older backup.
        DefaultsKey.cleaningModeEnabled,
        Defaults.pageOwnedControlsMigrationKey,
        DefaultsKey.autoQuitEnabled,
        DefaultsKey.shelfEnabled,
        DefaultsKey.textSnippets,
        DefaultsKey.radialMenuItems,
        DefaultsKey.radialMenuProfiles,
        // Travels so a new backup restores as migrated, while an older one,
        // which lacks it, migrates its per-profile triggers on relaunch.
        DefaultsKey.radialMenuSettingsVersion,
        DefaultsKey.commandBarLinks,
        DefaultsKey.commandBarRowShortcuts,
        DefaultsKey.language,
        DefaultsKey.appVolumes,
        DefaultsKey.appVolumesArePositions,
        DefaultsKey.appOutputDevices,
        DefaultsKey.preferredInputDevice,
        DefaultsKey.soundOutputSwitcherDeviceUIDs,
        DefaultsKey.soundOutputSwitcherSkippedUIDs,
        DefaultsKey.menuBarCPU,
        DefaultsKey.menuBarGPU,
        DefaultsKey.menuBarMemory,
        DefaultsKey.menuBarNetwork,
        DefaultsKey.menuBarBattery,
        DefaultsKey.menuBarPower,
        DefaultsKey.panelCollapsedSections,
        DefaultsKey.quickLauncherItemOrder,
        // Legacy island layouts stay restorable; absence selects the new layout.
        DefaultsKey.notchQuickAccessSide,
        DefaultsKey.notchQuickAccessSecond,
        DefaultsKey.notchQuickAccessThird,
        DefaultsKey.systemShortcutTakeOverKeys,
        DefaultsKey.lastLaunchedVersion,
        DefaultsKey.panelCollapsedResetVersion,
        // What a page's switch brings back when it is turned on again.
        DefaultsKey.monitorModulesBeforeOff,
        DefaultsKey.appManagerModulesBeforeOff,
        // No manual fan speed until one is chosen, no curves until one is changed.
        DefaultsKey.fanControlCoolingLevel,
        DefaultsKey.fanControlCurves,
    ]

    /// Never exported: live state, per-machine placement, private content and
    /// anything an update flow owns. Clipboard entries and shelf items stay
    /// out by construction (they are not preference keys), listed here only
    /// when they would otherwise slip in through the registered set.
    static let machineStateKeys: Set<String> = [
        DefaultsKey.diskImageInstallerOpensDiskImages,
        DefaultsKey.displaysSwitchedOff,
        DefaultsKey.displaysSwitchedOffFingerprints,
        // Agent profiles are folders on this Mac whose sign-in the cards use,
        // never settings to bring to another one.
        DefaultsKey.notchAgentsCodexProfiles,
        DefaultsKey.notchAgentsCodexFolders,
        DefaultsKey.notchAgentsCodexHiddenFolders,
        DefaultsKey.notchAgentsClaudeProfile,
        DefaultsKey.dockPreviewRestoreAutohide,
        // The Space arrangement setting to put back, and a Dock restart still
        // owed, belong to this Mac's Dock.
        DefaultsKey.spacesOrderRestore,
        DefaultsKey.spacesOrderRestartPending,
        // A Bluetooth restore owed by one sleeping Mac means nothing on another.
        DefaultsKey.bluetoothSleepRestorePending,
        DefaultsKey.micMuteActive,
        // Levels and device ids belong to the microphones of one Mac.
        DefaultsKey.micMuteSavedVolumes,
        DefaultsKey.cleanerLastAutoRun,
        // When the last check ran and what it found belong to one Mac.
        DefaultsKey.appUpdatesLastCheck,
        DefaultsKey.appUpdatesLastCount,
        DefaultsKey.appUpdatesNotifiedIDs,
        DefaultsKey.cleanerLastAutoFreed,
        DefaultsKey.cleanerLastAutoFailed,
        // What one person runs most is habit, not configuration.
        DefaultsKey.commandBarUsage,
        DefaultsKey.commandBarQueryHabits,
        DefaultsKey.commandBarQueryHabitKey,
        // A chosen folder is authority on one Mac, not portable configuration.
        // Restoring it elsewhere could search a different volume or trigger a
        // protected-folder prompt without a fresh choice.
        DefaultsKey.commandBarFileScopes,
        DefaultsKey.notchDownloadsFolderBookmark,
        DefaultsKey.wallpaperOwnBookmarks,
        DefaultsKey.wallpaperExcludedOwnPaths,
        DefaultsKey.captureSaveLocationBookmark,
        DefaultsKey.recorderSaveFolder,
        DefaultsKey.screenshotSaveFolder,
        DefaultsKey.musicBlockReplacementPath,
        // A local watermark file is authority on this Mac, not portable data.
        DefaultsKey.mediaImageWatermarkLogoPath,
        DefaultsKey.unifiedScreenCaptureShortcutMigrated,
        DefaultsKey.restoredScreenCaptureShortcutsMigrated,
        DefaultsKey.orphanedCaptureShortcutMigrated,
        DefaultsKey.notchAgentsOptInMigrated,
        DefaultsKey.settingsWindowHeight,
        DefaultsKey.clipboardHistoryWindowWidth,
        DefaultsKey.clipboardHistoryWindowHeight,
        DefaultsKey.clipboardHistoryWindowX,
        DefaultsKey.clipboardHistoryWindowY,
        // The last magnifier level is session history; its remembered/default
        // policy remains portable, but another Mac need not inherit the value.
        DefaultsKey.screenshotLoupeLastZoom,
        DefaultsKey.screenshotSharingDeveloperEndpoint,
        // Whether the audio system let a recording hear the Mac's sound is a
        // grant this Mac gave, not a setting.
        DefaultsKey.recorderSystemAudioTapVerified,
        DefaultsKey.fanControlRecoveryNeeded,
        DefaultsKey.fanControlUnregisterPending,
        DefaultsKey.fanControlInterruptedStop,
        DefaultsKey.fanControlDismissedStop,
        DefaultsKey.fanControlHelperVersion,
        // Control left running on one Mac must not start fans on another.
        DefaultsKey.fanControlResumeConfiguration,
        DefaultsKey.switcherNativeHotkeysSuppressed,
        DefaultsKey.systemShortcutsSuppressed,
        // DDC capability belongs to one physical monitor on one Mac port.
        DefaultsKey.brightnessDDCWriteOnlyPaths,
        // Restoring it would skip the one-time recheck of the cache above on
        // a Mac that still holds its own stale verdicts.
        DefaultsKey.brightnessDDCWriteOnlyPathsRechecked,
        DefaultsKey.brightnessDDCReadChecksumRechecked,
        DefaultsKey.brightnessDDCHDMIConverterRechecked,
        DefaultsKey.brightnessForcedSoftwarePaths,
        DefaultsKey.brightnessExtendedDimmingPaths,
    ]

    /// The file's content: an envelope with the format version, the app
    /// version that wrote it, and the filtered settings.
    static func payload(appVersion: String,
                        valueFor: (String) -> Any?) -> [String: Any] {
        var settings: [String: Any] = [:]
        for key in exportKeys() {
            if let value = valueFor(key) {
                settings[key] = value
            }
        }
        return [
            formatVersionKey: formatVersion,
            appVersionKey: appVersion,
            settingsKey: portableSettings(settings),
        ]
    }

    static func portableSettings(_ settings: [String: Any]) -> [String: Any] {
        let media = portableMediaSettings(portableNotchPresentation(settings))
        let exceptions = portableWindowLayoutIgnoredApps(portableMouseExceptions(media))
        return exportedAppVolumes(portableThumbnailPauseLists(exceptions))
    }

    /// Validates an incoming file and returns only the keys this build knows
    /// and exports — unknown, renamed or never-exported keys are dropped, so
    /// a tampered or future file can never write outside the allowed set.
    static func sanitizedSettings(from payload: [String: Any]) -> [String: Any]? {
        guard let version = formatVersion(from: payload),
              version >= 1, version <= formatVersion,
              let settings = payload[settingsKey] as? [String: Any]
        else { return nil }
        let allowed = exportKeys()
        let filtered = settings.filter { allowed.contains($0.key) && valueLooksRight($0.key, $0.value) }
        return portableNotchPresentation(portableThumbnailPauseLists(portableWindowLayoutIgnoredApps(
            portableMouseExceptions(portableMediaSettings(filtered)))))
    }

    /// 3.4.1 and earlier play a saved app volume as the gain itself. A backup
    /// keeps that format, so an older version restores the same loudness, and
    /// leaves the marker out, so the relaunch after an import here converts
    /// the levels back to slider positions.
    private static func exportedAppVolumes(_ settings: [String: Any]) -> [String: Any] {
        guard settings[DefaultsKey.appVolumesArePositions] as? Bool == true,
              let positions = settings[DefaultsKey.appVolumes] as? [String: Any] else { return settings }
        var result = settings
        result[DefaultsKey.appVolumes] = positions.compactMapValues { value -> Double? in
            guard let position = (value as? NSNumber)?.doubleValue, position.isFinite else { return nil }
            return Double(MixerRoutingSupport.gain(forVolume: position))
        }
        result.removeValue(forKey: DefaultsKey.appVolumesArePositions)
        return result
    }

    /// Retired presentation choices restore to supported display and size presets.
    private static func portableNotchPresentation(_ settings: [String: Any]) -> [String: Any] {
        var result = settings
        if let size = result[DefaultsKey.notchSize] as? String, NotchSize(rawValue: size) == nil {
            result[DefaultsKey.notchSize] = NotchSize.spacious.rawValue
        }
        if let mode = result[DefaultsKey.notchDisplay] as? String, NotchDisplay(rawValue: mode) == nil {
            result[DefaultsKey.notchDisplay] = NotchDisplay.automatic.rawValue
        }
        return result
    }

    /// An optional settings file the app reads at launch (issue #497): `$XDG_CONFIG_HOME/lattice/settings.plist`, or
    /// `~/.config` in its place when the variable is unset, empty or relative,
    /// as the XDG spec asks. The Developer build reads its own folder.
    static func configFileURL(environment: [String: String],
                              home: URL,
                              isDeveloperBuild: Bool) -> URL {
        var base = home.appendingPathComponent(".config", isDirectory: true)
        if let xdg = environment["XDG_CONFIG_HOME"], xdg.hasPrefix("/") {
            base = URL(fileURLWithPath: xdg, isDirectory: true)
        }
        var folder = "lattice"
        if isDeveloperBuild {
            folder += "-dev"
        }
        return base
            .appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent("settings.plist")
    }

    /// Every cleanup, diagnostic and backup mode is a `--` flag, and none of
    /// them should take on the file's settings; only a plain launch does.
    static func appliesConfigFile(arguments: [String]) -> Bool {
        !arguments.dropFirst().contains { $0.hasPrefix("--") }
    }

    /// These portable values contain JSON re-encoded by both export and import.
    /// Object key order can change even when the user has changed no setting.
    static func matchesPortableValue(_ value: Any, local: Any?, key: String) -> Bool {
        if value as? NSObject == local as? NSObject { return true }
        let incoming: Data
        let current: Data
        switch key {
        case DefaultsKey.screenshotWatermarkStyle, DefaultsKey.screenshotWatermarkPresets,
             DefaultsKey.mediaImageProfiles:
            guard let lhs = value as? String, let rhs = local as? String else { return false }
            incoming = Data(lhs.utf8)
            current = Data(rhs.utf8)
        case DefaultsKey.recorderEditorPresets:
            guard let lhs = value as? Data, let rhs = local as? Data else { return false }
            incoming = lhs
            current = rhs
        default: return false
        }
        guard let lhs = try? JSONSerialization.jsonObject(with: incoming) as? NSObject,
              let rhs = try? JSONSerialization.jsonObject(with: current) as? NSObject else { return false }
        return lhs == rhs
    }

    /// These keys have no registered type for the ordinary backup validator
    /// to inspect. A damaged declaration must leave the local choice intact.
    static func configOverrides(from settings: [String: Any]) -> [String: Any] {
        let availability = AppFeature.availabilityDefaults
        var values = settings.filter { key, value in
            if availability[key] != nil { return isBoolean(value) }
            switch key {
            case DefaultsKey.autoQuitEnabled, DefaultsKey.shelfEnabled:
                return isBoolean(value)
            case DefaultsKey.textSnippets:
                guard let data = value as? Data else { return false }
                return (try? JSONDecoder().decode([TextSnippet].self, from: data)) != nil
            case DefaultsKey.recorderEditorPresets:
                guard let data = value as? Data else { return false }
                return data.isEmpty || (try? JSONDecoder().decode([RecorderEditPreset].self, from: data)) != nil
            case DefaultsKey.appVolumes:
                guard let levels = value as? [String: Any] else { return false }
                let validUnit = settings[DefaultsKey.appVolumesArePositions].map(isBoolean) ?? true
                return validUnit && levels.values.allSatisfy(isNumber)
            default: return true
            }
        }
        if values[DefaultsKey.appVolumes] == nil {
            values.removeValue(forKey: DefaultsKey.appVolumesArePositions)
        }
        // These retired switches name choices in the current pickers. Resolve
        // them in the file so they cannot retrigger a Mac migration next time.
        if values.removeValue(forKey: DefaultsKey.switcherShowWindowlessFinder) as? Bool == false,
           values[DefaultsKey.switcherWindowlessApps] == nil {
            values[DefaultsKey.switcherWindowlessApps] = SwitcherWindowlessApps.migrated(showsWindowlessFinder: false).rawValue
        }
        if values.removeValue(forKey: DefaultsKey.screenshotOpenEditorDirectly) as? Bool == true,
           (values[DefaultsKey.screenshotDefaultAction] as? String ?? "").isEmpty {
            values[DefaultsKey.screenshotDefaultAction] = ScreenshotDefaultAction.edit.rawValue
        }
        return values
    }

    /// The portable form leaves out media logos, which name files on one Mac.
    /// Where the file holds exactly that form of this Mac's value, this Mac's
    /// value stays, so applying the file where it was exported keeps the logo.
    static func keepingLocalMediaLogos(_ settings: [String: Any],
                                       local: [String: Any]) -> [String: Any] {
        var result = settings
        let kindKey = DefaultsKey.mediaImageWatermarkKind
        let textKey = DefaultsKey.mediaImageWatermarkText
        let localText = local[textKey] as? String ?? ""
        let incomingText = settings[textKey] as? String ?? localText
        if let raw = local[kindKey] as? String, let kind = MediaImageWatermarkKind(rawValue: raw),
           let incomingRaw = settings[kindKey] as? String,
           let incoming = MediaImageWatermarkKind(rawValue: incomingRaw),
           kind.matchesPortable(incoming, localText: localText, incomingText: incomingText) {
            result[kindKey] = incoming.withLogo().rawValue
        }
        let profilesKey = DefaultsKey.mediaImageProfiles
        if let portable = settings[profilesKey] as? String, let saved = local[profilesKey] as? String {
            result[profilesKey] = MediaSupport.restoringProfileLogos(portable, local: saved)
        }
        return result
    }

    static func formatVersion(from payload: [String: Any]) -> Int? {
        if let intValue = payload[formatVersionKey] as? Int {
            return intValue
        }
        if let number = payload[formatVersionKey] as? NSNumber {
            return number.intValue
        }
        if let string = payload[formatVersionKey] as? String,
           let intValue = Int(string.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return intValue
        }
        return nil
    }

    private static func portableWindowLayoutIgnoredApps(_ source: [String: Any]) -> [String: Any] {
        var settings = source
        for key in [DefaultsKey.windowLayoutIgnoredApps, DefaultsKey.windowGestureIgnoredApps] {
            if let apps = settings[key] as? [String] {
                // Executable paths belong to this Mac; only bundle IDs travel in backups.
                settings[key] = apps.filter {
                    !MouseAppExceptionSupport.isExecutablePathIdentity($0)
                }
            }
        }
        return settings
    }

    /// The list of apps Dock Preview leaves alone. It takes a program that is
    /// not an app by its path, too (issue #3033).
    static let thumbnailPauseListKeys = [DefaultsKey.windowPreviewExcludedApps]

    private static func portableThumbnailPauseLists(_ source: [String: Any]) -> [String: Any] {
        var settings = source
        for key in thumbnailPauseListKeys {
            guard let apps = settings[key] as? [String] else { continue }
            settings[key] = apps.filter { !MouseAppExceptionSupport.isExecutablePathIdentity($0) }
        }
        return settings
    }

    private static func portableMediaSettings(_ source: [String: Any]) -> [String: Any] {
        var settings = source
        if let raw = settings[DefaultsKey.screenshotWatermarkStyle] as? String {
            var style = raw.data(using: .utf8).flatMap {
                try? JSONDecoder().decode(ScreenshotSupport.WatermarkStyle.self, from: $0)
            } ?? ScreenshotSupport.WatermarkStyle()
            style.imagePath = nil
            settings[DefaultsKey.screenshotWatermarkStyle] = style.encoded()
        }
        if let raw = settings[DefaultsKey.screenshotWatermarkPresets] as? String {
            let portable = ScreenshotSupport.decodedWatermarkPresets(raw)
                .filter { $0.kind != .image }
                .map { style in
                    var style = style
                    style.imagePath = nil
                    return style
                }
            settings[DefaultsKey.screenshotWatermarkPresets] =
                ScreenshotSupport.encodedWatermarkPresets(portable)
        }
        // Preset pictures are private files on this Mac. A backup carries the
        // visual settings, never authority to read a caller-supplied image path.
        if let data = settings[DefaultsKey.recorderEditorPresets] as? Data,
           var presets = try? JSONDecoder().decode([RecorderEditPreset].self, from: data) {
            for index in presets.indices where presets[index].images?.isEmpty == false {
                presets[index].images = nil
            }
            settings[DefaultsKey.recorderEditorPresets] = try? JSONEncoder().encode(presets)
        }
        if let rawProfiles = settings[DefaultsKey.mediaImageProfiles] as? String {
            if let portableProfiles = MediaSupport.portableImageProfiles(rawProfiles) {
                settings[DefaultsKey.mediaImageProfiles] = portableProfiles
            } else {
                settings.removeValue(forKey: DefaultsKey.mediaImageProfiles)
            }
        }
        guard let kind = settings[DefaultsKey.mediaImageWatermarkKind] as? String else {
            return settings
        }
        if let known = MediaImageWatermarkKind(rawValue: kind) {
            let text = settings[DefaultsKey.mediaImageWatermarkText] as? String ?? ""
            settings[DefaultsKey.mediaImageWatermarkKind] = known.withoutLogo(text: text).rawValue
        }
        return settings
    }

    /// Only a choice already made on this Mac can supply an image. A portable
    /// image style keeps its appearance, but cannot select a file on another Mac.
    static func restoredScreenshotWatermark(restored: String?, local: String?) -> String {
        var style = restored?.data(using: .utf8).flatMap {
            try? JSONDecoder().decode(ScreenshotSupport.WatermarkStyle.self, from: $0)
        } ?? ScreenshotSupport.WatermarkStyle()
        style.imagePath = ScreenshotSupport.WatermarkStyle.decoded(local).imagePath
        return style.sanitized().encoded()
    }

    /// Image presets stay on their original Mac. Reserve their places before
    /// taking portable text presets, so a restore never discards a local image.
    static func restoredScreenshotWatermarkPresets(restored: String?, local: String?) -> String {
        let pictures = ScreenshotSupport.decodedWatermarkPresets(local).filter { $0.kind == .image }
        let text = ScreenshotSupport.decodedWatermarkPresets(restored)
            .filter { $0.kind == .text }
            .map { style in
                var style = style
                style.imagePath = nil
                return style
            }
        return ScreenshotSupport.encodedWatermarkPresets(
            Array(text.suffix(ScreenshotSupport.backdropPresetLimit - pictures.count)) + pictures)
    }

    /// Restoring settings on the same Mac keeps the pictures already owned by
    /// matching presets, just as mouse exceptions keep their local paths.
    static func preservingLocalPresetImages(restored: Data, local: Data?) -> Data {
        guard var presets = try? JSONDecoder().decode([RecorderEditPreset].self, from: restored),
              let local,
              let localPresets = try? JSONDecoder().decode([RecorderEditPreset].self, from: local)
        else { return restored }
        for index in presets.indices where presets[index].images == nil {
            let id = presets[index].id
            presets[index].images = localPresets.first { $0.id == id }?.images
        }
        return (try? JSONEncoder().encode(presets)) ?? restored
    }

    /// A backup is a file the user can hand around and edit, so a value has to
    /// look like the setting it claims to be before it is written back. The
    /// registered defaults already say what each setting is, and a value of
    /// the wrong shape is dropped rather than restored: a number where a
    /// switch belongs, or text where a number belongs, would otherwise reach
    /// code that trusts its own settings.
    static func valueLooksRight(_ key: String, _ value: Any) -> Bool {
        switch key {
        case DefaultsKey.monitorModulesBeforeOff, DefaultsKey.appManagerModulesBeforeOff:
            return value is [String]
        case DefaultsKey.mouseShortcutAppExceptions:
            guard let lists = value as? [String: [String]] else { return false }
            return lists.allSatisfy { key, apps in
                guard let button = Int64(key), MouseButtonShortcutSupport.canMap(button) else { return false }
                return apps == Defaults.sanitizedBundleIdentifierList(apps)
            }
        case DefaultsKey.cleaningModeEnabled, Defaults.cleaningModeShortcutMigrationKey:
            return isBoolean(value)
        // Unregistered, yet read with integer(forKey:), which would also take
        // text such as "2" and skip the migration an older backup still needs.
        case DefaultsKey.radialMenuSettingsVersion:
            return isInteger(value)
        case DefaultsKey.fanControlCoolingLevel:
            let levels = FanControlPolicy.minimumCoolingLevel...FanControlPolicy.maximumCoolingLevel
            return isInteger(value) && (value as? Int).map(levels.contains) == true
        case DefaultsKey.fanControlCurves:
            return value is String
        case DefaultsKey.notchQuickAccessSide, DefaultsKey.notchQuickAccessSecond, DefaultsKey.notchQuickAccessThird:
            return value is String
        default: break
        }
        guard let expected = Defaults.registeredDefaults[key] else {
            // Not a registered setting, so there is nothing to compare
            // against; the allowed list is the only gate for these.
            return true
        }
        switch expected {
        case is Bool: return isBoolean(value)
        case is Int: return isInteger(value)
        case is Double: return isNumber(value)
        case is String: return value is String
        case is [String]: return value is [String]
        case is [String: String]: return value is [String: String]
        case is [Any]: return value is [Any]
        case is [String: Any]: return value is [String: Any]
        default: return true
        }
    }

    private static func number(_ value: Any) -> NSNumber? {
        value as? NSNumber
    }

    private static func isBoolean(_ value: Any) -> Bool {
        guard let value = number(value) else { return false }
        return CFGetTypeID(value) == CFBooleanGetTypeID()
    }

    private static func isInteger(_ value: Any) -> Bool {
        guard let value = number(value), CFGetTypeID(value) != CFBooleanGetTypeID() else {
            return false
        }
        return !CFNumberIsFloatType(unsafeBitCast(value, to: CFNumber.self))
    }

    private static func isNumber(_ value: Any) -> Bool {
        guard let value = number(value), CFGetTypeID(value) != CFBooleanGetTypeID() else {
            return false
        }
        return value.doubleValue.isFinite
    }
}
