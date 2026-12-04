// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Standalone Agents settings page under Utilities. Activation lives in the
/// title bar via `FeatureActivationPage`; deep account configuration opens in
/// unified sheets and widget ordering lives in the `Dashboard` subpage.
struct AgentsSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var router = SettingsRouter.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var codexAccounts = CodexProfileLimitsService.shared

    @AppStorage(DefaultsKey.notchAgentsEnabled) private var enabled = false
    @AppStorage(DefaultsKey.notchAgentsClaude) private var claude = true
    @AppStorage(DefaultsKey.notchAgentsClaudeProfile) private var claudeProfile = ""
    @AppStorage(DefaultsKey.notchAgentsCodex) private var codex = true
    @AppStorage(DefaultsKey.notchAgentsCodexProfiles) private var codexProfilesRaw = ""
    @AppStorage(DefaultsKey.notchAgentsOpenCode) private var opencode = true
    @AppStorage(DefaultsKey.notchAgentsCopilot) private var copilot = true
    @AppStorage(DefaultsKey.notchAgentsCursor) private var cursor = true
    @AppStorage(DefaultsKey.notchAgentsAntigravity) private var antigravity = true
    @AppStorage(DefaultsKey.notchAgentsHiddenCards) private var hiddenCards = ""
    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var limitDisplay = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsFinishAlert) private var finishAlert = true
    @AppStorage(DefaultsKey.notchAgentsFinishMinimum) private var finishMinimum = NotchAgentSupport.defaultFinishMinimum
    @AppStorage(DefaultsKey.notchAgentsLimitAlert) private var limitAlert = true
    @AppStorage(DefaultsKey.notchAgentsLimitThreshold) private var limitThreshold = NotchAgentSupport.defaultLimitThreshold
    @AppStorage(DefaultsKey.notchAgentsDailyBudget) private var dailyBudget = 0.0

    @State private var roots: [AgentProvider: Bool] = [:]
    @State private var claudeApp: URL?
    @State private var activeSheet: Sheet?

    private enum Sheet: Identifiable {
        case claude, codex, privacy
        var id: Self { self }
    }

    private var text: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    private var enabledProviderCount: Int {
        [claude, codex, opencode, copilot, cursor, antigravity].filter { $0 }.count
    }

    private var allDashboardCards: [NotchAgentCard] {
        NotchAgentCard.allCases.filter { $0 != .resets }
    }

    private var visibleWidgetCount: Int {
        let hidden = Set(hiddenCards.split(separator: ",").map(String.init))
        return allDashboardCards.filter { !hidden.contains($0.rawValue) }.count
    }

    private var dashboardCaption: String {
        FeatureStrings.agentsSettings(l10n.language).widgets(shown: visibleWidgetCount, of: allDashboardCards.count)
    }

    private var isActive: Bool {
        enabled && AppFeature.notchAgents.isAvailable
    }

    private func setAgentsEnabled(_ isOn: Bool) {
        if isOn && !AppFeature.notchAgents.isAvailable {
            FeatureRuntime.shared.setAvailable([.notchAgents], true)
        }
        enabled = isOn
        syncServices()
        settingsFinishAvailabilityChange()
    }

    var body: some View {
        Group {
            if isActive {
                activeContent
            } else {
                SettingsFeatureEmptyState(title: text.title,
                                          symbol: AppFeature.notchAgents.symbolName,
                                          description: text.settingsDescription) {
                    Button(SettingsOwnershipStrings.enable(text.title, l10n.language)) {
                        setAgentsEnabled(true)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .toolbar {
            SettingsTitleBarItem(id: "feature-activation-notchAgents") {
                SettingsTitleBarSwitch(title: text.title, isOn: isActive) { isOn in
                    setAgentsEnabled(isOn)
                }
                .padding(.horizontal, 8)
            }
        }
    }

    private var activeContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                dashboardCard
                providersCard
                alertsCard
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .settingsExpansionAnimation(value: [finishAlert, limitAlert, claude, codex])
        .onAppear {
            findRoots()
            if claude { findClaudeApp() }
            codexAccounts.synchronize()
            // A reader paused with the island away resumes for this page.
            AgentUsageService.shared.syncWithPreferences()
        }
        .onChange(of: claude) { _, on in if on { findClaudeApp() } }
        .onChange(of: claudeProfile) { _, _ in
            findRoots()
            if claude { findClaudeApp() }
            syncServices()
        }
        .onChange(of: [String(claude), String(codex), String(opencode), String(copilot),
                       String(cursor), String(antigravity)]) { _, _ in
            syncServices()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .claude:
                ClaudeAccountSheet(claudeApp: claudeApp) { activeSheet = nil }
            case .codex:
                CodexAccountsSheet { activeSheet = nil }
            case .privacy:
                AgentsPrivacySheet()
            }
        }
    }

    // MARK: Dashboard Card

    private var dashboardCard: some View {
        SettingsCard {
            SettingsSubpageRow(symbol: "square.grid.2x2", title: FeatureStrings.agentsSettings(l10n.language).dashboard, caption: dashboardCaption) {
                router.request(FeatureSettingsDestination(.agentsDashboard))
            }
        }
    }

    // MARK: Providers Card

    private var providersCard: some View {
        SettingsCard(title: text.agents, headerAccessory: {
            Button {
                activeSheet = .privacy
            } label: {
                Label(FeatureStrings.agentsSettings(l10n.language).privacy, systemImage: "hand.raised")
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
        }) {
            VStack(spacing: 0) {
                providerRow(.claude, isOn: $claude, configurable: true)
                Divider()
                providerRow(.codex, isOn: $codex, configurable: true)
                Divider()
                providerRow(.opencode, isOn: $opencode, configurable: false)
                Divider()
                providerRow(.copilot, isOn: $copilot, configurable: false)
                Divider()
                providerRow(.cursor, isOn: $cursor, configurable: false)
                Divider()
                providerRow(.antigravity, isOn: $antigravity, configurable: false)
            }
        }
        .settingsSectionAnchor(.agentsProviders, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.notchAgents(l10n.language).agents,
                            page: .agents, anchor: .agentsProviders, feature: .notchAgents,
                            aliases: ["Claude", "Codex", "OpenCode", "GitHub Copilot", "Grok Build", "Cursor", "Antigravity", "agy", "AI", "tokens", "limits"])
    }

    private func providerRow(_ provider: AgentProvider, isOn: Binding<Bool>, configurable: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: provider == .claude ? 30 : 3600)) { context in
            let status = providerStatus(provider, isOn: isOn.wrappedValue, now: context.date)
            let warn = status.isWarning
            HStack(spacing: 12) {
                NotchAgentMark(provider: provider, size: 13)
                    .frame(width: 28, height: 28)
                    .background(provider.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.displayName)
                        .font(.body)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(status.dotColor)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(status.label)
                            .font(.caption)
                            .foregroundStyle(warn ? Color.red : Color.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 12)

                if configurable && isOn.wrappedValue {
                    Button(warn ? FeatureStrings.claudeAccount(l10n.language).updateLimits : FeatureStrings.agentsSettings(l10n.language).manage) {
                        activeSheet = provider == .claude ? .claude : .codex
                    }
                    .controlSize(.small)
                    .fixedSize()
                }

                Toggle(provider.displayName, isOn: isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(isOn.wrappedValue && enabledProviderCount <= 1)
            }
            .padding(.vertical, 7)
        }
    }

    private struct ProviderStatus {
        let label: String
        let dotColor: Color
        let isWarning: Bool
    }

    private func providerStatus(_ provider: AgentProvider, isOn: Bool, now: Date = Date()) -> ProviderStatus {
        if provider == .claude && isOn {
            let profile = ClaudeAccountProfile(directory: claudeProfile)
            let strings = FeatureStrings.claudeAccount(l10n.language)
            let name = profile.name(defaultName: strings.defaultAccount)
            let fresh: (Date) -> Bool = { now.timeIntervalSince($0) < AgentClaudeAppUsage.freshness }
            let limits = usage.snapshot.limits[.claude]
            let account = limits.flatMap { $0.source == .account ? $0.observedAt : nil }
            let app = claudeProfile.isEmpty
                ? [limits?.source == .claudeApp ? limits?.observedAt : nil, usage.claudeAppChecked].compactMap { $0 }.filter(fresh).max()
                : nil
            if usage.claudeAccountChecking {
                return ProviderStatus(label: "\(name) · \(strings.checkingLimits)", dotColor: .orange, isWarning: false)
            }
            if let current = account.flatMap({ fresh($0) ? $0 : nil }) ?? app {
                let rel = min(current, now).formatted(.relative(presentation: .named, unitsStyle: .abbreviated).locale(locale))
                return ProviderStatus(label: "\(name) · \(text.updated(rel))", dotColor: .green, isWarning: false)
            }
            if usage.claudeAccountFailure != nil {
                return ProviderStatus(label: "\(name) · \(strings.checkFailed)", dotColor: .red, isWarning: true)
            }
            return ProviderStatus(label: "\(name) · \(strings.notChecked)", dotColor: Color.secondary.opacity(0.45), isWarning: false)
        }
        if provider == .codex && isOn {
            let profiles = CodexAccountProfile.decode(codexProfilesRaw)
            if !profiles.isEmpty {
                let suffix = FeatureStrings.agentsSettings(l10n.language).accounts(profiles.count)
                return ProviderStatus(label: suffix, dotColor: .green, isWarning: false)
            }
            if roots[.codex] == true {
                return ProviderStatus(label: FeatureStrings.agentsSettings(l10n.language).localSessions, dotColor: .green, isWarning: false)
            }
        }
        let found = roots[provider] == true
        return ProviderStatus(label: found ? text.found : text.notFound,
                              dotColor: found ? .green : Color.secondary.opacity(0.45),
                              isWarning: false)
    }

    // MARK: Alerts Card

    private var page: AgentsSettingsStrings { FeatureStrings.agentsSettings(l10n.language) }
    /// The menu value that stands for an alert switched off.
    private static let alertOff: Double = -1

    private var finishChoice: Binding<Double> {
        Binding {
            finishAlert ? finishMinimum : Self.alertOff
        } set: { value in
            finishAlert = value != Self.alertOff
            if value != Self.alertOff { finishMinimum = value }
        }
    }

    private var limitChoice: Binding<Double> {
        Binding {
            limitAlert ? limitThreshold : Self.alertOff
        } set: { value in
            limitAlert = value != Self.alertOff
            if value != Self.alertOff { limitThreshold = value }
        }
    }

    private var alertsCard: some View {
        SettingsCard(symbol: "bell.badge", title: text.alerts) {
            // Spaced as Dock & Applications' rows are.
            VStack(alignment: .leading, spacing: 13) {
                // Each alert is one row: its menu's first choice turns it off.
                SettingsControlRow(title: page.finishAlertTitle) {
                    Picker(page.finishAlertTitle, selection: finishChoice) {
                        Text(text.off).tag(Self.alertOff)
                        ForEach(NotchAgentSupport.finishMinimums, id: \.self) { seconds in
                            Text(seconds == 0 ? page.anyTask
                                 : page.longerThan(AgentFormat.duration(seconds, locale: locale, style: .short)))
                                .tag(seconds)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }

                SettingsControlRow(title: text.limitAlert) {
                    Picker(text.limitAlert, selection: limitChoice) {
                        Text(text.off).tag(Self.alertOff)
                        ForEach(NotchAgentSupport.limitThresholds, id: \.self) { value in
                            // The label already says "plan usage reaches".
                            Text(AgentFormat.percent(value / 100)).tag(value)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }

                SettingsControlRow(title: text.budget) {
                    Picker(text.budget, selection: $dailyBudget) {
                        ForEach(NotchAgentSupport.budgets, id: \.self) { value in
                            Text(value == 0 ? text.off : AgentFormat.cost(value)).tag(value)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding(.leading, MonitorSettings.cardTextInset)
        }
        .settingsSectionAnchor(.agentsAlerts, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.notchAgents(l10n.language).alerts,
                            page: .agents, anchor: .agentsAlerts, feature: .notchAgents,
                            aliases: [FeatureStrings.agentsSettings(l10n.language).finishAlertTitle, FeatureStrings.notchAgents(l10n.language).limitAlert, FeatureStrings.notchAgents(l10n.language).budget, "alerts", "budget", "limit alert"])
    }

    private func findRoots() {
        let found = AgentLogRoot.all(claudeProfile: ClaudeAccountProfile(directory: claudeProfile))
            .filter(\.exists).map(\.provider)
        roots = Dictionary(uniqueKeysWithValues: AgentProvider.allCases.map { ($0, found.contains($0)) })
    }

    /// Whether the Claude app is installed, looked up when the page opens.
    private func findClaudeApp() {
        guard claudeProfile.isEmpty else { claudeApp = nil; return }
        claudeApp = NSWorkspace.shared.urlForApplication(withBundleIdentifier: AgentClaudeAppUsage.bundleIdentifier)
    }

    private func syncServices() {
        AgentUsageService.shared.syncWithPreferences()
        if AppFeature.notch.isAvailable { NotchService.shared.syncWithPreferences() }
    }
}

// MARK: - Dashboard Subpage

/// Subpage under Agents: unified live preview + vertical drag-to-reorder
/// `Widgets` list (with `Left | Used` managed directly on the `Limits` row).
struct AgentsDashboardSettings: View {
    @ObservedObject private var usage = AgentUsageService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchAgentsCardOrder) private var cardOrder = ""
    @AppStorage(DefaultsKey.notchAgentsHiddenCards) private var hiddenCards = ""
    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var limitDisplay = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsCodex) private var codex = true

    private var text: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }

    private var orderedCards: [NotchAgentCard] {
        let stored = cardOrder.split(separator: ",").compactMap { NotchAgentCard(rawValue: String($0)) }
        var seen = Set<NotchAgentCard>()
        return (stored + NotchAgentCard.allCases).filter { $0 != .resets && seen.insert($0).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                previewWell
                widgetsCard
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .onChange(of: [cardOrder, hiddenCards, limitDisplay]) { _, _ in
            if AppFeature.notch.isAvailable { NotchService.shared.syncWithPreferences() }
        }
    }

    private var previewWell: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(text.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                NotchAgentPeriodMenu(surface: .island)
            }
            .padding(.horizontal, 4)

            // As tall as the cards, as the island and the HUD are.
            NotchAgentsView(size: CGSize(width: 460,
                                         height: NotchAgentsView.contentHeight(width: 460).map { $0 > 0 ? $0 : 224 } ?? 224))
                .environment(\.notchSettingsPreview, true)
                .environment(\.colorScheme, .dark)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        }
    }

    private var widgetsCard: some View {
        SettingsCard(title: text.cardsTitle) {
            ReorderableSettingsList(items: orderedCards,
                                    onMove: { cardOrder = $0.map(\.rawValue).joined(separator: ",") },
                                    dividerInset: 50) { card in
                let shown = cardBinding(card).wrappedValue
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .frame(width: 14)
                        .accessibilityHidden(true)

                    Image(systemName: card.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(shown ? Color.accentColor : Color.secondary)
                        .frame(width: 24, height: 24)
                        .background((shown ? Color.accentColor : Color.secondary).opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Text(text.card(card))
                        .foregroundStyle(shown ? .primary : .secondary)

                }
                .frame(minHeight: 38)
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: FeatureStrings.clipboard(l10n.language).moveUp) { moveCard(card, by: -1) }
                .accessibilityAction(named: FeatureStrings.clipboard(l10n.language).moveDown) { moveCard(card, by: 1) }
            } accessory: { card in
                let binding = cardBinding(card)
                if card == .limits && binding.wrappedValue {
                    Picker(text.limitsAs, selection: $limitDisplay) {
                        Text(text.remaining).tag(NotchAgentLimitDisplay.remaining.rawValue)
                        Text(text.used).tag(NotchAgentLimitDisplay.used.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }
                Toggle(text.card(card), isOn: binding)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
        .settingsSectionAnchor(.agentsDashboardWidgets, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.notchAgents(l10n.language).cardsTitle,
                            page: .agentsDashboard, anchor: .agentsDashboardWidgets, feature: .notchAgents,
                            aliases: [FeatureStrings.notchAgents(l10n.language).resetsCard, FeatureStrings.agentsSettings(l10n.language).dashboard, "dashboard", "resets", "cards"])
    }

    private func cardBinding(_ card: NotchAgentCard) -> Binding<Bool> {
        Binding {
            !hiddenCards.split(separator: ",").contains(Substring(card.rawValue))
        } set: { shown in
            var hidden = Set(hiddenCards.split(separator: ",").map(String.init))
            if shown { hidden.remove(card.rawValue) } else { hidden.insert(card.rawValue) }
            withAnimation(reduceMotion ? nil : .settingsExpansion) {
                hiddenCards = hidden.sorted().joined(separator: ",")
            }
        }
    }

    private func moveCard(_ card: NotchAgentCard, by offset: Int) {
        var order = orderedCards
        guard let index = order.firstIndex(of: card), order.indices.contains(index + offset) else { return }
        order.swapAt(index, index + offset)
        cardOrder = order.map(\.rawValue).joined(separator: ",")
    }
}

// MARK: - Dynamic Island Live Activity Subpage

/// Pushed from Dynamic Island → Live Activity → Agents (disabled when Agents is off).
struct NotchAgentsLiveActivitySettings: View {
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var router = SettingsRouter.shared
    @AppStorage(DefaultsKey.notchAgentsEnabled) private var agentsEnabled = false

    private var isActive: Bool {
        agentsEnabled && features.isAvailable(.notchAgents)
    }

    var body: some View {
        Group {
            if isActive {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        NotchAgentsLiveActivityControls()
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(22)
                }
                .toggleStyle(.switch)
            } else {
                Color.clear
            }
        }
        .onAppear {
            if !isActive {
                router.request(FeatureSettingsDestination(.notch), replacingVisit: true)
            }
        }
        .onChange(of: isActive) { _, active in
            if !active {
                router.request(FeatureSettingsDestination(.notch), replacingVisit: true)
            }
        }
    }
}

struct NotchAgentsLiveActivityControls: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchAgentsLiveActivity) private var liveActivity = true
    @AppStorage(DefaultsKey.notchAgentsReadout) private var readout = NotchAgentReadout.elapsed.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var limitDisplay = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitFocus) private var limitFocus = NotchAgentLimitFocus.mostUsed.rawValue
    @AppStorage(DefaultsKey.notchAgentsClaude) private var claude = true
    @AppStorage(DefaultsKey.notchAgentsCodex) private var codex = true
    @AppStorage(DefaultsKey.notchAgentsOpenCode) private var opencode = true
    @AppStorage(DefaultsKey.notchAgentsCopilot) private var copilot = true
    @AppStorage(DefaultsKey.notchAgentsCursor) private var cursor = true

    private var text: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }

    private var sampleProvider: AgentProvider {
        claude ? .claude : codex ? .codex : opencode ? .opencode : copilot ? .copilot : cursor ? .cursor : .antigravity
    }

    var body: some View {
        SettingsCard(title: text.liveTitle, caption: text.liveActivity, headerAccessory: {
            Toggle(text.liveTitle, isOn: $liveActivity)
                .labelsHidden()
                .toggleStyle(.switch)
        }) {
            if liveActivity {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Spacer()
                        NotchAgentStripSample(
                            readout: NotchAgentReadout(rawValue: readout) ?? .elapsed,
                            display: NotchAgentLimitDisplay(rawValue: limitDisplay) ?? .remaining,
                            focus: NotchAgentLimitFocus(rawValue: limitFocus) ?? .mostUsed,
                            provider: sampleProvider
                        )
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    SettingsControlRow(title: text.readout) {
                        Picker(text.readout, selection: $readout) {
                            ForEach(NotchAgentReadout.allCases) { option in
                                Text(text.readout(option)).tag(option.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }

                    Divider()

                    SettingsControlRow(title: text.limitFocus,
                                       caption: FeatureStrings.agentsSettings(l10n.language).limitFocusCaption) {
                        Picker(text.limitFocus, selection: $limitFocus) {
                            ForEach(NotchAgentLimitFocus.allCases) { focus in
                                Text(text.limitFocus(focus)).tag(focus.rawValue)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .fixedSize()
                    }
                }
                .transition(.settingsReveal)
            }
        }
        .settingsSectionAnchor(.agentsLiveActivity, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.notchAgents(l10n.language).liveTitle,
                            page: .notchAgentsLiveActivity, anchor: .agentsLiveActivity,
                            feature: .notchAgents, shownWhen: DefaultsKey.notchAgentsEnabled,
                            shownIf: .agentsEnabled,
                            aliases: [FeatureStrings.notchAgents(l10n.language).readout, FeatureStrings.notchAgents(l10n.language).limitFocus, "live activity", "agents"])
        .settingsExpansionAnimation(value: liveActivity)
        .onChange(of: [String(liveActivity), readout, limitFocus]) { _, _ in
            if AppFeature.notch.isAvailable { NotchService.shared.syncWithPreferences() }
        }
    }
}

// MARK: - Privacy Sheet

private struct AgentsPrivacySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared

    private var text: AgentsSettingsStrings { FeatureStrings.agentsSettings(l10n.language) }

    private var items: [(symbol: String, text: String)] {
        [("lock", text.privacyLogs), ("lock.shield", text.privacyLimits), ("dollarsign.circle", text.privacyValue)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(text.privacy)
                .font(.title2.bold())
                .padding(.horizontal, 24)
                .padding(.top, 20)
            VStack(alignment: .leading, spacing: 20) {
                ForEach(items.indices, id: \.self) { index in
                    privacyParagraph(symbol: items[index].symbol, text: items[index].text)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            Divider()
            HStack {
                Spacer()
                Button(l10n.s.doneButton) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.borderedProminent)
                    .focusEffectDisabled()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .frame(width: 500, height: 340, alignment: .topLeading)
    }

    private func privacyParagraph(symbol: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 16, alignment: .center)
                .padding(.top, 2)
            Text(text)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension NotchAgentCard: PanelOrderItem {}

/// The closed island while an agent works, drawn small beside its option:
/// the mark on one side of the camera and the chosen reading on the other.
/// A turn in progress shows its own numbers; otherwise an example does.
private struct NotchAgentStripSample: View {
    let readout: NotchAgentReadout
    let display: NotchAgentLimitDisplay
    let focus: NotchAgentLimitFocus
    let provider: AgentProvider
    @ObservedObject private var usage = AgentUsageService.shared
    private static let camera: CGFloat = 64

    var body: some View {
        NotchAgentReadoutTimeline(readout: readout) { date in
            let working = usage.snapshot.live.first?.provider ?? provider
            HStack(spacing: 0) {
                NotchAgentGlyph(provider: working, size: 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: Self.camera)
                Text(reading(at: date))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(working.tint)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .frame(width: Self.camera + 116, height: 24)
            .background(NotchShape(attached: true, radius: 9).fill(.black))
            .environment(\.colorScheme, .dark)
        }
        .accessibilityHidden(true)
    }

    private func reading(at now: Date) -> String {
        let snapshot = NotchAgentSupport.stripSampleSnapshot(usage.snapshot, provider: provider, focus: focus, now: now)
        return NotchAgentSupport.stripReading(snapshot, readout: readout, display: display, focus: focus, now: now)
    }
}
