// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The one-line description under a redesigned Settings page's title, for
/// pages whose own string catalog has no room for it.
struct SettingsPageStrings {
    let dockTitle: String
    let switcherLayoutWindows: String
    let switcherLayoutIcons: String
    let switcherLayoutSimple: String
    let keyboardTitle: String
    let audioTitle: String
    let audioInputSegment: String
    let audioOutputSegment: String
}

extension FeatureStrings {
    static func settingsPages(_ language: AppLanguage) -> SettingsPageStrings {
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

extension SettingsPageStrings {
    static let uk = SettingsPageStrings(
        dockTitle: "Dock і програми",
        switcherLayoutWindows: "Мініатюри вікон",
        switcherLayoutIcons: "Великі значки",
        switcherLayoutSimple: "Простий список",
        keyboardTitle: "Клавіатура",
        audioTitle: "Звук",
        audioInputSegment: "Вхід",
        audioOutputSegment: "Вихід"
    )

    static let enUS = SettingsPageStrings(
        dockTitle: "Dock & Applications",
        switcherLayoutWindows: "Window previews",
        switcherLayoutIcons: "Large icons",
        switcherLayoutSimple: "Simple list",
        keyboardTitle: "Keyboard",
        audioTitle: "Audio",
        audioInputSegment: "Input",
        audioOutputSegment: "Output"
    )

    static let ptBR = SettingsPageStrings(
        dockTitle: "Dock e apps",
        switcherLayoutWindows: "Previews das janelas",
        switcherLayoutIcons: "Ícones grandes",
        switcherLayoutSimple: "Lista simples",
        keyboardTitle: "Teclado",
        audioTitle: "Áudio",
        audioInputSegment: "Entrada",
        audioOutputSegment: "Saída"
    )

    static let tr = SettingsPageStrings(
        dockTitle: "Dock ve Uygulamalar",
        switcherLayoutWindows: "Pencere önizlemeleri",
        switcherLayoutIcons: "Büyük simgeler",
        switcherLayoutSimple: "Basit liste",
        keyboardTitle: "Klavye",
        audioTitle: "Ses",
        audioInputSegment: "Giriş",
        audioOutputSegment: "Çıkış"
    )

    static let ru = SettingsPageStrings(
        dockTitle: "Dock и приложения",
        switcherLayoutWindows: "Миниатюры окон",
        switcherLayoutIcons: "Крупные значки",
        switcherLayoutSimple: "Простой список",
        keyboardTitle: "Клавиатура",
        audioTitle: "Звук",
        audioInputSegment: "Вход",
        audioOutputSegment: "Выход"
    )

    static let es = SettingsPageStrings(
        dockTitle: "Dock y apps",
        switcherLayoutWindows: "Vistas previas de ventanas",
        switcherLayoutIcons: "Iconos grandes",
        switcherLayoutSimple: "Lista simple",
        keyboardTitle: "Teclado",
        audioTitle: "Audio",
        audioInputSegment: "Entrada",
        audioOutputSegment: "Salida"
    )

    static let sk = SettingsPageStrings(
        dockTitle: "Dock a aplikácie",
        switcherLayoutWindows: "Náhľady okien",
        switcherLayoutIcons: "Veľké ikony",
        switcherLayoutSimple: "Jednoduchý zoznam",
        keyboardTitle: "Klávesnica",
        audioTitle: "Zvuk",
        audioInputSegment: "Vstup",
        audioOutputSegment: "Výstup"
    )

    static let de = SettingsPageStrings(
        dockTitle: "Dock & Apps",
        switcherLayoutWindows: "Fenstervorschauen",
        switcherLayoutIcons: "Große Symbole",
        switcherLayoutSimple: "Einfache Liste",
        keyboardTitle: "Tastatur",
        audioTitle: "Audio",
        audioInputSegment: "Eingabe",
        audioOutputSegment: "Ausgabe"
    )

    static let fr = SettingsPageStrings(
        dockTitle: "Dock et apps",
        switcherLayoutWindows: "Aperçus des fenêtres",
        switcherLayoutIcons: "Grandes icônes",
        switcherLayoutSimple: "Liste simple",
        keyboardTitle: "Clavier",
        audioTitle: "Audio",
        audioInputSegment: "Entrée",
        audioOutputSegment: "Sortie"
    )

    static let it = SettingsPageStrings(
        dockTitle: "Dock e app",
        switcherLayoutWindows: "Anteprime delle finestre",
        switcherLayoutIcons: "Icone grandi",
        switcherLayoutSimple: "Elenco semplice",
        keyboardTitle: "Tastiera",
        audioTitle: "Audio",
        audioInputSegment: "Ingresso",
        audioOutputSegment: "Uscita"
    )

    static let ja = SettingsPageStrings(
        dockTitle: "Dockとアプリケーション",
        switcherLayoutWindows: "ウインドウのプレビュー",
        switcherLayoutIcons: "大きなアイコン",
        switcherLayoutSimple: "シンプルなリスト",
        keyboardTitle: "キーボード",
        audioTitle: "オーディオ",
        audioInputSegment: "入力",
        audioOutputSegment: "出力"
    )

    static let ko = SettingsPageStrings(
        dockTitle: "Dock 및 응용 프로그램",
        switcherLayoutWindows: "윈도우 미리보기",
        switcherLayoutIcons: "큰 아이콘",
        switcherLayoutSimple: "간단한 목록",
        keyboardTitle: "키보드",
        audioTitle: "오디오",
        audioInputSegment: "입력",
        audioOutputSegment: "출력"
    )

    static let zhHans = SettingsPageStrings(
        dockTitle: "程序坞与应用程序",
        switcherLayoutWindows: "窗口预览",
        switcherLayoutIcons: "大图标",
        switcherLayoutSimple: "简单列表",
        keyboardTitle: "键盘",
        audioTitle: "音频",
        audioInputSegment: "输入",
        audioOutputSegment: "输出"
    )

    static let zhTW = SettingsPageStrings(
        dockTitle: "Dock 與應用程式",
        switcherLayoutWindows: "視窗預覽",
        switcherLayoutIcons: "大圖示",
        switcherLayoutSimple: "簡單列表",
        keyboardTitle: "鍵盤",
        audioTitle: "音訊",
        audioInputSegment: "輸入",
        audioOutputSegment: "輸出"
    )

    static let zhHK = SettingsPageStrings(
        dockTitle: "Dock 與應用程式",
        switcherLayoutWindows: "視窗預覽",
        switcherLayoutIcons: "大圖示",
        switcherLayoutSimple: "簡單列表",
        keyboardTitle: "鍵盤",
        audioTitle: "音訊",
        audioInputSegment: "輸入",
        audioOutputSegment: "輸出"
    )
}
