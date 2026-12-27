// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Plain-language copy for the General page: one short line per control and
/// one per panel section, so the page explains itself without paragraphs.
struct GeneralSettingsStrings {
    let launchAtLoginCaption: String
    let menuBarIconTitle: String
    let menuBarIconReset: String
    let menuBarIconSearchPlaceholder: String
    /// General's section for what plugs into the Mac, such as disks.
    let sectionConnections: String
}

extension FeatureStrings {
    static func generalSettings(_ language: AppLanguage) -> GeneralSettingsStrings {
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

extension GeneralSettingsStrings {
    static let uk = GeneralSettingsStrings(
        launchAtLoginCaption: "Автоматично відкривається щоразу після запуску Mac.",
        menuBarIconTitle: "Виберіть значок для смуги меню",
        menuBarIconReset: "Використовувати значок Lattice",
        menuBarIconSearchPlaceholder: "Пошук значків…",
        sectionConnections: "Підключення"
    )

    static let enUS = GeneralSettingsStrings(
        launchAtLoginCaption: "Opens by itself every time you turn on your Mac.",
        menuBarIconTitle: "Choose a menu bar icon",
        menuBarIconReset: "Use the Lattice icon",
        menuBarIconSearchPlaceholder: "Search icons…",
        sectionConnections: "Connections"
    )

    static let ptBR = GeneralSettingsStrings(
        launchAtLoginCaption: "Abre sozinho toda vez que você liga o Mac.",
        menuBarIconTitle: "Escolha um ícone da barra de menus",
        menuBarIconReset: "Usar o ícone do Lattice",
        menuBarIconSearchPlaceholder: "Buscar ícones…",
        sectionConnections: "Conexões"
    )

    static let tr = GeneralSettingsStrings(
        launchAtLoginCaption: "Mac’i her açtığınızda kendiliğinden açılır.",
        menuBarIconTitle: "Bir menü çubuğu simgesi seçin",
        menuBarIconReset: "Lattice simgesini kullan",
        menuBarIconSearchPlaceholder: "Simge ara…",
        sectionConnections: "Bağlantılar"
    )

    static let ru = GeneralSettingsStrings(
        launchAtLoginCaption: "Открывается сам при каждом включении Mac.",
        menuBarIconTitle: "Выберите значок для строки меню",
        menuBarIconReset: "Использовать значок Lattice",
        menuBarIconSearchPlaceholder: "Поиск значков…",
        sectionConnections: "Подключения"
    )

    static let es = GeneralSettingsStrings(
        launchAtLoginCaption: "Se abre solo cada vez que enciendes el Mac.",
        menuBarIconTitle: "Elige un icono de la barra de menús",
        menuBarIconReset: "Usar el icono de Lattice",
        menuBarIconSearchPlaceholder: "Buscar iconos…",
        sectionConnections: "Conexiones"
    )

    static let sk = GeneralSettingsStrings(
        launchAtLoginCaption: "Otvorí sa sám vždy, keď zapnete Mac.",
        menuBarIconTitle: "Vyberte ikonu v lište s ponukami",
        menuBarIconReset: "Použiť ikonu Lattice",
        menuBarIconSearchPlaceholder: "Hľadať ikony…",
        sectionConnections: "Pripojenia"
    )

    static let de = GeneralSettingsStrings(
        launchAtLoginCaption: "Öffnet sich von selbst, sobald du den Mac einschaltest.",
        menuBarIconTitle: "Wähle ein Menüleistensymbol",
        menuBarIconReset: "Lattice-Symbol verwenden",
        menuBarIconSearchPlaceholder: "Symbole suchen…",
        sectionConnections: "Verbindungen"
    )

    static let fr = GeneralSettingsStrings(
        launchAtLoginCaption: "S’ouvre tout seul à chaque démarrage du Mac.",
        menuBarIconTitle: "Choisir une icône de barre des menus",
        menuBarIconReset: "Utiliser l’icône de Lattice",
        menuBarIconSearchPlaceholder: "Rechercher des icônes…",
        sectionConnections: "Connexions"
    )

    static let it = GeneralSettingsStrings(
        launchAtLoginCaption: "Si apre da solo ogni volta che accendi il Mac.",
        menuBarIconTitle: "Scegli un’icona della barra dei menu",
        menuBarIconReset: "Usa l’icona di Lattice",
        menuBarIconSearchPlaceholder: "Cerca icone…",
        sectionConnections: "Connessioni"
    )

    static let ja = GeneralSettingsStrings(
        launchAtLoginCaption: "Mac の電源を入れるたびに自動で開きます。",
        menuBarIconTitle: "メニューバーのアイコンを選択",
        menuBarIconReset: "Lattice のアイコンを使用",
        menuBarIconSearchPlaceholder: "アイコンを検索…",
        sectionConnections: "接続"
    )

    static let ko = GeneralSettingsStrings(
        launchAtLoginCaption: "Mac을 켤 때마다 자동으로 열립니다.",
        menuBarIconTitle: "메뉴 막대 아이콘 선택",
        menuBarIconReset: "Lattice 아이콘 사용",
        menuBarIconSearchPlaceholder: "아이콘 검색…",
        sectionConnections: "연결"
    )

    static let zhHans = GeneralSettingsStrings(
        launchAtLoginCaption: "每次开机时自动打开。",
        menuBarIconTitle: "选择菜单栏图标",
        menuBarIconReset: "使用 Lattice 图标",
        menuBarIconSearchPlaceholder: "搜索图标…",
        sectionConnections: "连接"
    )

    static let zhTW = GeneralSettingsStrings(
        launchAtLoginCaption: "每次開機時自動開啟。",
        menuBarIconTitle: "選擇選單列圖示",
        menuBarIconReset: "使用 Lattice 圖示",
        menuBarIconSearchPlaceholder: "搜尋圖示…",
        sectionConnections: "連接"
    )

    static let zhHK = GeneralSettingsStrings(
        launchAtLoginCaption: "每次開機時自動開啟。",
        menuBarIconTitle: "選擇選單列圖示",
        menuBarIconReset: "使用 Lattice 圖示",
        menuBarIconSearchPlaceholder: "搜尋圖示…",
        sectionConnections: "連接"
    )
}
