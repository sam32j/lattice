// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct BatteryTimeFeatureStrings {
    let title: String
}

extension FeatureStrings {
    static func batteryTime(_ language: AppLanguage) -> BatteryTimeFeatureStrings {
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

extension BatteryTimeFeatureStrings {
    static let enUS = BatteryTimeFeatureStrings(
        title: "Battery time remaining"
    )

    static let ptBR = BatteryTimeFeatureStrings(
        title: "Tempo restante da bateria"
    )

    static let tr = BatteryTimeFeatureStrings(
        title: "Kalan pil süresi"
    )

    static let ru = BatteryTimeFeatureStrings(
        title: "Оставшееся время работы"
    )

    static let es = BatteryTimeFeatureStrings(
        title: "Tiempo restante de batería"
    )

    static let sk = BatteryTimeFeatureStrings(
        title: "Zostávajúci čas batérie"
    )

    static let de = BatteryTimeFeatureStrings(
        title: "Verbleibende Batterielaufzeit"
    )

    static let fr = BatteryTimeFeatureStrings(
        title: "Autonomie restante"
    )

    static let it = BatteryTimeFeatureStrings(
        title: "Autonomia residua"
    )

    static let ja = BatteryTimeFeatureStrings(
        title: "バッテリー残り時間"
    )

    static let ko = BatteryTimeFeatureStrings(
        title: "남은 배터리 시간"
    )

    static let zhHans = BatteryTimeFeatureStrings(
        title: "电池剩余时间"
    )

    static let zhTW = BatteryTimeFeatureStrings(
        title: "電池剩餘時間"
    )

    static let zhHK = BatteryTimeFeatureStrings(
        title: "電池剩餘時間"
    )
    static let uk = BatteryTimeFeatureStrings(
        title: "Залишок часу роботи від акумулятора"
    )
}
