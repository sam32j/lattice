// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Unified Claude configuration sheet matching Lattice's `AppListSheet` layout:
/// auto-discovers local `~/.claude*` profiles on open and shows inline Plan
/// Limits status with a single refresh/action button.
struct ClaudeAccountSheet: View {
    /// The Claude app, offered to install when neither it nor Claude Code
    /// can tell this Mac the plan's limits.
    let claudeApp: URL?
    /// Closes the sheet: the page that shows it clears its own state, which
    /// does not depend on the environment's dismiss reaching the sheet.
    let onDone: () -> Void
    @AppStorage(DefaultsKey.notchAgentsClaudeProfile) private var selected = ""
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @State private var entries: [Entry] = []
    @State private var effectiveSelected: String?
    @State private var readID = UUID()
    @State private var invalidFolder = false
    /// The sheet asks Claude Code for limits as it opens; until that answer
    /// lands, an old reading is not shown as if it were the current one.
    @State private var awaitingCheck = true

    private var text: ClaudeAccountStrings { FeatureStrings.claudeAccount(l10n.language) }
    private var agentText: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    private struct Entry: Identifiable {
        let profile: ClaudeAccountProfile
        var identity: ClaudeAccountProfile.Identity?
        var available = true
        var id: String { profile.id }
    }

    private var activeSelection: String {
        effectiveSelected ?? selected
    }

    /// The Claude app's reading can stand in only for the usual login.
    private var usesClaudeApp: Bool {
        usage.claudeProfile.id == activeSelection ? usage.claudeProfile.isUsualLogin : activeSelection.isEmpty
    }

    private var options: [Entry] {
        guard !entries.isEmpty else {
            return [Entry(profile: ClaudeAccountProfile(directory: selected))]
        }
        var options = entries
        if !options.contains(where: { $0.id == activeSelection }) {
            options.append(Entry(profile: ClaudeAccountProfile(directory: activeSelection)))
        }
        return options
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 6) {
                    Text("Claude")
                        .font(.title2.weight(.semibold))
                    Link(destination: URL(string: "https://code.claude.com/docs/en/authentication#log-in-with-multiple-accounts")!) {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                    .focusEffectDisabled()
                    .help(text.multiAccountGuide)
                    .accessibilityLabel(text.multiAccountGuide)
                }
                Text(text.sheetSubtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            // One list of profiles: the selected one says how current its
            // plan usage is, beside its name.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, entry in
                        profileRow(entry, now: context.date)
                        if index < options.count - 1 { Divider() }
                    }
                }
            }
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                Button {
                    chooseFolder()
                } label: {
                    Label(text.chooseFolder, systemImage: "plus")
                }
                .focusEffectDisabled()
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
            refresh()
            usage.checkClaudeAccount()
            // Nothing was asked (paused, offline, or Claude off): show what is known.
            if !usage.claudeAccountChecking { awaitingCheck = false }
        }
        // The service clears "checking" only once the new reading is out.
        .onChange(of: usage.claudeAccountChecking) { _, checking in if !checking { awaitingCheck = false } }
        .onChange(of: usage.snapshot.limits[.claude]?.observedAt) { _, _ in awaitingCheck = false }
        .onChange(of: usage.claudeAppChecked) { _, _ in awaitingCheck = false }
        .onChange(of: selected) { _, _ in refresh() }
        .onChange(of: usage.claudeAccountIdentity) { _, _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .onDisappear { readID = UUID() }
        .alert(text.title, isPresented: $invalidFolder) {} message: { Text(text.invalidFolder) }
    }

    private func profileRow(_ entry: Entry, now: Date) -> some View {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let isSelected = entry.id == activeSelection
        let disambiguateHome = options.contains(where: { $0.profile.isDefault })
            && options.contains(where: { $0.profile.isHomeDefaultDirectory(home: home) })
        let name = (entry.profile.isDefault || (entry.profile.isHomeDefaultDirectory(home: home) && !disambiguateHome))
            ? text.defaultAccount : entry.profile.name(defaultName: text.defaultAccount)
        let pathText = displayPath(for: entry.profile, home: home, disambiguateHome: disambiguateHome)
        let status = isSelected && entry.available ? limitStatus(now: now) : nil
        return HStack(alignment: .center, spacing: Self.iconSpacing) {
            Button {
                selected = entry.id
                effectiveSelected = entry.id
            } label: {
                // The mark is centered on the name and path it selects.
                HStack(alignment: .center, spacing: Self.iconSpacing) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
                        .frame(width: Self.iconWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(name)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .layoutPriority(1)
                            if let status { statusBadge(status) }
                        }
                        Group {
                            if !entry.available {
                                Text(text.invalidFolder).foregroundStyle(Color.orange)
                            } else if let email = entry.identity?.email {
                                Text(email + " · ") + Text(pathText).monospaced()
                            } else {
                                Text(pathText).monospaced()
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        if let detail = status?.detail {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            if let status { accessory(status.action) }
        }
        .padding(.horizontal, Self.rowInset)
        .padding(.vertical, 10)
    }

    /// The four states a profile's plan usage can be in, each with its dot.
    private enum StatusTone { case checking, current, failed, notChecked }
    private enum StatusAction { case refresh, getClaude }
    private struct LimitStatus {
        let tone: StatusTone
        let text: String
        /// Why a check failed, under the profile.
        var detail: String?
        /// Where the reading came from, on hover.
        var source: String?
        var action: StatusAction?
    }

    /// Claude Code's reading of the account is the source. The Claude app's
    /// own file stands in for the default profile only while it is current:
    /// it is written only while that app's menu bar icon is on.
    private func limitStatus(now: Date) -> LimitStatus {
        let limits = usage.snapshot.limits[.claude]
        let account = limits.flatMap { $0.source == .account ? $0.observedAt : nil }
        let fresh: (Date) -> Bool = { now.timeIntervalSince($0) < AgentClaudeAppUsage.freshness }
        let app = usesClaudeApp
            ? [limits?.source == .claudeApp ? limits?.observedAt : nil, usage.claudeAppChecked].compactMap { $0 }.filter(fresh).max()
            : nil
        let current = account.flatMap { fresh($0) ? $0 : nil } ?? app

        if usage.claudeAccountChecking || (awaitingCheck && current == nil) {
            return LimitStatus(tone: .checking, text: text.checkingLimits)
        }
        if let current {
            return LimitStatus(tone: .current, text: agentText.updated(relative(current, now: now)),
                               source: current == account ? text.syncedViaClaudeCode : text.syncedViaClaudeApp,
                               action: .refresh)
        }
        if let failure = usage.claudeAccountFailure {
            let offerApp = failure == .missing && claudeApp == nil && usesClaudeApp
            return LimitStatus(tone: .failed, text: text.checkFailed, detail: agentText.claudeCode(failure),
                               action: offerApp ? .getClaude : .refresh)
        }
        return LimitStatus(tone: .notChecked, text: text.notChecked, action: .refresh)
    }

    private func statusBadge(_ status: LimitStatus) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(dotColor(status.tone))
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(status.text)
                .foregroundStyle(status.tone == .failed ? Color.red : Color.secondary)
                .lineLimit(1)
        }
        .font(.caption)
        .help(status.source ?? "")
    }

    private func dotColor(_ tone: StatusTone) -> Color {
        switch tone {
        case .checking: return .orange
        case .current: return .green
        case .failed: return .red
        case .notChecked: return .secondary.opacity(0.6)
        }
    }

    @ViewBuilder private func accessory(_ action: StatusAction?) -> some View {
        switch action {
        case .refresh: refreshButton
        case .getClaude:
            Button(agentText.getClaude) { NSWorkspace.shared.open(AgentClaudeAppUsage.downloadURL) }
                .controlSize(.small)
                .focusEffectDisabled()
        case nil: EmptyView()
        }
    }

    private static let rowInset: CGFloat = 12
    private static let iconWidth: CGFloat = 20
    private static let iconSpacing: CGFloat = 10

    private var refreshButton: some View {
        Button {
            usage.checkClaudeAccount()
        } label: {
            if usage.claudeAccountChecking {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(usage.claudeAccountChecking)
        .help(text.refreshLimits)
    }

    private func relative(_ date: Date, now: Date) -> String {
        min(date, now).formatted(.relative(presentation: .named, unitsStyle: .abbreviated).locale(locale))
    }

    private func displayPath(for profile: ClaudeAccountProfile, home: URL, disambiguateHome: Bool) -> String {
        if disambiguateHome {
            if profile.isDefault { return "~/.claude.json" }
            if profile.isHomeDefaultDirectory(home: home) { return "~/.claude/.claude.json" }
        }
        if profile.isDefault { return "~/.claude" }
        let homePath = home.standardizedFileURL.path
        let prefix = homePath.hasSuffix("/") ? homePath : homePath + "/"
        if profile.directory.hasPrefix(prefix) {
            return "~/" + profile.directory.dropFirst(prefix.count)
        }
        return profile.directory
    }

    private func refresh() {
        let id = UUID()
        readID = id
        let current = selected
        DispatchQueue.global(qos: .utility).async {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let active = ClaudeAccountProfile(directory: current).resolved(home: home)
            let profiles = [ClaudeAccountProfile(), active]
                + ClaudeAccountProfile.discover(home: home)
            let found = ClaudeAccountProfile.deduplicate(profiles, home: home).map { profile in
                Entry(profile: profile, identity: profile.read(home: home).identity, available: profile.isAvailable(home: home))
            }
            DispatchQueue.main.async {
                guard readID == id else { return }
                // Which account file is current can change while the choice
                // does not. The service moves first, so its limits are never
                // shown under another account.
                if NotchAgentSupport.isEnabled(), usage.claudeProfile != active { usage.syncWithPreferences() }
                entries = found
                effectiveSelected = NotchAgentSupport.isEnabled() ? usage.claudeProfile.id : active.id
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        let home = FileManager.default.homeDirectoryForCurrentUser
        panel.directoryURL = home
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        if let profile = ClaudeAccountProfile.chosen(folder, home: home) {
            selected = profile.directory
        } else {
            invalidFolder = true
        }
    }
}
