// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct AppUpdateStrings {
    let pageTitle: String
    let hubDescription: String
    let checkNow: String
    let checking: String
    let lastCheckFormat: String
    let neverChecked: String
    let upToDate: String
    let partialUpToDate: String
    let updateOne: String
    let appStoreBadge: String
    let frequencyLabel: String
    let frequencyOff: String
    let frequencyDaily: String
    let frequencyWeekly: String
    let notifyToggle: String
    let notificationBodyFormat: String
    /// Used when exactly one app is waiting, so the note never reads "1 apps".
    let notificationBodyOne: String
    let homebrewBadge: String
    let sourcesTitle: String
    let incompleteCheck: String
    let oneUpdateAvailable: String
    let updatesAvailableFormat: String
    let noUpdatesAvailable: String
    let emptyUpToDate: String
    let updatesAvailableShort: String
    let openAppUpdates: String
    let totalAppsFormat: String
    let onlineUnavailable: String
    let skipVersionFormat: String
    let excludeApp: String
    let removeRule: String
    let uncomparableVersions: String
    let uncomparableVersionsNote: String
    let noSourcesSelected: String
    let checksOff: String
    let checksOffDetail: String
    let foundCountFormat: String
    let availableCountFormat: String
    let checkFailed: String
    let retryHint: String
    let checkedRelativeFormat: String
    let appCountFormat: String
    let updatePreferences: String
    let applicationChannel: String
    let applicationChannelCaption: String
    let excludedAppsTitle: String
    let excludedCountFormat: String
    let manage: String
    let manageExcludedApps: String
    let noExcludedApps: String
    let excludedAppsCaption: String
    let noExcludedAppsDetail: String
    let selectSource: String
    let selectSourceDetail: String
    let justNow: String
    let updating: String
    let openToUpdate: String
    let updateAppFormat: String
    let openToUpdateAppFormat: String
    let retry: String
}
extension FeatureStrings {
    static func appUpdates(_ language: AppLanguage) -> AppUpdateStrings {
        switch language {
        case .enUS: return .enUS
        case .ptBR: return .ptBR
        case .tr: return .tr
        case .ru: return .ru
        case .es: return .es
        case .sk: return .sk
        case .de: return .de
        case .fr: return .fr
        case .it: return .it
        case .ja: return .ja
        case .ko: return .ko
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        case .uk: return .uk
        }
    }
}
