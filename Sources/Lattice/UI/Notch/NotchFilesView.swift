// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchFilesView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var shelf = ShelfService.shared
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var archives = NotchFileToolsService.shared
    @ObservedObject private var media = NotchFileToolsService.shared.media
    @ObservedObject private var details = ShelfFileDetails.shared
    @State private var scroll = ShelfTilesScroll()
    @Environment(\.notchSettingsPreview) private var preview
    private var text: NotchFilesStrings { FeatureStrings.notchFiles(l10n.language) }

    var body: some View {
        VStack(spacing: NotchLayout.rowSpacing) {
            if let session = archives.mediaSession, archives.mediaPresented, AppFeature.mediaTools.isAvailable {
                MediaWorkspaceView(compact: true, onClose: archives.closeMedia,
                                   media: media, initialInputs: session.inputs,
                                   initialTool: session.tool, preservesServiceState: true,
                                   acceptsDirectDrops: false, workspace: archives.mediaSelection,
                                   onContentHeightChange: { mediaHeightChanged($0, id: session.id) },
                                   onToolChange: { service.refreshPresentation(transitionContent: .replace) })
                    .id(session.id)
            } else if shelf.currentItems.isEmpty {
                ShelfEmptyPrompt(message: FeatureStrings.notch(l10n.language).dropHint,
                                 lit: service.offeredFileDrop != nil)
                    .background { ShelfDropGlow(lit: service.offeredFileDrop != nil) }
                if shelf.caches.ids.count > 1 { caches }
            } else {
                ShelfTilesView(items: shelf.visibleItems,
                               contentRevision: shelf.contentRevision,
                               selection: shelf.selection,
                               expandedBatches: shelf.expandedBatches,
                               pinnedIDs: shelf.pinnedIDs,
                               revealID: shelf.revealTargetID,
                               revealSerial: shelf.addSerial,
                               detailsRevision: details.revision,
                               sideways: true,
                               scrolled: { if scroll != $0 { scroll = $0 } })
                    .id(shelf.caches.current)
                    .transition(.opacity)
                    .frame(maxHeight: .infinity)
                    .mask { ShelfTilesFade(scroll: scroll, axis: .horizontal) }
                caches
                    .notchBand(trailing: {
                        HStack(spacing: 6) {
                            ShelfShareButton()
                            ShelfTrashButton().disabled(archives.isRunning)
                        }
                        .environmentObject(shelf)
                    })
            }
            if !service.choosingFileDropDestination, !archives.mediaPresented, AppFeature.mediaTools.isAvailable {
                archiveStatus
                if archives.mediaSession != nil {
                    Button(action: archives.showMedia) {
                        Label(text.resumeMedia, systemImage: "wand.and.stars")
                    }.controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.18), value: shelf.caches.current)
        .onAppear { details.load(shelf.leaves) }
        .onChange(of: shelf.contentRevision) { details.load(shelf.leaves) }
        .onChange(of: archives.mediaSession?.id) {
            service.refreshPresentation()
        }
        .onChange(of: archives.mediaPresented) { service.refreshPresentation() }
        .onDisappear {
            // Only the island's own page holds the island open.
            guard !preview else { return }
            ShelfFileActions.shared.cancel()
            service.keepFileInteractionOpen(false)
            if !shelf.isVisible { shelf.leaveEmptyCache() }
        }
        .onChange(of: features.revision) {
            if !AppFeature.mediaTools.isAvailable {
                archives.syncWithPreferences()
                ShelfFileActions.shared.cancel()
            }
        }
    }

    private func mediaHeightChanged(_ height: CGFloat, id: UUID) {
        let previous = archives.mediaContentHeight
        archives.updateMediaHeight(id: id, height: height)
        // Start the native resize in the same layout callback. Waiting for a
        // second SwiftUI update leaves the new controls inside the old frame,
        // and an unrelated preference refresh can settle it without animation.
        if archives.mediaContentHeight != previous { service.refreshPresentation() }
    }

    private var caches: some View {
        ShelfCacheSwitcher(offersWindow: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environmentObject(shelf)
    }

    @ViewBuilder private var archiveStatus: some View {
        if archives.isRunning {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("\(text.archive) · \(archives.completed)/\(archives.total)")
                    .font(.caption).monospacedDigit()
                Spacer()
                Button(l10n.s.uninstallerCancel, action: archives.cancel)
                    .controlSize(.small).disabled(archives.wasCancelled)
            }
        } else if let failure = archives.failure {
            Text(failure).font(.caption).foregroundStyle(.orange).lineLimit(3)
        } else if !archives.outputURLs.isEmpty {
            HStack {
                Label(text.saved, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Spacer()
                Button(l10n.s.mediaOpenInFinder) {
                    NSWorkspace.shared.activateFileViewerSelecting(archives.outputURLs)
                }
            }.font(.caption).controlSize(.small)
        } else if archives.wasCancelled {
            Text(l10n.s.mediaCancelled).font(.caption).foregroundStyle(.secondary)
        }
    }
}
