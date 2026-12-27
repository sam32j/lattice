// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct StayAwakeAutomationStrings {
    let automationCaption: String
    let externalDisplayToggle: String
    let externalDisplayActive: String
    let powerToggle: String
    let powerActive: String
    let powerDisconnectDelay: String
    let waitingForPower: String
    let runningAppsToggle: String
    let runningAppsActive: String
    let runningAppsRemoveButton: String
    let runningAppsListCaption: String
    let automationActive: String
    let matchAny: String
    let matchAll: String
    let automationCaptionAll: String

    /// The caption under the condition tiles. The Any wording predates the
    /// match mode and would lie about an All setup, so it is chosen here
    /// rather than read straight out of the struct (issue #1587).
    func caption(requireAll: Bool) -> String {
        requireAll ? automationCaptionAll : automationCaption
    }

    func activeStatus(for conditions: Set<StayAwakeAutomationCondition>, waitingForPower: Bool = false) -> String {
        if waitingForPower { return self.waitingForPower }
        if conditions == [.externalDisplay] { return externalDisplayActive }
        if conditions == [.power] { return powerActive }
        if conditions == [.runningApps] { return runningAppsActive }
        return automationActive
    }
}

extension FeatureStrings {
    static func stayAwakeAutomation(_ language: AppLanguage) -> StayAwakeAutomationStrings {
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

extension StayAwakeAutomationStrings {
    static let enUS = StayAwakeAutomationStrings(
        automationCaption: "Starts when any selected condition is active.",
        externalDisplayToggle: "External display",
        externalDisplayActive: "Active while an external display is connected",
        powerToggle: "Power",
        powerActive: "Active while connected to power",
        powerDisconnectDelay: "Wait before stopping on battery",
        waitingForPower: "Waiting for power to return…",
        runningAppsToggle: "Applications",
        runningAppsActive: "Active while a selected app is running",
        runningAppsRemoveButton: "Remove",
        runningAppsListCaption: "Stay Awake starts while any of these apps is open.",
        automationActive: "Active because an automatic condition is met",
        matchAny: "Any",
        matchAll: "All",
        automationCaptionAll: "Starts only when every selected condition is active."
    )

    static let ptBR = StayAwakeAutomationStrings(
        automationCaption: "Inicia quando qualquer condição selecionada estiver ativa.",
        externalDisplayToggle: "Monitor externo",
        externalDisplayActive: "Ativo enquanto há um monitor externo conectado",
        powerToggle: "Energia",
        powerActive: "Ativo enquanto está conectado à energia",
        powerDisconnectDelay: "Atraso ao desconectar da energia",
        waitingForPower: "Aguardando a energia voltar…",
        runningAppsToggle: "Aplicativos",
        runningAppsActive: "Ativo enquanto um app selecionado estiver aberto",
        runningAppsRemoveButton: "Remover",
        runningAppsListCaption: "O Ficar acordado inicia enquanto qualquer um destes apps estiver aberto.",
        automationActive: "Ativo porque uma condição automática foi atendida",
        matchAny: "Qualquer",
        matchAll: "Todas",
        automationCaptionAll: "Inicia somente quando todas as condições selecionadas estiverem ativas."
    )

    static let tr = StayAwakeAutomationStrings(
        automationCaption: "Seçilen koşullardan biri etkinken başlar.",
        externalDisplayToggle: "Harici ekran",
        externalDisplayActive: "Harici ekran bağlı olduğu sürece etkin",
        powerToggle: "Güç",
        powerActive: "Güce bağlı olduğu sürece etkin",
        powerDisconnectDelay: "Güç kesildikten sonra bekleme süresi",
        waitingForPower: "Güç bağlantısı bekleniyor…",
        runningAppsToggle: "Uygulamalar",
        runningAppsActive: "Seçili bir uygulama çalışırken etkin",
        runningAppsRemoveButton: "Kaldır",
        runningAppsListCaption: "Bu uygulamalardan herhangi biri açıkken Uyanık Tut başlar.",
        automationActive: "Otomatik bir koşul sağlandığı için etkin",
        matchAny: "Herhangi",
        matchAll: "Tümü",
        automationCaptionAll: "Yalnızca seçili tüm koşullar etkinken başlar."
    )

    static let ru = StayAwakeAutomationStrings(
        automationCaption: "Запускается при выполнении любого выбранного условия.",
        externalDisplayToggle: "Внешний дисплей",
        externalDisplayActive: "Активно, пока подключён внешний дисплей",
        powerToggle: "Питание",
        powerActive: "Активно, пока подключено питание",
        powerDisconnectDelay: "Задержка после отключения питания",
        waitingForPower: "Ожидание восстановления питания…",
        runningAppsToggle: "Приложения",
        runningAppsActive: "Активно, пока запущено выбранное приложение",
        runningAppsRemoveButton: "Удалить",
        runningAppsListCaption: "Не давать Mac уснуть, пока открыто любое из этих приложений.",
        automationActive: "Активно по автоматическому условию",
        matchAny: "Любое",
        matchAll: "Все",
        automationCaptionAll: "Запускается только когда активны все выбранные условия."
    )

    static let es = StayAwakeAutomationStrings(
        automationCaption: "Se inicia cuando se cumple cualquier condición seleccionada.",
        externalDisplayToggle: "Pantalla externa",
        externalDisplayActive: "Activo mientras haya una pantalla externa conectada",
        powerToggle: "Corriente",
        powerActive: "Activo mientras está conectado a la corriente",
        powerDisconnectDelay: "Espera tras desconectar la corriente",
        waitingForPower: "Esperando a que vuelva la corriente…",
        runningAppsToggle: "Aplicaciones",
        runningAppsActive: "Activo mientras se ejecuta una app seleccionada",
        runningAppsRemoveButton: "Quitar",
        runningAppsListCaption: "Permanecer activo se activa mientras cualquiera de estas apps esté abierta.",
        automationActive: "Activo porque se cumple una condición automática",
        matchAny: "Cualquiera",
        matchAll: "Todas",
        automationCaptionAll: "Se activa solo cuando todas las condiciones seleccionadas están activas."
    )

    static let sk = StayAwakeAutomationStrings(
        automationCaption: "Spustí sa, keď je aktívna ktorákoľvek vybraná podmienka.",
        externalDisplayToggle: "Externý displej",
        externalDisplayActive: "Aktívne, kým je pripojený externý displej",
        powerToggle: "Napájanie",
        powerActive: "Aktívne, kým je pripojené napájanie",
        powerDisconnectDelay: "Oneskorenie po odpojení napájania",
        waitingForPower: "Čaká sa na obnovenie napájania…",
        runningAppsToggle: "Aplikácie",
        runningAppsActive: "Aktívne, kým beží vybraná aplikácia",
        runningAppsRemoveButton: "Odstrániť",
        runningAppsListCaption: "Bdelý režim je aktívny, kým je otvorená ktorákoľvek z týchto aplikácií.",
        automationActive: "Aktívne, pretože je splnená automatická podmienka",
        matchAny: "Ktorákoľvek",
        matchAll: "Všetky",
        automationCaptionAll: "Spustí sa iba vtedy, keď sú aktívne všetky vybrané podmienky."
    )

    static let de = StayAwakeAutomationStrings(
        automationCaption: "Startet, wenn eine ausgewählte Bedingung erfüllt ist.",
        externalDisplayToggle: "Externes Display",
        externalDisplayActive: "Aktiv, solange ein externes Display verbunden ist",
        powerToggle: "Strom",
        powerActive: "Aktiv, solange Strom verbunden ist",
        powerDisconnectDelay: "Verzögerung nach Trennen vom Strom",
        waitingForPower: "Warten auf die Stromversorgung …",
        runningAppsToggle: "Apps",
        runningAppsActive: "Aktiv, solange eine ausgewählte App läuft",
        runningAppsRemoveButton: "Entfernen",
        runningAppsListCaption: "Wachhalten startet, solange eine dieser Apps geöffnet ist.",
        automationActive: "Aktiv, weil eine automatische Bedingung erfüllt ist",
        matchAny: "Eine",
        matchAll: "Alle",
        automationCaptionAll: "Startet nur, wenn alle ausgewählten Bedingungen erfüllt sind."
    )

    static let fr = StayAwakeAutomationStrings(
        automationCaption: "Démarre lorsqu’une condition sélectionnée est remplie.",
        externalDisplayToggle: "Écran externe",
        externalDisplayActive: "Actif tant qu’un écran externe est connecté",
        powerToggle: "Secteur",
        powerActive: "Actif tant que le Mac est branché sur secteur",
        powerDisconnectDelay: "Délai après débranchement du secteur",
        waitingForPower: "En attente du retour de l’alimentation…",
        runningAppsToggle: "Applications",
        runningAppsActive: "Actif tant qu’une app sélectionnée est ouverte",
        runningAppsRemoveButton: "Retirer",
        runningAppsListCaption: "Garder éveillé démarre tant que l’une de ces apps est ouverte.",
        automationActive: "Actif car une condition automatique est remplie",
        matchAny: "L’une",
        matchAll: "Toutes",
        automationCaptionAll: "Démarre uniquement lorsque toutes les conditions sélectionnées sont actives."
    )

    static let it = StayAwakeAutomationStrings(
        automationCaption: "Si avvia quando una condizione selezionata è soddisfatta.",
        externalDisplayToggle: "Schermo esterno",
        externalDisplayActive: "Attivo mentre è collegato uno schermo esterno",
        powerToggle: "Alimentazione",
        powerActive: "Attivo mentre è collegato all’alimentazione",
        powerDisconnectDelay: "Ritardo dopo lo scollegamento dall’alimentazione",
        waitingForPower: "In attesa del ripristino dell’alimentazione…",
        runningAppsToggle: "App",
        runningAppsActive: "Attivo mentre un’app selezionata è in esecuzione",
        runningAppsRemoveButton: "Rimuovi",
        runningAppsListCaption: "Mantieni attivo si avvia mentre una di queste app è aperta.",
        automationActive: "Attivo perché una condizione automatica è soddisfatta",
        matchAny: "Qualsiasi",
        matchAll: "Tutte",
        automationCaptionAll: "Si avvia solo quando tutte le condizioni selezionate sono attive."
    )

    static let ja = StayAwakeAutomationStrings(
        automationCaption: "選択した条件のいずれかが満たされると開始します。",
        externalDisplayToggle: "外部ディスプレイ",
        externalDisplayActive: "外部ディスプレイ接続中は有効",
        powerToggle: "電源",
        powerActive: "電源に接続されている間は有効",
        powerDisconnectDelay: "電源を外してからの待機時間",
        waitingForPower: "電源の復帰を待機中…",
        runningAppsToggle: "アプリケーション",
        runningAppsActive: "選択したアプリの実行中は有効",
        runningAppsRemoveButton: "削除",
        runningAppsListCaption: "これらのアプリのいずれかが開いている間、スリープを防ぎます。",
        automationActive: "自動条件が満たされているため有効",
        matchAny: "いずれか",
        matchAll: "すべて",
        automationCaptionAll: "選択したすべての条件が満たされているときだけ開始します。"
    )

    static let ko = StayAwakeAutomationStrings(
        automationCaption: "선택한 조건 중 하나가 충족되면 시작합니다.",
        externalDisplayToggle: "외부 디스플레이",
        externalDisplayActive: "외부 디스플레이가 연결된 동안 활성화",
        powerToggle: "전원",
        powerActive: "전원에 연결된 동안 활성화",
        powerDisconnectDelay: "전원 분리 후 대기 시간",
        waitingForPower: "전원이 다시 연결되기를 기다리는 중…",
        runningAppsToggle: "앱",
        runningAppsActive: "선택한 앱이 실행 중일 때 활성화",
        runningAppsRemoveButton: "제거",
        runningAppsListCaption: "이 앱 중 하나라도 열려 있으면 절전 방지가 시작됩니다.",
        automationActive: "자동 조건이 충족되어 활성화",
        matchAny: "하나",
        matchAll: "모두",
        automationCaptionAll: "선택한 모든 조건이 충족될 때만 시작합니다."
    )

    static let zhHans = StayAwakeAutomationStrings(
        automationCaption: "任一所选条件满足时自动启动。",
        externalDisplayToggle: "外接显示器",
        externalDisplayActive: "外接显示器连接期间保持唤醒",
        powerToggle: "电源",
        powerActive: "连接电源期间保持唤醒",
        powerDisconnectDelay: "断开电源后的延迟",
        waitingForPower: "正在等待恢复供电…",
        runningAppsToggle: "应用",
        runningAppsActive: "所选应用运行期间保持唤醒",
        runningAppsRemoveButton: "移除",
        runningAppsListCaption: "只要这些应用中有任一在运行，就会保持唤醒。",
        automationActive: "因满足自动条件而保持唤醒",
        matchAny: "任一",
        matchAll: "所有",
        automationCaptionAll: "仅当所有选定条件都满足时才启动。"
    )

    static let zhTW = StayAwakeAutomationStrings(
        automationCaption: "任一所選條件符合時自動啟動。",
        externalDisplayToggle: "外接顯示器",
        externalDisplayActive: "外接顯示器連接期間保持喚醒",
        powerToggle: "電源",
        powerActive: "連接電源期間保持喚醒",
        powerDisconnectDelay: "拔除電源後的延遲",
        waitingForPower: "正在等待恢復供電…",
        runningAppsToggle: "應用程式",
        runningAppsActive: "所選應用程式執行期間保持喚醒",
        runningAppsRemoveButton: "移除",
        runningAppsListCaption: "只要這些應用程式中有任一正在執行，就會保持喚醒。",
        automationActive: "因符合自動條件而保持喚醒",
        matchAny: "任一",
        matchAll: "所有",
        automationCaptionAll: "僅當所有選定條件都符合時才啟動。"
    )

    static let zhHK = StayAwakeAutomationStrings(
        automationCaption: "任何所選條件符合時自動啟動。",
        externalDisplayToggle: "外置顯示器",
        externalDisplayActive: "外置顯示器連接期間保持喚醒",
        powerToggle: "電源",
        powerActive: "連接電源期間保持喚醒",
        powerDisconnectDelay: "拔除電源後的延遲",
        waitingForPower: "正在等候恢復供電…",
        runningAppsToggle: "應用程式",
        runningAppsActive: "所選應用程式執行期間保持喚醒",
        runningAppsRemoveButton: "移除",
        runningAppsListCaption: "只要這些應用程式中有任何一個正在執行，就會保持喚醒。",
        automationActive: "因符合自動條件而保持喚醒",
        matchAny: "任一",
        matchAll: "所有",
        automationCaptionAll: "只有當所有已選條件都符合時才啟動。"
    )
    static let uk = StayAwakeAutomationStrings(
        automationCaption: "Запускається, коли будь-яка обрана умова активна.",
        externalDisplayToggle: "Зовнішній дисплей",
        externalDisplayActive: "Активно при підключеному зовнішньому дисплеї",
        powerToggle: "Живлення",
        powerActive: "Активно при підключеному живленні",
        powerDisconnectDelay: "Затримка після відʼєднання живлення",
        waitingForPower: "Очікування відновлення живлення…",
        runningAppsToggle: "Програми",
        runningAppsActive: "Активно, поки запущена обрана програма",
        runningAppsRemoveButton: "Видалити",
        runningAppsListCaption: "Режим без сну вмикається, поки будь-яка з цих програм відкрита.",
        automationActive: "Активно, оскільки виконано автоматичну умову",
        matchAny: "Будь-яка",
        matchAll: "Усі",
        automationCaptionAll: "Запускається лише коли всі обрані умови активні."
    )
}
