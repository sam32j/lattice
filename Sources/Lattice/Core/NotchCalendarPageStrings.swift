// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The island's Calendar page: the day's agenda under the week strip.
struct NotchCalendarPageStrings: Equatable {
    /// The tag over the event under way.
    let now: String
    /// Joins an event's video call from its card.
    let join: String
    let joinHelp: String
    /// The month title over the week strip opens the grid, and over the grid returns.
    let showMonth: String
    let showWeek: String
    /// A day with nothing on it.
    let noEvents: String
}

extension FeatureStrings {
    static func notchCalendarPage(_ language: AppLanguage) -> NotchCalendarPageStrings {
        switch language {
        case .enUS: return NotchCalendarPageStrings(
            now: "Now", join: "Join", joinHelp: "Join the video call",
            showMonth: "Show month", showWeek: "Back to week",
            noEvents: "No events scheduled")
        case .ptBR: return NotchCalendarPageStrings(
            now: "Agora", join: "Entrar", joinHelp: "Entrar na videochamada",
            showMonth: "Mostrar mês", showWeek: "Voltar à semana",
            noEvents: "Nenhum evento agendado")
        case .tr: return NotchCalendarPageStrings(
            now: "Şimdi", join: "Katıl", joinHelp: "Görüntülü görüşmeye katıl",
            showMonth: "Ayı göster", showWeek: "Haftaya dön",
            noEvents: "Planlanmış etkinlik yok")
        case .ru: return NotchCalendarPageStrings(
            now: "Сейчас", join: "Войти", joinHelp: "Подключиться к видеозвонку",
            showMonth: "Показать месяц", showWeek: "Назад к неделе",
            noEvents: "Нет запланированных событий")
        case .es: return NotchCalendarPageStrings(
            now: "Ahora", join: "Unirse", joinHelp: "Unirse a la videollamada",
            showMonth: "Mostrar mes", showWeek: "Volver a la semana",
            noEvents: "No hay eventos programados")
        case .sk: return NotchCalendarPageStrings(
            now: "Teraz", join: "Pripojiť sa", joinHelp: "Pripojiť sa k videohovoru",
            showMonth: "Zobraziť mesiac", showWeek: "Späť na týždeň",
            noEvents: "Žiadne naplánované udalosti")
        case .de: return NotchCalendarPageStrings(
            now: "Jetzt", join: "Beitreten", joinHelp: "Dem Videoanruf beitreten",
            showMonth: "Monat anzeigen", showWeek: "Zurück zur Woche",
            noEvents: "Keine Termine geplant")
        case .fr: return NotchCalendarPageStrings(
            now: "En cours", join: "Rejoindre", joinHelp: "Rejoindre l’appel vidéo",
            showMonth: "Afficher le mois", showWeek: "Revenir à la semaine",
            noEvents: "Aucun événement prévu")
        case .it: return NotchCalendarPageStrings(
            now: "Ora", join: "Partecipa", joinHelp: "Partecipa alla videochiamata",
            showMonth: "Mostra mese", showWeek: "Torna alla settimana",
            noEvents: "Nessun evento in programma")
        case .ja: return NotchCalendarPageStrings(
            now: "進行中", join: "参加", joinHelp: "ビデオ通話に参加",
            showMonth: "月を表示", showWeek: "週に戻る",
            noEvents: "予定はありません")
        case .ko: return NotchCalendarPageStrings(
            now: "진행 중", join: "참여", joinHelp: "화상 통화 참여",
            showMonth: "월 보기", showWeek: "주로 돌아가기",
            noEvents: "예정된 일정 없음")
        case .uk: return NotchCalendarPageStrings(
            now: "Зараз", join: "Приєднатися", joinHelp: "Приєднатися до відеодзвінка",
            showMonth: "Показати місяць", showWeek: "Назад до тижня",
            noEvents: "Немає запланованих подій")
        case .zhHans: return NotchCalendarPageStrings(
            now: "进行中", join: "加入", joinHelp: "加入视频通话",
            showMonth: "显示月份", showWeek: "返回周视图",
            noEvents: "没有日程安排")
        case .zhTW: return NotchCalendarPageStrings(
            now: "進行中", join: "加入", joinHelp: "加入視訊通話",
            showMonth: "顯示月份", showWeek: "返回週視圖",
            noEvents: "沒有排定的行程")
        case .zhHK: return NotchCalendarPageStrings(
            now: "進行中", join: "加入", joinHelp: "加入視像通話",
            showMonth: "顯示月份", showWeek: "返回週視圖",
            noEvents: "沒有已安排的行程")
        }
    }
}
