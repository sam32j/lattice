// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// AirPods listening-mode labels for the Quick Status Bluetooth rows, using
/// Apple's own terms in each of the 15 supported locales.
struct QuickStatusListeningModeStrings {
    let group: String
    let off: String
    let noiseCancellation: String
    let transparency: String
    let adaptive: String

    func title(for mode: QuickStatusListeningMode) -> String {
        switch mode {
        case .off: return off
        case .noiseCancellation: return noiseCancellation
        case .transparency: return transparency
        case .adaptive: return adaptive
        }
    }
}

extension FeatureStrings {
    static func quickStatusListeningModes(_ language: AppLanguage) -> QuickStatusListeningModeStrings {
        switch language {
        case .enUS: return .init(group: "Listening Mode", off: "Off", noiseCancellation: "Noise Cancellation",
                                 transparency: "Transparency", adaptive: "Adaptive")
        case .zhHans: return .init(group: "聆听模式", off: "关闭", noiseCancellation: "降噪",
                                   transparency: "通透模式", adaptive: "自适应")
        case .zhTW: return .init(group: "聆聽模式", off: "關閉", noiseCancellation: "降噪",
                                 transparency: "通透模式", adaptive: "自適應")
        case .zhHK: return .init(group: "聆聽模式", off: "關閉", noiseCancellation: "降噪",
                                 transparency: "通透模式", adaptive: "自適應")
        case .ja: return .init(group: "リスニングモード", off: "オフ", noiseCancellation: "ノイズキャンセリング",
                               transparency: "外部音取り込み", adaptive: "適応型")
        case .ko: return .init(group: "듣기 모드", off: "끔", noiseCancellation: "노이즈 캔슬링",
                               transparency: "주변음 허용", adaptive: "적응형")
        case .de: return .init(group: "Geräuschkontrolle", off: "Aus", noiseCancellation: "Geräuschunterdrückung",
                               transparency: "Transparenz", adaptive: "Adaptiv")
        case .fr: return .init(group: "Contrôle du bruit", off: "Désactivé", noiseCancellation: "Réduction de bruit",
                               transparency: "Transparence", adaptive: "Adaptatif")
        case .es: return .init(group: "Control de ruido", off: "Desactivado", noiseCancellation: "Cancelación de ruido",
                               transparency: "Transparencia", adaptive: "Adaptativo")
        case .ptBR: return .init(group: "Controle de Ruído", off: "Desativado", noiseCancellation: "Cancelamento de Ruído",
                                 transparency: "Transparência", adaptive: "Adaptativo")
        case .it: return .init(group: "Controllo del rumore", off: "Disattivato", noiseCancellation: "Cancellazione del rumore",
                               transparency: "Trasparenza", adaptive: "Adattiva")
        case .ru: return .init(group: "Управление шумом", off: "Выкл.", noiseCancellation: "Шумоподавление",
                               transparency: "Прозрачность", adaptive: "Адаптивный")
        case .uk: return .init(group: "Керування шумом", off: "Вимк.", noiseCancellation: "Шумозаглушення",
                               transparency: "Прозорість", adaptive: "Адаптивний")
        case .tr: return .init(group: "Gürültü Kontrolü", off: "Kapalı", noiseCancellation: "Gürültü Engelleme",
                               transparency: "Saydamlık", adaptive: "Uyarlanabilir")
        case .sk: return .init(group: "Ovládanie hluku", off: "Vypnuté", noiseCancellation: "Potlačenie hluku",
                               transparency: "Priepustnosť", adaptive: "Adaptívny")
        }
    }
}
