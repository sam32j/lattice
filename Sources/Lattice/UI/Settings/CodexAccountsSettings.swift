// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The Codex accounts sheet, laid out as `ClaudeAccountSheet`: the local
/// `~/.codex*` homes it finds and the folders the person added, each
/// checked to give it a usage card. Checking and unchecking never moves a
/// row while the sheet is open; a folder leaves the list only through its
/// context menu.
struct CodexAccountsSheet: View {
    /// Closes the sheet; the page that shows it clears its own state.
    let onDone: () -> Void
    /// The checked folders: the ones with usage cards.
    @AppStorage(DefaultsKey.notchAgentsCodexProfiles) private var saved = ""
    /// Folders the person added, checked or not, so unchecking one keeps it.
    @AppStorage(DefaultsKey.notchAgentsCodexFolders) private var addedRaw = ""
    /// Found folders the person removed from the list, by path.
    @AppStorage(DefaultsKey.notchAgentsCodexHiddenFolders) private var hiddenRaw = ""
    @ObservedObject private var service = CodexProfileLimitsService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var discovered: [CodexAccountProfile] = []
    @State private var invalidFolder = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Until the first look for local folders ends, an empty list means
    /// "not known yet", not "none", so the sheet does not flash an empty state.
    @State private var discovering = true
    /// The rows' order as the sheet opened; rows added meanwhile go last.
    /// The list regroups, checked folders first, the next time it opens.
    @State private var order: [String] = []
    @State private var renaming: String?
    @State private var draftName = ""
    @FocusState private var nameFocused: Bool

    private var savedProfiles: [CodexAccountProfile] { CodexAccountProfile.decode(saved) }
    private var addedProfiles: [CodexAccountProfile] { CodexAccountProfile.decode(addedRaw) }
    private var hiddenPaths: Set<String> { Set(hiddenRaw.split(separator: "\n").map(String.init)) }
    private var text: CodexAccountStrings { FeatureStrings.codexAccounts(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    private struct RowItem: Identifiable {
        let profile: CodexAccountProfile
        let isEnabled: Bool
        let isDiscovered: Bool
        var id: String { profile.canonicalDirectory?.path ?? profile.directory }
    }

    private static func key(_ profile: CodexAccountProfile) -> String {
        profile.canonicalDirectory?.path ?? profile.directory
    }

    /// Checked folders, then added ones, then the ones found on this Mac.
    private var naturalRows: [RowItem] {
        var result: [RowItem] = []
        var seen = Set<String>()
        let found = Set(discovered.map(Self.key))
        let hidden = hiddenPaths
        for profile in savedProfiles where seen.insert(Self.key(profile)).inserted {
            result.append(RowItem(profile: profile, isEnabled: true, isDiscovered: found.contains(Self.key(profile))))
        }
        for profile in addedProfiles where seen.insert(Self.key(profile)).inserted {
            result.append(RowItem(profile: profile, isEnabled: false, isDiscovered: found.contains(Self.key(profile))))
        }
        for profile in discovered where !hidden.contains(Self.key(profile)) && seen.insert(Self.key(profile)).inserted {
            result.append(RowItem(profile: profile, isEnabled: false, isDiscovered: true))
        }
        return result
    }

    private var rows: [RowItem] {
        let natural = naturalRows
        guard !order.isEmpty else { return natural }
        let position = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return natural.enumerated().sorted { a, b in
            (position[a.element.id] ?? order.count + a.offset) < (position[b.element.id] ?? order.count + b.offset)
        }.map(\.element)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Codex")
                    .font(.title2.weight(.semibold))
                Text(text.sheetSubtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Group {
                if rows.isEmpty, discovering {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, minHeight: 60)
                } else if rows.isEmpty {
                    VStack(spacing: 4) {
                        Text(text.noneFound)
                            .font(.callout.weight(.medium))
                        Text(text.fallback)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        let rows = rows
                        VStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                accountRow(row, now: context.date)
                                if index < rows.count - 1 { Divider() }
                            }
                        }
                    }
                }
            }
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Folders listed but none turned on: say where usage comes from
            // meanwhile. With none listed, the empty state already says it.
            if savedProfiles.isEmpty && !rows.isEmpty {
                Text(text.fallback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button {
                    addFolder()
                } label: {
                    Label(text.add, systemImage: "plus")
                }
                .focusEffectDisabled()
                .disabled(savedProfiles.count >= CodexAccountProfile.maximum)
                Spacer()
                Button(l10n.s.doneButton) { onDone() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .focusEffectDisabled()
            }
        }
        .padding(24)
        .frame(width: 480)
        .onAppear {
            order = naturalRows.map(\.id)
            service.synchronize()
            discoverLocal()
        }
        .alert(text.chooseFolder, isPresented: $invalidFolder) {} message: {
            Text(text.invalidFolder)
        }
    }

    /// Laid out as the Claude sheet's profiles: a mark, then the name with
    /// its status tag centered beside it, and the folder (and plan) under it.
    private func accountRow(_ row: RowItem, now: Date) -> some View {
        let state = service.states.first { $0.id == row.profile.id }
        let status = status(for: row, state: state, now: now)
        let atMaximum = !row.isEnabled && savedProfiles.count >= CodexAccountProfile.maximum
        let onlyChecked = row.isEnabled && savedProfiles.count == 1
        return HStack(alignment: .center, spacing: 10) {
            // One folder checked reads as a choice, a circle as the Claude
            // sheet has; from two on, squares as a multiple choice does. The
            // last checked folder stays (setEnabled ignores the click) but
            // keeps its full color: it is chosen, not unavailable.
            Button {
                setEnabled(row, !row.isEnabled)
            } label: {
                MorphingCheckmark(checked: row.isEnabled, square: multipleChecked)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: multipleChecked)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .disabled(atMaximum)
            .accessibilityLabel(row.profile.name)
            .accessibilityAddTraits(row.isEnabled ? .isSelected : [])

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 8) {
                    if renaming == row.id {
                        TextField(text.accountName, text: $draftName)
                            .textFieldStyle(.plain)
                            .font(.body)
                            .focused($nameFocused)
                            .onSubmit { commitRename(row) }
                            .onChange(of: nameFocused) { _, focused in if !focused { commitRename(row) } }
                            .fixedSize()
                    } else {
                        Text(row.profile.name)
                            .font(.body)
                            .foregroundStyle(row.isEnabled ? .primary : .secondary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Circle()
                            .fill(status.dot)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(status.label)
                            .foregroundStyle(status.failed ? Color.red : Color.secondary)
                            .lineLimit(1)
                    }
                    .font(.caption)
                    // Why a check failed, on hover rather than in the row.
                    .help(status.detail ?? "")
                }
                Text([abbreviatedPath(row.profile.directory), state?.plan].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(row.profile.directory)
            }
            .contentShape(Rectangle())
            .onTapGesture { if !row.isEnabled, !atMaximum { setEnabled(row, true) } }

            Spacer(minLength: 8)

            if row.isEnabled {
                Button {
                    service.refresh(id: row.profile.id, force: true)
                } label: {
                    if state?.checking == true {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(!service.isEnabled || state?.checking == true)
                .help(text.check)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .contextMenu {
            Button(text.renameMenu) { beginRename(row) }
            Divider()
            // Any row can go, checked or not; the last checked one cannot.
            Button(text.removeFromList, role: .destructive) { remove(row) }
                .disabled(onlyChecked)
        }
    }

    private var multipleChecked: Bool { savedProfiles.count > 1 }

    private func setEnabled(_ row: RowItem, _ enabled: Bool) {
        // The marks morph between circle and square on their own animation.
        if enabled {
            guard savedProfiles.count < CodexAccountProfile.maximum else { return }
            save(savedProfiles + [row.profile])
            service.refresh(id: row.profile.id, force: true)
        } else {
            guard savedProfiles.count > 1 else { return }
            // An added folder stays in the list, unchecked.
            if !row.isDiscovered, !addedProfiles.contains(where: { Self.key($0) == row.id }) {
                addedRaw = CodexAccountProfile.encode(addedProfiles + [row.profile])
            }
            save(savedProfiles.filter { $0.id != row.profile.id })
        }
    }

    /// Takes the folder off the list: an added one is forgotten, a found
    /// one is hidden until it is added again.
    private func remove(_ row: RowItem) {
        guard !(row.isEnabled && savedProfiles.count == 1) else { return }
        addedRaw = CodexAccountProfile.encode(addedProfiles.filter { Self.key($0) != row.id })
        if row.isDiscovered {
            hiddenRaw = (hiddenPaths.union([row.id])).sorted().joined(separator: "\n")
        }
        save(savedProfiles.filter { Self.key($0) != row.id })
    }

    private func beginRename(_ row: RowItem) {
        draftName = row.profile.name
        renaming = row.id
        DispatchQueue.main.async { nameFocused = true }
    }

    private func commitRename(_ row: RowItem) {
        guard renaming == row.id else { return }
        renaming = nil
        let name = String(draftName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !name.isEmpty, name != row.profile.name else { return }
        func renamed(_ list: [CodexAccountProfile]) -> [CodexAccountProfile] {
            list.map { Self.key($0) == row.id ? CodexAccountProfile(id: $0.id, name: name, directory: $0.directory) : $0 }
        }
        if row.isDiscovered {
            // A found folder keeps its name by being remembered as added; update
            // in place when an added record already exists for this folder.
            if addedProfiles.contains(where: { Self.key($0) == row.id }) {
                addedRaw = CodexAccountProfile.encode(renamed(addedProfiles))
            } else {
                addedRaw = CodexAccountProfile.encode(addedProfiles
                    + [CodexAccountProfile(id: row.profile.id, name: name, directory: row.profile.directory)])
            }
            if row.isEnabled {
                save(renamed(savedProfiles))
            }
            return
        }
        addedRaw = CodexAccountProfile.encode(renamed(addedProfiles))
        save(renamed(savedProfiles))
    }

    /// The Claude sheet's states and colors: checking orange, updated green,
    /// failed red, and grey while off or not checked yet. Why a check
    /// failed is kept for the tag's tooltip.
    private func status(for row: RowItem, state: CodexProfileLimitsState?, now: Date)
        -> (label: String, dot: Color, failed: Bool, detail: String?) {
        let shared = FeatureStrings.claudeAccount(l10n.language)
        guard row.isEnabled else { return (text.off, Color.secondary.opacity(0.45), false, nil) }
        if state?.checking == true { return (shared.checkingLimits, .orange, false, nil) }
        if let failure = state?.failure {
            let reason: String
            switch failure {
            case .needsSignIn: reason = text.signIn
            case .missingCLI: reason = FeatureStrings.notchAgents(l10n.language).resetsNeedCodex
            case .outdated: reason = text.update
            case .invalidProfile: reason = text.folderProblem
            case .unavailable, .cancelled: reason = text.failed
            }
            return (shared.checkFailed, .red, true, reason)
        }
        if let limits = state?.limits {
            let rel = min(limits.observedAt, now).formatted(.relative(presentation: .named, unitsStyle: .abbreviated).locale(locale))
            return (FeatureStrings.notchAgents(l10n.language).updated(rel), .green, false, nil)
        }
        return (shared.notChecked, Color.secondary.opacity(0.6), false, nil)
    }

    private func abbreviatedPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private func discoverLocal() {
        let defaultName = text.defaultName
        DispatchQueue.global(qos: .utility).async {
            let found = CodexAccountProfile.discover(defaultName: defaultName)
            DispatchQueue.main.async {
                discovered = found
                discovering = false
                // Append newly found rows after the order recorded on open; never replace it.
                for id in naturalRows.map(\.id) where !order.contains(id) {
                    order.append(id)
                }
            }
        }
    }

    private func save(_ value: [CodexAccountProfile]) {
        saved = CodexAccountProfile.encode(value)
        service.synchronize()
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let profile = CodexAccountProfile(id: UUID().uuidString,
                                          name: CodexAccountProfile.name(for: url, defaultName: text.defaultName),
                                          directory: url.path)
        guard let canonical = profile.canonicalDirectory else { invalidFolder = true; return }
        // Adding a folder that was taken off the list brings it back.
        hiddenRaw = hiddenPaths.subtracting([canonical.path]).sorted().joined(separator: "\n")
        guard !savedProfiles.contains(where: { $0.canonicalDirectory == canonical }) else { return }
        let added = addedProfiles.first { $0.canonicalDirectory == canonical }
            ?? CodexAccountProfile(id: profile.id, name: profile.name, directory: canonical.path)
        if !addedProfiles.contains(where: { $0.id == added.id }) {
            addedRaw = CodexAccountProfile.encode(addedProfiles + [added])
        }
        save(savedProfiles + [added])
        let key = Self.key(added)
        if !order.contains(key) {
            order.append(key)
        }
        service.refresh(id: added.id, force: true)
    }
}

/// A selection mark that is one rounded shape: a circle while it stands
/// for a single choice, and a rounded square once several can be chosen.
/// Only the corner radius changes between the two, so the circle grows
/// its edges into a square rather than being redrawn.
private struct MorphingCheckmark: View {
    let checked: Bool
    let square: Bool
    private static let side: CGFloat = 15

    var body: some View {
        let radius = square ? 3.5 : Self.side / 2
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .circular)
                .fill(checked ? Color.accentColor : Color.clear)
            RoundedRectangle(cornerRadius: radius, style: .circular)
                .strokeBorder(checked ? Color.clear : Color.secondary.opacity(0.5), lineWidth: 1.2)
            if checked {
                Image(systemName: "checkmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: Self.side, height: Self.side)
    }
}
