import SwiftUI
import EventKit

extension NotchSettings {
    private static let calendarCountdownOptions = [5, 10, 15, 30, 60]

    @ViewBuilder var calendarPopoverContent: some View {
        let lead = NotchCalendarSupport.countdownLeadMinutes(calendarCountdownLead)
        let choices = Set(Self.calendarCountdownOptions + (calendarCountdown ? [lead] : [])).sorted()
        let countdownBinding = Binding<Int>(
            get: { calendarCountdown ? lead : 0 },
            set: { value in
                if value == 0 {
                    calendarCountdown = false
                } else {
                    calendarCountdown = true
                    calendarCountdownLead = value
                }
            }
        )
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        let locale = l10n.language.formattingLocale()
        let countdownActive = calendarCountdown || calendarTimeLeft
        NotchSettingsPopoverContainer(symbol: "calendar", title: NotchModule.calendar.title(l10n.language)) {
            NotchPopoverSectionLabel(copy.liveActivitySection)
            SettingsControlRow(title: copy.eventCountdown) {
                Picker(copy.eventCountdown, selection: countdownBinding) {
                    Text(copy.off).tag(0)
                    ForEach(choices, id: \.self) { minutes in
                        Text(Self.calendarCountdownLabel(minutes: minutes, locale: locale)).tag(minutes)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }
            SettingsToggleRow(title: copy.showRemainingTime, isOn: $calendarTimeLeft)
            SettingsToggleRow(title: copy.hideSeconds, isOn: $calendarHideSeconds)
                .disabled(!countdownActive)
                .opacity(countdownActive ? 1 : 0.45)
            Divider()
            SettingsToggleRow(title: copy.weekNumbers, isOn: $calendarWeekNumbers)
            if permissions.calendarAccess == .fullAccess {
                NotchCalendarSelection(initialChoices: calendarChoices) {
                    calendarExcluded = NotchCalendarSupport.excludedCalendars()
                }
            }
        }
    }

    private static func calendarCountdownLabel(minutes: Int, locale: Locale) -> String {
        Duration.seconds(Double(minutes * 60)).formatted(
            .units(allowed: [.hours, .minutes], width: .wide).locale(locale)
        )
    }

    @ViewBuilder var timerPopoverContent: some View {
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        NotchSettingsPopoverContainer(symbol: "timer", title: NotchModule.timer.title(l10n.language)) {
            NotchPopoverSectionLabel(copy.liveActivitySection)
            SettingsToggleRow(
                title: copy.showLiveActivity,
                isOn: Binding(get: { !hideTimerCountdown }, set: { hideTimerCountdown = !$0 })
            )
            .disabled(!AppFeature.notchTimer.isAvailable)
            Divider()
            SettingsToggleRow(title: copy.playSoundWhenFinished, isOn: $timerSoundEnabled)
                .disabled(!AppFeature.notchTimer.isAvailable)
        }
    }

    var calendarLiveSummary: String {
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        guard permissions.calendarAccess == .fullAccess && isShown(.calendar) else { return copy.off }
        var parts: [String] = []
        if calendarCountdown {
            let lead = NotchCalendarSupport.countdownLeadMinutes(calendarCountdownLead)
            parts.append(copy.leadMinutes(lead))
        }
        if calendarTimeLeft {
            parts.append(copy.timeLeft)
        }
        if !calendarChoices.isEmpty {
            let checked = calendarChoices.filter { !calendarExcluded.contains($0.id) }.count
            parts.append(copy.calendarsCount(checked))
        }
        return parts.joined(separator: " · ")
    }

    var timerLiveSummary: String {
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        guard isShown(.timer) else { return copy.off }
        let countdownPart = hideTimerCountdown ? copy.countdownHidden : copy.showsCountdown
        let soundPart = timerSoundEnabled ? copy.soundOn : copy.muted
        return "\(countdownPart) · \(soundPart)"
    }

    var calendarActionBinding: Binding<Bool> {
        Binding(
            get: { permissions.calendarAccess == .fullAccess && isShown(.calendar) },
            set: { on in
                if on {
                    if permissions.calendarAccess == .fullAccess {
                        calendarPermissionFailed = false
                        setCalendarEnabled(true)
                    } else {
                        requestCalendarPermission()
                    }
                } else {
                    calendarPermissionFailed = false
                    pendingCalendarEnable = false
                    setCalendarEnabled(false)
                }
            }
        )
    }

    func requestCalendarPermission() {
        pendingCalendarEnable = true
        if permissions.calendarAccess == .notDetermined {
            permissions.requestCalendar()
        } else {
            calendarPermissionFailed = true
            permissions.openCalendarSettings()
        }
    }

    var notificationsActionBinding: Binding<Bool> {
        Binding(
            get: { permissions.accessibility && isShown(.notifications) },
            set: { on in
                if on {
                    if permissions.accessibility {
                        notificationsPermissionFailed = false
                        setNotificationsCoupled(true)
                    } else {
                        requestNotificationsPermission()
                    }
                } else {
                    notificationsPermissionFailed = false
                    pendingNotificationsEnable = false
                    setNotificationsCoupled(false)
                }
            }
        )
    }

    func requestNotificationsPermission() {
        pendingNotificationsEnable = true
        notificationsPermissionFailed = true
        permissions.requestAccessibility()
    }

    var downloadsCoupledBinding: Binding<Bool> {
        Binding(
            get: { AppFeature.notchDownloads.isAvailable && downloadsEnabled && moduleBinding(.downloads).wrappedValue },
            set: { on in
                FeatureRuntime.shared.setIslandFeature(.notchDownloads, enabled: on)
                downloadsEnabled = on
                moduleBinding(.downloads).wrappedValue = on
                sync()
            }
        )
    }
}

struct NotchPopoverSectionLabel: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 9, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
    }
}

struct NotchSettingsPopoverContainer<Content: View>: View {
    let symbol: String
    let title: String
    let content: Content

    init(symbol: String, title: String, @ViewBuilder content: () -> Content) {
        self.symbol = symbol
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                LatticeSymbol(symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 26, height: 26)
                    .background(Color.accentColor.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
            }
            Divider()
            content
        }
        .padding(16)
        .frame(width: 340)
    }
}
