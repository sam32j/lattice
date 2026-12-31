// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchNotificationStrings {
    let title: String
    let description: String
    let privacy: String
    let waiting: String
    let open: String
    let dismiss: String
    let clearAll: String
    let unavailable: String
}

extension FeatureStrings {
    static func notchNotifications(_ language: AppLanguage) -> NotchNotificationStrings {
        switch language {
        case .enUS: return NotchNotificationStrings(
            title: "Notifications",
            description: "New system notifications in the Dynamic Island.",
            privacy: "Show new visible banners only. Messages stay in memory and are cleared when you lock this Mac or turn this off.",
            waiting: "Waiting for the system notification service",
            open: "Open",
            dismiss: "Dismiss",
            clearAll: "Clear All",
            unavailable: "This notification can no longer accept this action.")
        case .ptBR: return NotchNotificationStrings(
            title: "Notificações",
            description: "Novas notificações do sistema na Ilha Dinâmica.",
            privacy: "Mostre apenas os novos avisos visíveis. As mensagens ficam na memória e somem ao bloquear este Mac ou desligar o recurso.",
            waiting: "Aguardando as notificações do sistema",
            open: "Abrir",
            dismiss: "Dispensar",
            clearAll: "Limpar tudo",
            unavailable: "Esta notificação não aceita mais esta ação.")
        case .es: return NotchNotificationStrings(
            title: "Notificaciones",
            description: "Nuevas notificaciones del sistema en la Isla Dinámica.",
            privacy: "Muestra solo los avisos nuevos visibles. Los mensajes se guardan en memoria y se borran al bloquear este Mac o desactivar la función.",
            waiting: "Esperando las notificaciones del sistema",
            open: "Abrir",
            dismiss: "Descartar",
            clearAll: "Borrar todo",
            unavailable: "Esta notificación ya no admite esta acción.")
        case .sk: return NotchNotificationStrings(
            title: "Hlásenia",
            description: "Nové systémové hlásenia v Dynamickom ostrove.",
            privacy: "Zobrazuje iba nové viditeľné hlásenia. Správy zostávajú v pamäti a vymažú sa pri uzamknutí tohto Macu alebo pri vypnutí tejto funkcie.",
            waiting: "Čaká sa na systémovú službu hlásení",
            open: "Otvoriť",
            dismiss: "Zavrieť",
            clearAll: "Vymazať všetko",
            unavailable: "Toto hlásenie už túto akciu neumožňuje.")
        case .de: return NotchNotificationStrings(
            title: "Mitteilungen",
            description: "Neue Systemmitteilungen im Dynamic Island.",
            privacy: "Zeigt nur neue sichtbare Hinweise. Nachrichten bleiben im Arbeitsspeicher und werden beim Sperren oder Ausschalten gelöscht.",
            waiting: "Warten auf den Mitteilungsdienst des Systems",
            open: "Öffnen",
            dismiss: "Verwerfen",
            clearAll: "Alle löschen",
            unavailable: "Diese Mitteilung unterstützt diese Aktion nicht mehr.")
        case .fr: return NotchNotificationStrings(
            title: "Notifications",
            description: "Les nouvelles notifications système dans le Dynamic Island.",
            privacy: "Affiche uniquement les nouvelles alertes visibles. Les messages restent en mémoire et sont effacés au verrouillage ou à la désactivation.",
            waiting: "En attente du service de notifications système",
            open: "Ouvrir",
            dismiss: "Ignorer",
            clearAll: "Tout effacer",
            unavailable: "Cette notification ne permet plus cette action.")
        case .it: return NotchNotificationStrings(
            title: "Notifiche",
            description: "Nuove notifiche di sistema nel Dynamic Island.",
            privacy: "Mostra solo i nuovi avvisi visibili. I messaggi restano in memoria e vengono cancellati al blocco o alla disattivazione.",
            waiting: "In attesa del servizio notifiche di sistema",
            open: "Apri",
            dismiss: "Ignora",
            clearAll: "Cancella tutto",
            unavailable: "Questa notifica non consente più questa azione.")
        case .ru: return NotchNotificationStrings(
            title: "Уведомления",
            description: "Новые системные уведомления в вырезе экрана.",
            privacy: "Только новые видимые уведомления. Сообщения хранятся в памяти и удаляются при блокировке Mac или отключении функции.",
            waiting: "Ожидание службы системных уведомлений",
            open: "Открыть",
            dismiss: "Убрать",
            clearAll: "Очистить все",
            unavailable: "Это уведомление больше не поддерживает данное действие.")
        case .tr: return NotchNotificationStrings(
            title: "Bildirimler",
            description: "Yeni sistem bildirimleri çentikte.",
            privacy: "Yalnızca yeni ve görünür bildirimleri gösterir. Mesajlar bellekte kalır ve Mac kilitlendiğinde veya özellik kapatıldığında silinir.",
            waiting: "Sistem bildirim hizmeti bekleniyor",
            open: "Aç",
            dismiss: "Kapat",
            clearAll: "Tümünü temizle",
            unavailable: "Bu bildirim artık bu işlemi desteklemiyor.")
        case .ja: return NotchNotificationStrings(
            title: "通知",
            description: "新しいシステム通知をDynamic Islandに表示します。",
            privacy: "新しく表示された通知のみを表示します。メッセージはメモリ内に保持され、Macのロック時や機能をオフにしたときに消去されます。",
            waiting: "システムの通知サービスを待機中",
            open: "開く",
            dismiss: "閉じる",
            clearAll: "すべて消去",
            unavailable: "この通知では、この操作を実行できなくなりました。")
        case .ko: return NotchNotificationStrings(
            title: "알림",
            description: "새 시스템 알림을 Dynamic Island에서 확인하세요.",
            privacy: "새로 표시된 알림만 보여줍니다. 메시지는 메모리에 보관되며 Mac을 잠그거나 기능을 끄면 지워집니다.",
            waiting: "시스템 알림 서비스를 기다리는 중",
            open: "열기",
            dismiss: "닫기",
            clearAll: "모두 지우기",
            unavailable: "이 알림에서는 더 이상 이 동작을 사용할 수 없습니다.")
        case .zhHans: return NotchNotificationStrings(
            title: "通知",
            description: "在灵动岛中查看新的系统通知。",
            privacy: "仅显示新出现的通知。消息只保存在内存中，锁定此 Mac 或关闭功能时会清除。",
            waiting: "正在等待系统通知服务",
            open: "打开",
            dismiss: "忽略",
            clearAll: "全部清除",
            unavailable: "此通知已无法执行此操作。")
        case .zhTW: return NotchNotificationStrings(
            title: "通知",
            description: "在動態島中查看新的系統通知。",
            privacy: "只顯示新出現的通知。訊息僅保留在記憶體中，鎖定這部 Mac 或關閉功能時會清除。",
            waiting: "正在等待系統通知服務",
            open: "打開",
            dismiss: "關閉",
            clearAll: "全部清除",
            unavailable: "此通知已無法執行此操作。")
        case .zhHK: return NotchNotificationStrings(
            title: "通知",
            description: "在動態島中查看新的系統通知。",
            privacy: "只顯示新出現的通知。訊息只保留在記憶體中，鎖定此 Mac 或關閉功能時會清除。",
            waiting: "正在等候系統通知服務",
            open: "開啟",
            dismiss: "關閉",
            clearAll: "全部清除",
            unavailable: "此通知已無法執行此操作。")
        case .uk: return NotchNotificationStrings(
            title: "Сповіщення",
            description: "Нові системні сповіщення у Динамічному острові.",
            privacy: "Показує лише нові видимі банери. Повідомлення залишаються в пам’яті та очищаються, коли ви блокуєте цей Mac або вимикаєте цю функцію.",
            waiting: "Очікування на службу системних сповіщень",
            open: "Відкрити",
            dismiss: "Відхилити",
            clearAll: "Очистити все",
            unavailable: "Це сповіщення більше не підтримує цю дію.")
        }
    }
}
