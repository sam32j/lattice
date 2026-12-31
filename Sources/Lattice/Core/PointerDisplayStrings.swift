// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

struct PointerDisplayStrings {
    let title: String

    static func localized(_ language: AppLanguage) -> PointerDisplayStrings {
        switch language {
        case .enUS: return .init(title: "Move pointer to next display")
        case .ptBR: return .init(title: "Mover ponteiro para o próximo display")
        case .tr: return .init(title: "İşaretçiyi sonraki ekrana taşı")
        case .ru: return .init(title: "Переместить указатель на следующий дисплей")
        case .es: return .init(title: "Mover puntero a la siguiente pantalla")
        case .sk: return .init(title: "Presunúť kurzor na ďalší displej")
        case .de: return .init(title: "Zeiger auf nächstes Display bewegen")
        case .fr: return .init(title: "Déplacer le pointeur vers l’écran suivant")
        case .it: return .init(title: "Sposta il puntatore al display successivo")
        case .ja: return .init(title: "ポインタを次のディスプレイへ移動")
        case .ko: return .init(title: "포인터를 다음 디스플레이로 이동")
        case .uk: return .init(title: "Перемістити вказівник на наступний дисплей")
        case .zhHans: return .init(title: "将指针移到下一台显示器")
        case .zhTW: return .init(title: "將指標移到下一台顯示器")
        case .zhHK: return .init(title: "將指標移到下一部顯示器")
        }
    }
}
