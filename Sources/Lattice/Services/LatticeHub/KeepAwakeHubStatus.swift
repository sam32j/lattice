// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Shared spoken status, independent of live services so every state can be verified.
enum KeepAwakeHubStatus {
    private static let formatterLock = NSLock()
    private static let endDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        return f
    }()
    private static let durationFormatter: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute]
        f.unitsStyle = .full
        return f
    }()

    static func text(active: Bool, failed: Bool, paused: Bool, end: Date?, sessionMinutes: Int?,
                     now: Date, language: AppLanguage, calendar: Calendar = .current) -> String {
        let text = FeatureStrings.keepAwakeHub(language)
        let strings = Strings.localized(language)
        let locale = language.formattingLocale()
        if failed { return text.updateFailed }
        if paused { return text.paused }
        guard active else { return text.off }
        guard let end else { return strings.keepAwakeUntilDisabled }
        if sessionMinutes == nil {
            let dateStyle: DateFormatter.Style = calendar.isDate(end, inSameDayAs: now) ? .none : .medium
            let formatted: String = formatterLock.withLock {
                if endDateFormatter.locale != locale { endDateFormatter.locale = locale }
                if endDateFormatter.calendar != calendar { endDateFormatter.calendar = calendar }
                if endDateFormatter.timeZone != calendar.timeZone { endDateFormatter.timeZone = calendar.timeZone }
                if endDateFormatter.dateStyle != dateStyle { endDateFormatter.dateStyle = dateStyle }
                return endDateFormatter.string(from: end)
            }
            return String(format: text.onUntil, formatted)
        }
        var localizedCalendar = calendar
        localizedCalendar.locale = locale
        let duration = max(60, ceil(end.timeIntervalSince(now) / 60) * 60)
        let formatted: String = formatterLock.withLock {
            if durationFormatter.calendar != localizedCalendar {
                durationFormatter.calendar = localizedCalendar
            }
            return durationFormatter.string(from: duration) ?? ""
        }
        return "\(strings.keepAwakeEndsIn) \(formatted)"
    }
}
