// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

struct RecorderExportFormatStrings {
    let gifSize: String
    let customSize: String
    let frameRate: String
}

extension FeatureStrings {
    static func recorderExportFormat(_ language: AppLanguage) -> RecorderExportFormatStrings {
        switch language {
        case .enUS:
            return RecorderExportFormatStrings(
                gifSize: "GIF size",
                customSize: "Custom size",
                frameRate: "Frame rate")
        case .ptBR:
            return RecorderExportFormatStrings(
                gifSize: "Tamanho do GIF",
                customSize: "Tamanho personalizado",
                frameRate: "Taxa de quadros")
        case .tr:
            return RecorderExportFormatStrings(
                gifSize: "GIF boyutu",
                customSize: "Özel boyut",
                frameRate: "Kare hızı")
        case .ru:
            return RecorderExportFormatStrings(
                gifSize: "Размер GIF",
                customSize: "Свой размер",
                frameRate: "Частота кадров")
        case .es:
            return RecorderExportFormatStrings(
                gifSize: "Tamaño del GIF",
                customSize: "Tamaño personalizado",
                frameRate: "Fotogramas por segundo")
        case .sk:
            return RecorderExportFormatStrings(
                gifSize: "Veľkosť GIF",
                customSize: "Vlastná veľkosť",
                frameRate: "Snímková frekvencia")
        case .de:
            return RecorderExportFormatStrings(
                gifSize: "GIF-Größe",
                customSize: "Eigene Größe",
                frameRate: "Bildrate")
        case .fr:
            return RecorderExportFormatStrings(
                gifSize: "Taille du GIF",
                customSize: "Taille personnalisée",
                frameRate: "Fréquence d’images")
        case .it:
            return RecorderExportFormatStrings(
                gifSize: "Dimensioni GIF",
                customSize: "Dimensioni personalizzate",
                frameRate: "Frequenza fotogrammi")
        case .ja:
            return RecorderExportFormatStrings(
                gifSize: "GIFサイズ",
                customSize: "カスタムサイズ",
                frameRate: "フレームレート")
        case .ko:
            return RecorderExportFormatStrings(
                gifSize: "GIF 크기",
                customSize: "사용자 지정 크기",
                frameRate: "프레임 속도")
        case .uk:
            return RecorderExportFormatStrings(
                gifSize: "Розмір GIF",
                customSize: "Власний розмір",
                frameRate: "Частота кадрів")
        case .zhHans:
            return RecorderExportFormatStrings(
                gifSize: "GIF 大小",
                customSize: "自定义大小",
                frameRate: "帧率")
        case .zhTW:
            return RecorderExportFormatStrings(
                gifSize: "GIF 大小",
                customSize: "自訂大小",
                frameRate: "影格率")
        case .zhHK:
            return RecorderExportFormatStrings(
                gifSize: "GIF 大小",
                customSize: "自訂大小",
                frameRate: "影格率")
        }
    }
}
