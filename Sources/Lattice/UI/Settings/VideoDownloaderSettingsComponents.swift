// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The page's cards, laid out like Detrack URL's: a link to work on, what came
/// of it, and what was done lately. The rows and buttons are the App Manager's.
extension VideoDownloaderSettings {
    var linkCard: some View {
        SettingsCard(title: VideoDownloaderStrings.cardTitle) {
            VStack(alignment: .leading, spacing: 10) {
                VideoDownloaderSearchBar(downloader: model, surface: .settings, isSettingsPreview: false)
                    .modifier(VideoDownloaderFieldSurface(downloader: model, surface: .settings))
                if let lookupNotice {
                    lookupFailedLine(lookupNotice)
                } else {
                    Text(VideoDownloaderStrings.supportedSites)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 22)
                }
            }
        }
        .settingsSectionAnchor(.videoDownloaderLink, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.videoDownloader(l10n.language).cardTitle,
                            anchor: .videoDownloaderLink, feature: .videoDownloader,
                            shownWhen: DefaultsKey.videoDownloaderEnabled,
                            aliases: ["get video", "video url", "download link"])
    }

    // MARK: - What went wrong

    /// Set while the link in the field led to no video.
    var lookupNotice: String? {
        model.isFetching || model.info != nil ? nil : model.notice
    }

    private func lookupFailedLine(_ notice: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(notice)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            sessionButton
        }
        .font(.callout)
        .frame(minHeight: 25)
    }

    private func downloadFailedBanner(_ notice: String) -> some View {
        AppManagerBanner(title: VideoDownloaderStrings.downloadFailed, detail: notice) {
            HStack(spacing: 8) {
                sessionButton
                Button(VideoDownloaderStrings.retry, action: model.download)
                    .buttonStyle(.appManager())
            }
        }
    }

    @ViewBuilder
    private var sessionButton: some View {
        if model.websiteFailure != nil {
            Button(model.websiteSessions.hasSession
                   ? VideoDownloaderStrings.tryDifferentSessions
                   : VideoDownloaderStrings.manageSessions) { model.showWebsiteSessions = true }
                .buttonStyle(.appManager(.neutral))
                .fixedSize()
        }
    }

    // MARK: - The video

    func mediaCard(info: VideoDownloadInfo, isCompact: Bool) -> some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 14) {
                videoHeader(isCompact: isCompact) {
                    thumbnailView(duration: info.duration)
                } details: {
                    metadataView(info: info, isCompact: isCompact)
                }

                Divider()

                if model.isDownloading {
                    downloadProgressContent
                } else if let output = model.output {
                    downloadCompleteContent(output: output)
                } else {
                    choices(isCompact: isCompact) {
                        qualityPicker(info: info)
                    } folder: {
                        saveToButton
                    }
                    if let notice = model.notice {
                        downloadFailedBanner(notice)
                    } else {
                        Button(VideoDownloaderStrings.download, action: model.download)
                            .buttonStyle(.appManager())
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
    }

    /// The picture above its details where the page is narrow, else beside them.
    @ViewBuilder
    private func videoHeader<Picture: View, Details: View>(isCompact: Bool, @ViewBuilder picture: () -> Picture,
                                                           @ViewBuilder details: () -> Details) -> some View {
        if isCompact {
            picture()
                .frame(maxWidth: .infinity)
                .aspectRatio(16 / 9, contentMode: .fit)
            details()
        } else {
            HStack(alignment: .top, spacing: 16) {
                picture()
                    .frame(width: 230, height: 130)
                details()
            }
        }
    }

    @ViewBuilder
    private func choices<Quality: View, Folder: View>(isCompact: Bool, @ViewBuilder quality: () -> Quality,
                                                      @ViewBuilder folder: () -> Folder) -> some View {
        if isCompact {
            quality()
            folder()
        } else {
            HStack(alignment: .top, spacing: 16) {
                quality()
                Spacer(minLength: 0)
                folder()
            }
        }
    }

    private func thumbnailView(duration: Double?) -> some View {
        Color.primary.opacity(0.07)
            .overlay {
                if let thumb = model.thumbnailImage {
                    Image(nsImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    playGlyph
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let duration, duration.isFinite, duration > 0 {
                    Text(VideoDownloadRequest.formatDuration(duration))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var playGlyph: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.tertiary)
            .offset(x: 1.5)
            .frame(width: 40, height: 40)
            .background(Color.primary.opacity(0.07), in: Circle())
            .accessibilityHidden(true)
    }

    private func metadataView(info: VideoDownloadInfo, isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !info.sourceLabel.isEmpty {
                Text(info.sourceLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(info.title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(isCompact ? 2 : 3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if model.selectedQuality.isBest {
                    AppManagerChip(text: VideoDownloaderStrings.bestQuality)
                    if let actual = info.qualities.first?.title { AppManagerChip(text: actual) }
                } else {
                    AppManagerChip(text: model.selectedQuality.title)
                }
                if let size = info.estimatedSizeFormatted(for: model.selectedQuality) { AppManagerChip(text: size) }
                AppManagerChip(text: model.selectedQuality.containerTag)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func qualityPicker(info: VideoDownloadInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            label(VideoDownloaderStrings.quality)
            ScrollableVideoQualitySegments(info: info, selectedQuality: model.selectedQuality, spacing: 2,
                                           viewportWidth: 320) { quality in
                let isSelected = model.selectedQuality == quality
                    || (model.selectedQuality.isBest && quality == info.qualities.first)
                Button {
                    model.selectedQuality = quality
                    model.selectedHeight = quality.height != 0 ? quality.height : (info.qualities.first?.height ?? 0)
                } label: {
                    Text(quality.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Color.primary.opacity(isSelected ? 0.12 : 0),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            .frame(height: 32)
            .padding(.horizontal, 1)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private var saveToButton: some View {
        VStack(alignment: .leading, spacing: 6) {
            label(VideoDownloaderStrings.saveTo)
            Button(action: model.chooseDestination) {
                HStack(spacing: 7) {
                    Image(systemName: "folder")
                    Text(folderName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(model.destination?.path ?? VideoDownloaderStrings.defaultFolder)
            .accessibilityLabel(VideoDownloaderStrings.saveTo + ": " + folderName)
        }
        .frame(maxWidth: 235, alignment: .leading)
    }

    private var folderName: String {
        guard let path = model.destination?.path else { return VideoDownloaderStrings.defaultFolder }
        return (path as NSString).abbreviatingWithTildeInPath
    }

    private var downloadProgressContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.isPaused ? VideoDownloaderStrings.paused : VideoDownloaderStrings.downloading)
                Spacer()
                Text(model.downloadProgress?.percentText ?? "\(Int((model.progress ?? 0) * 100))%")
                    .monospacedDigit()
            }
            .font(.system(size: 13, weight: .semibold))

            ProgressView(value: model.progress ?? 0)

            HStack(spacing: 8) {
                // The phase alone would only say "Downloading…" again.
                Text(model.downloadProgress?.formattedDetails
                     ?? (model.phase == VideoDownloaderStrings.downloading ? "" : model.phase))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(model.isPaused ? VideoDownloaderStrings.resume : VideoDownloaderStrings.pause) {
                    if model.isPaused { model.resume() } else { model.pause() }
                }
                Button(VideoDownloaderStrings.cancel, action: model.cancel)
            }
            .buttonStyle(.appManager(.neutral))
        }
    }

    private func downloadCompleteContent(output: URL) -> some View {
        HStack(spacing: 12) {
            AppManagerSymbolTile(symbol: "checkmark", tint: .green)
            VStack(alignment: .leading, spacing: 2) {
                Text(VideoDownloaderStrings.downloadComplete)
                    .font(.system(size: 13, weight: .semibold))
                Text(output.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button(VideoDownloaderStrings.showInFinder) {
                NSWorkspace.shared.activateFileViewerSelecting([output])
            }
            .buttonStyle(.appManager(.neutral))
        }
    }

    // MARK: - While a video is looked up

    /// The card to come, in outline. The field above holds the way to stop.
    func skeletonMediaCard(isCompact: Bool) -> some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 14) {
                Group {
                    videoHeader(isCompact: isCompact) {
                        bone(radius: 10).overlay { playGlyph }
                    } details: {
                        VStack(alignment: .leading, spacing: 8) {
                            bone(width: 70, height: 10)
                            bone(height: 14).frame(maxWidth: 260)
                            bone(width: 160, height: 14)
                            HStack(spacing: 6) {
                                ForEach([44, 48, 60, 40] as [CGFloat], id: \.self) { bone(width: $0, height: 15, radius: 7.5) }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Divider()

                    choices(isCompact: isCompact) {
                        VStack(alignment: .leading, spacing: 8) {
                            bone(width: 44, height: 10)
                            bone(height: 32, radius: 9).frame(maxWidth: isCompact ? 320 : 240)
                        }
                    } folder: {
                        VStack(alignment: .leading, spacing: 8) {
                            bone(width: 48, height: 10)
                            bone(height: 32, radius: 9)
                        }
                        .frame(maxWidth: 235)
                    }
                }
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: skeletonPulsing)
                .accessibilityHidden(true)

                Text(VideoDownloaderStrings.fetchingDetails)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 25)
            }
        }
    }

    private func bone(width: CGFloat? = nil, height: CGFloat? = nil, radius: CGFloat = 4) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.primary.opacity(skeletonPulsing ? 0.05 : 0.1))
            .frame(width: width, height: height)
    }

    // MARK: - Recent downloads

    var recentSection: some View {
        SettingsCard(title: VideoDownloaderStrings.recent, headerAccessory: {
            if !history.items.isEmpty {
                Button(VideoDownloaderStrings.clearHistory) { history.clear() }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }) {
            if history.items.isEmpty {
                Text(VideoDownloaderStrings.recentEmpty)
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(history.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().padding(.leading, 42).padding(.vertical, 6) }
                        recentRow(item)
                    }
                }
            }
        }
        .settingsSectionAnchor(.videoDownloaderRecent, cornerRadius: 16)
        .settingsSearchable(FeatureStrings.videoDownloader(l10n.language).recent,
                            anchor: .videoDownloaderRecent, feature: .videoDownloader,
                            shownWhen: DefaultsKey.videoDownloaderEnabled,
                            aliases: ["download history"])
    }

    private func recentRow(_ item: RecentDownloadItem) -> some View {
        let exists = FileManager.default.fileExists(atPath: item.fileURL.path)
        return HStack(spacing: 12) {
            AppManagerSymbolTile(symbol: item.qualityTag == VideoDownloaderStrings.audioQuality ? "waveform" : "film",
                                 tint: exists ? .accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(exists ? .primary : .secondary)
                    .lineLimit(1)
                Text(item.formattedSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(VideoDownloaderStrings.showInFinder) { history.showInFinder(item) }
                .buttonStyle(.appManager(.neutral))
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button(VideoDownloaderStrings.showInFinder) { history.showInFinder(item) }
            Button(VideoDownloaderStrings.copyFilePath) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.declareLatticeSource()
                NSPasteboard.general.setString(item.fileURL.path, forType: .string)
            }
            Divider()
            Button(VideoDownloaderStrings.removeFromHistory, role: .destructive) { history.remove(item) }
        }
        .help(item.fileURL.path)
    }
}

/// What stands around the link field: the settings page's field, the floating
/// Hub's glass, or the island's, each as its other search fields wear it.
struct VideoDownloaderFieldSurface: ViewModifier {
    @ObservedObject var downloader: VideoDownloader
    let surface: VideoDownloaderSearchBar.Surface

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        switch surface {
        case .settings:
            content
                .background(Color(nsColor: .textBackgroundColor).opacity(0.55), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
        case .hud:
            content.modifier(HubSearchFieldGlass(active: !downloader.link.isEmpty))
        case .island:
            content.modifier(NotchControlSurface(cornerRadius: 10, selected: !downloader.link.isEmpty, interactive: false))
        }
    }
}
