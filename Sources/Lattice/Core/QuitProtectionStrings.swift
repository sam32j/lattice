// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct QuitProtectionStrings {
    let name: String
    let description: String
    let intro: String
    let enabled: String
    let mode: String
    let hold: String
    let doublePress: String
    let extraModifier: String
    let holdDuration: String
    let doublePressInterval: String
    let modifier: String
    let appScope: String
    let allApps: String
    let selectedOnly: String
    let allExceptSelected: String
    let exceptions: String
    let addApp: String
    let feedback: String
    let holdQuitHUDFormat: String
    let holdCloseHUDFormat: String
    let doubleQuitHUDFormat: String
    let doubleCloseHUDFormat: String
    let extraQuitHUDFormat: String
    let extraCloseHUDFormat: String
    let cancelHint: String
    let shiftKey: String
    let optionKey: String
    let controlKey: String

    func holdHUDFormat(for shortcut: QuitProtectionShortcut) -> String {
        shortcut == .quit ? holdQuitHUDFormat : holdCloseHUDFormat
    }

    func doubleHUDFormat(for shortcut: QuitProtectionShortcut) -> String {
        shortcut == .quit ? doubleQuitHUDFormat : doubleCloseHUDFormat
    }

    func extraHUDFormat(for shortcut: QuitProtectionShortcut) -> String {
        shortcut == .quit ? extraQuitHUDFormat : extraCloseHUDFormat
    }

    static func make(_ language: AppLanguage) -> QuitProtectionStrings {
        FeatureStrings.quitProtection(language)
    }
}

extension FeatureStrings {
    static func quitProtection(_ language: AppLanguage) -> QuitProtectionStrings {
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

extension QuitProtectionStrings {
    static let enUS = QuitProtectionStrings(
        name: "Quit & Close Protection",
        description: "Protects ⌘Q and ⌘W from accidental presses",
        intro: "Configure each shortcut independently. The original action passes only after the selected confirmation.",
        enabled: "Protect this shortcut",
        mode: "Confirmation mode",
        hold: "Hold to confirm",
        doublePress: "Double press",
        extraModifier: "Require extra modifier",
        holdDuration: "Hold duration",
        doublePressInterval: "Double press interval",
        modifier: "Extra modifier",
        appScope: "Applications",
        allApps: "All apps",
        selectedOnly: "Selected apps only",
        allExceptSelected: "All except selected apps",
        exceptions: "Selected applications",
        addApp: "Add application…",
        feedback: "Show visual feedback",
        holdQuitHUDFormat: "Hold %@ to quit",
        holdCloseHUDFormat: "Hold %@ to close",
        doubleQuitHUDFormat: "Press %@ again to quit",
        doubleCloseHUDFormat: "Press %@ again to close",
        extraQuitHUDFormat: "Use %@ to quit",
        extraCloseHUDFormat: "Use %@ to close",
        cancelHint: "Esc cancels",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let ptBR = QuitProtectionStrings(
        name: "Proteção de encerramento",
        description: "Protege ⌘Q e ⌘W contra toques acidentais",
        intro: "Configure cada atalho separadamente. A ação original só passa depois da confirmação escolhida.",
        enabled: "Proteger este atalho",
        mode: "Modo de confirmação",
        hold: "Segurar para confirmar",
        doublePress: "Pressionar duas vezes",
        extraModifier: "Exigir modificador extra",
        holdDuration: "Tempo pressionado",
        doublePressInterval: "Intervalo entre pressões",
        modifier: "Modificador extra",
        appScope: "Aplicativos",
        allApps: "Todos os apps",
        selectedOnly: "Somente apps selecionados",
        allExceptSelected: "Todos, exceto os apps selecionados",
        exceptions: "Aplicativos selecionados",
        addApp: "Adicionar aplicativo…",
        feedback: "Mostrar feedback visual",
        holdQuitHUDFormat: "Segure %@ para encerrar",
        holdCloseHUDFormat: "Segure %@ para fechar",
        doubleQuitHUDFormat: "Pressione %@ novamente para encerrar",
        doubleCloseHUDFormat: "Pressione %@ novamente para fechar",
        extraQuitHUDFormat: "Use %@ para encerrar",
        extraCloseHUDFormat: "Use %@ para fechar",
        cancelHint: "Esc cancela",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let es = QuitProtectionStrings(
        name: "Protección de cierre",
        description: "Protege ⌘Q y ⌘W contra pulsaciones accidentales",
        intro: "Configura cada atajo de forma independiente. La acción original solo se ejecuta tras la confirmación elegida.",
        enabled: "Proteger este atajo",
        mode: "Modo de confirmación",
        hold: "Mantener para confirmar",
        doublePress: "Pulsar dos veces",
        extraModifier: "Requerir modificador adicional",
        holdDuration: "Tiempo de pulsación",
        doublePressInterval: "Intervalo entre pulsaciones",
        modifier: "Modificador adicional",
        appScope: "Aplicaciones",
        allApps: "Todas las apps",
        selectedOnly: "Solo apps seleccionadas",
        allExceptSelected: "Todas excepto las apps seleccionadas",
        exceptions: "Aplicaciones seleccionadas",
        addApp: "Añadir aplicación…",
        feedback: "Mostrar respuesta visual",
        holdQuitHUDFormat: "Mantén %@ para salir",
        holdCloseHUDFormat: "Mantén %@ para cerrar",
        doubleQuitHUDFormat: "Pulsa %@ de nuevo para salir",
        doubleCloseHUDFormat: "Pulsa %@ de nuevo para cerrar",
        extraQuitHUDFormat: "Usa %@ para salir",
        extraCloseHUDFormat: "Usa %@ para cerrar",
        cancelHint: "Esc cancela",
        shiftKey: "Mayúsculas",
        optionKey: "Opción",
        controlKey: "Control"
    )

    static let sk = QuitProtectionStrings(
        name: "Ochrana pred ukončením a zatvorením",
        description: "Chráni ⌘Q a ⌘W pred náhodným stlačením",
        intro: "Nastavte každú skratku samostatne. Pôvodná akcia sa vykoná až po zvolenom potvrdení.",
        enabled: "Chrániť túto skratku",
        mode: "Režim potvrdenia",
        hold: "Podržať na potvrdenie",
        doublePress: "Dvojité stlačenie",
        extraModifier: "Vyžadovať ďalší modifikátor",
        holdDuration: "Doba podržania",
        doublePressInterval: "Interval medzi stlačeniami",
        modifier: "Ďalší modifikátor",
        appScope: "Aplikácie",
        allApps: "Všetky aplikácie",
        selectedOnly: "Iba vybrané aplikácie",
        allExceptSelected: "Všetky okrem vybraných aplikácií",
        exceptions: "Vybrané aplikácie",
        addApp: "Pridať aplikáciu…",
        feedback: "Zobraziť vizuálnu spätnú väzbu",
        holdQuitHUDFormat: "Podržte %@ na ukončenie",
        holdCloseHUDFormat: "Podržte %@ na zatvorenie",
        doubleQuitHUDFormat: "Stlačte %@ znova na ukončenie",
        doubleCloseHUDFormat: "Stlačte %@ znova na zatvorenie",
        extraQuitHUDFormat: "Použite %@ na ukončenie",
        extraCloseHUDFormat: "Použite %@ na zatvorenie",
        cancelHint: "Esc zruší",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let de = QuitProtectionStrings(
        name: "Beenden- & Schließen-Schutz",
        description: "Schützt ⌘Q und ⌘W vor versehentlichem Drücken",
        intro: "Konfigurieren Sie jeden Kurzbefehl unabhängig. Die ursprüngliche Aktion wird erst nach der Bestätigung ausgeführt.",
        enabled: "Diesen Kurzbefehl schützen",
        mode: "Bestätigungsmodus",
        hold: "Halten zum Bestätigen",
        doublePress: "Zweimal drücken",
        extraModifier: "Zusätzliche Sondertaste erfordern",
        holdDuration: "Haltedauer",
        doublePressInterval: "Intervall zwischen Betätigungen",
        modifier: "Zusätzliche Sondertaste",
        appScope: "Programme",
        allApps: "Alle Apps",
        selectedOnly: "Nur ausgewählte Apps",
        allExceptSelected: "Alle außer ausgewählten Apps",
        exceptions: "Ausgewählte Programme",
        addApp: "Programm hinzufügen…",
        feedback: "Visuelles Feedback anzeigen",
        holdQuitHUDFormat: "%@ halten zum Beenden",
        holdCloseHUDFormat: "%@ halten zum Schließen",
        doubleQuitHUDFormat: "%@ erneut drücken zum Beenden",
        doubleCloseHUDFormat: "%@ erneut drücken zum Schließen",
        extraQuitHUDFormat: "%@ verwenden zum Beenden",
        extraCloseHUDFormat: "%@ verwenden zum Schließen",
        cancelHint: "Esc bricht ab",
        shiftKey: "Umschalttaste",
        optionKey: "Wahltaste",
        controlKey: "Control"
    )

    static let fr = QuitProtectionStrings(
        name: "Protection fermeture et quitter",
        description: "Protège ⌘Q et ⌘W contre les frappes accidentelles",
        intro: "Configurez chaque raccourci indépendamment. L’action originale ne passe qu’après la confirmation choisie.",
        enabled: "Protéger ce raccourci",
        mode: "Mode de confirmation",
        hold: "Maintenir pour confirmer",
        doublePress: "Appuyer deux fois",
        extraModifier: "Exiger une touche de modification",
        holdDuration: "Durée de maintien",
        doublePressInterval: "Intervalle entre les frappes",
        modifier: "Touche de modification",
        appScope: "Applications",
        allApps: "Toutes les apps",
        selectedOnly: "Apps sélectionnées uniquement",
        allExceptSelected: "Toutes sauf les apps sélectionnées",
        exceptions: "Applications sélectionnées",
        addApp: "Ajouter une application…",
        feedback: "Afficher le retour visuel",
        holdQuitHUDFormat: "Maintenez %@ pour quitter",
        holdCloseHUDFormat: "Maintenez %@ pour fermer",
        doubleQuitHUDFormat: "Appuyez à nouveau sur %@ pour quitter",
        doubleCloseHUDFormat: "Appuyez à nouveau sur %@ pour fermer",
        extraQuitHUDFormat: "Utilisez %@ pour quitter",
        extraCloseHUDFormat: "Utilisez %@ pour fermer",
        cancelHint: "Échap pour annuler",
        shiftKey: "Maj",
        optionKey: "Option",
        controlKey: "Contrôle"
    )

    static let it = QuitProtectionStrings(
        name: "Protezione chiusura e uscita",
        description: "Protegge ⌘Q e ⌘W da pressioni accidentali",
        intro: "Configura ogni abbreviazione in modo indipendente. L’azione originale viene eseguita solo dopo la conferma.",
        enabled: "Proteggi questa abbreviazione",
        mode: "Modalità di conferma",
        hold: "Tieni premuto per confermare",
        doublePress: "Premi due volte",
        extraModifier: "Richiedi modificatore aggiuntivo",
        holdDuration: "Durata della pressione",
        doublePressInterval: "Intervallo tra le pressioni",
        modifier: "Modificatore aggiuntivo",
        appScope: "Applicazioni",
        allApps: "Tutte le app",
        selectedOnly: "Solo app selezionate",
        allExceptSelected: "Tutte tranne le app selezionate",
        exceptions: "Applicazioni selezionate",
        addApp: "Aggiungi applicazione…",
        feedback: "Mostra feedback visivo",
        holdQuitHUDFormat: "Tieni premuto %@ per uscire",
        holdCloseHUDFormat: "Tieni premuto %@ per chiudere",
        doubleQuitHUDFormat: "Premi di nuovo %@ per uscire",
        doubleCloseHUDFormat: "Premi di nuovo %@ per chiudere",
        extraQuitHUDFormat: "Usa %@ per uscire",
        extraCloseHUDFormat: "Usa %@ per chiudere",
        cancelHint: "Esc annulla",
        shiftKey: "Maiuscole",
        optionKey: "Opzione",
        controlKey: "Controllo"
    )

    static let tr = QuitProtectionStrings(
        name: "Kapatma ve çıkış koruması",
        description: "⌘Q ve ⌘W kısayollarını yanlışlıkla basılmaya karşı korur",
        intro: "Her kısayolu bağımsız yapılandırın. Asıl eylem yalnızca seçilen onaydan sonra iletilir.",
        enabled: "Bu kısayolu koru",
        mode: "Onay modu",
        hold: "Onaylamak için basılı tutun",
        doublePress: "İki kez basın",
        extraModifier: "Ek niteleyici tuş iste",
        holdDuration: "Basılı tutma süresi",
        doublePressInterval: "Basma aralığı",
        modifier: "Ek niteleyici",
        appScope: "Uygulamalar",
        allApps: "Tüm uygulamalar",
        selectedOnly: "Yalnızca seçilen uygulamalar",
        allExceptSelected: "Seçilen uygulamalar dışındaki tümü",
        exceptions: "Seçilen uygulamalar",
        addApp: "Uygulama ekle…",
        feedback: "Görsel geri bildirim göster",
        holdQuitHUDFormat: "Çıkmak için %@ basılı tutun",
        holdCloseHUDFormat: "Kapatmak için %@ basılı tutun",
        doubleQuitHUDFormat: "Çıkmak için tekrar %@ basın",
        doubleCloseHUDFormat: "Kapatmak için tekrar %@ basın",
        extraQuitHUDFormat: "Çıkmak için %@ kullanın",
        extraCloseHUDFormat: "Kapatmak için %@ kullanın",
        cancelHint: "Esc iptal eder",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let ru = QuitProtectionStrings(
        name: "Защита от закрытия",
        description: "Защищает ⌘Q и ⌘W от случайного нажатия",
        intro: "Настройте каждое сочетание отдельно. Исходное действие выполняется только после подтверждения.",
        enabled: "Защитить это сочетание",
        mode: "Режим подтверждения",
        hold: "Удержание для подтверждения",
        doublePress: "Двойное нажатие",
        extraModifier: "Требовать доп. клавишу",
        holdDuration: "Время удержания",
        doublePressInterval: "Интервал между нажатиями",
        modifier: "Дополнительная клавиша",
        appScope: "Приложения",
        allApps: "Все приложения",
        selectedOnly: "Только выбранные приложения",
        allExceptSelected: "Все, кроме выбранных приложений",
        exceptions: "Выбранные приложения",
        addApp: "Добавить приложение…",
        feedback: "Показывать подсказку",
        holdQuitHUDFormat: "Удерживайте %@ для выхода",
        holdCloseHUDFormat: "Удерживайте %@ для закрытия",
        doubleQuitHUDFormat: "Нажмите %@ ещё раз для выхода",
        doubleCloseHUDFormat: "Нажмите %@ ещё раз для закрытия",
        extraQuitHUDFormat: "Используйте %@ для выхода",
        extraCloseHUDFormat: "Используйте %@ для закрытия",
        cancelHint: "Esc отменяет",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let ja = QuitProtectionStrings(
        name: "終了・閉じるの誤操作防止",
        description: "⌘Q と ⌘W の誤入力を防止します",
        intro: "ショートカットごとに個別に設定できます。確認操作を行ってから元の操作が実行されます。",
        enabled: "このショートカットを保護",
        mode: "確認モード",
        hold: "長押しで確認",
        doublePress: "2回押して確認",
        extraModifier: "追加の修飾キーを要求",
        holdDuration: "長押し時間",
        doublePressInterval: "連続入力の間隔",
        modifier: "追加の修飾キー",
        appScope: "対象アプリケーション",
        allApps: "すべてのアプリ",
        selectedOnly: "選択したアプリのみ",
        allExceptSelected: "選択したアプリ以外すべて",
        exceptions: "選択したアプリケーション",
        addApp: "アプリケーションを追加…",
        feedback: "視覚的フィードバックを表示",
        holdQuitHUDFormat: "終了するには %@ を長押し",
        holdCloseHUDFormat: "閉じるには %@ を長押し",
        doubleQuitHUDFormat: "終了するにはもう一度 %@ を入力",
        doubleCloseHUDFormat: "閉じるにはもう一度 %@ を入力",
        extraQuitHUDFormat: "終了するには %@ を使用",
        extraCloseHUDFormat: "閉じるには %@ を使用",
        cancelHint: "Esc でキャンセル",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let ko = QuitProtectionStrings(
        name: "종료 및 닫기 보호",
        description: "⌘Q 및 ⌘W의 실수 입력을 방지합니다",
        intro: "각 단축키를 개별적으로 설정합니다. 선택한 확인 동작을 완료해야 원래 동작이 실행됩니다.",
        enabled: "이 단축키 보호",
        mode: "확인 방식",
        hold: "길게 눌러 확인",
        doublePress: "두 번 눌러 확인",
        extraModifier: "추가 보조 키 필요",
        holdDuration: "길게 누르는 시간",
        doublePressInterval: "입력 간격",
        modifier: "추가 보조 키",
        appScope: "응용 프로그램",
        allApps: "모든 앱",
        selectedOnly: "선택한 앱만",
        allExceptSelected: "선택한 앱 제외 전체",
        exceptions: "선택한 응용 프로그램",
        addApp: "응용 프로그램 추가…",
        feedback: "시각적 피드백 표시",
        holdQuitHUDFormat: "종료하려면 %@ 길게 누르기",
        holdCloseHUDFormat: "닫으려면 %@ 길게 누르기",
        doubleQuitHUDFormat: "종료하려면 %@ 다시 누르기",
        doubleCloseHUDFormat: "닫으려면 %@ 다시 누르기",
        extraQuitHUDFormat: "종료하려면 %@ 사용",
        extraCloseHUDFormat: "닫으려면 %@ 사용",
        cancelHint: "Esc 취소",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let zhHans = QuitProtectionStrings(
        name: "退出与关闭保护",
        description: "防止误按 ⌘Q 和 ⌘W",
        intro: "可单独配置每个快捷键。仅在完成选定的确认操作后才执行原操作。",
        enabled: "保护此快捷键",
        mode: "确认模式",
        hold: "按住以确认",
        doublePress: "连按两次",
        extraModifier: "需要额外修饰键",
        holdDuration: "按住时长",
        doublePressInterval: "连按间隔",
        modifier: "额外修饰键",
        appScope: "应用",
        allApps: "所有应用",
        selectedOnly: "仅所选应用",
        allExceptSelected: "除所选外的所有应用",
        exceptions: "所选应用",
        addApp: "添加应用…",
        feedback: "显示视觉反馈",
        holdQuitHUDFormat: "按住 %@ 以退出",
        holdCloseHUDFormat: "按住 %@ 以关闭",
        doubleQuitHUDFormat: "再次按 %@ 以退出",
        doubleCloseHUDFormat: "再次按 %@ 以关闭",
        extraQuitHUDFormat: "使用 %@ 以退出",
        extraCloseHUDFormat: "使用 %@ 以关闭",
        cancelHint: "Esc 取消",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let zhTW = QuitProtectionStrings(
        name: "結束與關閉保護",
        description: "防止誤按 ⌘Q 和 ⌘W",
        intro: "可單獨設定每個快速鍵。僅在完成選定的確認動作後才執行原動作。",
        enabled: "保護此快速鍵",
        mode: "確認模式",
        hold: "按住以確認",
        doublePress: "連按兩次",
        extraModifier: "需要額外變更鍵",
        holdDuration: "按住時間",
        doublePressInterval: "連按間隔",
        modifier: "額外變更鍵",
        appScope: "應用程式",
        allApps: "所有應用程式",
        selectedOnly: "僅所選應用程式",
        allExceptSelected: "除所選外的所有應用程式",
        exceptions: "所選應用程式",
        addApp: "加入應用程式…",
        feedback: "顯示視覺回饋",
        holdQuitHUDFormat: "按住 %@ 以結束",
        holdCloseHUDFormat: "按住 %@ 以關閉",
        doubleQuitHUDFormat: "再次按 %@ 以結束",
        doubleCloseHUDFormat: "再次按 %@ 以關閉",
        extraQuitHUDFormat: "使用 %@ 以結束",
        extraCloseHUDFormat: "使用 %@ 以關閉",
        cancelHint: "Esc 取消",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let zhHK = QuitProtectionStrings(
        name: "結束與關閉保護",
        description: "防止誤按 ⌘Q 和 ⌘W",
        intro: "可單獨設定每個快捷鍵。僅在完成選定的確認動作後才執行原動作。",
        enabled: "保護此快捷鍵",
        mode: "確認模式",
        hold: "按住以確認",
        doublePress: "連按兩次",
        extraModifier: "需要額外修飾鍵",
        holdDuration: "按住時間",
        doublePressInterval: "連按間隔",
        modifier: "額外修飾鍵",
        appScope: "應用程式",
        allApps: "所有應用程式",
        selectedOnly: "僅所選應用程式",
        allExceptSelected: "除所選外的所有應用程式",
        exceptions: "所選應用程式",
        addApp: "加入應用程式…",
        feedback: "顯示視覺回饋",
        holdQuitHUDFormat: "按住 %@ 以結束",
        holdCloseHUDFormat: "按住 %@ 以關閉",
        doubleQuitHUDFormat: "再次按 %@ 以結束",
        doubleCloseHUDFormat: "再次按 %@ 以關閉",
        extraQuitHUDFormat: "使用 %@ 以結束",
        extraCloseHUDFormat: "使用 %@ 以關閉",
        cancelHint: "Esc 取消",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )

    static let uk = QuitProtectionStrings(
        name: "Захист від виходу та закриття",
        description: "Захищає ⌘Q та ⌘W від випадкових натискань",
        intro: "Налаштуйте кожне клавіатурне скорочення окремо. Початкова дія виконується лише після вибраного підтвердження.",
        enabled: "Захищати це клавіатурне скорочення",
        mode: "Режим підтвердження",
        hold: "Утримувати для підтвердження",
        doublePress: "Натиснути двічі",
        extraModifier: "Вимагати додаткову клавішу-модифікатор",
        holdDuration: "Тривалість утримання",
        doublePressInterval: "Інтервал подвійного натискання",
        modifier: "Додаткова клавіша-модифікатор",
        appScope: "Програми",
        allApps: "Усі програми",
        selectedOnly: "Лише вибрані програми",
        allExceptSelected: "Усі, крім вибраних програм",
        exceptions: "Вибрані програми",
        addApp: "Додати програму…",
        feedback: "Показувати візуальний відгук",
        holdQuitHUDFormat: "Утримуйте %@, щоб завершити програму",
        holdCloseHUDFormat: "Утримуйте %@, щоб закрити вікно",
        doubleQuitHUDFormat: "Натисніть %@ ще раз, щоб завершити програму",
        doubleCloseHUDFormat: "Натисніть %@ ще раз, щоб закрити вікно",
        extraQuitHUDFormat: "Використайте %@, щоб завершити програму",
        extraCloseHUDFormat: "Використайте %@, щоб закрити вікно",
        cancelHint: "Esc скасовує",
        shiftKey: "Shift",
        optionKey: "Option",
        controlKey: "Control"
    )
}
