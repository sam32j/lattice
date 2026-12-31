// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchGestureStrings {
    let title: String
    let description: String
}

extension FeatureStrings {
    static func notchGestures(_ language: AppLanguage) -> NotchGestureStrings {
        switch language {
        case .enUS: return NotchGestureStrings(
            title: "Dynamic Island Gestures",
            description: "Open and close the Dynamic Island with scrolling, and swipe to change tracks.")
        case .ptBR: return NotchGestureStrings(
            title: "Gestos da Ilha Dinâmica",
            description: "Abra e feche a Ilha Dinâmica com a rolagem e deslize para trocar de música.")
        case .es: return NotchGestureStrings(
            title: "Gestos de la Isla Dinámica",
            description: "Abre y cierra la Isla Dinámica al desplazarte y desliza para cambiar de canción.")
        case .sk: return NotchGestureStrings(
            title: "Gestá Dynamický ostrov",
            description: "Otvorte a zatvorte Dynamický ostrov posúvaním a potiahnutím zmeňte skladbu.")
        case .de: return NotchGestureStrings(
            title: "Dynamic Island-Gesten",
            description: "Öffne und schließe den Dynamic Island durch Scrollen und wechsle Titel durch Wischen.")
        case .fr: return NotchGestureStrings(
            title: "Gestes du Dynamic Island",
            description: "Ouvrez et fermez le Dynamic Island par défilement et balayez pour changer de morceau.")
        case .it: return NotchGestureStrings(
            title: "Gesti del Dynamic Island",
            description: "Apri e chiudi il Dynamic Island scorrendo e cambia brano con un gesto laterale.")
        case .ru: return NotchGestureStrings(
            title: "Жесты для выреза",
            description: "Открывайте и закрывайте панель прокруткой, меняйте треки смахиванием.")
        case .tr: return NotchGestureStrings(
            title: "Çentik Hareketleri",
            description: "Kaydırarak çentiği açıp kapatın ve parçaları değiştirin.")
        case .ja: return NotchGestureStrings(
            title: "Dynamic Islandのジェスチャ",
            description: "スクロールでDynamic Islandを開閉し、スワイプで曲を切り替えます。")
        case .ko: return NotchGestureStrings(
            title: "Dynamic Island 제스처",
            description: "스크롤로 Dynamic Island를 열고 닫고, 옆으로 쓸어 곡을 바꾸세요.")
        case .zhHans: return NotchGestureStrings(
            title: "灵动岛手势",
            description: "滚动以打开或关闭灵动岛，左右轻扫以切换歌曲。")
        case .zhTW: return NotchGestureStrings(
            title: "動態島手勢",
            description: "捲動以打開或關閉動態島，左右滑動以切換歌曲。")
        case .zhHK: return NotchGestureStrings(
            title: "動態島手勢",
            description: "捲動以開啟或關閉動態島，左右滑動以切換歌曲。")
        case .uk: return NotchGestureStrings(
            title: "Жести Динамічний острів",
            description: "Відкривайте та закривайте Динамічний острів прокручуванням і змінюйте треки змахуванням.")
        }
    }
}
