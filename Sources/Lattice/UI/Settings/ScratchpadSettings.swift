// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The Scratchpad page: the main switch in the title bar, a card for how the
/// pad opens and closes, and one for the notes in it.
struct ScratchpadSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var scratchpad = ScratchpadService.shared
    @AppStorage(AppFeature.scratchpad.availabilityKey) private var enabled = false
    @AppStorage(DefaultsKey.notchEnabled) private var islandEnabled = false
    @AppStorage(DefaultsKey.scratchpadPresentationDestination) private var destination = ""
    @AppStorage(DefaultsKey.scratchpadRetention) private var retention = ScratchpadRetention.never.rawValue
    @AppStorage(DefaultsKey.scratchpadCloseOnClickOutside) private var closesOnClickOutside = true
    @AppStorage(DefaultsKey.scratchpadTextSize) private var textSize = ScratchpadSupport.defaultTextSize
    @AppStorage(DefaultsKey.scratchpadShowsFormatting) private var showsFormatting = true

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }
    private var hasIsland: Bool { islandEnabled && features.isAvailable(.notch) }
    /// The window has nothing to set while the pad only opens in the island.
    private var usesWindow: Bool {
        _ = destination
        return !hasIsland || IslandPageRouting.scratchpad.preference() != .dynamicIsland
    }

    var body: some View {
        Group {
            if enabled {
                page
            } else {
                SettingsFeatureEmptyState(title: text.pageTitle, symbol: AppFeature.scratchpad.symbolName,
                                          description: text.hubDescription) {
                    Button(SettingsOwnershipStrings.enable(text.pageTitle, l10n.language)) { setEnabled(true) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .toolbar {
            SettingsTitleBarItem(id: "feature-activation-scratchpad") {
                SettingsTitleBarSwitch(title: SettingsOwnershipStrings.enable(text.pageTitle, l10n.language),
                                       isOn: enabled, apply: setEnabled)
                    .padding(.horizontal, 8)
            }
        }
        .settingsSearchAliases(["notes", "quick notes", "memo", "markdown"])
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                openingCard
                    .settingsSectionAnchor(.scratchpad, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.scratchpad(l10n.language).openAt,
                                        anchor: .scratchpad, feature: .scratchpad,
                                        shownWhen: AppFeature.scratchpad.availabilityKey,
                                        aliases: [FeatureStrings.scratchpad(l10n.language).closeOnClickOutside,
                                                  "shortcut", "floating window", "click outside"])
                notesCard
                    .settingsSectionAnchor(.scratchpadNotes, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.scratchpad(l10n.language).retentionTitle,
                                        anchor: .scratchpadNotes, feature: .scratchpad,
                                        shownWhen: AppFeature.scratchpad.availabilityKey,
                                        aliases: [FeatureStrings.scratchpad(l10n.language).textSize,
                                                  FeatureStrings.scratchpad(l10n.language).showsFormatting,
                                                  FeatureStrings.scratchpad(l10n.language).exportAll,
                                                  "font size", "retention", "expire"])
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .settingsExpansionAnimation(value: [hasIsland, usesWindow, scratchpad.shortcutRegistrationFailed])
    }

    // MARK: Opening

    private var openingCard: some View {
        SettingsCard {
            CompactShortcutPreferenceRow(title: UtilitySettingsCopy.open(text.pageTitle, l10n.language),
                                         role: .scratchpad, enabledKey: DefaultsKey.scratchpadShortcutEnabled) {
                ScratchpadService.shared.syncWithPreferences()
            }
            if scratchpad.shortcutRegistrationFailed {
                Text(l10n.s.shortcutUnavailable)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .transition(.settingsReveal)
            }
            // Only with the Dynamic Island is there a choice; without it the
            // pad always opens in its window.
            if hasIsland {
                SettingsControlRow(title: text.openAt) {
                    IslandPagePicker(title: text.openAt, routing: .scratchpad) {
                        ScratchpadService.shared.syncWithPreferences()
                    }
                }
                .transition(.settingsReveal)
            }
            if usesWindow {
                SettingsToggleRow(title: text.closeOnClickOutside, isOn: $closesOnClickOutside)
                    .transition(.settingsReveal)
            }
        }
    }

    // MARK: Notes

    private var notesCard: some View {
        SettingsCard {
            SettingsControlRow(title: text.textSize) {
                HStack(spacing: 10) {
                    Slider(value: Binding(get: { ScratchpadSupport.sanitizedTextSize(textSize) },
                                          set: { textSize = ScratchpadSupport.sanitizedTextSize($0) }),
                           in: ScratchpadSupport.textSizeRange)
                        .frame(width: 180)
                        .accessibilityLabel(text.textSize)
                    Text(verbatim: "\(Int(ScratchpadSupport.sanitizedTextSize(textSize)))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(width: 20, alignment: .trailing)
                }
            }
            SettingsToggleRow(title: text.showsFormatting, isOn: $showsFormatting)
            SettingsControlRow(title: text.retentionTitle, caption: text.retentionCaption) {
                Picker(text.retentionTitle, selection: $retention) {
                    Text(text.retentionNever).tag(ScratchpadRetention.never.rawValue)
                    Text(text.retentionDay).tag(ScratchpadRetention.day.rawValue)
                    Text(text.retentionWeek).tag(ScratchpadRetention.week.rawValue)
                    Text(text.retentionMonth).tag(ScratchpadRetention.month.rawValue)
                }
                .pickerStyle(.menu).labelsHidden().fixedSize()
            }
            SettingsControlRow(title: text.exportAll) {
                Button(text.exportButton) { ScratchpadService.shared.exportAll() }
                    .accessibilityLabel(text.exportAll)
            }
        }
    }

    private func setEnabled(_ on: Bool) {
        enabled = on
        ScratchpadService.shared.syncWithPreferences()
        settingsFinishAvailabilityChange()
    }
}
