// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct WindowMaximizerExclusionStrings {
    let listTitle: String
    let removeButton: String
}

extension FeatureStrings {
    static func windowMaximizerExclusions(_ language: AppLanguage) -> WindowMaximizerExclusionStrings {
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
        case .uk: return .uk
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        }
    }
}

extension WindowMaximizerExclusionStrings {
    static let enUS = WindowMaximizerExclusionStrings(
        listTitle: "Keep full screen in these apps",
        removeButton: "Remove"
    )

    static let ptBR = WindowMaximizerExclusionStrings(
        listTitle: "Manter tela cheia nestes apps",
        removeButton: "Remover"
    )

    static let tr = WindowMaximizerExclusionStrings(
        listTitle: "Bu uygulamalarda tam ekranı koru",
        removeButton: "Kaldır"
    )

    static let ru = WindowMaximizerExclusionStrings(
        listTitle: "Полноэкранный режим в этих приложениях",
        removeButton: "Удалить"
    )

    static let es = WindowMaximizerExclusionStrings(
        listTitle: "Mantener pantalla completa en estas apps",
        removeButton: "Quitar"
    )
    static let sk = WindowMaximizerExclusionStrings(
        listTitle: "Ponechať režim celej obrazovky v týchto aplikáciách",
        removeButton: "Odstrániť"
    )

    static let de = WindowMaximizerExclusionStrings(
        listTitle: "Vollbild in diesen Apps beibehalten",
        removeButton: "Entfernen"
    )

    static let fr = WindowMaximizerExclusionStrings(
        listTitle: "Garder le plein écran dans ces apps",
        removeButton: "Retirer"
    )

    static let it = WindowMaximizerExclusionStrings(
        listTitle: "Mantieni lo schermo intero in queste app",
        removeButton: "Rimuovi"
    )

    static let ja = WindowMaximizerExclusionStrings(
        listTitle: "これらのアプリではフルスクリーンを維持",
        removeButton: "削除"
    )

    static let ko = WindowMaximizerExclusionStrings(
        listTitle: "이 앱에서는 전체 화면 유지",
        removeButton: "제거"
    )
    static let uk = WindowMaximizerExclusionStrings(
        listTitle: "Повноекранний режим у цих програмах",
        removeButton: "Видалити"
    )

    static let zhHans = WindowMaximizerExclusionStrings(
        listTitle: "在这些应用中保留全屏",
        removeButton: "移除"
    )

    static let zhTW = WindowMaximizerExclusionStrings(
        listTitle: "在這些應用程式中保留全螢幕",
        removeButton: "移除"
    )

    static let zhHK = WindowMaximizerExclusionStrings(
        listTitle: "在這些應用程式中保留全螢幕",
        removeButton: "移除"
    )
}
