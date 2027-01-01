// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchOpeningStrings {
    let opening: String
    let clickToOpen: String
    let hoverToOpen: String
    let hoverDelay: String
    let hoverDelayHint: String
    let closeDelay: String
    let closeDelayHint: String
    let defaultPage: String
    let openVisibleActivity: String
    let openVisibleActivityHint: String
}

extension FeatureStrings {
    static func notchOpening(_ language: AppLanguage) -> NotchOpeningStrings {
        switch language {
        case .enUS:
            return NotchOpeningStrings(
                opening: "Opening",
                clickToOpen: "Click to open",
                hoverToOpen: "Hover to open",
                hoverDelay: "Hover delay",
                hoverDelayHint: "Time before the island responds when you hover.",
                closeDelay: "Close delay",
                closeDelayHint: "Time before the island closes after you move away.",
                defaultPage: "Default page",
                openVisibleActivity: "Open live activity",
                openVisibleActivityHint: "Open a running activity instead of the default page.")
        case .ptBR:
            return NotchOpeningStrings(
                opening: "Abertura",
                clickToOpen: "Clique para abrir",
                hoverToOpen: "Passar o cursor para abrir",
                hoverDelay: "Atraso ao passar o cursor",
                hoverDelayHint: "Tempo até a Ilha Dinâmica responder ao passar o cursor.",
                closeDelay: "Atraso para fechar",
                closeDelayHint: "Tempo até a Ilha Dinâmica fechar após afastar o cursor.",
                defaultPage: "Página padrão",
                openVisibleActivity: "Abrir atividade ao vivo",
                openVisibleActivityHint: "Abrir uma atividade em execução em vez da página padrão.")
        case .es:
            return NotchOpeningStrings(
                opening: "Apertura",
                clickToOpen: "Hacer clic para abrir",
                hoverToOpen: "Pasar el cursor para abrir",
                hoverDelay: "Retardo al pasar el cursor",
                hoverDelayHint: "Tiempo hasta que Isla Dinámica responde al pasar el cursor.",
                closeDelay: "Retardo de cierre",
                closeDelayHint: "Tiempo hasta que Isla Dinámica se cierra al alejar el cursor.",
                defaultPage: "Página predeterminada",
                openVisibleActivity: "Abrir actividad en vivo",
                openVisibleActivityHint: "Abrir una actividad en ejecución en lugar de la página predeterminada.")
        case .sk:
            return NotchOpeningStrings(
                opening: "Otváranie",
                clickToOpen: "Kliknutím otvoriť",
                hoverToOpen: "Otvoriť prejdením",
                hoverDelay: "Oneskorenie prejdenia",
                hoverDelayHint: "Čas, kým ostrov zareaguje na kurzor.",
                closeDelay: "Oneskorenie zatvorenia",
                closeDelayHint: "Čas, kým sa ostrov zatvorí po odsunutí kurzora.",
                defaultPage: "Predvolená stránka",
                openVisibleActivity: "Otvoriť živú aktivitu",
                openVisibleActivityHint: "Otvoriť bežiacu aktivitu namiesto predvolenej stránky.")
        case .de:
            return NotchOpeningStrings(
                opening: "Öffnen",
                clickToOpen: "Zum Öffnen klicken",
                hoverToOpen: "Beim Zeigen öffnen",
                hoverDelay: "Zeigeverzögerung",
                hoverDelayHint: "Zeit, bis die Insel auf den Zeiger reagiert.",
                closeDelay: "Schließverzögerung",
                closeDelayHint: "Zeit, bis die Insel nach dem Wegbewegen schließt.",
                defaultPage: "Standardseite",
                openVisibleActivity: "Live-Aktivität öffnen",
                openVisibleActivityHint: "Eine aktive Aktivität statt der Standardseite öffnen.")
        case .fr:
            return NotchOpeningStrings(
                opening: "Ouverture",
                clickToOpen: "Cliquer pour ouvrir",
                hoverToOpen: "Survoler pour ouvrir",
                hoverDelay: "Délai de survol",
                hoverDelayHint: "Délai avant que l’îlot réagisse au survol.",
                closeDelay: "Délai de fermeture",
                closeDelayHint: "Délai avant que l’îlot se ferme après le départ du pointeur.",
                defaultPage: "Page par défaut",
                openVisibleActivity: "Ouvrir l’activité en direct",
                openVisibleActivityHint: "Ouvrir une activité en cours au lieu de la page par défaut.")
        case .it:
            return NotchOpeningStrings(
                opening: "Apertura",
                clickToOpen: "Fai clic per aprire",
                hoverToOpen: "Passa sopra per aprire",
                hoverDelay: "Ritardo passaggio",
                hoverDelayHint: "Tempo prima che l’isola risponda al passaggio del puntatore.",
                closeDelay: "Ritardo chiusura",
                closeDelayHint: "Tempo prima che l’isola si chiuda quando allontani il puntatore.",
                defaultPage: "Pagina predefinita",
                openVisibleActivity: "Apri attività dal vivo",
                openVisibleActivityHint: "Apri un’attività in esecuzione anziché la pagina predefinita.")
        case .ru:
            return NotchOpeningStrings(
                opening: "Открытие",
                clickToOpen: "Нажмите для открытия",
                hoverToOpen: "Наведите для открытия",
                hoverDelay: "Задержка наведения",
                hoverDelayHint: "Время до реакции острова при наведении указателя.",
                closeDelay: "Задержка закрытия",
                closeDelayHint: "Время до закрытия острова после отвода указателя.",
                defaultPage: "Страница по умолчанию",
                openVisibleActivity: "Открывать эфир активности",
                openVisibleActivityHint: "Открывать активный процесс вместо страницы по умолчанию.")
        case .tr:
            return NotchOpeningStrings(
                opening: "Açılma",
                clickToOpen: "Açmak için tıkla",
                hoverToOpen: "Açmak için üzerine gelin",
                hoverDelay: "Gecikme süresi",
                hoverDelayHint: "Üzerine geldiğinizde adanın yanıt vermesine kadar geçen süre.",
                closeDelay: "Kapanma gecikmesi",
                closeDelayHint: "Uzaklaştığınızda adanın kapanmasına kadar geçen süre.",
                defaultPage: "Varsayılan sayfa",
                openVisibleActivity: "Canlı etkinliği aç",
                openVisibleActivityHint: "Varsayılan sayfa yerine çalışan bir etkinliği aç.")
        case .ja:
            return NotchOpeningStrings(
                opening: "開き方",
                clickToOpen: "クリックして開く",
                hoverToOpen: "ポイントして開く",
                hoverDelay: "ポイント遅延",
                hoverDelayHint: "ポインタを合わせてから反応するまでの時間。",
                closeDelay: "閉じる遅延",
                closeDelayHint: "ポインタを離してから閉じるまでの時間。",
                defaultPage: "デフォルトのページ",
                openVisibleActivity: "ライブアクティビティを開く",
                openVisibleActivityHint: "デフォルトのページの代わりに実行中のアクティビティを開きます。")
        case .ko:
            return NotchOpeningStrings(
                opening: "열기",
                clickToOpen: "클릭하여 열기",
                hoverToOpen: "마우스를 올려 열기",
                hoverDelay: "지연 시간",
                hoverDelayHint: "포인터를 올린 후 아일랜드가 반응할 때까지의 시간입니다.",
                closeDelay: "닫기 지연 시간",
                closeDelayHint: "포인터를 옮긴 후 아일랜드가 닫힐 때까지의 시간입니다.",
                defaultPage: "기본 페이지",
                openVisibleActivity: "실시간 활동 열기",
                openVisibleActivityHint: "기본 페이지 대신 실행 중인 활동을 엽니다.")
        case .zhHans:
            return NotchOpeningStrings(
                opening: "打开方式",
                clickToOpen: "点击打开",
                hoverToOpen: "悬停打开",
                hoverDelay: "悬停延迟",
                hoverDelayHint: "悬停后灵动岛响应前的等待时间。",
                closeDelay: "关闭延迟",
                closeDelayHint: "移开指针后灵动岛关闭前的等待时间。",
                defaultPage: "默认页面",
                openVisibleActivity: "打开实时活动",
                openVisibleActivityHint: "打开正在运行的活动，而非默认页面。")
        case .zhTW, .zhHK:
            return NotchOpeningStrings(
                opening: "開啟方式",
                clickToOpen: "點按開啟",
                hoverToOpen: "停留開啟",
                hoverDelay: "停留延遲",
                hoverDelayHint: "游標停留後動態島回應前的等待時間。",
                closeDelay: "關閉延遲",
                closeDelayHint: "移開游標後動態島關閉前的等待時間。",
                defaultPage: "預設頁面",
                openVisibleActivity: "開啟即時動態",
                openVisibleActivityHint: "開啟正在執行的活動，而非預設頁面。")
        case .uk:
            return NotchOpeningStrings(
                opening: "Відкривання",
                clickToOpen: "Натиснути для відкриття",
                hoverToOpen: "Наведіть для відкриття",
                hoverDelay: "Затримка наведення",
                hoverDelayHint: "Час до реакції острова при наведенні вказівника.",
                closeDelay: "Затримка закриття",
                closeDelayHint: "Час до закриття острова після відведення вказівника.",
                defaultPage: "Сторінка за замовчуванням",
                openVisibleActivity: "Відкривати інтерактивну активність",
                openVisibleActivityHint: "Відкривати активний процес замість стандартної сторінки.")
        }
    }
}
