// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// One drop layout shared by Files and editor-only installations.
struct NotchMediaDropTargets: View {
    let canDropOnShelf: Bool
    let optimizationDropAvailable: Bool
    let editorDropAvailable: Bool
    let optimizationAvailable: Bool
    let targetsMediaDrop: Bool
    let targetsEditorDrop: Bool
    var appDrop: NotchAppDrop? = nil
    var targetsAppDrop = false
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        HStack(spacing: NotchFileToolsSupport.dropSpacing) {
            // Without the File Cache, a disk image or app has the island to itself.
            if appDrop == nil || canDropOnShelf {
                target(FeatureStrings.notch(l10n.language).files, symbol: "tray.full",
                       selected: !targetsMediaDrop && !targetsEditorDrop && !targetsAppDrop,
                       available: canDropOnShelf)
            }
            VStack(spacing: NotchFileToolsSupport.dropSpacing) {
                if let appDrop {
                    target(appDrop.isInstall
                               ? FeatureStrings.diskImageInstaller(l10n.language).installButton
                               : l10n.s.homebrewUninstall,
                           symbol: appDrop.isInstall ? "arrow.down.app" : "trash",
                           selected: targetsAppDrop, available: true)
                }
                if optimizationDropAvailable {
                    target(FeatureStrings.notchFiles(l10n.language).optimizeMedia, symbol: "wand.and.stars",
                           selected: targetsMediaDrop, available: optimizationAvailable)
                }
                if editorDropAvailable {
                    target(MediaEditorFileStrings.openInEditor, symbol: "pencil.and.outline",
                           selected: targetsEditorDrop, available: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func target(_ title: String, symbol: String, selected: Bool, available: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 22, weight: .light))
            Text(title).font(.system(size: 12, weight: .medium)).multilineTextAlignment(.center)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Only the one the file is over is lit; the others lie on the island.
        .background { FileCacheDropGlow(lit: selected) }
        .opacity(!available ? 0.35 : selected ? 1 : 0.6)
        .animation(.easeOut(duration: 0.16), value: selected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension NotchMediaDropTargets {
    init(service: NotchService) {
        self.init(canDropOnShelf: service.canDropOnShelf,
                  optimizationDropAvailable: service.optimizationDropAvailable,
                  editorDropAvailable: service.editorDropAvailable,
                  optimizationAvailable: service.optimizationDropAvailable && NotchFileToolsService.shared.canAcceptMediaDrop,
                  targetsMediaDrop: service.targetsMediaDrop, targetsEditorDrop: service.targetsEditorDrop,
                  appDrop: service.appDrop, targetsAppDrop: service.targetsAppDrop)
    }
}
