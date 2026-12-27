// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

struct CommandBarIslandStrings {
    let commandBar: String
    let opensAs: String
    let droplet: String
    let openIsland: String

    static func localized(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS: return Self(
            commandBar: "Command Bar in the island",
            opensAs: "Opens as", droplet: "Drop", openIsland: "Open island")
        case .ptBR: return Self(
            commandBar: "Barra de comando na ilha",
            opensAs: "Abre como", droplet: "Gota", openIsland: "Ilha aberta")
        case .es: return Self(
            commandBar: "Barra de comandos en la isla",
            opensAs: "Se abre como", droplet: "Gota", openIsland: "Isla abierta")
        case .sk: return Self(
            commandBar: "Príkazová lišta na ostrove",
            opensAs: "Otvorí sa ako", droplet: "Kvapka", openIsland: "Otvorený ostrov")
        case .de: return Self(
            commandBar: "Befehlsleiste in der Insel",
            opensAs: "Öffnet als", droplet: "Tropfen", openIsland: "Geöffnete Insel")
        case .fr: return Self(
            commandBar: "Barre de commande dans l’île",
            opensAs: "S’ouvre en", droplet: "Goutte", openIsland: "Île ouverte")
        case .it: return Self(
            commandBar: "Barra dei comandi nell’isola",
            opensAs: "Si apre come", droplet: "Goccia", openIsland: "Isola aperta")
        case .ru: return Self(
            commandBar: "Командная панель на острове",
            opensAs: "Открывается как", droplet: "Капля", openIsland: "Открытый остров")
        case .tr: return Self(
            commandBar: "Komut çubuğu adada",
            opensAs: "Açılış biçimi", droplet: "Damla", openIsland: "Açık ada")
        case .ja: return Self(
            commandBar: "アイランドのコマンドバー",
            opensAs: "開き方", droplet: "しずく", openIsland: "開いたアイランド")
        case .ko: return Self(
            commandBar: "아일랜드의 명령 막대",
            opensAs: "열리는 방식", droplet: "물방울", openIsland: "열린 아일랜드")
        case .zhHans: return Self(
            commandBar: "在岛中使用命令栏",
            opensAs: "打开方式", droplet: "水滴", openIsland: "展开的岛")
        case .zhTW: return Self(
            commandBar: "在動態島中使用指令列",
            opensAs: "開啟方式", droplet: "水滴", openIsland: "展開的動態島")
        case .zhHK: return Self(
            commandBar: "在動態島中使用指令列",
            opensAs: "開啟方式", droplet: "水滴", openIsland: "展開的動態島")
        case .uk: return Self(
            commandBar: "Панель команд в острівці",
            opensAs: "Відкривається як", droplet: "Крапля", openIsland: "Відкритий острівець")
        }
    }
}
