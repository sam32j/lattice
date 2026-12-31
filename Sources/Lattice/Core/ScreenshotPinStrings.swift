// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct ScreenshotPinStrings {
    let lock: String
    let unlock: String
    let clickThrough: String
    let drag: String

    static func localized(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS: return .init(lock: "Lock position and size", unlock: "Unlock position and size", clickThrough: "Click through image", drag: "Drag me")
        case .ptBR: return .init(lock: "Bloquear posição e tamanho", unlock: "Desbloquear posição e tamanho", clickThrough: "Clicar através da imagem", drag: "Arraste-me")
        case .tr: return .init(lock: "Konumu ve boyutu kilitle", unlock: "Konum ve boyut kilidini aç", clickThrough: "Görüntünün arkasına tıkla", drag: "Beni sürükle")
        case .ru: return .init(lock: "Заблокировать положение и размер", unlock: "Разблокировать положение и размер", clickThrough: "Пропускать нажатия сквозь изображение", drag: "Перетащите")
        case .es: return .init(lock: "Bloquear posición y tamaño", unlock: "Desbloquear posición y tamaño", clickThrough: "Hacer clic a través de la imagen", drag: "Arrástrame")
        case .sk: return .init(lock: "Zamknúť polohu a veľkosť", unlock: "Odomknúť polohu a veľkosť", clickThrough: "Kliknúť cez obrázok", drag: "Potiahnite ma")
        case .de: return .init(lock: "Position und Größe sperren", unlock: "Position und Größe entsperren", clickThrough: "Durch das Bild klicken", drag: "Ziehen")
        case .fr: return .init(lock: "Verrouiller la position et la taille", unlock: "Déverrouiller la position et la taille", clickThrough: "Cliquer à travers l’image", drag: "Glissez-moi")
        case .it: return .init(lock: "Blocca posizione e dimensioni", unlock: "Sblocca posizione e dimensioni", clickThrough: "Fai clic attraverso l’immagine", drag: "Trascinami")
        case .ja: return .init(lock: "位置とサイズをロック", unlock: "位置とサイズのロックを解除", clickThrough: "画像をクリック透過", drag: "ドラッグ")
        case .ko: return .init(lock: "위치와 크기 잠금", unlock: "위치와 크기 잠금 해제", clickThrough: "이미지 클릭 통과", drag: "드래그")
        case .uk: return .init(lock: "Заблокувати положення та розмір", unlock: "Розблокувати положення та розмір", clickThrough: "Пропускати натискання крізь зображення", drag: "Перетягніть")
        case .zhHans: return .init(lock: "锁定位置和大小", unlock: "解锁位置和大小", clickThrough: "点击穿透图像", drag: "拖动文件")
        case .zhTW: return .init(lock: "鎖定位置與大小", unlock: "解除鎖定位置與大小", clickThrough: "點擊穿透影像", drag: "拖移檔案")
        case .zhHK: return .init(lock: "鎖定位置與大小", unlock: "解除鎖定位置與大小", clickThrough: "點擊穿透圖像", drag: "拖移檔案")
        }
    }
}
