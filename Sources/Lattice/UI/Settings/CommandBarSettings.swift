// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The Command Bar page: its switch, with how the bar opens under it, then
/// what it searches, the person's quick links, and what they changed or
/// the bar learned, once there is any.
struct CommandBarSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var service = CommandBarService.shared
    @ObservedObject private var secureInput = SecureInputMonitor.shared
    @AppStorage(DefaultsKey.commandBarShortcutEnabled) private var shortcutEnabled = false
    @AppStorage(DefaultsKey.notchEnabled) private var islandEnabled = false
    @AppStorage(DefaultsKey.notchCommandBar) private var opensFromIsland = true
    @AppStorage(DefaultsKey.notchCommandBarStyle) private var islandStyle = NotchCommandBarStyle.droplet.rawValue
    @AppStorage(DefaultsKey.commandBarCompactMode) private var compactMode = false
    @AppStorage(DefaultsKey.commandBarASCIILayoutEnabled) private var asciiLayoutEnabled = false
    @AppStorage(DefaultsKey.commandBarDisabledSources) private var disabledSources = ""
    @AppStorage(DefaultsKey.commandBarFileScopes) private var fileScopesRaw = ""
    @AppStorage(DefaultsKey.commandBarLinks) private var linksData = Data()
    @AppStorage(DefaultsKey.commandBarAliases) private var aliasesRaw = ""
    @AppStorage(DefaultsKey.commandBarPins) private var pinsRaw = ""
    @AppStorage(DefaultsKey.commandBarHidden) private var hiddenRaw = ""
    @AppStorage(DefaultsKey.commandBarRowShortcuts) private var rowShortcutsRaw = ""
    @AppStorage(DefaultsKey.commandBarUsage) private var usageRaw = ""
    @State private var editing: CommandBarLink?
    /// Whether this Mac types with something besides a Latin layout.
    @State private var offersASCIILayout = false

    private var text: CommandBarFeatureStrings { FeatureStrings.commandBar(l10n.language) }
    private var isOn: Bool { features.isAvailable(.commandBar) }
    private var hasIsland: Bool { islandEnabled && features.isAvailable(.notch) }

    var body: some View {
        let customized = isOn ? customized : []
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                openingCard
                    .settingsSectionAnchor(.commandBarGeneral, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.commandBar(l10n.language).pageTitle,
                                        anchor: .commandBarGeneral, feature: .commandBar,
                                        aliases: [FeatureStrings.commandBar(l10n.language).openAt,
                                                  FeatureStrings.commandBar(l10n.language).compactMode,
                                                  "launcher", "spotlight", "raycast", "dynamic island", "floating window",
                                                  "ABC layout", "input source"])
                if isOn {
                    sourcesCard
                        .settingsSectionAnchor(.commandBarSources, cornerRadius: 16)
                        .settingsSearchable(FeatureStrings.commandBar(l10n.language).sourcesTitle,
                                            anchor: .commandBarSources, feature: .commandBar,
                                            aliases: [FeatureStrings.commandBar(l10n.language).filesTitle,
                                                      "sources", "folders", "emoji", "clipboard", "menus"])
                    linksCard
                        .settingsSectionAnchor(.commandBarLinks, cornerRadius: 16)
                        .settingsSearchable(FeatureStrings.commandBar(l10n.language).linksTitle,
                                            anchor: .commandBarLinks, feature: .commandBar,
                                            aliases: ["quicklinks", "script", "bookmark", "web search"])
                }
                if isOn, hasLearned || !customized.isEmpty {
                    customizedCard(customized)
                        .transition(.settingsReveal)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .observesSecureInput()
        .onAppear {
            offersASCIILayout = InputSourceSelection.offersLatinLayout(InputSourceSelection.snapshots())
        }
        .sheet(item: $editing) { link in
            CommandBarLinkEditor(draft: link, isNew: !links.contains { $0.id == link.id }) { saved in
                save(saved)
                editing = nil
            } cancel: {
                editing = nil
            }
        }
        .settingsExpansionAnimation(value: [isOn, hasIsland, shortcutEnabled && service.shortcutRegistrationFailed,
                                            secureInput.holder != .off, searchesFiles, customized.isEmpty, hasLearned])
        .settingsExpansionAnimation(value: [fileScopes.count, links.count, customized.count])
    }

    // MARK: Opening

    private enum Place: Hashable {
        case window, top, island
    }

    private var place: Binding<Place> {
        Binding {
            guard opensFromIsland else { return .window }
            return islandStyle == NotchCommandBarStyle.island.rawValue ? .island : .top
        } set: { place in
            opensFromIsland = place != .window
            guard place != .window else { return }
            islandStyle = (place == .island ? NotchCommandBarStyle.island : .droplet).rawValue
        }
    }

    private var openingCard: some View {
        SettingsCard {
            SettingsRow(symbol: AppFeature.commandBar.symbolName,
                        title: SettingsOwnershipStrings.enable(text.pageTitle, l10n.language)) {
                FeatureActivationControl(feature: .commandBar)
                    .labelsHidden()
            }
            if isOn {
                openingRows
                    .padding(.leading, settingsRowTextInset)
                    .transition(.settingsReveal)
            }
        }
    }

    private var openingRows: some View {
        VStack(alignment: .leading, spacing: SettingsCard<EmptyView>.headerSpacing) {
            CompactShortcutPreferenceRow(title: UtilitySettingsCopy.open(text.pageTitle, l10n.language),
                                         role: .commandBar, enabledKey: DefaultsKey.commandBarShortcutEnabled) {
                CommandBarService.shared.syncWithPreferences()
            }
            if shortcutEnabled, service.shortcutRegistrationFailed {
                Text(l10n.s.shortcutUnavailable)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .transition(.settingsReveal)
            }
            if secureInput.holder != .off {
                SecureInputRow()
                    .transition(.settingsReveal)
            }
            // Only with the Dynamic Island is there a choice.
            if hasIsland {
                SettingsControlRow(title: text.openAt) {
                    Picker(text.openAt, selection: place) {
                        Text(CaptureInterfaceStrings.localized(l10n.language).dynamicIsland).tag(Place.island)
                        Text(text.topOfScreen).tag(Place.top)
                        Text(text.centerOfScreen).tag(Place.window)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
                .transition(.settingsReveal)
            }
            SettingsToggleRow(title: text.compactMode, isOn: $compactMode)
            if offersASCIILayout || asciiLayoutEnabled {
                SettingsToggleRow(title: text.englishKeyboard, isOn: $asciiLayoutEnabled)
            }
        }
    }

    // MARK: What it searches

    private var disabled: Set<CommandBarSource> {
        CommandBarPreferences.disabledSources(from: disabledSources)
    }

    /// Kinds whose feature is off have nothing to offer, so they have no tile.
    private var groups: [CommandBarSourceGroup] {
        CommandBarSourceGroup.allCases.filter {
            switch $0 {
            case .clipboard: return features.isAvailable(.clipboardHistory)
            case .snippets: return features.isAvailable(.textSnippets)
            default: return true
            }
        }
    }

    /// Files are looked for only in chosen folders, so the kind is on once
    /// there is one.
    private var searchesFiles: Bool {
        CommandBarSourceGroup.files.isOn(disabled: disabled) && !fileScopes.isEmpty
    }

    private func isOn(_ group: CommandBarSourceGroup) -> Bool {
        group == .files ? searchesFiles : group.isOn(disabled: disabled)
    }

    private func toggle(_ group: CommandBarSourceGroup) {
        let on = !isOn(group)
        if group == .files, on, fileScopes.isEmpty {
            fileScopesRaw = CommandBarFileSearchSupport.encodeList([CommandBarFileSearchSupport.homeScope])
        }
        disabledSources = CommandBarPreferences.storageValue(for: group.setting(on, in: disabled))
        CommandBarService.shared.syncWithPreferences()
    }

    private var sourcesCard: some View {
        SettingsCard(title: text.sourcesTitle) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: groups.count > 6 ? 4 : 3),
                      spacing: 8) {
                ForEach(groups) { group in
                    SettingsChoiceTile(title: title(for: group), symbol: symbol(for: group), selected: isOn(group)) {
                        toggle(group)
                    }
                    .accessibilityAddTraits(.isToggle)
                }
            }
            if searchesFiles {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(text.filesTitle)
                        Spacer(minLength: 12)
                        SettingsCardAddButton(title: text.filesAddFolder) { addFileScope() }
                    }
                    ForEach(fileScopes, id: \.self) { scope in
                        let isHome = scope == CommandBarFileSearchSupport.homeScope
                        listRow(symbol: isHome ? "house" : "folder",
                                title: isHome ? FileManager.default.displayName(atPath: NSHomeDirectory()) : scope) {
                            writeFileScopes(fileScopes.filter { $0 != scope })
                        }
                    }
                }
                .transition(.settingsReveal)
            }
        }
    }

    private func title(for group: CommandBarSourceGroup) -> String {
        switch group {
        case .apps: return text.sourceApps
        case .menus: return text.sourceMenus
        case .files: return text.sourceFiles
        case .clipboard: return text.sourceClipboard
        case .snippets: return text.sourceSnippets
        case .emoji: return text.sourceEmoji
        case .selection: return text.kindSelection
        case .settings: return text.sourceSettingsPages
        }
    }

    private func symbol(for group: CommandBarSourceGroup) -> String {
        group.sources[0].symbolName
    }

    private var fileScopes: [String] {
        CommandBarFileSearchSupport.decodeList(fileScopesRaw)
    }

    /// Stored with a tilde, so the list still points somewhere after the home
    /// folder is renamed.
    private func addFileScope() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        writeFileScopes(fileScopes + panel.urls.map { ($0.path as NSString).abbreviatingWithTildeInPath })
    }

    private func writeFileScopes(_ scopes: [String]) {
        fileScopesRaw = CommandBarFileSearchSupport.encodeList(scopes)
        CommandBarService.shared.syncWithPreferences()
    }

    // MARK: Quick links

    private var links: [CommandBarLink] { CommandBarLinks.decode(linksData) }

    @ViewBuilder
    private var linksCard: some View {
        let links = links
        if links.isEmpty {
            SettingsCard {
                SettingsControlRow(title: text.linksTitle, caption: text.linksEmpty) {
                    Button(text.linkAddButton) { editing = CommandBarLink() }
                }
            }
        } else {
            SettingsCard(title: text.linksTitle) {
                SettingsCardAddButton(title: text.linkAddButton) { editing = CommandBarLink() }
            } content: {
                ForEach(links) { link in
                    listRow(symbol: link.kind.symbolName, title: link.name, detail: link.destination) {
                        linksData = CommandBarLinks.encode(links.filter { $0.id != link.id }) ?? Data()
                    } open: {
                        editing = link
                    }
                }
            }
        }
    }

    private func save(_ link: CommandBarLink) {
        var next = links
        if let index = next.firstIndex(where: { $0.id == link.id }) {
            next[index] = link
        } else {
            next.append(link)
        }
        linksData = CommandBarLinks.encode(next) ?? Data()
    }

    // MARK: Customized results

    /// One result and everything the person changed about it in the bar.
    private struct Customized: Identifiable {
        let id: String
        let title: String
        let isPinned: Bool
        let alias: String?
        let shortcut: GlobalShortcut?
        let isHidden: Bool
    }

    private var customized: [Customized] {
        let pins = Set(CommandBarPreferences.listedPins(CommandBarPreferences.decodePins(pinsRaw),
                                                        present: pinsRaw.isEmpty ? [] : service.presentStableKeys))
        let aliases = CommandBarPreferences.decodeAliases(aliasesRaw)
        // Apps keep theirs on the Shortcuts page.
        let shortcuts = CommandBarRowShortcuts.decode(rowShortcutsRaw)
            .filter { CommandBarRowShortcuts.app(forKey: $0.key) == nil }
        let hidden = CommandBarPreferences.decodeHidden(hiddenRaw)
        return pins.union(aliases.keys).union(shortcuts.keys).union(hidden).map { key in
            // A key whose row is gone still shows, by its key, so nothing the
            // person set becomes impossible to remove.
            Customized(id: key,
                       title: service.entryTitle(forStableKey: key)
                           ?? CommandBarRowShortcuts.app(forKey: key).map(InstalledApps.name(of:)) ?? key,
                       isPinned: pins.contains(key),
                       alias: aliases[key], shortcut: shortcuts[key], isHidden: hidden.contains(key))
        }
        .sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    /// Whether the order of the results already follows what was used.
    private var hasLearned: Bool { !CommandBarUsage.decode(usageRaw).isEmpty }

    private func customizedCard(_ rows: [Customized]) -> some View {
        // settings-search-ignore: only there once something was changed in the bar
        SettingsCard(title: text.customizedTitle) {
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    Text(row.title)
                        .foregroundStyle(row.isHidden ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 12)
                    if row.isPinned { mark("pin.fill", text.pinnedTitle) }
                    if row.isHidden { mark("eye.slash", text.actionHide) }
                    if let alias = row.alias { badge(alias).help(text.namedTitle) }
                    if let shortcut = row.shortcut {
                        // A combination another app holds never fires.
                        if service.refusedRowShortcutKeys.contains(row.id) {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                                .help(l10n.s.shortcutUnavailable)
                                .accessibilityLabel(l10n.s.shortcutUnavailable)
                        }
                        badge(shortcut.displayString)
                    }
                    removeButton(row.title) { reset(row.id) }
                }
            }
            if hasLearned {
                SettingsControlRow(title: text.mostUsedTitle) {
                    Button(l10n.s.shortcutReset) { service.forgetLearnedRanking() }
                }
                .transition(.settingsReveal)
            }
        }
    }

    private func mark(_ symbol: String, _ label: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .help(label)
            .accessibilityLabel(label)
    }

    private func badge(_ value: String) -> some View {
        Text(value)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    /// Puts one result back the way it came.
    private func reset(_ key: String) {
        pinsRaw = CommandBarPreferences.encodePins(CommandBarPreferences.decodePins(pinsRaw).filter { $0 != key })
        var aliases = CommandBarPreferences.decodeAliases(aliasesRaw)
        if aliases.removeValue(forKey: key) != nil { aliasesRaw = CommandBarPreferences.encodeAliases(aliases) ?? "" }
        var hidden = CommandBarPreferences.decodeHidden(hiddenRaw)
        if hidden.remove(key) != nil { hiddenRaw = CommandBarPreferences.encodeHidden(hidden) }
        var shortcuts = CommandBarRowShortcuts.decode(rowShortcutsRaw)
        if shortcuts.removeValue(forKey: key) != nil { rowShortcutsRaw = CommandBarRowShortcuts.encode(shortcuts) ?? "" }
        CommandBarService.shared.syncWithPreferences()
    }

    // MARK: Rows

    private func listRow(symbol: String, title: String, detail: String? = nil,
                         remove: @escaping () -> Void, open: (() -> Void)? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
            if let detail {
                Text(detail)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            if let open {
                Button(FeatureStrings.screenshot(l10n.language).editButton, action: open)
                    .controlSize(.small)
            }
            removeButton(title, action: remove)
        }
    }

    private func removeButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help(text.removeButton)
        .accessibilityLabel("\(text.removeButton): \(title)")
    }
}
