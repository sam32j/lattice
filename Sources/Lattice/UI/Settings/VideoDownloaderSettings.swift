// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import SwiftUI

struct VideoDownloaderSettings: View {
    @ObservedObject var model: VideoDownloader
    @ObservedObject var toolchain: ToolchainManager
    @ObservedObject var history: DownloadHistoryStore = .shared
    @ObservedObject var sessions: VideoWebsiteSessions
    @ObservedObject var l10n = L10n.shared

    @AppStorage(DefaultsKey.videoDownloaderEnabled) var enabled = true
    @State var showDownloadConfirmation = false
    @State var skeletonPulsing = false
    @State private var showingMenu = false
    /// A click on the menu button while the menu is open first closes it as a
    /// click outside; this keeps that same click from opening it again.
    @State private var menuClosedAt = Date.distantPast


    init(model: VideoDownloader = .shared, toolchain: ToolchainManager = .shared) {
        self.model = model
        self.toolchain = toolchain
        self.sessions = model.websiteSessions
    }

    var body: some View {
        Group {
            if enabled {
                page
            } else {
                SettingsFeatureEmptyState(title: VideoDownloaderStrings.enableTitle,
                                          symbol: "lattice.video.downloader",
                                          description: VideoDownloaderStrings.enableSubtitle) {
                    Button(SettingsOwnershipStrings.enable(VideoDownloaderStrings.enableTitle, l10n.language)) {
                        enabled = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .toolbar {
            SettingsTitleBarItem(id: "video-downloader-activation") {
                HStack(spacing: 6) {
                    if enabled { menuButton }
                    SettingsTitleBarSwitch(title: VideoDownloaderStrings.enableTitle, isOn: enabled) { enabled = $0 }
                }
                .padding(.horizontal, 8)
            }
        }
        .onChange(of: enabled) { oldValue, isNowEnabled in
            if !isNowEnabled {
                showingMenu = false
                model.teardown()
                toolchain.removeTools()
            } else if !oldValue && isNowEnabled {
                model.refreshDependencies()
                toolchain.checkHealth()
                if !toolchain.dependencies.ready {
                    showDownloadConfirmation = true
                }
            }
        }
        .alert(VideoDownloaderStrings.downloadRequiredTitle, isPresented: $showDownloadConfirmation) {
            Button(VideoDownloaderStrings.cancel, role: .cancel) {
                enabled = false
            }
            Button(VideoDownloaderStrings.continueAction) {
                toolchain.install()
            }
        } message: {
            Text(VideoDownloaderStrings.downloadRequiredBody)
        }
        .onChange(of: showDownloadConfirmation) { wasShowing, isNowShowing in
            if wasShowing && !isNowShowing && !toolchain.dependencies.ready && !toolchain.isInstalling {
                enabled = false
            }
        }
        .sheet(isPresented: $model.showWebsiteSessions) {
            VideoWebsiteSessionsSheet(downloader: model)
        }
        .settingsSearchAliases(["yt-dlp", "download video", "quality", "ffmpeg", "youtube", "video"])
    }

    private var page: some View {
        GeometryReader { geometry in
            let isCompact = geometry.size.width < 540

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content(isCompact: isCompact)
                }
                .frame(maxWidth: 760, alignment: .topLeading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, isCompact ? 14 : 22)
                .padding(.vertical, 22)
            }
            .settingsExpansionAnimation(value: stage)
        }
        .onAppear {
            skeletonPulsing = true
            model.refreshDependencies()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshDependencies()
        }
    }

    @ViewBuilder
    private func content(isCompact: Bool) -> some View {
        if case .installing(_, _, let fraction, let message) = toolchain.state {
            SettingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(VideoDownloaderStrings.gettingReady)
                            .font(.headline)
                        Spacer()
                        Text("\(Int(fraction * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: fraction)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else if !toolchain.dependencies.ready {
            if !showDownloadConfirmation {
                AppManagerStatusCard(leading: {
                    AppManagerSymbolTile(symbol: "wrench.and.screwdriver", tint: .orange)
                }, headline: VideoDownloaderStrings.missingToolsTitle, detail: VideoDownloaderStrings.missingToolsBody) {
                    Button(VideoDownloaderStrings.repairAction) { toolchain.install() }
                        .buttonStyle(.appManager())
                }
                .transition(.settingsReveal)
            }
        } else if case .failed(let error) = toolchain.state {
            AppManagerStatusCard(leading: {
                AppManagerSymbolTile(symbol: "exclamationmark.triangle", tint: .red)
            }, headline: VideoDownloaderStrings.installationFailed, detail: error) {
                HStack(spacing: 8) {
                    Button(VideoDownloaderStrings.keepOff) { enabled = false }
                        .buttonStyle(.appManager(.neutral))
                    Button(VideoDownloaderStrings.retry) { toolchain.install() }
                        .buttonStyle(.appManager())
                }
            }
        } else {
            linkCard
            if model.isFetching || model.info != nil {
                ZStack(alignment: .top) {
                    if model.isFetching {
                        skeletonMediaCard(isCompact: isCompact)
                            .transition(.opacity)
                    } else if let info = model.info {
                        mediaCard(info: info, isCompact: isCompact)
                            .transition(.opacity)
                    }
                }
                .transition(.settingsReveal)
            }
            recentSection
        }
    }

    /// Everything that adds, removes or resizes a card.
    private var stage: [AnyHashable] {
        [model.isFetching, model.info != nil, model.isDownloading, model.output, model.notice, history.items.count]
    }

    // MARK: - Subviews
 
    /// The title bar menu holds the browser session: it is set once and only
    /// matters when a site asks for a sign-in, and then the error card offers
    /// the same sheet, so the page itself stays the link and the downloads.
    private var menuButton: some View {
        Button {
            guard Date().timeIntervalSince(menuClosedAt) > 0.3 else { return }
            showingMenu.toggle()
        } label: {
            Image(systemName: "slider.horizontal.3")
                .foregroundStyle(showingMenu ? Color.accentColor : Color.primary)
        }
        .buttonStyle(FlatSettingsOptionsButtonStyle())
        // The page hands this button first focus as it opens; no ring for that.
        .focusEffectDisabled()
        .help(FeatureStrings.recorder(l10n.language).moreOptions)
        .accessibilityLabel(FeatureStrings.recorder(l10n.language).moreOptions)
        .accessibilityAddTraits(showingMenu ? .isSelected : [])
        .popover(isPresented: $showingMenu, arrowEdge: .bottom) {
            // Sized to its content, so no line ever wraps.
            browserSignInRow
                .fixedSize()
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
        }
        .onChange(of: showingMenu) { _, open in
            if !open { menuClosedAt = Date() }
        }
    }

    private var browserSignInRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 5) {
                    Text(VideoDownloaderStrings.browserSessionTitle)
                        .font(.body)
                        .lineLimit(1)

                    browserSessionStatusSpan
                }

                Text(VideoDownloaderStrings.browserSignInDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            Button(VideoDownloaderStrings.manage) {
                // The sheet takes over from the menu rather than stacking on it.
                showingMenu = false
                model.showWebsiteSessions = true
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .fixedSize()
            // The menu hands Manage first focus as it opens; no ring for that.
            .focusEffectDisabled()
        }
    }

    private var browserSessionStatusSpan: some View {
        let label = sessions.hasSession ? sessions.summaryText : VideoDownloaderStrings.inactive
        let fullPath: String = {
            guard let session = sessions.activeSession else { return label }
            // A saved profile can be an absolute folder or just a profile ID.
            // Default profiles (including Safari) have no stored path, so
            // resolve their real on-disk location for the hover tooltip.
            if session.profile.hasPrefix("/") { return session.profile }
            let detected = VideoWebsiteSessions.detectDefaultProfile(for: session.browser)
            if let profile = detected.profiles.first(where: { $0.id == session.profile }) {
                return profile.path
            }
            return session.profile.isEmpty ? (detected.path ?? label) : session.profile
        }()
        // Fit short names naturally and cap lengthy profile names. Only the
        // label is truncated, in the middle, so both ends remain visible.
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let measuredLabelWidth = (label as NSString).size(withAttributes: [.font: font]).width
        let chipWidth = min(CGFloat(150), ceil(measuredLabelWidth) + 22)

        return HStack(spacing: 4) {
            Circle()
                .fill(sessions.hasSession ? Color.green : Color.secondary)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(sessions.hasSession ? Color.primary : Color.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: chipWidth - 22, alignment: .leading)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .frame(width: chipWidth, alignment: .leading)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        // A plain tooltip with the folder; the home folder reads as ~ so the
        // path fits on one line.
        .help((fullPath as NSString).abbreviatingWithTildeInPath)
    }
}
