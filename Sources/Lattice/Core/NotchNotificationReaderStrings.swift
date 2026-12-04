// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The island's Notifications page read one message at a time: the unread
/// feed, and the Archived view the read ones move to.
struct NotchNotificationReaderStrings {
    let inbox: String
    let archive: String
    let switchView: String
    let markUnread: String
    let showMore: String
    let showLess: String
    let archiveAndNext: String
    let positionFormat: String   // + position, + count
    let caughtUp: String
    /// The page with no message at all.
    let noRecent: String
    let archiveEmpty: String
    let restore: String
    /// The rail of dots beside the feed, read out as a slider.
    let scrub: String
    /// The inbox menu's way to move every message to Archived at once.
    let markAllRead: String
    /// Asked before Archived is emptied.
    let clearArchivedTitle: String
    let clearArchivedMessage: String
}

extension FeatureStrings {
    static func notchNotificationReader(_ language: AppLanguage) -> NotchNotificationReaderStrings {
        switch language {
        case .enUS: return NotchNotificationReaderStrings(
            inbox: "Inbox", archive: "Archived", switchView: "Switch view", markUnread: "Mark unread",
            showMore: "Show more", showLess: "Show less", archiveAndNext: "Archive and go to next",
            positionFormat: "%1$d of %2$d", caughtUp: "You’re all caught up",
            noRecent: "No recent notifications",
            archiveEmpty: "Messages you’ve read will appear here.", restore: "Restore",
            scrub: "Scrub notifications",
            markAllRead: "Mark All as Read", clearArchivedTitle: "Clear archived notifications?",
            clearArchivedMessage: "Every notification you’ve read will be removed from the island. This can’t be undone.")
        case .ptBR: return NotchNotificationReaderStrings(
            inbox: "Entrada", archive: "Arquivadas", switchView: "Trocar visualização", markUnread: "Marcar como não lida",
            showMore: "Mostrar mais", showLess: "Mostrar menos", archiveAndNext: "Arquivar e ir para a próxima",
            positionFormat: "%1$d de %2$d", caughtUp: "Tudo lido por aqui",
            noRecent: "Nenhuma notificação recente",
            archiveEmpty: "As mensagens que você leu aparecerão aqui.", restore: "Restaurar",
            scrub: "Percorrer notificações",
            markAllRead: "Marcar todas como lidas", clearArchivedTitle: "Limpar notificações arquivadas?",
            clearArchivedMessage: "Todas as notificações lidas serão removidas da ilha. Não é possível desfazer.")
        case .tr: return NotchNotificationReaderStrings(
            inbox: "Gelen", archive: "Arşivlenenler", switchView: "Görünümü değiştir", markUnread: "Okunmadı yap",
            showMore: "Daha fazla", showLess: "Daha az", archiveAndNext: "Arşivle ve sonrakine geç",
            positionFormat: "%1$d / %2$d", caughtUp: "Hepsini okudun",
            noRecent: "Yeni bildirim yok",
            archiveEmpty: "Okuduğun mesajlar burada görünür.", restore: "Geri Yükle",
            scrub: "Bildirimlerde gezin",
            markAllRead: "Tümünü okundu yap", clearArchivedTitle: "Arşivlenen bildirimler temizlensin mi?",
            clearArchivedMessage: "Okuduğun tüm bildirimler adadan kaldırılacak. Bu işlem geri alınamaz.")
        case .ru: return NotchNotificationReaderStrings(
            inbox: "Входящие", archive: "Архивные", switchView: "Сменить вид", markUnread: "Отметить непрочитанным",
            showMore: "Показать больше", showLess: "Показать меньше", archiveAndNext: "В архив и к следующему",
            positionFormat: "%1$d из %2$d", caughtUp: "Всё прочитано",
            noRecent: "Нет недавних уведомлений",
            archiveEmpty: "Здесь появятся прочитанные сообщения.", restore: "Вернуть",
            scrub: "Прокрутка уведомлений",
            markAllRead: "Прочитать все", clearArchivedTitle: "Очистить архивные уведомления?",
            clearArchivedMessage: "Все прочитанные уведомления будут удалены с острова. Это действие нельзя отменить.")
        case .es: return NotchNotificationReaderStrings(
            inbox: "Entrada", archive: "Archivadas", switchView: "Cambiar vista", markUnread: "Marcar como no leída",
            showMore: "Mostrar más", showLess: "Mostrar menos", archiveAndNext: "Archivar e ir a la siguiente",
            positionFormat: "%1$d de %2$d", caughtUp: "Lo has leído todo",
            noRecent: "No hay notificaciones recientes",
            archiveEmpty: "Aquí aparecerán los mensajes que hayas leído.", restore: "Restaurar",
            scrub: "Recorrer notificaciones",
            markAllRead: "Marcar todas como leídas", clearArchivedTitle: "¿Borrar las notificaciones archivadas?",
            clearArchivedMessage: "Todas las notificaciones leídas se eliminarán de la isla. No se puede deshacer.")
        case .sk: return NotchNotificationReaderStrings(
            inbox: "Doručené", archive: "Archivované", switchView: "Prepnúť zobrazenie", markUnread: "Označiť ako neprečítané",
            showMore: "Zobraziť viac", showLess: "Zobraziť menej", archiveAndNext: "Archivovať a prejsť na ďalšie",
            positionFormat: "%1$d z %2$d", caughtUp: "Všetko prečítané",
            noRecent: "Žiadne nedávne hlásenia",
            archiveEmpty: "Tu sa zobrazia prečítané správy.", restore: "Obnoviť",
            scrub: "Prechádzať hlásenia",
            markAllRead: "Označiť všetko ako prečítané", clearArchivedTitle: "Vymazať archivované hlásenia?",
            clearArchivedMessage: "Všetky prečítané hlásenia sa z ostrova odstránia. Túto akciu nie je možné vrátiť.")
        case .de: return NotchNotificationReaderStrings(
            inbox: "Eingang", archive: "Archiviert", switchView: "Ansicht wechseln", markUnread: "Als ungelesen markieren",
            showMore: "Mehr anzeigen", showLess: "Weniger anzeigen", archiveAndNext: "Archivieren und weiter",
            positionFormat: "%1$d von %2$d", caughtUp: "Alles gelesen",
            noRecent: "Keine neuen Mitteilungen",
            archiveEmpty: "Hier erscheinen Mitteilungen, die du gelesen hast.", restore: "Wiederherstellen",
            scrub: "Mitteilungen durchblättern",
            markAllRead: "Alle als gelesen markieren", clearArchivedTitle: "Archivierte Mitteilungen löschen?",
            clearArchivedMessage: "Alle gelesenen Mitteilungen werden von der Insel entfernt. Dies kann nicht widerrufen werden.")
        case .fr: return NotchNotificationReaderStrings(
            inbox: "Réception", archive: "Archivées", switchView: "Changer de vue", markUnread: "Marquer comme non lue",
            showMore: "Afficher plus", showLess: "Afficher moins", archiveAndNext: "Archiver et passer à la suivante",
            positionFormat: "%1$d sur %2$d", caughtUp: "Tout est lu",
            noRecent: "Aucune notification récente",
            archiveEmpty: "Les messages que vous avez lus apparaîtront ici.", restore: "Restaurer",
            scrub: "Parcourir les notifications",
            markAllRead: "Tout marquer comme lu", clearArchivedTitle: "Effacer les notifications archivées ?",
            clearArchivedMessage: "Toutes les notifications lues seront retirées de l’île. Cette action est irréversible.")
        case .it: return NotchNotificationReaderStrings(
            inbox: "In arrivo", archive: "Archiviate", switchView: "Cambia vista", markUnread: "Segna come non letta",
            showMore: "Mostra altro", showLess: "Mostra meno", archiveAndNext: "Archivia e vai alla successiva",
            positionFormat: "%1$d di %2$d", caughtUp: "Hai letto tutto",
            noRecent: "Nessuna notifica recente",
            archiveEmpty: "Qui appariranno i messaggi che hai letto.", restore: "Ripristina",
            scrub: "Scorri le notifiche",
            markAllRead: "Segna tutte come lette", clearArchivedTitle: "Cancellare le notifiche archiviate?",
            clearArchivedMessage: "Tutte le notifiche lette verranno rimosse dall’isola. L’operazione non può essere annullata.")
        case .ja: return NotchNotificationReaderStrings(
            inbox: "受信", archive: "アーカイブ済み", switchView: "表示を切り替える", markUnread: "未読にする",
            showMore: "続きを表示", showLess: "折りたたむ", archiveAndNext: "アーカイブして次へ",
            positionFormat: "%1$d / %2$d", caughtUp: "すべて既読です",
            noRecent: "最近の通知はありません",
            archiveEmpty: "読んだメッセージはここに表示されます。", restore: "戻す",
            scrub: "通知をスクラブ",
            markAllRead: "すべて既読にする", clearArchivedTitle: "アーカイブ済みの通知を消去しますか？",
            clearArchivedMessage: "既読の通知はすべてアイランドから削除されます。この操作は取り消せません。")
        case .ko: return NotchNotificationReaderStrings(
            inbox: "받은 알림", archive: "보관됨", switchView: "보기 전환", markUnread: "읽지 않음으로 표시",
            showMore: "더 보기", showLess: "간단히 보기", archiveAndNext: "보관하고 다음으로",
            positionFormat: "%1$d / %2$d", caughtUp: "모두 읽었습니다",
            noRecent: "최근 알림 없음",
            archiveEmpty: "읽은 메시지가 여기에 표시됩니다.", restore: "복원",
            scrub: "알림 훑어보기",
            markAllRead: "모두 읽음으로 표시", clearArchivedTitle: "보관된 알림을 지우시겠습니까?",
            clearArchivedMessage: "읽은 알림이 모두 아일랜드에서 삭제됩니다. 이 작업은 되돌릴 수 없습니다.")
        case .uk: return NotchNotificationReaderStrings(
            inbox: "Вхідні", archive: "Архівні", switchView: "Змінити вигляд", markUnread: "Позначити непрочитаним",
            showMore: "Показати більше", showLess: "Показати менше", archiveAndNext: "В архів і до наступного",
            positionFormat: "%1$d з %2$d", caughtUp: "Усе прочитано",
            noRecent: "Немає нещодавніх сповіщень",
            archiveEmpty: "Тут з’являться прочитані повідомлення.", restore: "Повернути",
            scrub: "Прокручування сповіщень",
            markAllRead: "Позначити всі як прочитані", clearArchivedTitle: "Очистити архівні сповіщення?",
            clearArchivedMessage: "Усі прочитані сповіщення буде видалено з острова. Цю дію не можна скасувати.")
        case .zhHans: return NotchNotificationReaderStrings(
            inbox: "收件", archive: "已归档", switchView: "切换视图", markUnread: "标为未读",
            showMore: "显示更多", showLess: "收起", archiveAndNext: "归档并转到下一条",
            positionFormat: "第 %1$d 条，共 %2$d 条", caughtUp: "全部已读",
            noRecent: "没有最近的通知",
            archiveEmpty: "你读过的消息会显示在这里。", restore: "恢复",
            scrub: "快速浏览通知",
            markAllRead: "全部标为已读", clearArchivedTitle: "清除已归档的通知？",
            clearArchivedMessage: "所有已读通知都将从灵动岛中移除。此操作无法撤销。")
        case .zhTW: return NotchNotificationReaderStrings(
            inbox: "收件", archive: "已封存", switchView: "切換顯示方式", markUnread: "標示為未讀",
            showMore: "顯示更多", showLess: "收合", archiveAndNext: "封存並前往下一則",
            positionFormat: "第 %1$d 則，共 %2$d 則", caughtUp: "全部已讀",
            noRecent: "沒有最近的通知",
            archiveEmpty: "你讀過的訊息會顯示在這裡。", restore: "復原",
            scrub: "快速瀏覽通知",
            markAllRead: "全部標示為已讀", clearArchivedTitle: "清除已封存的通知？",
            clearArchivedMessage: "所有已讀通知都會從動態島中移除。此動作無法還原。")
        case .zhHK: return NotchNotificationReaderStrings(
            inbox: "收件", archive: "已封存", switchView: "切換顯示方式", markUnread: "標示為未讀",
            showMore: "顯示更多", showLess: "收合", archiveAndNext: "封存並前往下一則",
            positionFormat: "第 %1$d 則，共 %2$d 則", caughtUp: "全部已讀",
            noRecent: "沒有最近的通知",
            archiveEmpty: "你讀過的訊息會在這裡顯示。", restore: "還原",
            scrub: "快速瀏覽通知",
            markAllRead: "全部標示為已讀", clearArchivedTitle: "清除已封存的通知？",
            clearArchivedMessage: "所有已讀通知都會從動態島中移除。此動作無法復原。")
        }
    }
}
