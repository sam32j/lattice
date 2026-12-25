import SwiftUI

enum UtilitySettingsCopy {
    static func open(_ name: String, _ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Open \(name)"
        case .ptBR: return "Abrir \(name)"
        case .es: return "Abrir \(name)"
        case .de: return "\(name) öffnen"
        case .fr: return "Ouvrir \(name)"
        case .it: return "Apri \(name)"
        case .ja: return "\(name)を開く"
        case .ko: return "\(name) 열기"
        case .zhHans: return "打开\(name)"
        case .zhTW, .zhHK: return "開啟\(name)"
        case .ru: return "Открыть \(name)"
        case .uk: return "Відкрити \(name)"
        case .tr: return "\(name) aç"
        case .sk: return "Otvoriť \(name)"
        }
    }

    static func openWithShortcut(_ name: String, _ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Open \(name) with shortcut"
        case .ptBR: return "Abrir \(name) com atalho"
        case .es: return "Abrir \(name) con atajo"
        case .de: return "\(name) mit Kurzbefehl öffnen"
        case .fr: return "Ouvrir \(name) avec le raccourci"
        case .it: return "Apri \(name) con scorciatoia"
        case .ja: return "ショートカットで\(name)を開く"
        case .ko: return "단축키로 \(name) 열기"
        case .zhHans: return "通过快捷键打开\(name)"
        case .zhTW, .zhHK: return "透過快速鍵開啟\(name)"
        case .ru: return "Открыть \(name) сочетанием клавиш"
        case .uk: return "Відкрити \(name) комбінацією клавіш"
        case .tr: return "\(name) kısayol ile aç"
        case .sk: return "Otvoriť \(name) skratkou"
        }
    }
}
