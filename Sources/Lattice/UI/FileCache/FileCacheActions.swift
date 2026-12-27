// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import UniformTypeIdentifiers

/// What a right-click on a file offers beyond opening it: smaller copies,
/// other formats, a ZIP, and the floating window.
final class FileCacheActions: NSObject {
    static let shared = FileCacheActions()
    private var destinationPanel: NSSavePanel?

    /// The media tools that take these files, in their place in a menu.
    func items(for urls: [URL]) -> [NSMenuItem] {
        guard AppFeature.mediaTools.isAvailable, !urls.isEmpty else { return [] }
        let tools = NotchFileToolsService.shared
        let onIsland = tools.offersMediaDrop
        guard onIsland ? tools.canAcceptMediaDrop : LatticeHubItem.media.isAvailable() else { return [] }
        let text = FeatureStrings.fileCache(L10n.shared.language)
        var items = MediaTool.allCases.filter { NotchFileToolsSupport.accepts(urls, for: $0) }.map { tool in
            let (title, symbol): (String, String)
            switch tool {
            case .videoCompressor: (title, symbol) = (text.compressVideo, "arrow.down.right.and.arrow.up.left")
            case .gifMaker: (title, symbol) = (text.makeGIF, "photo.stack")
            case .imageCompressor: (title, symbol) = (text.compressImage, "arrow.down.right.and.arrow.up.left")
            case .textExtractor: (title, symbol) = (text.extractText, "text.viewfinder")
            }
            return item(title, symbol) { [weak self] in self?.open(tool, urls) }
        }
        // Its progress and result show on the island's page.
        if onIsland {
            items.append(item(FeatureStrings.notchFiles(L10n.shared.language).archive + "…", "doc.zipper") { [weak self] in
                self?.archive(urls)
            })
        }
        return items
    }

    func windowItem(showing cache: UUID? = nil) -> NSMenuItem {
        item(FeatureStrings.fileCache(L10n.shared.language).openInWindow, "macwindow.on.rectangle") {
            if let cache { FileCacheService.shared.openCache(cache) }
            NotchService.shared.collapse()
            FileCacheService.shared.showWindow()
        }
    }

    private func item(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = action
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    @objc private func choose(_ sender: NSMenuItem) { (sender.representedObject as? () -> Void)?() }

    /// On the island's page while it keeps the files, in the Hub otherwise.
    private func open(_ tool: MediaTool, _ urls: [URL]) {
        if NotchFileToolsService.shared.offersMediaDrop {
            guard NotchFileToolsService.shared.openMedia(tool, inputs: urls) else { return }
            NotchService.shared.open(.files)
        } else {
            PanelMediaView.receive(tool, inputs: urls)
            LatticeHubService.shared.show(forceFloating: true, initialUtility: .media)
        }
    }

    // MARK: ZIP

    func cancel() {
        destinationPanel?.cancel(nil)
        destinationPanel = nil
    }

    private func archive(_ inputs: [URL]) {
        guard destinationPanel == nil else { return }
        let service = NotchService.shared, multiple = inputs.count > 1
        let panel: NSSavePanel
        if multiple {
            let folder = NSOpenPanel()
            folder.canChooseFiles = false
            folder.canChooseDirectories = true
            folder.allowsMultipleSelection = false
            panel = folder
        } else {
            panel = NSSavePanel()
            panel.allowedContentTypes = [.zip]
            panel.nameFieldStringValue = MediaSupport.uniqueOutputURL(
                in: inputs[0].deletingLastPathComponent(), baseName: inputs[0].lastPathComponent,
                fileExtension: "zip").lastPathComponent
        }
        panel.directoryURL = inputs[0].deletingLastPathComponent()
        panel.message = FeatureStrings.notchFiles(L10n.shared.language).archiveHint
        destinationPanel = panel
        service.keepFileInteractionOpen(true)
        let completed: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            self?.destinationPanel = nil
            service.keepFileInteractionOpen(false)
            guard response == .OK, let destination = panel.url,
                  AppFeature.mediaTools.isAvailable, AppFeature.shelf.isAvailable,
                  NotchSupport.isEnabled() else { return }
            NotchFileToolsService.shared.archive(inputs, destination: destination, directory: multiple)
            service.open(.files)
        }
        guard let island = service.presentationWindow, island.isVisible else {
            NSApp.activate(ignoringOtherApps: true)
            panel.begin(completionHandler: completed)
            return
        }
        // The island floats above ordinary windows, and a sheet would move and
        // reskin it. The panel opens on its own just above it instead, and
        // holds the island open meanwhile.
        panel.level = NSWindow.Level(rawValue: island.level.rawValue + 1)
        // Like the island's other dialogs, it stays up while another app is active.
        panel.hidesOnDeactivate = false
        panel.begin { response in
            completed(response)
            // Dismissal restores the previous key window after this callback.
            DispatchQueue.main.async { if service.expanded { island.makeKey() } }
        }
        NSApp.activate(ignoringOtherApps: true)
        // Activation alone can leave the nonactivating island holding focus.
        panel.makeKeyAndOrderFront(nil)
    }
}
