// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import AppKit
import Combine
import SwiftUI

/// The link field of the Video Downloader, the same on its page, in the
/// floating Hub and in the island: what to do with the link stands inside the
/// field, behind a thin line, like the filter in the app's other search fields.
/// In settings it is a button, as in the link field of Detrack URL. The surface
/// around it comes from the caller.
struct VideoDownloaderSearchBar: View {
    enum Surface {
        case settings, hud, island

        var height: CGFloat { self == .settings ? 38 : VideoDownloader.fieldHeight }
        var font: Font { self == .settings ? .system(.callout, design: .monospaced) : .system(size: 12) }
    }

    @ObservedObject var downloader: VideoDownloader
    @ObservedObject var l10n = L10n.shared
    var surface: Surface = .island
    let isSettingsPreview: Bool
    @State private var clipboardURL: String?
    @State private var clipboardCount: Int?
    @State private var isPresented = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        field
            .onAppear { isPresented = true; refreshClipboard() }
            .onDisappear { isPresented = false; clipboardURL = nil; clipboardCount = nil }
            .onChange(of: downloader.link) { _, value in
                downloader.linkChanged()
                if value.isEmpty { refreshClipboard() }
            }
            .onChange(of: downloader.isSearchInputEnabled) { _, _ in refreshClipboard() }
            .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
                // Only the count is looked at while nothing new was copied.
                if clipboardCount != downloader.clipboardChangeCount() { refreshClipboard() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                refreshClipboard()
            }
    }

    private func refreshClipboard() {
        guard isPresented, !isSettingsPreview, downloader.isSearchInputEnabled, downloader.link.isEmpty else { return }
        clipboardCount = downloader.clipboardChangeCount()
        let current = VideoDownloadRequest.validClipboardURL(read: downloader.readClipboard)
        if clipboardURL != current { clipboardURL = current }
    }

    // MARK: - The action in the field

    private enum Action: Equatable {
        case clear, cancel, searchClipboard, search(enabled: Bool)

        var title: String {
            switch self {
            case .clear: return VideoDownloaderStrings.clear
            case .cancel: return VideoDownloaderStrings.cancel
            case .searchClipboard: return VideoDownloaderStrings.searchClipboardURL
            case .search: return VideoDownloaderStrings.search
            }
        }

        var isEnabled: Bool { self != .search(enabled: false) }

        /// Getting a video is what the field is for; stopping and starting
        /// over stay quiet.
        var leads: Bool { self == .searchClipboard || self == .search(enabled: true) }

        var identifier: String {
            switch self {
            case .clear: return "video-downloader.clear"
            case .searchClipboard: return "video-downloader.paste"
            case .cancel, .search: return "video-downloader.search"
            }
        }
    }

    /// None while a video downloads: its own controls say what can be done.
    private var action: Action? {
        if downloader.isFetching { return .cancel }
        guard downloader.isSearchInputEnabled else { return nil }
        if downloader.hasCurrentSearchResult || downloader.error != nil { return .clear }
        if downloader.link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return clipboardURL != nil ? .searchClipboard : .search(enabled: false)
        }
        return .search(enabled: !downloader.busy)
    }

    private var erasesDraft: Bool {
        !downloader.link.isEmpty && !downloader.isFetching && downloader.isSearchInputEnabled
            && !downloader.hasCurrentSearchResult && downloader.error == nil
    }

    // MARK: - Field

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
                .font(surface == .settings ? .callout : surface.font)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(placeholder, text: $downloader.link)
                .accessibilityIdentifier("video-downloader.url")
                .textFieldStyle(.plain)
                .disableAutocorrection(true)
                .foregroundStyle(.primary)
                .onSubmit { submitLink() }
                .disabled(!downloader.isSearchInputEnabled)
                .clipped()

            if downloader.isFetching {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                    .frame(width: 14, height: 14)
                    .transition(.opacity)
            } else if erasesDraft {
                Button {
                    downloader.link = ""
                    downloader.linkChanged()
                    refreshClipboard()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(VideoDownloaderStrings.clear)
                .transition(.opacity)
            }

            if let action {
                Group {
                    if surface == .settings {
                        settingsButton(action)
                    } else {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(Color.primary.opacity(0.18))
                                .frame(width: 1, height: 13)
                                .accessibilityHidden(true)
                            actionButton(action)
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .transition(.opacity)
            }
        }
        .font(surface.font)
        .padding(.leading, 10)
        .padding(.trailing, action == nil || surface == .settings ? 10 : 0)
        .frame(height: surface.height)
        .opacity(downloader.isSearchInputEnabled ? 1 : 0.5)
        .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: action?.title)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: erasesDraft)
    }

    private var placeholder: String {
        surface == .settings ? FeatureStrings.urlSanitizer(l10n.language).originalPlaceholder
            : VideoDownloaderStrings.urlPlaceholder
    }

    /// Filled once there is a link to get a video from, plain otherwise.
    @ViewBuilder
    private func settingsButton(_ action: Action) -> some View {
        let button = Button(action.title) { perform(action) }
            .controlSize(.small)
            .accessibilityIdentifier(action.identifier)
            .disabled(!action.isEnabled || (downloader.busy && action != .cancel))
        if action == .search(enabled: true) {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private func actionButton(_ action: Action) -> some View {
        Button { perform(action) } label: {
            Text(action.title)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(color(of: action))
                .contentTransition(.opacity)
                .padding(.leading, 10)
                .padding(.trailing, 12)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(VideoDownloaderFieldActionStyle())
        .accessibilityIdentifier(action.identifier)
        .disabled(!action.isEnabled || (downloader.busy && action != .cancel))
    }

    private func color(of action: Action) -> Color {
        guard action.isEnabled else { return .primary.opacity(0.3) }
        return action.leads ? .primary : .secondary
    }

    private func perform(_ action: Action) {
        guard !downloader.busy || action == .cancel else { return }
        switch action {
        case .clear:
            downloader.resetDownloadState()
            refreshClipboard()
        case .cancel:
            downloader.cancel()
        case .searchClipboard:
            downloader.pasteFromClipboard()
            refreshClipboard()
            guard !downloader.link.isEmpty else { return }
            downloader.fetchInfo()
        case .search(let enabled):
            guard enabled else { return }
            submitLink()
        }
    }

    private func submitLink() {
        guard !downloader.busy else { return }
        if downloader.link.isEmpty {
            downloader.pasteFromClipboard()
            refreshClipboard()
            guard !downloader.link.isEmpty else { return }
        }
        downloader.fetchInfo()
    }
}

/// Words in a field that answer the pointer without a plate of their own.
private struct VideoDownloaderFieldActionStyle: ButtonStyle {
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : (hovered && isEnabled ? 0.8 : 1))
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.12), value: hovered)
    }
}
