// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import EventKit
import SwiftUI

/// Per-calendar checkboxes, grouped by account like Calendar.app. Unchecked
/// calendars stay out of the Calendar section and the event countdown.
struct NotchCalendarSelection: View {
    var initialChoices: [NotchCalendarChoice] = []
    var onSelectionChange: (() -> Void)? = nil
    @ObservedObject private var l10n = L10n.shared
    @State private var choices: [NotchCalendarChoice] = []
    @State private var excluded = NotchCalendarSupport.excludedCalendars()
    @State private var expanded = false

    init(initialChoices: [NotchCalendarChoice] = [], onSelectionChange: (() -> Void)? = nil) {
        self.initialChoices = initialChoices
        self.onSelectionChange = onSelectionChange
        _choices = State(initialValue: initialChoices)
    }

    var body: some View {
        let groups = NotchCalendarSupport.grouped(choices)
        let checkedCount = choices.filter { !excluded.contains($0.id) }.count
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        VStack(alignment: .leading, spacing: 8) {
            if !groups.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        expanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(copy.calendars)
                            .font(.body)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(copy.xOfY(checkedCount, choices.count))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if expanded {
                    if choices.count > 6 {
                        ScrollView {
                            calendarGroupsList(groups)
                                .padding(.trailing, 4)
                        }
                        .frame(height: 168)
                    } else {
                        calendarGroupsList(groups)
                    }
                }
            }
        }
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            Task { await reload() }
        }
    }

    private func calendarGroupsList(_ groups: [[NotchCalendarChoice]]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(groups, id: \.first?.sourceID) { group in
                VStack(alignment: .leading, spacing: 5) {
                    if let source = group.first?.source, !source.isEmpty {
                        Text(source)
                            .font(.system(size: 10, weight: .semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(.tertiary)
                    }
                    ForEach(group) { choice in
                        Toggle(isOn: shown(choice.id)) {
                            HStack(spacing: 7) {
                                Circle().fill(choice.color.color).frame(width: 8, height: 8)
                                Text(choice.title)
                                    .font(.system(size: 12.5))
                                    .lineLimit(1)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .accessibilityLabel(choice.title)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }

    private func reload() async {
        let fetched = await NotchCalendarService.shared.calendarChoices()
        if !fetched.isEmpty || choices.isEmpty {
            choices = fetched
        }
        excluded = NotchCalendarSupport.excludedCalendars()
    }

    private func shown(_ identifier: String) -> Binding<Bool> {
        Binding(get: { !excluded.contains(identifier) }, set: { shown in
            NotchCalendarSupport.setCalendar(identifier, shown: shown)
            excluded = NotchCalendarSupport.excludedCalendars()
            NotchCalendarService.shared.syncWithPreferences()
            onSelectionChange?()
        })
    }
}
