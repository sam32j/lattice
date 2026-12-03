// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

// MARK: - About

struct AboutSettings: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var l10n = L10n.shared
    @State private var showingReleaseNotes = false

    private var feedbackStrings: FeedbackStrings { FeatureStrings.feedback(l10n.language) }

    var body: some View {
        Form {
            Section {
                aboutContent
            }

            UpdatesView()
                .settingsFormSectionAnchor(.aboutUpdates)
                .settingsSearchable(UpdateSettingsStrings.localized(l10n.language).changelog,
                                    anchor: .aboutUpdates,
                                    aliases: ["updates", "release notes", "version", "check for updates"])
        }
        .formStyle(.grouped)
        .settingsSearchAliases(["version", "changelog", "release notes", "feedback", "github"])
        .sheet(isPresented: $showingReleaseNotes) {
            ReleaseNotesSettings()
                .frame(width: 620, height: 600)
        }
    }

    private var aboutContent: some View {
        VStack(spacing: 14) {
            Image(nsImage: AppInfo.icon(isDark: colorScheme == .dark))
                .resizable().scaledToFit().frame(width: 76, height: 76)
            VStack(spacing: 3) {
                Text(AppInfo.name)
                    .font(.title2.bold())
                HStack(spacing: 6) {
                    Text("\(l10n.s.versionPrefix) \(AppInfo.version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if AppInfo.isBeta {
                        Text(l10n.s.betaBadgeLabel)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.18))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }
                if AppInfo.isDeveloperBuild, let commit = AppInfo.buildCommit {
                    // Dev-only: which source commit this build came from. Never shipped.
                    Text(commit)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                }
            }
            HStack(spacing: 12) {
                Button {
                    showingReleaseNotes = true
                } label: {
                    Label(UpdateSettingsStrings.localized(l10n.language).changelog,
                          systemImage: "doc.text.magnifyingglass")
                }
                Button {
                    NSWorkspace.shared.open(AppInfo.repositoryURL)
                } label: {
                    Label("GitHub", systemImage: "link")
                }
                Button {
                    appDelegate()?.openFeedbackWindow()
                } label: {
                    Label(feedbackStrings.openButton, systemImage: "questionmark.bubble")
                }
            }
            Text("©️ Lattice")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}
