// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

enum NotchQuickActionsCopy {
    static func editingTools(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Editing Tools..."
        case .ptBR: return "Editando ferramentas..."
        case .es: return "Editando herramientas..."
        case .sk: return "Úprava nástrojov..."
        case .de: return "Tools bearbeiten..."
        case .fr: return "Modification des outils..."
        case .it: return "Modifica strumenti..."
        case .ru: return "Редактирование инструментов..."
        case .tr: return "Araçları düzenleme..."
        case .ja: return "ツールを編集中..."
        case .ko: return "도구 편집 중..."
        case .zhHans: return "正在编辑工具..."
        case .zhTW: return "正在編輯工具..."
        case .zhHK: return "正在編輯工具..."
        case .uk: return "Редагування інструментів..."
        }
    }

    /// The gear menu action starts the same live editing mode as the Done button.
    /// Keep it separate from `manageTools`, which is also used by non-menu UI.
    static func editToolsMenu(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Edit Tools..."
        case .ptBR: return "Editar ferramentas..."
        case .es: return "Editar herramientas..."
        case .sk: return "Upraviť nástroje..."
        case .de: return "Werkzeuge bearbeiten..."
        case .fr: return "Modifier les outils..."
        case .it: return "Modifica strumenti..."
        case .ru: return "Редактировать инструменты..."
        case .tr: return "Araçları düzenle..."
        case .ja: return "ツールを編集..."
        case .ko: return "도구 편집..."
        case .zhHans: return "编辑工具..."
        case .zhTW: return "編輯工具..."
        case .zhHK: return "編輯工具..."
        case .uk: return "Редагувати інструменти..."
        }
    }

    static func hideThisControlMenu(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Hide this Control"
        case .ptBR: return "Ocultar este controle"
        case .es: return "Ocultar este control"
        case .sk: return "Skryť tento ovládač"
        case .de: return "Dieses Steuerelement ausblenden"
        case .fr: return "Masquer ce contrôle"
        case .it: return "Nascondi questo controllo"
        case .ru: return "Скрыть этот элемент управления"
        case .tr: return "Bu denetimi gizle"
        case .ja: return "このコントロールを非表示"
        case .ko: return "이 제어기 가리기"
        case .zhHans: return "隐藏此控制项"
        case .zhTW: return "隱藏此控制項目"
        case .zhHK: return "隱藏此控制項目"
        case .uk: return "Сховати цей елемент керування"
        }
    }

    static func hideThisToolMenu(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Hide this Tool"
        case .ptBR: return "Ocultar esta ferramenta"
        case .es: return "Ocultar esta herramienta"
        case .sk: return "Skryť tento nástroj"
        case .de: return "Dieses Werkzeug ausblenden"
        case .fr: return "Masquer cet outil"
        case .it: return "Nascondi questo strumento"
        case .ru: return "Скрыть этот инструмент"
        case .tr: return "Bu aracı gizle"
        case .ja: return "このツールを非表示"
        case .ko: return "이 도구 가리기"
        case .zhHans: return "隐藏此工具"
        case .zhTW: return "隱藏此工具"
        case .zhHK: return "隱藏此工具"
        case .uk: return "Сховати цей інструмент"
        }
    }

    static func utilityTools(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Utility Tools"
        case .ptBR: return "Ferramentas utilitárias"
        case .es: return "Herramientas de utilidad"
        case .sk: return "Pomocné nástroje"
        case .de: return "Dienstprogramme"
        case .fr: return "Outils utilitaires"
        case .it: return "Strumenti di utilità"
        case .ru: return "Утилиты"
        case .tr: return "Yardımcı Araçlar"
        case .ja: return "ユーティリティツール"
        case .ko: return "유틸리티 도구"
        case .zhHans: return "实用工具"
        case .zhTW, .zhHK: return "實用工具"
        case .uk: return "Утиліти"
        }
    }
}
