// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// The apps opened by a shortcut of their own, at the top of the Shortcuts
/// page. Only apps the person added are listed; clearing the shortcut takes
/// the app off the list.
struct AppShortcutsSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = AppShortcutService.shared
    @ObservedObject private var recorder = CompactShortcutCoordinator.shared
    @AppStorage(DefaultsKey.commandBarRowShortcuts) private var shortcutsRaw = ""
    /// Apps just added, listed until the page closes even without a shortcut.
    @State private var added: Set<String> = []
    @State private var showsPicker = false
    /// The app picked in the sheet, which listens for its keys as soon as the
    /// sheet is gone: a closing window ends any recording.
    @State private var recordsNext: String?
    @State private var refusal: (key: String, text: String)?
    @State private var pendingTakeOver: (key: String, shortcut: GlobalShortcut)?

    private struct Row: Identifiable {
        let id: String
        let app: CommandBarRowShortcuts.App
        let name: String
        let shortcut: GlobalShortcut?
    }

    private var text: ShortcutSettingsStrings { FeatureStrings.shortcuts(l10n.language) }

    private var rows: [Row] {
        let shortcuts = CommandBarRowShortcuts.decode(shortcutsRaw)
        return Set(shortcuts.keys).union(added).compactMap { key in
            CommandBarRowShortcuts.app(forKey: key).map {
                Row(id: key, app: $0, name: InstalledApps.name(of: $0), shortcut: shortcuts[key])
            }
        }
        .sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    var body: some View {
        let rows = rows
        Section {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 8) {
                    appRow(row)
                    if let pendingTakeOver, pendingTakeOver.key == row.id {
                        takeOverOffer(pendingTakeOver.shortcut, for: row.id)
                            .transition(.settingsReveal)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Button { showsPicker = true } label: {
                    Label(AppListAction.add.title(l10n.language), systemImage: "plus")
                }
                if rows.isEmpty {
                    Text(text.openAppsCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .sheet(isPresented: $showsPicker, onDismiss: recordPickedApp) { picker(excluding: rows) }
        } header: {
            Text(text.openAppsTitle)
        }
        .settingsFormSectionAnchor(.openApps)
        .settingsSearchable(FeatureStrings.shortcuts(l10n.language).openAppsTitle, anchor: .openApps,
                            aliases: ["app shortcuts", "launch app", "app hotkey", "hide app"])
    }

    private func appRow(_ row: Row) -> some View {
        HStack(spacing: 8) {
            Image(nsImage: InstalledApps.icon(of: row.app))
                .resizable()
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            Text(row.name)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if service.refusedKeys.contains(row.id) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .help(l10n.s.shortcutUnavailable)
                    .accessibilityLabel(l10n.s.shortcutUnavailable)
            }
            CompactShortcutBindingRecorder(
                recordingID: recordingID(row.id),
                shortcut: row.shortcut,
                isEnabled: true,
                canClear: true,
                errorText: Binding(get: { refusal?.key == row.id ? refusal?.text : nil },
                                   set: { newValue in refusal = newValue.map { (row.id, $0) } }),
                onClear: { remove(row.id) },
                onReset: {},
                onCapture: { record($0, for: row.id) },
                onRecordingChange: { if $0 { pendingTakeOver = nil } })
                .accessibilityLabel(row.name)
        }
    }

    private func recordingID(_ key: String) -> String { "app-shortcut-\(key)" }

    // MARK: - Adding

    private func picker(excluding rows: [Row]) -> some View {
        var listed = Set(rows.compactMap { row -> String? in
            if case .bundle(let id) = row.app { return id }
            return nil
        })
        // Lattice has no window of its own to bring forward.
        if let own = Bundle.main.bundleIdentifier { listed.insert(own) }
        return AppPickerView(canBrowseApplications: true) {
            showsPicker = false
        } onSelect: { url in
            add(bundleID: Bundle(url: url)?.bundleIdentifier, url: url)
        } onSelectApp: { app in
            add(bundleID: app.bundleID, url: app.url)
        } loadApps: {
            InstalledApps.installedBundleApplications(excluding: listed, includeRunningApplications: true)
        }
    }

    private func add(bundleID: String?, url: URL) {
        showsPicker = false
        guard bundleID != Bundle.main.bundleIdentifier else { return }
        let key = CommandBarRowShortcuts.appKey(bundleID: bundleID, path: url.standardizedFileURL.path)
        added.insert(key)
        recordsNext = key
    }

    private func recordPickedApp() {
        guard let key = recordsNext else { return }
        recordsNext = nil
        DispatchQueue.main.async { recorder.startRecording(customID: recordingID(key)) }
    }

    // MARK: - Saving

    /// The offer is the last word on a combination, as in every other
    /// shortcut field: it only appears once nothing but macOS is in the way.
    private func record(_ shortcut: GlobalShortcut, for key: String) {
        if CommandBarRowShortcutEditor.offersTakeOver(shortcut, for: key) {
            pendingTakeOver = (key, shortcut)
        } else {
            save(shortcut, for: key)
        }
    }

    private func save(_ shortcut: GlobalShortcut, for key: String, takingOver: Bool = false) {
        pendingTakeOver = nil
        refusal = CommandBarRowShortcutEditor.set(shortcut, for: key, takingOver: takingOver).map { (key, $0) }
    }

    private func remove(_ key: String) {
        pendingTakeOver = nil
        added.remove(key)
        CommandBarRowShortcutEditor.set(nil, for: key)
    }

    private func takeOverOffer(_ shortcut: GlobalShortcut, for key: String) -> some View {
        SystemShortcutTakeOverOffer(
            shortcut: shortcut,
            onAccept: { save(shortcut, for: key, takingOver: true) },
            onDismiss: {
                pendingTakeOver = nil
                refusal = (key, String(format: l10n.s.shortcutConflictFormat, "macOS"))
            })
    }
}
