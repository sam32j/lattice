// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The text snippets page: the main switch and a Settings menu in the title
/// bar, a card for snippet search, and the snippets themselves. Edits persist
/// to defaults and nudge the services, so a change works on the very next
/// keystroke.
struct TextSnippetsSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var library = SnippetLibraryService.shared
    @ObservedObject private var secureInput = SecureInputMonitor.shared
    @Environment(\.settingsPermissionAccess) private var access
    @AppStorage(DefaultsKey.textSnippetsEnabled) private var enabled = false
    @AppStorage(DefaultsKey.notchEnabled) private var islandEnabled = false
    @AppStorage(DefaultsKey.textSnippets) private var stored = Data()
    @State private var search = ""
    @State private var sheet: SheetRequest?
    @State private var activation: PermissionActivationCoordinator?

    private var text: SnippetFeatureStrings { FeatureStrings.snippets(l10n.language) }
    private var snippets: [TextSnippet] { TextSnippetSupport.decode(stored) }

    var body: some View {
        Group {
            if enabled {
                page
            } else {
                emptyState
            }
        }
        .toolbar {
            SettingsTitleBarItem(id: "text-snippets-controls") {
                TextSnippetsTitleBarControls(enabled: enabled, setEnabled: setEnabled)
            }
        }
        .settingsSearchAliases(["snippet library", "trigger", "expansion", "text expansion", "abbreviation"])
        .permissionActivationLifetime($activation)
        .observesSecureInput(isActive: enabled)
        .onChange(of: library.addRequested, initial: true) { _, requested in
            guard requested else { return }
            library.addRequested = false
            guard enabled, sheet == nil else { return }
            // After the page is on screen, or its window has nothing to
            // attach the sheet to yet.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if sheet == nil { add() }
            }
        }
        .sheet(item: $sheet) { request in
            let snippet = request.snippet
            TextSnippetEditorSheet(snippet: snippet, isNew: request.isNew,
                                   others: snippets.filter { $0.id != snippet.id },
                                   save: upsert,
                                   delete: { remove(snippet.id) })
        }
    }

    /// Off, the page is only what the feature is for and a way to turn it on,
    /// like every other switched-off feature page.
    private var emptyState: some View {
        SettingsFeatureEmptyState(title: text.pageTitle, symbol: AppFeature.textSnippets.symbolName,
                                  description: text.hubDescription) {
            Button(SettingsOwnershipStrings.enable(text.pageTitle, l10n.language)) { setEnabled(true) }
                .buttonStyle(.borderedProminent)
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !permissions.accessibility {
                    SettingsCard { PermissionRow(kind: .accessibility) }
                        .transition(.settingsReveal)
                }
                if secureInput.holder != .off {
                    SettingsCard { SecureInputRow() }
                        .transition(.settingsReveal)
                }
                searchCard
                    .settingsSectionAnchor(.snippetsLibrary, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.snippets(l10n.language).libraryTitle,
                                        anchor: .snippetsLibrary, feature: .textSnippets,
                                        shownWhen: DefaultsKey.textSnippetsEnabled,
                                        aliases: [FeatureStrings.snippets(l10n.language).openAt,
                                                  "snippet library", "quick menu", "open at", "floating window"])
                snippetsCard
                    .settingsSectionAnchor(.snippetsList, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.snippets(l10n.language).addButton,
                                        anchor: .snippetsList, feature: .textSnippets,
                                        shownWhen: DefaultsKey.textSnippetsEnabled,
                                        aliases: ["trigger", "expansion", "text expansion", "abbreviation"])
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .settingsExpansionAnimation(value: [permissions.accessibility, secureInput.holder != .off, islandEnabled,
                                            library.shortcutRegistrationFailed])
    }

    // MARK: Snippet search

    private var searchCard: some View {
        SettingsCard {
            CompactShortcutPreferenceRow(title: text.libraryTitle, role: .snippetLibrary,
                                         enabledKey: DefaultsKey.snippetLibraryEnabled) {
                SnippetLibraryService.shared.syncWithPreferences()
            }
            .help(text.libraryCaption)
            if library.shortcutRegistrationFailed {
                Text(l10n.s.shortcutUnavailable)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .transition(.settingsReveal)
            }
            // Only with the Dynamic Island is there a choice; without it the
            // menu always opens in the floating window.
            if islandEnabled && features.isAvailable(.notch) {
                SettingsControlRow(title: text.openAt) {
                    SnippetPresentationPicker()
                        .labelsHidden()
                        .fixedSize()
                }
                .transition(.settingsReveal)
            }
        }
    }

    // MARK: Snippets

    @ViewBuilder
    private var snippetsCard: some View {
        let snippets = snippets
        if snippets.isEmpty {
            // One row like the card above: nothing to title or search yet.
            SettingsCard {
                SettingsControlRow(title: text.emptyList) {
                    Button(text.addButton) { add() }
                }
            }
        } else {
            listCard(snippets)
        }
    }

    private func listCard(_ snippets: [TextSnippet]) -> some View {
        let sections = TextSnippetSupport.sections(snippets, query: search)
        // settings-search-ignore: `snippetsCard` carries the tag.
        return SettingsCard(title: text.pageTitle, headerAccessory: {
            HStack(spacing: 8) {
                SettingsCardSearchField(text: $search, prompt: text.librarySearchPlaceholder)
                    .frame(width: 180)
                SettingsCardAddButton(title: text.addButton) { add() }
            }
        }) {
            if sections.isEmpty {
                Text(text.libraryNoResults)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(sections, id: \.folder) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            if !section.folder.isEmpty {
                                Label(section.folder, systemImage: "tag")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            VStack(spacing: 0) {
                                ForEach(Array(section.snippets.enumerated()), id: \.element.id) { index, snippet in
                                    if index > 0 { Divider() }
                                    TextSnippetSettingsRow(snippet: snippet, text: text,
                                                           edit: { sheet = SheetRequest(snippet: snippet, isNew: false) },
                                                           delete: { remove(snippet.id) },
                                                           setOn: { setSnippet(snippet.id, isOn: $0) },
                                                           setFavorite: { setFavorite(snippet.id, isFavorite: $0) })
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Actions

    /// Typing the replacement needs Accessibility, so the switch only stays on
    /// once that is granted.
    private func setEnabled(_ on: Bool) {
        activation?.cancel()
        let next = PermissionActivationCoordinator(requirements: [.accessibility],
            verify: access.verify,
            requestAccess: access.request,
            applyEnabled: { on in
                enabled = on
                FeatureRuntime.shared.sync([.textSnippets])
                settingsFinishAvailabilityChange()
            })
        activation = next
        next.setEnabled(on)
    }

    private func add() {
        sheet = SheetRequest(snippet: TextSnippet(), isNew: true)
    }

    private func liveSnippets() -> [TextSnippet] {
        TextSnippetSupport.decode(UserDefaults.standard.data(forKey: DefaultsKey.textSnippets))
    }

    private func upsert(_ snippet: TextSnippet) {
        var updated = liveSnippets()
        if let index = updated.firstIndex(where: { $0.id == snippet.id }) {
            updated[index] = snippet
        } else {
            updated.append(snippet)
        }
        persist(updated)
    }

    private func remove(_ id: UUID) {
        persist(liveSnippets().filter { $0.id != id })
    }

    private func setSnippet(_ id: UUID, isOn: Bool) {
        var updated = liveSnippets()
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return }
        updated[index].enabled = isOn
        persist(updated)
    }

    private func setFavorite(_ id: UUID, isFavorite: Bool) {
        var updated = liveSnippets()
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return }
        updated[index].isFavorite = isFavorite
        persist(updated)
    }

    private func persist(_ snippets: [TextSnippet]) {
        guard let data = TextSnippetSupport.encode(snippets) else { return }
        UserDefaults.standard.set(data, forKey: DefaultsKey.textSnippets)
        stored = data
        TextSnippetService.shared.syncWithPreferences()
        SnippetLibraryService.shared.syncWithPreferences()
        CommandBarService.shared.noteHubChange()
    }

    private struct SheetRequest: Identifiable {
        let id = UUID()
        let snippet: TextSnippet
        let isNew: Bool
    }
}

/// Where snippet search opens, the choice Capture and Screen Watcher offer too.
struct SnippetPresentationPicker: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.snippetPresentationDestination) private var destination = ""
    // The island's own page switch moves the choice as well.
    @AppStorage(DefaultsKey.notchSnippetsWindow) private var pageShown = true
    @AppStorage(DefaultsKey.notchHiddenModules) private var hiddenPages = ""

    var body: some View {
        let copy = CaptureInterfaceStrings.localized(l10n.language)
        Picker(FeatureStrings.snippets(l10n.language).openAt, selection: selection) {
            Text(copy.automatic).tag(SnippetPresentationRouting.Preference.automatic)
            Text(copy.dynamicIsland).tag(SnippetPresentationRouting.Preference.dynamicIsland)
            Text(copy.floatingWindow).tag(SnippetPresentationRouting.Preference.floatingWindow)
        }
        .pickerStyle(.menu)
    }

    private var selection: Binding<SnippetPresentationRouting.Preference> {
        _ = (destination, pageShown, hiddenPages)
        return Binding(get: { SnippetPresentationRouting.preference() }, set: { choice in
            SnippetPresentationRouting.setPreference(choice)
            NotchService.shared.syncWithPreferences()
            SnippetLibraryService.shared.syncWithPreferences()
        })
    }
}

// MARK: - Title bar

/// The Settings menu and the main switch, laid out like the title bar
/// controls of the other utility pages.
private struct TextSnippetsTitleBarControls: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var router = SettingsRouter.shared
    let enabled: Bool
    let setEnabled: (Bool) -> Void
    @State private var showingMenu = false
    /// A click on the menu button while the menu is open first closes it as a click
    /// outside; this keeps that same click from opening it again.
    @State private var menuClosedAt = Date.distantPast

    var body: some View {
        HStack(spacing: 6) {
            if enabled { menuButton }
            SettingsTitleBarSwitch(
                title: SettingsOwnershipStrings.enable(FeatureStrings.snippets(l10n.language).pageTitle, l10n.language),
                isOn: enabled, apply: setEnabled)
        }
        .padding(.horizontal, 8)
        .onChange(of: enabled) { _, isOn in
            if !isOn { showingMenu = false }
        }
        // A search for the sound lands on this menu, which is where it is.
        .onChange(of: router.requestID, initial: true) { _, _ in
            guard enabled, router.destination.sectionAnchor == .snippetsGeneral else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if router.destination.sectionAnchor == .snippetsGeneral { showingMenu = true }
            }
        }
    }

    private var menuButton: some View {
        let label = FeatureStrings.recorder(l10n.language).moreOptions
        return Button {
            guard Date().timeIntervalSince(menuClosedAt) > 0.3 else { return }
            showingMenu.toggle()
        } label: {
            Image(systemName: "slider.horizontal.3")
                .foregroundStyle(showingMenu ? Color.accentColor : Color.primary)
        }
        .buttonStyle(FlatSettingsOptionsButtonStyle())
        // The page hands this button first focus as it opens; no ring for that.
        .focusEffectDisabled()
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(showingMenu ? .isSelected : [])
        .popover(isPresented: $showingMenu, arrowEdge: .bottom) { TextSnippetsSettingsMenu() }
        .onChange(of: showingMenu) { _, open in
            if !open { menuClosedAt = Date() }
        }
    }
}

/// The title bar menu: whether an expansion makes a sound, and which one.
private struct TextSnippetsSettingsMenu: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.snippetSoundEnabled) private var soundEnabled = false
    @AppStorage(DefaultsKey.snippetSoundName) private var soundName = Defaults.defaultSnippetSoundName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let text = FeatureStrings.snippets(l10n.language)
        VStack(alignment: .leading, spacing: 0) {
            SettingsMenuToggleRow(title: text.soundToggle, isOn: $soundEnabled)
                .help(text.soundCaption)
                .onChange(of: soundEnabled) { _, _ in
                    TextSnippetService.shared.syncExpansionSound()
                }
            // The popover follows the accordion's height on every frame.
            HubAccordion(isExpanded: soundEnabled) {
                SettingsControlRow(title: text.soundPickerLabel) { soundPicker(text) }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .disabled(!soundEnabled)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: soundEnabled)
        .padding(6)
        .frame(width: 300)
        .settingsSectionAnchor(.snippetsGeneral)
        .settingsSearchable(FeatureStrings.snippets(l10n.language).soundToggle,
                            anchor: .snippetsGeneral, feature: .textSnippets,
                            shownWhen: DefaultsKey.textSnippetsEnabled,
                            aliases: [FeatureStrings.snippets(l10n.language).soundPickerLabel, "sound", "expansion sound"])
    }

    private func soundPicker(_ text: SnippetFeatureStrings) -> some View {
        Picker(text.soundPickerLabel, selection: $soundName) {
            ForEach(AlertSoundStrings.sortedNames(TextSnippetSupport.alertSoundNames,
                                                  language: l10n.language), id: \.self) { name in
                Text(AlertSoundStrings.displayName(for: name, language: l10n.language)).tag(name)
            }
            // A name stored on another Mac, or dropped by a macOS update,
            // needs a row of its own or the picker shows an empty selection.
            // Asked through the same resolver the service arms the sound
            // with, so the row cannot call a name usable that an expansion
            // would substitute away from.
            if TextSnippetSupport.resolvedSoundName(stored: soundName) != soundName {
                Text(text.soundUnavailable).tag(soundName)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
        .onChange(of: soundName) { _, _ in
            TextSnippetService.shared.syncExpansionSound()
            TextSnippetService.shared.previewExpansionSound()
        }
    }
}

// MARK: - Rows

/// A trigger as it is typed, wherever snippets are listed.
struct SnippetTriggerChip: View {
    let trigger: String

    var body: some View {
        Text(trigger)
            .font(.system(size: 11, design: .monospaced))
            .lineLimit(1)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .frame(maxWidth: 150, alignment: .trailing)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// One line per snippet: what it is called, what it types and its trigger.
/// A click edits it.
private struct TextSnippetSettingsRow: View {
    let snippet: TextSnippet
    let text: SnippetFeatureStrings
    let edit: () -> Void
    let delete: () -> Void
    let setOn: (Bool) -> Void
    let setFavorite: (Bool) -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: edit) {
                HStack(spacing: 10) {
                    Text(snippet.title)
                        .font(snippet.name.isEmpty ? .body.monospaced() : .body)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Text(snippet.preview)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    if snippet.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.yellow.opacity(0.85))
                            .help(text.favoriteLabel)
                            .accessibilityLabel(text.favoriteLabel)
                    }
                    if snippet.expansion == .immediate {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                            .help("\(text.expansionLabel): \(text.expansionImmediate)")
                            .accessibilityLabel("\(text.expansionLabel): \(text.expansionImmediate)")
                    }
                    // An unnamed snippet already goes by its trigger.
                    if !snippet.name.isEmpty { SnippetTriggerChip(trigger: snippet.trigger) }
                }
                .padding(.horizontal, 6)
                .frame(height: 34)
                .background(hovered ? Color.primary.opacity(0.05) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
                .opacity(snippet.enabled ? 1 : 0.5)
            }
            .buttonStyle(.plain)
            .onHover { hovered = $0 }
            .help(text.editTitle)
            Toggle(snippet.title, isOn: Binding(get: { snippet.enabled }, set: setOn))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.leading, -6)
        .contextMenu {
            Button(text.editTitle, action: edit)
            Toggle(text.favoriteLabel, isOn: Binding(get: { snippet.isFavorite }, set: setFavorite))
            Divider()
            Button(text.deleteButton, role: .destructive, action: delete)
        }
    }
}
