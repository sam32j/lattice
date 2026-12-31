// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

struct WindowDirectionalStrings {
    let title: String

    static func localized(_ language: AppLanguage) -> WindowDirectionalStrings {
        switch language {
        case .enUS: return .init(title: "Window Snapping Dial")
        case .ptBR: return .init(title: "Atalho + ponteiro")
        case .tr: return .init(title: "Kestirme + işaretçi düzeni")
        case .ru: return .init(title: "Сочетание + указатель")
        case .es: return .init(title: "Atajo + puntero")
        case .sk: return .init(title: "Skratka + kurzor")
        case .de: return .init(title: "Kürzel + Zeiger")
        case .fr: return .init(title: "Raccourci + pointeur")
        case .it: return .init(title: "Scorciatoia + puntatore")
        case .ja: return .init(title: "ショートカット＋ポインタ配置")
        case .ko: return .init(title: "단축키 + 포인터 배치")
        case .zhHans: return .init(title: "快捷键 + 鼠标布局")
        case .zhTW: return .init(title: "快速鍵 + 滑鼠配置")
        case .zhHK: return .init(title: "快捷鍵 + 滑鼠配置")
        case .uk: return .init(title: "Скорочення + вказівник")
        }
    }
}
