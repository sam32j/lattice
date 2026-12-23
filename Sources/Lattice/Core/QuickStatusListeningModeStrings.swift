// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// AirPods listening-mode labels for the Quick Status Bluetooth rows, using
/// Apple's own terms in each of the 15 supported locales (plus compact pill
/// labels so segmented buttons never truncate).
struct QuickStatusListeningModeStrings {
    let group: String
    let off: String
    let noiseCancellation: String
    let transparency: String
    let adaptive: String
    let compactOff: String
    let compactNoiseCancellation: String
    let compactTransparency: String
    let compactAdaptive: String
}

extension FeatureStrings {
    static func quickStatusListeningModes(_ language: AppLanguage) -> QuickStatusListeningModeStrings {
        switch language {
        case .enUS: return .init(group: "Listening Mode",
                                 off: "Off", noiseCancellation: "Noise Cancellation",
                                 transparency: "Transparency", adaptive: "Adaptive",
                                 compactOff: "Off", compactNoiseCancellation: "ANC",
                                 compactTransparency: "Transparency", compactAdaptive: "Adaptive")
        case .zhHans: return .init(group: "聆听模式",
                                   off: "关闭", noiseCancellation: "降噪",
                                   transparency: "通透模式", adaptive: "自适应",
                                   compactOff: "关闭", compactNoiseCancellation: "降噪",
                                   compactTransparency: "通透", compactAdaptive: "自适应")
        case .zhTW: return .init(group: "聆聽模式",
                                 off: "關閉", noiseCancellation: "降噪",
                                 transparency: "通透模式", adaptive: "自適應",
                                 compactOff: "關閉", compactNoiseCancellation: "降噪",
                                 compactTransparency: "通透", compactAdaptive: "自適應")
        case .zhHK: return .init(group: "聆聽模式",
                                 off: "關閉", noiseCancellation: "降噪",
                                 transparency: "通透模式", adaptive: "自適應",
                                 compactOff: "關閉", compactNoiseCancellation: "降噪",
                                 compactTransparency: "通透", compactAdaptive: "自適應")
        case .ja: return .init(group: "リスニングモード",
                               off: "オフ", noiseCancellation: "ノイズキャンセリング",
                               transparency: "外部音取り込み", adaptive: "適応型",
                               compactOff: "オフ", compactNoiseCancellation: "ANC",
                               compactTransparency: "外部音", compactAdaptive: "適応型")
        case .ko: return .init(group: "듣기 모드",
                               off: "끔", noiseCancellation: "노이즈 캔슬링",
                               transparency: "주변음 허용", adaptive: "적응형",
                               compactOff: "끔", compactNoiseCancellation: "ANC",
                               compactTransparency: "주변음", compactAdaptive: "적응형")
        case .de: return .init(group: "Geräuschkontrolle",
                               off: "Aus", noiseCancellation: "Geräuschunterdrückung",
                               transparency: "Transparenz", adaptive: "Adaptiv",
                               compactOff: "Aus", compactNoiseCancellation: "ANC",
                               compactTransparency: "Transparenz", compactAdaptive: "Adaptiv")
        case .fr: return .init(group: "Contrôle du bruit",
                               off: "Désactivé", noiseCancellation: "Réduction de bruit",
                               transparency: "Transparence", adaptive: "Adaptatif",
                               compactOff: "Non", compactNoiseCancellation: "ANC",
                               compactTransparency: "Transparence", compactAdaptive: "Adaptatif")
        case .es: return .init(group: "Control de ruido",
                               off: "Desactivado", noiseCancellation: "Cancelación de ruido",
                               transparency: "Transparencia", adaptive: "Adaptativo",
                               compactOff: "No", compactNoiseCancellation: "ANC",
                               compactTransparency: "Transparencia", compactAdaptive: "Adaptativo")
        case .ptBR: return .init(group: "Controle de Ruído",
                                 off: "Desativado", noiseCancellation: "Cancelamento de Ruído",
                                 transparency: "Transparência", adaptive: "Adaptativo",
                                 compactOff: "Desat.", compactNoiseCancellation: "ANC",
                                 compactTransparency: "Transparência", compactAdaptive: "Adaptativo")
        case .it: return .init(group: "Controllo del rumore",
                               off: "Disattivato", noiseCancellation: "Cancellazione del rumore",
                               transparency: "Trasparenza", adaptive: "Adattiva",
                               compactOff: "No", compactNoiseCancellation: "ANC",
                               compactTransparency: "Trasparenza", compactAdaptive: "Adattiva")
        case .ru: return .init(group: "Управление шумом",
                               off: "Выкл.", noiseCancellation: "Шумоподавление",
                               transparency: "Прозрачность", adaptive: "Адаптивный",
                               compactOff: "Выкл.", compactNoiseCancellation: "ANC",
                               compactTransparency: "Прозрачность", compactAdaptive: "Адаптивный")
        case .uk: return .init(group: "Керування шумом",
                               off: "Вимк.", noiseCancellation: "Шумозаглушення",
                               transparency: "Прозорість", adaptive: "Адаптивний",
                               compactOff: "Вимк.", compactNoiseCancellation: "ANC",
                               compactTransparency: "Прозорість", compactAdaptive: "Адаптивний")
        case .tr: return .init(group: "Gürültü Kontrolü",
                               off: "Kapalı", noiseCancellation: "Gürültü Engelleme",
                               transparency: "Saydamlık", adaptive: "Uyarlanabilir",
                               compactOff: "Kapalı", compactNoiseCancellation: "ANC",
                               compactTransparency: "Saydamlık", compactAdaptive: "Uyarlanabilir")
        case .sk: return .init(group: "Ovládanie hluku",
                               off: "Vypnuté", noiseCancellation: "Potlačenie hluku",
                               transparency: "Priepustnosť", adaptive: "Adaptívny",
                               compactOff: "Vyp.", compactNoiseCancellation: "ANC",
                               compactTransparency: "Priepustnosť", compactAdaptive: "Adaptívny")
        }
    }
}
