// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct WindowPreviewExclusionStrings {
    let listTitle: String
    let removeButton: String
}

extension FeatureStrings {
    static func windowPreviewExclusions(_ language: AppLanguage) -> WindowPreviewExclusionStrings {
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

extension WindowPreviewExclusionStrings {
    static let enUS = WindowPreviewExclusionStrings(
        listTitle: "Pause for these apps",
        removeButton: "Remove"
    )

    static let ptBR = WindowPreviewExclusionStrings(
        listTitle: "Pausar para estes apps",
        removeButton: "Remover"
    )

    static let tr = WindowPreviewExclusionStrings(
        listTitle: "Bu uygulamalar için duraklat",
        removeButton: "Kaldır"
    )

    static let ru = WindowPreviewExclusionStrings(
        listTitle: "Приостанавливать для этих приложений",
        removeButton: "Удалить"
    )

    static let es = WindowPreviewExclusionStrings(
        listTitle: "Pausar para estas apps",
        removeButton: "Quitar"
    )

    static let sk = WindowPreviewExclusionStrings(
        listTitle: "Pozastaviť pre tieto aplikácie",
        removeButton: "Odstrániť"
    )

    static let de = WindowPreviewExclusionStrings(
        listTitle: "Für diese Apps pausieren",
        removeButton: "Entfernen"
    )

    static let fr = WindowPreviewExclusionStrings(
        listTitle: "Mettre en pause pour ces apps",
        removeButton: "Retirer"
    )

    static let it = WindowPreviewExclusionStrings(
        listTitle: "Metti in pausa per queste app",
        removeButton: "Rimuovi"
    )

    static let ja = WindowPreviewExclusionStrings(
        listTitle: "これらのアプリに対して一時停止",
        removeButton: "削除"
    )

    static let ko = WindowPreviewExclusionStrings(
        listTitle: "다음 앱에 대해 일시 정지",
        removeButton: "제거"
    )

    static let zhHans = WindowPreviewExclusionStrings(
        listTitle: "对这些应用暂停",
        removeButton: "移除"
    )

    static let zhTW = WindowPreviewExclusionStrings(
        listTitle: "對這些應用程式暫停",
        removeButton: "移除"
    )

    static let zhHK = WindowPreviewExclusionStrings(
        listTitle: "對這些應用程式暫停",
        removeButton: "移除"
    )

    static let uk = WindowPreviewExclusionStrings(
        listTitle: "Пауза для цих програм",
        removeButton: "Видалити"
    )
}
