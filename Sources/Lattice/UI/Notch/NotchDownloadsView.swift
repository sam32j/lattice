// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchDownloadsSettingsControls: View {
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchDownloadsEnabled) private var enabled = true
    private var text: NotchFilesStrings { FeatureStrings.notchFiles(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(text.downloadsTitle, isOn: $enabled)
                .disabled(!AppFeature.notchDownloads.isAvailable)
            Text(text.downloadsHint).font(.caption).foregroundStyle(.secondary)
            if downloads.folderUnavailable {
                Text(text.folderUnavailable).font(.caption).foregroundStyle(.orange)
            } else if let name = downloads.folderName {
                Label(name, systemImage: "folder").font(.caption).lineLimit(1).truncationMode(.middle)
            }
            HStack {
                Button(text.chooseFolder, action: downloads.chooseFolder)
                if downloads.folderName != nil || downloads.folderUnavailable {
                    Button(text.clearFolder, action: downloads.forgetFolder)
                }
            }.controlSize(.small)
        }
        .onChange(of: enabled) { NotchService.shared.syncWithPreferences() }
    }
}

/// Before a folder is chosen the page says what it will do and offers the one
/// step that starts it, in the same voice as the island's other empty pages.
private struct NotchDownloadsSetupView: View {
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchDownloadsEnabled) private var enabled = true
    private var text: NotchFilesStrings { FeatureStrings.notchFiles(l10n.language) }

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 12) {
                glyph
                copy.multilineTextAlignment(.center)
                actions
            }
            HStack(spacing: 16) {
                glyph
                VStack(alignment: .leading, spacing: 10) {
                    copy.multilineTextAlignment(.leading)
                    actions
                }
            }
        }
        .frame(maxWidth: 360)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var glyph: some View {
        Image(systemName: downloads.folderUnavailable ? "exclamationmark.triangle" : "arrow.down.circle")
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(.white.opacity(0.65))
            .frame(width: 56, height: 56)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityHidden(true)
    }

    private var copy: some View {
        // Off, the page says what Downloads does beside its switch; on, which
        // folder to choose.
        Text(downloads.folderUnavailable ? text.folderUnavailable
             : offersSwitchOnly ? text.downloadsTitle : enabled ? text.downloadsHint : text.downloadsDescription)
            .font(.system(size: 12))
            .foregroundStyle(downloads.folderUnavailable ? Color.orange : .white.opacity(0.65))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Off on a Mac without the feature: there is no folder to choose and
    /// nothing to switch, so the page only names itself.
    private var offersSwitchOnly: Bool { !enabled && !AppFeature.notchDownloads.isAvailable }

    @ViewBuilder private var actions: some View {
        if offersSwitchOnly {
            EmptyView()
        } else if !enabled {
            Toggle(text.downloadsTitle, isOn: $enabled)
                .toggleStyle(.switch)
                .onChange(of: enabled) { NotchService.shared.syncWithPreferences() }
        } else {
            chooseActions
        }
    }

    private var chooseActions: some View {
        HStack(spacing: 8) {
            Button(action: downloads.chooseFolder) {
                Text(text.chooseFolder)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 28)
                    .background(.white.opacity(0.14), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 14))
            if downloads.folderUnavailable {
                Button(action: downloads.forgetFolder) {
                    Text(text.clearFolder)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .contentShape(Capsule())
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 14))
            }
        }
    }
}

struct NotchDownloadsView: View {
    let size: CGSize
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchDownloadsEnabled) private var enabled = true
    @Environment(\.notchSettingsPreview) private var preview
    @Environment(\.notchBand) private var band
    private var text: NotchFilesStrings { FeatureStrings.notchFiles(l10n.language) }
    private var page: NotchDownloadsPageStrings { FeatureStrings.notchDownloadsPage(l10n.language) }

    private var needsSetup: Bool { !enabled || downloads.folderName == nil || downloads.folderUnavailable }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if needsSetup {
                NotchDownloadsSetupView()
            } else {
                // Each minute moves "Saved 2 min ago" on, and a partial file
                // left alone long enough into Earlier.
                TimelineView(.everyMinute) { context in
                    list(now: context.date)
                }
                .notchBand(trailing: {
                    if !band.besideCamera || band.side >= 28 * 2 + 6 {
                        NotchIconButton(symbol: "folder", title: page.openFolder) { downloads.openFolder() }
                    }
                })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.locale, l10n.language.formattingLocale())
        // Another section or a collapse takes the page away; its chooser
        // could no longer return the folder here. Settings keeps its own.
        .onDisappear { if !preview { downloads.cancelNotchFolderChoice() } }
    }

    private func list(now: Date) -> some View {
        let items = downloads.visibleItems(now: now)
        let active = items.filter { NotchDownloadSupport.rowState($0, now: now).inProgress }
        let finished = items.filter { !NotchDownloadSupport.rowState($0, now: now).inProgress }
        return Group {
            if items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 52, height: 52)
                        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityHidden(true)
                    Text(page.noRecent)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if !active.isEmpty {
                            // How many arrive and how many wait, beside the section's name.
                            section(page.inProgress) {
                                Text(NotchDownloadSupport.summary(active, now: now, text: page,
                                                                  language: l10n.language))
                                    .font(.system(size: 11)).monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.42))
                                    .contentTransition(.numericText())
                            }
                            ForEach(active) { row($0, now: now) }
                        }
                        if !finished.isEmpty {
                            // Clear rides the section it empties instead of a row of its own.
                            section(page.downloaded) {
                                Button {
                                    withAnimation(.smooth(duration: 0.25)) { downloads.clearFinished() }
                                } label: {
                                    Text(page.clear)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.6))
                                        .padding(.horizontal, 6)
                                        .frame(height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(NotchButtonStyle(cornerRadius: 6))
                                .padding(.trailing, -6)
                                .help(page.clearHelp)
                                .accessibilityHint(page.clearHelp)
                            }
                            .padding(.top, active.isEmpty ? 0 : 4)
                            ForEach(finished) { row($0, now: now) }
                        }
                    }
                    .padding(.bottom, 4)
                    .animation(.smooth(duration: 0.25), value: items.map(\.id))
                }
                .scrollIndicators(.never)
                .notchScrollEdgeFade()
            }
        }
        .padding(.horizontal, NotchLayout.pageSideInset)
    }

    private func section<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            trailing()
        }
        .lineLimit(1)
        .padding(.horizontal, 2)
        .frame(height: 20)
    }

    private func row(_ item: NotchDownloadItem, now: Date) -> some View {
        NotchDownloadRow(item: item, state: NotchDownloadSupport.rowState(item, now: now),
                         rate: downloads.rates[item.id], now: now, page: page,
                         locale: l10n.language.formattingLocale(), openTitle: l10n.s.shelfActionOpen,
                         revealTitle: l10n.s.mediaOpenInFinder,
                         shelfTitle: AppFeature.shelf.isAvailable ? FeatureStrings.notch(l10n.language).files : nil)
            .transition(.opacity)
    }
}

/// One file on the Downloads page: a tile for its kind, its name with the
/// extension kept in view, its progress or when it arrived, and what can be
/// done with it.
private struct NotchDownloadRow: View {
    let item: NotchDownloadItem
    let state: NotchDownloadRowState
    let rate: Double?
    let now: Date
    let page: NotchDownloadsPageStrings
    let locale: Locale
    let openTitle: String
    let revealTitle: String
    let shelfTitle: String?
    @State private var hovering = false
    private var downloads: NotchDownloadService { .shared }

    var body: some View {
        HStack(alignment: state.inProgress ? .top : .center, spacing: 10) {
            if state == .saved {
                Button(action: open) { summary.contentShape(Rectangle()) }
                    .buttonStyle(NotchButtonStyle(cornerRadius: 8, lifts: false))
                    .help(openTitle)
                    .accessibilityHint(openTitle)
            } else {
                summary
            }
            // The file's actions show under the pointer, so a list of saved
            // files reads as names rather than rows of buttons.
            controls
                .opacity(hovering ? 1 : 0)
                .allowsHitTesting(hovering)
                .accessibilityHidden(true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(hovering ? 0.09 : 0.065),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { hovering = inside } }
        .contextMenu { menu }
        .accessibilityElement(children: .contain)
        .modifier(NotchDownloadRowActions(state: state, revealTitle: revealTitle, page: page,
                                          reveal: reveal, remove: { downloads.removeFromList(item) },
                                          trash: { downloads.trashPartial(item) }))
    }

    private var summary: some View {
        HStack(alignment: state.inProgress ? .top : .center, spacing: 10) {
            NotchDownloadTile(name: item.name, state: state)
            VStack(alignment: .leading, spacing: 4) {
                name
                if state.inProgress {
                    progress
                }
                Text(NotchDownloadSupport.statLine(item, state: state, rate: rate, now: now, text: page,
                                                   locale: locale))
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        let parts = NotchDownloadSupport.nameParts(item.name)
        return HStack(spacing: 0) {
            Text(parts.head).lineLimit(1).truncationMode(.tail)
            if !parts.tail.isEmpty { Text(parts.tail).lineLimit(1).fixedSize() }
        }
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundStyle(.white)
        .help(item.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
    }

    private var progress: some View {
        HStack(spacing: 8) {
            NotchDownloadBar(fraction: item.fraction, moving: state == .downloading)
            if let fraction = item.fraction {
                Text(fraction, format: .percent.precision(.fractionLength(0)).locale(locale))
                    .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(minWidth: 30, alignment: .trailing)
            }
        }
        .frame(height: 14)
    }

    @ViewBuilder private var controls: some View {
        switch state {
        case .saved:
            HStack(spacing: 2) {
                NotchIconButton(symbol: "folder", title: revealTitle, action: reveal)
                NotchIconButton(symbol: "xmark", title: page.removeFromList) {
                    withAnimation(.smooth(duration: 0.25)) { downloads.removeFromList(item) }
                }
            }
        case .stale:
            HStack(spacing: 2) {
                NotchIconButton(symbol: "folder", title: revealTitle, action: reveal)
                NotchIconButton(symbol: "trash", title: page.moveToTrash) { downloads.trashPartial(item) }
            }
        case .downloading, .paused, .stalled:
            EmptyView()
        }
    }

    @ViewBuilder private var menu: some View {
        if state == .saved {
            Button(openTitle, action: open)
        }
        Button(revealTitle, action: reveal)
        if state == .saved, let shelfTitle {
            Button(shelfTitle) { _ = ShelfService.shared.addFiles([item.url]) }
        }
        if state == .saved {
            Divider()
            Button(page.removeFromList) { downloads.removeFromList(item) }
        } else if state == .stale {
            Divider()
            Button(page.moveToTrash) { downloads.trashPartial(item) }
        }
    }

    private func open() {
        if !NSWorkspace.shared.open(item.url) { NSSound.beep() }
    }

    private func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }
}

/// The actions a row shows under the pointer, offered to VoiceOver whether
/// or not the pointer is there.
private struct NotchDownloadRowActions: ViewModifier {
    let state: NotchDownloadRowState
    let revealTitle: String
    let page: NotchDownloadsPageStrings
    let reveal: () -> Void
    let remove: () -> Void
    let trash: () -> Void

    func body(content: Content) -> some View {
        switch state {
        case .saved:
            content
                .accessibilityAction(named: Text(revealTitle), reveal)
                .accessibilityAction(named: Text(page.removeFromList), remove)
        case .stale:
            content
                .accessibilityAction(named: Text(revealTitle), reveal)
                .accessibilityAction(named: Text(page.moveToTrash), trash)
        case .downloading, .paused, .stalled:
            content
        }
    }
}

/// The file's kind as a tinted tile with its extension, and a badge for a
/// file that arrived or one left unfinished.
private struct NotchDownloadTile: View {
    let name: String
    let state: NotchDownloadRowState

    static func tint(_ kind: NotchDownloadSupport.FileKind) -> Color {
        switch kind {
        case .installer: return Color(red: 0.54, green: 0.71, blue: 1)
        case .archive: return Color(red: 1, green: 0.72, blue: 0.30)
        case .document: return Color(red: 1, green: 0.48, blue: 0.48)
        case .code: return Color(red: 0.48, green: 0.88, blue: 0.63)
        case .image: return Color(red: 0.78, green: 0.62, blue: 1)
        case .media: return Color(red: 1, green: 0.55, blue: 0.80)
        case .other: return Color(white: 0.77)
        }
    }

    var body: some View {
        let tint = Self.tint(NotchDownloadSupport.fileKind(name))
        let label = NotchDownloadSupport.tileLabel(name)
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(tint.opacity(0.16))
            if label.isEmpty {
                Image(systemName: "doc").font(.system(size: 13, weight: .semibold))
            } else {
                Text(label).font(.system(size: 8.5, weight: .heavy)).tracking(0.2)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 2)
            }
        }
        .foregroundStyle(tint)
        .frame(width: 32, height: 32)
        .overlay(alignment: .bottomTrailing) { badge.offset(x: 4, y: 4) }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var badge: some View {
        switch state {
        case .saved:
            mark("checkmark", fill: Color(red: 0.19, green: 0.82, blue: 0.35), ink: .black)
        case .stale:
            mark("exclamationmark", fill: Color(white: 0.35), ink: .white)
        case .downloading, .paused, .stalled:
            EmptyView()
        }
    }

    private func mark(_ symbol: String, fill: Color, ink: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 6.5, weight: .black))
            .foregroundStyle(ink)
            .frame(width: 13, height: 13)
            .background(fill, in: Circle())
            .overlay(Circle().stroke(Color(white: 0.07), lineWidth: 2))
    }
}

/// A transfer's bar: filled to its fraction, or, before the size is known,
/// a short run sliding along it while bytes arrive.
private struct NotchDownloadBar: View {
    let fraction: Double?
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let fraction {
            NotchMeter(value: fraction, height: 5, tint: moving ? .white : .white.opacity(0.5))
                .animation(.easeOut(duration: 0.3), value: fraction)
        } else {
            GeometryReader { proxy in
                let run = proxy.size.width * 0.35
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous).fill(.white.opacity(0.14))
                    if moving && !reduceMotion {
                        TimelineView(.animation) { context in
                            let phase = context.date.timeIntervalSinceReferenceDate
                                .truncatingRemainder(dividingBy: 1.3) / 1.3
                            let eased = (1 - cos(phase * .pi * 2)) / 2
                            Capsule(style: .continuous).fill(.white.opacity(0.9))
                                .frame(width: run)
                                .offset(x: (proxy.size.width - run) * eased)
                        }
                    } else {
                        Capsule(style: .continuous).fill(.white.opacity(moving ? 0.9 : 0.5)).frame(width: run)
                    }
                }
            }
            .frame(height: 5)
            .clipShape(Capsule(style: .continuous))
            .accessibilityHidden(true)
        }
    }
}

struct NotchDownloadStrip: View {
    @ObservedObject var service: NotchService
    /// Where the island draws it: its own strip as of the last update, or
    /// another display's when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared

    private var geometry: NotchGeometry { displayGeometry ?? service.compactActivityGeometry }
    /// The arrow keeps the shared gap from the top and bottom edges too.
    private var iconSize: CGFloat {
        min(17, geometry.compactActivityContentHeight - NotchLayout.compactEdgeGap * 2)
    }
    private var iconInset: CGFloat {
        geometry.compactActivityEdgeInset(boxHeight: iconSize, radius: iconSize / 2)
    }

    var body: some View {
        let item = downloads.items.first { $0.active && !$0.completed }
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                if geometry.compactActivityWingWidth >= 40 {
                    Button { service.openActivity(.downloads) } label: {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: iconSize))
                    }
                    .buttonStyle(.plain)

                    if NotchDownloadSupport.showsCompactName(in: geometry) {
                        Button { service.openDefault() } label: {
                            Text(item?.name ?? FeatureStrings.notchFiles(l10n.language).downloadsTitle)
                                .font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.leading, geometry.compactActivityWingWidth >= 40 ? iconInset : 0)
            .padding(.trailing, 4)
            // Each wing anchors to its own edge, so the silhouette's curve
            // decides the margin instead of the content's own width.
            .frame(width: geometry.compactActivityWingWidth, alignment: .leading).clipped()
            Color.clear.frame(width: geometry.compactActivityCameraGap)
            Button { service.openDefault() } label: {
                HStack(spacing: 6) {
                    // The name widens both wings; the bar fills the side the
                    // percentage alone would leave as a band of black.
                    if NotchDownloadSupport.showsCompactName(in: geometry), let fraction = item?.fraction {
                        NotchMeter(value: fraction, height: 4).padding(.leading, 4)
                    } else {
                        Spacer(minLength: 0)
                    }
                    if geometry.compactActivityWingWidth >= 36 {
                        if let fraction = item?.fraction {
                            Text(fraction, format: NotchDownloadSupport.percentFormat(l10n.language))
                                .font(.system(size: NotchDownloadSupport.percentSize, weight: .medium))
                                .monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(NotchDownloadSupport.percentMinimumScale)
                                .layoutPriority(1)
                        } else {
                            ProgressView().controlSize(.mini)
                        }
                    }
                }
                .padding(.trailing, geometry.compactActivityWingWidth >= 36
                                    ? NotchDownloadSupport.percentInset(in: geometry) : 0)
                .frame(width: geometry.compactActivityWingWidth, alignment: .trailing).clipped()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(height: geometry.compactActivityContentHeight)
        .padding(.horizontal, geometry.compactActivityHorizontalPadding)
        .padding(.top, geometry.compactActivityTopPadding)
        .contentShape(Rectangle())
        .accessibilityLabel(item?.name ?? FeatureStrings.notchFiles(l10n.language).downloadsTitle)
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
    }
}
