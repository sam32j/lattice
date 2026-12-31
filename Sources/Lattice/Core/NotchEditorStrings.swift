// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchEditorStrings {
    let addButton: String
    let editButton: String
    let removeButton: String
    let bottom: String
    let findAction: String
    let feedback: String
    let lastPage: String
}

extension FeatureStrings {
    static func notchEditor(_ language: AppLanguage) -> NotchEditorStrings {
        switch language {
        case .enUS: return NotchEditorStrings(
            addButton: "Add button",
            editButton: "Edit button",
            removeButton: "Remove button",
            bottom: "Bottom",
            findAction: "Find an action",
            feedback: "Indicators",
            lastPage: "Recently used"
        )
        case .ptBR: return NotchEditorStrings(
            addButton: "Adicionar bolinha",
            editButton: "Editar bolinha",
            removeButton: "Remover bolinha",
            bottom: "Embaixo",
            findAction: "Encontrar uma ação",
            feedback: "Indicadores",
            lastPage: "Usada recentemente"
        )
        case .es: return NotchEditorStrings(
            addButton: "Añadir botón",
            editButton: "Editar botón",
            removeButton: "Eliminar botón",
            bottom: "Abajo",
            findAction: "Buscar una acción",
            feedback: "Indicadores",
            lastPage: "Usada recientemente"
        )
        case .sk: return NotchEditorStrings(
            addButton: "Pridať tlačidlo",
            editButton: "Upraviť tlačidlo",
            removeButton: "Odstrániť tlačidlo",
            bottom: "Dole",
            findAction: "Nájsť akciu",
            feedback: "Indikátory",
            lastPage: "Naposledy použitá"
        )
        case .de: return NotchEditorStrings(
            addButton: "Taste hinzufügen",
            editButton: "Taste bearbeiten",
            removeButton: "Taste entfernen",
            bottom: "Unten",
            findAction: "Aktion finden",
            feedback: "Anzeigen",
            lastPage: "Zuletzt verwendet"
        )
        case .fr: return NotchEditorStrings(
            addButton: "Ajouter un bouton",
            editButton: "Modifier le bouton",
            removeButton: "Retirer le bouton",
            bottom: "En bas",
            findAction: "Rechercher une action",
            feedback: "Indicateurs",
            lastPage: "Récemment utilisée"
        )
        case .it: return NotchEditorStrings(
            addButton: "Aggiungi pulsante",
            editButton: "Modifica pulsante",
            removeButton: "Rimuovi pulsante",
            bottom: "In basso",
            findAction: "Trova un’azione",
            feedback: "Indicatori",
            lastPage: "Usata di recente"
        )
        case .ru: return NotchEditorStrings(
            addButton: "Добавить кнопку",
            editButton: "Изменить кнопку",
            removeButton: "Удалить кнопку",
            bottom: "Снизу",
            findAction: "Найти действие",
            feedback: "Индикаторы",
            lastPage: "Недавно использованная"
        )
        case .tr: return NotchEditorStrings(
            addButton: "Düğme ekle",
            editButton: "Düğmeyi düzenle",
            removeButton: "Düğmeyi kaldır",
            bottom: "Alt",
            findAction: "Eylem bul",
            feedback: "Göstergeler",
            lastPage: "Son kullanılan"
        )
        case .ja: return NotchEditorStrings(
            addButton: "ボタンを追加",
            editButton: "ボタンを編集",
            removeButton: "ボタンを削除",
            bottom: "下",
            findAction: "アクションを検索",
            feedback: "インジケータ",
            lastPage: "最近使用したページ"
        )
        case .ko: return NotchEditorStrings(
            addButton: "버튼 추가",
            editButton: "버튼 편집",
            removeButton: "버튼 제거",
            bottom: "아래",
            findAction: "동작 찾기",
            feedback: "표시기",
            lastPage: "최근 사용한 페이지"
        )
        case .zhHans: return NotchEditorStrings(
            addButton: "添加按钮",
            editButton: "编辑按钮",
            removeButton: "移除按钮",
            bottom: "底部",
            findAction: "查找操作",
            feedback: "提示",
            lastPage: "最近使用"
        )
        case .zhTW: return NotchEditorStrings(
            addButton: "新增按鈕",
            editButton: "編輯按鈕",
            removeButton: "移除按鈕",
            bottom: "下方",
            findAction: "尋找操作",
            feedback: "提示",
            lastPage: "最近使用"
        )
        case .zhHK: return NotchEditorStrings(
            addButton: "新增按鈕",
            editButton: "編輯按鈕",
            removeButton: "移除按鈕",
            bottom: "下方",
            findAction: "尋找操作",
            feedback: "提示",
            lastPage: "最近使用"
        )
        case .uk: return NotchEditorStrings(
            addButton: "Додати кнопку",
            editButton: "Редагувати кнопку",
            removeButton: "Видалити кнопку",
            bottom: "Унизу",
            findAction: "Знайти дію",
            feedback: "Індикатори",
            lastPage: "Нещодавно використана"
        )
        }
    }
}
