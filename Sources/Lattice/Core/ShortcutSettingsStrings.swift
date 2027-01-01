// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct ShortcutSettingsStrings {
    let active: String
    let inactive: String
    let superKeyAlternativeFormat: String
    let openAppsTitle: String
    let openAppsCaption: String
}

extension FeatureStrings {
    static func shortcuts(_ language: AppLanguage) -> ShortcutSettingsStrings {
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

extension ShortcutSettingsStrings {
    static let enUS = ShortcutSettingsStrings(
        active: "Active",
        inactive: "Inactive",
        superKeyAlternativeFormat: "or %@",
        openAppsTitle: "Open Apps",
        openAppsCaption: "Give an app a shortcut to open it from anywhere. Press it again to hide the app."
    )

    static let ptBR = ShortcutSettingsStrings(
        active: "Ativo",
        inactive: "Inativo",
        superKeyAlternativeFormat: "ou %@",
        openAppsTitle: "Abrir apps",
        openAppsCaption: "Dê um atalho a um app para abri-lo de qualquer lugar. Pressione de novo para ocultar o app."
    )

    static let tr = ShortcutSettingsStrings(
        active: "Etkin",
        inactive: "Etkin değil",
        superKeyAlternativeFormat: "veya %@",
        openAppsTitle: "Uygulamaları aç",
        openAppsCaption: "Bir uygulamaya kısayol verin ve onu her yerden açın. Yeniden basınca uygulama gizlenir."
    )

    static let ru = ShortcutSettingsStrings(
        active: "Активно",
        inactive: "Неактивно",
        superKeyAlternativeFormat: "или %@",
        openAppsTitle: "Открытие приложений",
        openAppsCaption: "Назначьте приложению сочетание клавиш, чтобы открывать его откуда угодно. Повторное нажатие скрывает приложение."
    )

    static let es = ShortcutSettingsStrings(
        active: "Activo",
        inactive: "Inactivo",
        superKeyAlternativeFormat: "o %@",
        openAppsTitle: "Abrir apps",
        openAppsCaption: "Asigna un atajo a una app para abrirla desde cualquier lugar. Púlsalo otra vez para ocultarla."
    )

    static let sk = ShortcutSettingsStrings(
        active: "Aktívna",
        inactive: "Neaktívna",
        superKeyAlternativeFormat: "alebo %@",
        openAppsTitle: "Otváranie aplikácií",
        openAppsCaption: "Priraďte aplikácii skratku a otvoríte ju odkiaľkoľvek. Ďalším stlačením sa aplikácia skryje."
    )

    static let de = ShortcutSettingsStrings(
        active: "Aktiv",
        inactive: "Inaktiv",
        superKeyAlternativeFormat: "oder %@",
        openAppsTitle: "Apps öffnen",
        openAppsCaption: "Gib einer App einen Kurzbefehl, um sie von überall zu öffnen. Erneutes Drücken blendet sie aus."
    )

    static let fr = ShortcutSettingsStrings(
        active: "Actif",
        inactive: "Inactif",
        superKeyAlternativeFormat: "ou %@",
        openAppsTitle: "Ouvrir des apps",
        openAppsCaption: "Donnez un raccourci à une app pour l’ouvrir de n’importe où. Appuyez de nouveau pour la masquer."
    )

    static let it = ShortcutSettingsStrings(
        active: "Attiva",
        inactive: "Inattiva",
        superKeyAlternativeFormat: "oppure %@",
        openAppsTitle: "Apri app",
        openAppsCaption: "Assegna una scorciatoia a un’app per aprirla da ovunque. Premila di nuovo per nascondere l’app."
    )

    static let ja = ShortcutSettingsStrings(
        active: "有効",
        inactive: "無効",
        superKeyAlternativeFormat: "または %@",
        openAppsTitle: "アプリを開く",
        openAppsCaption: "アプリにショートカットを割り当てると、どこからでも開けます。もう一度押すとアプリが隠れます。"
    )

    static let ko = ShortcutSettingsStrings(
        active: "활성",
        inactive: "비활성",
        superKeyAlternativeFormat: "또는 %@",
        openAppsTitle: "앱 열기",
        openAppsCaption: "앱에 단축키를 지정하면 어디서나 열 수 있습니다. 다시 누르면 앱이 가려집니다."
    )

    static let zhHans = ShortcutSettingsStrings(
        active: "已启用",
        inactive: "未启用",
        superKeyAlternativeFormat: "或 %@",
        openAppsTitle: "打开应用",
        openAppsCaption: "为应用设置快捷键，即可随时随地打开。再按一次可隐藏该应用。"
    )

    static let zhTW = ShortcutSettingsStrings(
        active: "已啟用",
        inactive: "未啟用",
        superKeyAlternativeFormat: "或 %@",
        openAppsTitle: "打開應用程式",
        openAppsCaption: "為應用程式設定快速鍵，即可隨時隨地打開。再按一次可隱藏該應用程式。"
    )

    static let zhHK = ShortcutSettingsStrings(
        active: "已啟用",
        inactive: "未啟用",
        superKeyAlternativeFormat: "或 %@",
        openAppsTitle: "開啟應用程式",
        openAppsCaption: "為應用程式設定快速鍵，即可隨時隨地開啟。再按一次可隱藏該應用程式。"
    )
    static let uk = ShortcutSettingsStrings(
        active: "Активно",
        inactive: "Неактивно",
        superKeyAlternativeFormat: "або %@",
        openAppsTitle: "Відкриття програм",
        openAppsCaption: "Призначте програмі сполучення клавіш, щоб відкривати її звідусіль. Повторне натискання ховає програму."
    )
}
