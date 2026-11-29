// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct WindowLayoutIgnoredAppsStrings {
    let sectionTitle: String
    let listTitle: String
    let addButton: String
    let removeButton: String
    let caption: String
    let gestureCaption: String
}

extension FeatureStrings {
    static func windowLayoutIgnoredApps(_ language: AppLanguage) -> WindowLayoutIgnoredAppsStrings {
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

extension WindowLayoutIgnoredAppsStrings {
    static let enUS = WindowLayoutIgnoredAppsStrings(sectionTitle: "Ignore apps", listTitle: "Disable for these apps", addButton: "Add an app…", removeButton: "Remove", caption: "Window snapping keyboard shortcuts will not apply while these apps are focused.", gestureCaption: "Key-down move and resize dragging will not apply while these apps are focused.")
    static let ptBR = WindowLayoutIgnoredAppsStrings(sectionTitle: "Ignorar apps", listTitle: "Pausar nestes apps", addButton: "Adicionar app…", removeButton: "Remover", caption: "Os atalhos de teclado do Layout de janelas ficam pausados enquanto um destes apps está em foco.", gestureCaption: "Arrastar para mover e redimensionar fica pausado enquanto um destes apps está em foco.")
    static let tr = WindowLayoutIgnoredAppsStrings(sectionTitle: "Yoksayılacak uygulamalar", listTitle: "Bu uygulamalarda duraklat", addButton: "Uygulama ekle…", removeButton: "Kaldır", caption: "Bu uygulamalardan biri odaktayken Pencere yerleşimi klavye kısayolları devre dışı kalır.", gestureCaption: "Bu uygulamalardan biri odaktayken tuşa basılı tutarak taşıma ve boyutlandırma devre dışı kalır.")
    static let ru = WindowLayoutIgnoredAppsStrings(sectionTitle: "Игнорируемые приложения", listTitle: "Приостанавливать в этих приложениях", addButton: "Добавить приложение…", removeButton: "Удалить", caption: "Сочетания клавиш раскладки окон не работают, пока одно из этих приложений в фокусе.", gestureCaption: "Перемещение и изменение размера с клавишей-модификатором не работают, пока одно из этих приложений в фокусе.")
    static let es = WindowLayoutIgnoredAppsStrings(sectionTitle: "Ignorar apps", listTitle: "Pausar en estas apps", addButton: "Añadir app…", removeButton: "Quitar", caption: "Los atajos de teclado de Diseño de ventanas no se aplican mientras una de estas apps tiene el foco.", gestureCaption: "Arrastrar para mover y redimensionar no se aplica mientras una de estas apps tiene el foco.")
    static let sk = WindowLayoutIgnoredAppsStrings(sectionTitle: "Ignorované aplikácie", listTitle: "Pozastaviť v týchto aplikáciách", addButton: "Pridať aplikáciu…", removeButton: "Odstrániť", caption: "Klávesové skratky rozloženia okien sa nepoužijú, kým je jedna z týchto aplikácií v popredí.", gestureCaption: "Presúvanie a zmena veľkosti ťahaním sa nepoužijú, kým je jedna z týchto aplikácií v popredí.")
    static let de = WindowLayoutIgnoredAppsStrings(sectionTitle: "Apps ignorieren", listTitle: "In diesen Apps pausieren", addButton: "App hinzufügen…", removeButton: "Entfernen", caption: "Tastaturkurzbefehle für das Fensterlayout gelten nicht, solange eine dieser Apps fokussiert ist.", gestureCaption: "Bewegen und Skalieren per Tastendruck gelten nicht, solange eine dieser Apps fokussiert ist.")
    static let fr = WindowLayoutIgnoredAppsStrings(sectionTitle: "Apps à ignorer", listTitle: "Mettre en pause dans ces apps", addButton: "Ajouter une app…", removeButton: "Retirer", caption: "Les raccourcis clavier de Disposition des fenêtres sont suspendus tant que l’une de ces apps est active.", gestureCaption: "Le déplacement et le redimensionnement par glisser-déposer sont suspendus tant que l’une de ces apps est active.")
    static let it = WindowLayoutIgnoredAppsStrings(sectionTitle: "Ignora app", listTitle: "Sospendi in queste app", addButton: "Aggiungi app…", removeButton: "Rimuovi", caption: "Le scorciatoie da tastiera di Layout finestre sono sospese finché una di queste app è attiva.", gestureCaption: "Spostamento e ridimensionamento con trascinamento sono sospesi finché una di queste app è attiva.")
    static let ja = WindowLayoutIgnoredAppsStrings(sectionTitle: "無視するApp", listTitle: "これらのAppで一時停止", addButton: "Appを追加…", removeButton: "削除", caption: "これらのAppが前面にある間、ウインドウ配置のキーボードショートカットは一時停止されます。", gestureCaption: "これらのAppが前面にある間、キー押下による移動・リサイズドラッグは一時停止されます。")
    static let ko = WindowLayoutIgnoredAppsStrings(sectionTitle: "무시할 앱", listTitle: "이 앱에서 일시 정지", addButton: "앱 추가…", removeButton: "제거", caption: "이 앱 중 하나에 포커스가 있을 때 윈도우 정렬 키보드 단축키가 적용되지 않습니다.", gestureCaption: "이 앱 중 하나에 포커스가 있을 때 키를 누른 상태의 이동 및 크기 조절 드래그가 적용되지 않습니다.")
    static let uk = WindowLayoutIgnoredAppsStrings(sectionTitle: "Ігноровані програми", listTitle: "Призупиняти в цих програмах", addButton: "Додати програму…", removeButton: "Видалити", caption: "Клавіатурні скорочення розкладки вікон не діють, поки одна з цих програм у фокусі.", gestureCaption: "Переміщення та зміна розміру перетягуванням не діють, поки одна з цих програм у фокусі.")
    static let zhHans = WindowLayoutIgnoredAppsStrings(sectionTitle: "忽略的 App", listTitle: "在这些 App 中暂停", addButton: "添加 App…", removeButton: "移除", caption: "当这些 App 之一处于焦点时，窗口布局快捷键将不会生效。", gestureCaption: "当这些 App 之一处于焦点时，按键拖拽移动和调整大小将不会生效。")
    static let zhTW = WindowLayoutIgnoredAppsStrings(sectionTitle: "忽略的 App", listTitle: "在這些 App 中暫停", addButton: "加入 App…", removeButton: "移除", caption: "當這些 App 之一處於焦點時，視窗排列快速鍵將不會生效。", gestureCaption: "當這些 App 之一處於焦點時，按鍵拖曳移動與調整大小將不會生效。")
    static let zhHK = WindowLayoutIgnoredAppsStrings(sectionTitle: "忽略的 App", listTitle: "在這些 App 中暫停", addButton: "加入 App…", removeButton: "移除", caption: "當這些 App 之一處於焦點時，視窗排列快速鍵將不會生效。", gestureCaption: "當這些 App 之一處於焦點時，按鍵拖曳移動與調整大小將不會生效。")
}
