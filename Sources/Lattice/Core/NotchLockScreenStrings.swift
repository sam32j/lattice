// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchLockScreenStrings {
    /// Beside the names of the agents working while the Mac is locked.
    let working: String
}

extension FeatureStrings {
    static func notchLockScreen(_ language: AppLanguage) -> NotchLockScreenStrings {
        switch language {
        case .enUS: return NotchLockScreenStrings(
            working: "Working")
        case .ptBR: return NotchLockScreenStrings(
            working: "Trabalhando")
        case .es: return NotchLockScreenStrings(
            working: "Trabajando")
        case .sk: return NotchLockScreenStrings(
            working: "Pracuje")
        case .de: return NotchLockScreenStrings(
            working: "Arbeitet")
        case .fr: return NotchLockScreenStrings(
            working: "En cours")
        case .it: return NotchLockScreenStrings(
            working: "Al lavoro")
        case .ru: return NotchLockScreenStrings(
            working: "Работает")
        case .tr: return NotchLockScreenStrings(
            working: "Çalışıyor")
        case .ja: return NotchLockScreenStrings(
            working: "作業中")
        case .ko: return NotchLockScreenStrings(
            working: "작업 중")
        case .zhHans: return NotchLockScreenStrings(
            working: "工作中")
        case .zhTW: return NotchLockScreenStrings(
            working: "工作中")
        case .zhHK: return NotchLockScreenStrings(
            working: "工作中")
        case .uk: return NotchLockScreenStrings(
            working: "Працює")
        }
    }
}
