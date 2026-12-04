// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// The Agents settings page: its Dashboard row, Providers card, widget list
/// and Privacy sheet.
struct AgentsSettingsStrings {
    let dashboard: String
    let widgetsFormat: String
    let dashboardTitle: String
    let privacy: String
    let manage: String
    let localSessions: String
    let oneAccount: String
    let accountsFormat: String
    let limitFocusCaption: String
    let privacyLogs: String
    let privacyLimits: String
    let privacyValue: String
    let finishAlertTitle: String
    let anyTask: String
    let longerThanFormat: String

    func widgets(shown: Int, of total: Int) -> String { String(format: widgetsFormat, shown, total) }
    func longerThan(_ duration: String) -> String { String(format: longerThanFormat, duration) }
    func accounts(_ count: Int) -> String { count == 1 ? oneAccount : String(format: accountsFormat, count) }
}

extension FeatureStrings {
    static func agentsSettings(_ language: AppLanguage) -> AgentsSettingsStrings {
        switch language {
        case .enUS: return AgentsSettingsStrings(
            dashboard: "Dashboard",
            widgetsFormat: "%1$d of %2$d widgets",
            dashboardTitle: "Agents Dashboard",
            privacy: "Privacy",
            manage: "Manage…",
            localSessions: "Local sessions",
            oneAccount: "1 account",
            accountsFormat: "%d accounts",
            limitFocusCaption: "Which usage the island shows",
            privacyLogs: "Lattice reads session logs on this Mac. Prompts, replies, and files are never kept or uploaded.",
            privacyLimits: "Plan usage comes from each provider’s app or command-line sign-in. Lattice never sees your passwords or tokens.",
            privacyValue: "API value is estimated on this Mac from the model price list.",
            finishAlertTitle: "Alert when a task finishes",
            anyTask: "Always",
            longerThanFormat: "If longer than %@")
        case .ptBR: return AgentsSettingsStrings(
            dashboard: "Painel",
            widgetsFormat: "%1$d de %2$d widgets",
            dashboardTitle: "Painel de agentes",
            privacy: "Privacidade",
            manage: "Gerenciar…",
            localSessions: "Sessões locais",
            oneAccount: "1 conta",
            accountsFormat: "%d contas",
            limitFocusCaption: "Qual uso a ilha mostra",
            privacyLogs: "O Lattice lê os registros de sessão neste Mac. Prompts, respostas e arquivos nunca são guardados nem enviados.",
            privacyLimits: "O uso do plano vem do app de cada provedor ou do login na linha de comando. O Lattice nunca vê suas senhas ou tokens.",
            privacyValue: "O valor de API é estimado neste Mac a partir da lista de preços dos modelos.",
            finishAlertTitle: "Avisar quando uma tarefa terminar",
            anyTask: "Sempre",
            longerThanFormat: "Se durar mais de %@")
        case .tr: return AgentsSettingsStrings(
            dashboard: "Pano",
            widgetsFormat: "%1$d/%2$d widget",
            dashboardTitle: "Ajan panosu",
            privacy: "Gizlilik",
            manage: "Yönet…",
            localSessions: "Yerel oturumlar",
            oneAccount: "1 hesap",
            accountsFormat: "%d hesap",
            limitFocusCaption: "Adanın gösterdiği kullanım",
            privacyLogs: "Lattice bu Mac’teki oturum kayıtlarını okur. İstemler, yanıtlar ve dosyalar asla saklanmaz veya yüklenmez.",
            privacyLimits: "Plan kullanımı her sağlayıcının uygulamasından veya komut satırı oturumundan gelir. Lattice parolalarınızı veya belirteçlerinizi asla görmez.",
            privacyValue: "API değeri, model fiyat listesinden bu Mac’te tahmin edilir.",
            finishAlertTitle: "Görev bitince uyar",
            anyTask: "Her zaman",
            longerThanFormat: "%@ üzerindeyse")
        case .ru: return AgentsSettingsStrings(
            dashboard: "Панель",
            widgetsFormat: "Виджетов: %1$d из %2$d",
            dashboardTitle: "Панель агентов",
            privacy: "Конфиденциальность",
            manage: "Настроить…",
            localSessions: "Локальные сеансы",
            oneAccount: "1 аккаунт",
            accountsFormat: "Аккаунтов: %d",
            limitFocusCaption: "Какое использование показывает остров",
            privacyLogs: "Lattice читает журналы сеансов на этом Mac. Запросы, ответы и файлы не сохраняются и не отправляются.",
            privacyLimits: "Использование тарифа берётся из приложения каждого провайдера или входа в командной строке. Lattice не видит ваши пароли и токены.",
            privacyValue: "Стоимость API оценивается на этом Mac по прайс-листу моделей.",
            finishAlertTitle: "Сообщать о завершении задачи",
            anyTask: "Всегда",
            longerThanFormat: "Если дольше %@")
        case .es: return AgentsSettingsStrings(
            dashboard: "Panel",
            widgetsFormat: "%1$d de %2$d widgets",
            dashboardTitle: "Panel de agentes",
            privacy: "Privacidad",
            manage: "Gestionar…",
            localSessions: "Sesiones locales",
            oneAccount: "1 cuenta",
            accountsFormat: "%d cuentas",
            limitFocusCaption: "Qué uso muestra la isla",
            privacyLogs: "Lattice lee los registros de sesión de este Mac. Las instrucciones, respuestas y archivos nunca se guardan ni se suben.",
            privacyLimits: "El uso del plan procede de la app de cada proveedor o del inicio de sesión en la línea de comandos. Lattice nunca ve sus contraseñas ni tokens.",
            privacyValue: "El valor de API se estima en este Mac con la lista de precios de los modelos.",
            finishAlertTitle: "Avisar cuando termine una tarea",
            anyTask: "Siempre",
            longerThanFormat: "Si dura más de %@")
        case .sk: return AgentsSettingsStrings(
            dashboard: "Panel",
            widgetsFormat: "Widgety: %1$d z %2$d",
            dashboardTitle: "Panel agentov",
            privacy: "Súkromie",
            manage: "Spravovať…",
            localSessions: "Miestne relácie",
            oneAccount: "1 účet",
            accountsFormat: "Účty: %d",
            limitFocusCaption: "Ktoré využitie ostrov zobrazuje",
            privacyLogs: "Lattice číta denníky relácií na tomto Macu. Prompty, odpovede ani súbory sa nikdy neuchovávajú ani neodosielajú.",
            privacyLimits: "Využitie plánu pochádza z aplikácie každého poskytovateľa alebo z prihlásenia v príkazovom riadku. Lattice nikdy nevidí vaše heslá ani tokeny.",
            privacyValue: "Hodnota API sa odhaduje na tomto Macu podľa cenníka modelov.",
            finishAlertTitle: "Upozorniť na dokončenie úlohy",
            anyTask: "Vždy",
            longerThanFormat: "Ak trvá dlhšie ako %@")
        case .de: return AgentsSettingsStrings(
            dashboard: "Dashboard",
            widgetsFormat: "%1$d von %2$d Widgets",
            dashboardTitle: "Agenten-Dashboard",
            privacy: "Datenschutz",
            manage: "Verwalten…",
            localSessions: "Lokale Sitzungen",
            oneAccount: "1 Konto",
            accountsFormat: "%d Konten",
            limitFocusCaption: "Welche Nutzung die Insel zeigt",
            privacyLogs: "Lattice liest Sitzungsprotokolle auf diesem Mac. Prompts, Antworten und Dateien werden nie gespeichert oder hochgeladen.",
            privacyLimits: "Die Plannutzung stammt aus der App des jeweiligen Anbieters oder der Anmeldung in der Befehlszeile. Lattice sieht nie Ihre Passwörter oder Tokens.",
            privacyValue: "Der API-Wert wird auf diesem Mac anhand der Modellpreisliste geschätzt.",
            finishAlertTitle: "Melden, wenn eine Aufgabe fertig ist",
            anyTask: "Immer",
            longerThanFormat: "Wenn länger als %@")
        case .fr: return AgentsSettingsStrings(
            dashboard: "Tableau de bord",
            widgetsFormat: "%1$d widgets sur %2$d",
            dashboardTitle: "Tableau de bord des agents",
            privacy: "Confidentialité",
            manage: "Gérer…",
            localSessions: "Sessions locales",
            oneAccount: "1 compte",
            accountsFormat: "%d comptes",
            limitFocusCaption: "Utilisation affichée par l’île",
            privacyLogs: "Lattice lit les journaux de session de ce Mac. Les requêtes, réponses et fichiers ne sont jamais conservés ni envoyés.",
            privacyLimits: "L’utilisation du forfait provient de l’app de chaque fournisseur ou de la connexion en ligne de commande. Lattice ne voit jamais vos mots de passe ni vos jetons.",
            privacyValue: "La valeur API est estimée sur ce Mac à partir de la liste de prix des modèles.",
            finishAlertTitle: "Alerter à la fin d’une tâche",
            anyTask: "Toujours",
            longerThanFormat: "Si plus de %@")
        case .it: return AgentsSettingsStrings(
            dashboard: "Dashboard",
            widgetsFormat: "%1$d di %2$d widget",
            dashboardTitle: "Dashboard degli agenti",
            privacy: "Privacy",
            manage: "Gestisci…",
            localSessions: "Sessioni locali",
            oneAccount: "1 account",
            accountsFormat: "%d account",
            limitFocusCaption: "Quale utilizzo mostra l’isola",
            privacyLogs: "Lattice legge i log delle sessioni su questo Mac. Prompt, risposte e file non vengono mai conservati né caricati.",
            privacyLimits: "L’utilizzo del piano proviene dall’app di ciascun fornitore o dall’accesso da riga di comando. Lattice non vede mai le sue password o i token.",
            privacyValue: "Il valore API è stimato su questo Mac dal listino prezzi dei modelli.",
            finishAlertTitle: "Avvisa quando un’attività finisce",
            anyTask: "Sempre",
            longerThanFormat: "Se dura più di %@")
        case .ja: return AgentsSettingsStrings(
            dashboard: "ダッシュボード",
            widgetsFormat: "%2$d個中%1$d個のウィジェット",
            dashboardTitle: "エージェントのダッシュボード",
            privacy: "プライバシー",
            manage: "管理…",
            localSessions: "ローカルセッション",
            oneAccount: "1件のアカウント",
            accountsFormat: "%d件のアカウント",
            limitFocusCaption: "アイランドに表示する使用状況",
            privacyLogs: "LatticeはこのMacのセッションログを読み取ります。プロンプト、応答、ファイルを保持したりアップロードしたりすることはありません。",
            privacyLimits: "プランの使用状況は各プロバイダのアプリまたはコマンドラインのログインから取得します。Latticeがパスワードやトークンを見ることはありません。",
            privacyValue: "APIの価値は、モデルの価格表をもとにこのMac上で推定します。",
            finishAlertTitle: "タスク完了時に通知",
            anyTask: "常に",
            longerThanFormat: "%@以上の場合")
        case .ko: return AgentsSettingsStrings(
            dashboard: "대시보드",
            widgetsFormat: "위젯 %2$d개 중 %1$d개",
            dashboardTitle: "에이전트 대시보드",
            privacy: "개인정보 보호",
            manage: "관리…",
            localSessions: "로컬 세션",
            oneAccount: "계정 1개",
            accountsFormat: "계정 %d개",
            limitFocusCaption: "아일랜드에 표시할 사용량",
            privacyLogs: "Lattice는 이 Mac의 세션 로그를 읽습니다. 프롬프트, 응답, 파일은 보관하거나 업로드하지 않습니다.",
            privacyLimits: "요금제 사용량은 각 제공업체의 앱이나 명령줄 로그인에서 가져옵니다. Lattice는 암호나 토큰을 볼 수 없습니다.",
            privacyValue: "API 가치는 모델 가격표를 바탕으로 이 Mac에서 추정합니다.",
            finishAlertTitle: "작업이 끝나면 알림",
            anyTask: "항상",
            longerThanFormat: "%@ 이상일 때")
        case .uk: return AgentsSettingsStrings(
            dashboard: "Панель",
            widgetsFormat: "Віджетів: %1$d з %2$d",
            dashboardTitle: "Панель агентів",
            privacy: "Конфіденційність",
            manage: "Керувати…",
            localSessions: "Локальні сеанси",
            oneAccount: "1 обліковий запис",
            accountsFormat: "Облікових записів: %d",
            limitFocusCaption: "Яке використання показує острів",
            privacyLogs: "Lattice читає журнали сеансів на цьому Mac. Запити, відповіді й файли ніколи не зберігаються й не надсилаються.",
            privacyLimits: "Використання тарифу береться з програми кожного постачальника або входу в командному рядку. Lattice ніколи не бачить ваших паролів і токенів.",
            privacyValue: "Вартість API оцінюється на цьому Mac за прайс-листом моделей.",
            finishAlertTitle: "Повідомляти про завершення завдання",
            anyTask: "Завжди",
            longerThanFormat: "Якщо довше %@")
        case .zhHans: return AgentsSettingsStrings(
            dashboard: "仪表盘",
            widgetsFormat: "已显示 %1$d/%2$d 个小组件",
            dashboardTitle: "智能体仪表盘",
            privacy: "隐私",
            manage: "管理…",
            localSessions: "本地会话",
            oneAccount: "1 个账户",
            accountsFormat: "%d 个账户",
            limitFocusCaption: "灵动岛显示的用量",
            privacyLogs: "Lattice 读取这台 Mac 上的会话日志。提示、回复和文件不会被保存或上传。",
            privacyLimits: "套餐用量来自各服务商的应用或命令行登录。Lattice 不会看到你的密码或令牌。",
            privacyValue: "API 价值根据模型价目表在这台 Mac 上估算。",
            finishAlertTitle: "任务完成时提醒",
            anyTask: "总是",
            longerThanFormat: "超过 %@ 时")
        case .zhTW: return AgentsSettingsStrings(
            dashboard: "儀表板",
            widgetsFormat: "已顯示 %1$d/%2$d 個小工具",
            dashboardTitle: "代理程式儀表板",
            privacy: "隱私權",
            manage: "管理…",
            localSessions: "本機工作階段",
            oneAccount: "1 個帳號",
            accountsFormat: "%d 個帳號",
            limitFocusCaption: "動態島顯示的用量",
            privacyLogs: "Lattice 讀取這部 Mac 上的工作階段記錄。提示、回覆與檔案不會被保存或上傳。",
            privacyLimits: "方案用量來自各服務商的應用程式或命令列登入。Lattice 不會看到你的密碼或權杖。",
            privacyValue: "API 價值根據模型價目表在這部 Mac 上估算。",
            finishAlertTitle: "任務完成時提醒",
            anyTask: "總是",
            longerThanFormat: "超過 %@ 時")
        case .zhHK: return AgentsSettingsStrings(
            dashboard: "儀表板",
            widgetsFormat: "已顯示 %1$d/%2$d 個小工具",
            dashboardTitle: "代理程式儀表板",
            privacy: "私隱",
            manage: "管理…",
            localSessions: "本機工作階段",
            oneAccount: "1 個帳戶",
            accountsFormat: "%d 個帳戶",
            limitFocusCaption: "動態島顯示的用量",
            privacyLogs: "Lattice 讀取這部 Mac 上的工作階段記錄。提示、回覆與檔案不會被保存或上載。",
            privacyLimits: "計劃用量來自各服務供應商的應用程式或命令列登入。Lattice 不會看到你的密碼或權杖。",
            privacyValue: "API 價值根據模型價目表在這部 Mac 上估算。",
            finishAlertTitle: "任務完成時提示",
            anyTask: "總是",
            longerThanFormat: "超過 %@ 時")
        }
    }
}
