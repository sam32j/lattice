// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import AVFoundation
import ImageIO
import SwiftUI

/// A bounded, on-demand list of captures. Screenshots live in this cache so
/// copy-only captures can return after their preview closes. Recordings keep
/// only their file path and a small thumbnail, never a second video copy.
final class RecentCaptureService: ObservableObject {
    static let shared = RecentCaptureService()

    @Published private(set) var entries: [RecentCaptureEntry] = []
    /// The capture a reopened list scrolls to, such as the one just edited.
    var revealEntryID: UUID?
    @Published private(set) var shortcutRegistrationFailed = false

    private let manager = FileManager.default
    private let hotkey = QuickToolHotkey(id: 21)
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.recent-captures",
                                      qos: .utility)
    private let generationLock = NSLock()
    private let thumbnailCache = NSCache<NSString, NSImage>()
    private lazy var store = RecentCaptureStore(directoryURL: capturesRoot,
                                                thumbnailDirectoryURL: thumbnailRoot)
    private var clearGeneration = 0

    private init() {
        thumbnailCache.countLimit = ScreenshotSupport.recentCaptureLimit
        hotkey.onPress = { [weak self] in self?.showHistoryWindow() }
        reload()
    }

    func syncWithPreferences() {
        let available = AppFeature.screenshot.isAvailable || AppFeature.screenRecorder.isAvailable
        let enabled = available
            && UserDefaults.standard.bool(forKey: DefaultsKey.recentCapturesShortcutEnabled)
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.recentCapturesShortcut,
                                            fallback: .recentCapturesDefault)
        shortcutRegistrationFailed = !hotkey.sync(enabled: enabled, shortcut: shortcut,
                                                  storageKey: DefaultsKey.recentCapturesShortcut)
    }

    func suspend() {
        hotkey.unregister()
    }

    // MARK: - Hub history entry point

    /// The dedicated capture-history hotkey and existing recovery actions all
    /// open the Hub's Recent captures utility directly. There is no separate
    /// history panel or its own event-monitor/dismissal lifecycle.
    func showHistoryWindow(origin: CapturePresentationRouting.Origin = .external) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.showHistoryWindow(origin: origin) }
            return
        }
        guard LatticeHubItem.recentCaptures.isAvailable() else { return }
        reload()
        if CapturePresentationRouting.opensInIsland(origin: origin) {
            // Close a floating Hub before choosing the Island destination;
            // hiding the Hub resets activeUtility, so set it afterwards.
            if LatticeHubService.shared.isVisible { LatticeHubService.shared.hide() }
            LatticeHubService.shared.activeUtility = .recentCaptures
            NotchService.shared.open(.hub)
        } else if origin == .floatingWindow && LatticeHubService.shared.isVisible {
            // An ordinary tile click within the floating Hub keeps the Hub's
            // navigation crossfade. Hotkeys use the direct-open path below.
            LatticeHubService.shared.opensUtilityDirectly = false
            LatticeHubService.shared.activeUtility = .recentCaptures
        } else {
            LatticeHubService.shared.openRecentCaptures()
        }
    }

    private var capturesRoot: URL? {
        guard let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return base
            .appendingPathComponent("io.github.sam32j.lattice", isDirectory: true)
            .appendingPathComponent("RecentCaptures", isDirectory: true)
    }

    private var thumbnailRoot: URL? {
        guard let base = manager.urls(for: .cachesDirectory, in: .userDomainMask).first
        else { return nil }
        return base
            .appendingPathComponent("io.github.sam32j.lattice", isDirectory: true)
            .appendingPathComponent("RecentCaptures", isDirectory: true)
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    func reload() {
        queue.async { [weak self] in
            guard let self else { return }
            guard self.store.loadIfNeeded() else { return }
            self.pruneMissingEntries()
            self.store.persist()
            self.publish()
        }
    }

    func recordScreenshot(_ capture: ScreenshotSelectionController.Capture) {
        let id = capture.id
        let createdAt = Date()
        let day = Self.dayFormatter.string(from: createdAt)
        let screenshotName = "\(day)/\(id.uuidString).png"
        let thumbnailName = "\(day)/\(id.uuidString)-thumbnail.png"
        let entry = RecentCaptureEntry(
            id: id,
            kind: .screenshot,
            createdAt: createdAt,
            screenshotName: screenshotName,
            recordingPath: nil,
            thumbnailName: thumbnailName,
            scale: Double(capture.scale),
            anchorX: Double(capture.anchorRect.origin.x),
            anchorY: Double(capture.anchorRect.origin.y),
            anchorWidth: Double(capture.anchorRect.width),
            anchorHeight: Double(capture.anchorRect.height))
        let image = capture.image
        let scale = capture.scale

        queue.async { [weak self] in
            guard let self, let root = self.capturesRoot else { return }
            guard self.store.loadIfNeeded() else { return }
            do {
                guard let full = ScreenshotRenderer.pngData(from: image, scale: scale),
                      let smallImage = Self.thumbnail(from: image),
                      let small = ScreenshotRenderer.pngData(from: smallImage, scale: 1)
                else { return }
                try RecentCaptureStore.write(full, to: root.appendingPathComponent(screenshotName))
                if !capture.annotations.isEmpty {
                    try RecentCaptureEditableImage.save(original: full, rendered: full,
                        annotations: capture.annotations, scale: scale,
                        to: RecentCaptureEditableImage.documentURL(for: root.appendingPathComponent(screenshotName)))
                }
                if let storeRoot = self.thumbnailRoot {
                    do {
                        try RecentCaptureStore.write(small, to: storeRoot.appendingPathComponent(thumbnailName))
                    } catch {
                        try? self.manager.removeItem(at: root.appendingPathComponent(screenshotName))
                        try? self.manager.removeItem(at: storeRoot.appendingPathComponent(thumbnailName))
                        throw error
                    }
                }
                self.prepend(entry)
            } catch {
                return
            }
        }
    }

    func saveEditedCapture(
        id: UUID,
        renderedImage: CGImage,
        baseImage: CGImage,
        scale: CGFloat,
        annotations: [ScreenshotSupport.Annotation],
        completion: @escaping (Bool) -> Void
    ) {
        queue.async { [weak self] in
            var succeeded = false
            defer {
                let result = succeeded
                DispatchQueue.main.async { completion(result) }
            }
            guard let self, let root = self.capturesRoot else { return }
            guard self.store.loadIfNeeded() else { return }

            let screenshotName: String
            let thumbnailName: String
            let day: String
            let entry: RecentCaptureEntry

            if let existing = self.store.entries.first(where: { $0.id == id }) {
                let parts = (existing.screenshotName ?? "").split(separator: "/")
                day = parts.count > 1 ? String(parts[0]) : Self.dayFormatter.string(from: existing.createdAt)
                screenshotName = existing.screenshotName ?? "\(day)/\(id.uuidString).png"
                thumbnailName = existing.thumbnailName ?? "\(day)/\(id.uuidString)-thumbnail.png"
                entry = RecentCaptureEntry(id: id, kind: .screenshot, createdAt: existing.createdAt,
                    screenshotName: screenshotName, recordingPath: nil, thumbnailName: thumbnailName,
                    scale: Double(scale), anchorX: existing.anchorX, anchorY: existing.anchorY,
                    anchorWidth: existing.anchorWidth, anchorHeight: existing.anchorHeight)
            } else {
                let createdAt = Date()
                day = Self.dayFormatter.string(from: createdAt)
                screenshotName = "\(day)/\(id.uuidString).png"
                thumbnailName = "\(day)/\(id.uuidString)-thumbnail.png"
                entry = RecentCaptureEntry(
                    id: id,
                    kind: .screenshot,
                    createdAt: createdAt,
                    screenshotName: screenshotName,
                    recordingPath: nil,
                    thumbnailName: thumbnailName,
                    scale: Double(scale),
                    anchorX: nil,
                    anchorY: nil,
                    anchorWidth: nil,
                    anchorHeight: nil
                )

            }

            do {
                guard let renderedData = ScreenshotRenderer.pngData(from: renderedImage, scale: scale),
                      let baseData = ScreenshotRenderer.pngData(from: baseImage, scale: scale),
                      let smallImage = Self.thumbnail(from: renderedImage),
                      let smallData = ScreenshotRenderer.pngData(from: smallImage, scale: 1)
                else { return }

                let renderedURL = root.appendingPathComponent(screenshotName)
                try RecentCaptureEditableImage.save(original: baseData, rendered: renderedData,
                    annotations: annotations, scale: scale,
                    to: RecentCaptureEditableImage.documentURL(for: renderedURL))
                // This PNG is a recovery/export mirror, not an independent edit generation.
                try? RecentCaptureStore.write(renderedData, to: renderedURL)

                if let storeRoot = self.thumbnailRoot {
                    try? RecentCaptureStore.write(smallData, to: storeRoot.appendingPathComponent(thumbnailName))
                }
                self.thumbnailCache.removeObject(forKey: thumbnailName as NSString)

                let previous = self.store.entries
                if let index = self.store.entries.firstIndex(where: { $0.id == id }) {
                    self.store.entries[index] = entry
                } else {
                    self.store.entries.append(entry)
                    self.store.entries.sort { $0.createdAt > $1.createdAt }
                }
                self.pruneMissingEntries()
                guard self.store.persist() else { self.store.entries = previous; return }
                self.publish()
                succeeded = true
            } catch {
                return
            }
        }
    }

    func stashRecording(from sourceURL: URL, preferHardLink: Bool = false,
                        completion: @escaping (URL?) -> Void) {
        let id = UUID()
        let createdAt = Date()
        let day = Self.dayFormatter.string(from: createdAt)
        let ext = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension
        let relativePath = "\(day)/\(id.uuidString).\(ext)"
        let thumbnailName = "\(id.uuidString)-thumbnail.png"
        let generation = currentClearGeneration()
        let committedEntry = RecentCaptureEntry(
            id: id, kind: .recording, createdAt: createdAt,
            screenshotName: nil, recordingPath: relativePath, thumbnailName: nil, scale: nil,
            anchorX: nil, anchorY: nil, anchorWidth: nil, anchorHeight: nil)

        queue.async { [weak self] in
            guard let self, self.currentClearGeneration() == generation,
                  let root = self.capturesRoot,
                  self.store.importRecording(from: sourceURL, entry: committedEntry,
                                             preferHardLink: preferHardLink) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let destination = root.appendingPathComponent(relativePath)
            self.pruneMissingEntries()
            self.store.persist()
            self.publish()
            DispatchQueue.main.async { [weak self] in
                completion(destination)
                // Thumbnail work cannot leave an unindexed movie exposed to cleanup.
                Task { @MainActor [weak self] in
                    let thumbnail = await Self.recordingThumbnail(at: destination)
                    self?.storeRecording(at: destination, recordingPath: relativePath,
                                         id: id, createdAt: createdAt,
                                         thumbnailName: thumbnailName, thumbnail: thumbnail,
                                         generation: generation)
                }
            }
        }
    }

    func recordRecording(at url: URL) {
        guard RecentCaptureStore.isRegularFile(url) else { return }
        RecorderTakeStore.prewarmDragRender(for: url)
        let id = UUID()
        let thumbnailName = "\(id.uuidString)-thumbnail.png"
        let createdAt = Date()
        let generation = currentClearGeneration()

        Task { @MainActor [weak self] in
            let thumbnail = await Self.recordingThumbnail(at: url)
            self?.storeRecording(at: url,
                                 recordingPath: url.standardizedFileURL.path,
                                 id: id,
                                 createdAt: createdAt,
                                 thumbnailName: thumbnailName,
                                 thumbnail: thumbnail,
                                 generation: generation)
        }
    }

    private func storeRecording(at url: URL,
                                recordingPath: String,
                                id: UUID,
                                createdAt: Date,
                                thumbnailName: String,
                                thumbnail: CGImage?,
                                generation: Int) {
        queue.async { [weak self] in
            guard let self, self.currentClearGeneration() == generation,
                  RecentCaptureStore.isRegularFile(url) else { return }
            guard self.store.loadIfNeeded() else { return }
            var storedThumbnail: String?
            if let thumbnail,
               let thumbnailRoot = self.thumbnailRoot,
               let data = ScreenshotRenderer.pngData(from: thumbnail, scale: 1),
               (try? RecentCaptureStore.write(data, to: thumbnailRoot.appendingPathComponent(thumbnailName))) != nil {
                storedThumbnail = thumbnailName
            }
            guard self.currentClearGeneration() == generation else {
                if let storedThumbnail, let thumbnailRoot = self.thumbnailRoot {
                    try? self.manager.removeItem(
                        at: thumbnailRoot.appendingPathComponent(storedThumbnail))
                }
                return
            }
            let entry = RecentCaptureEntry(
                id: id,
                kind: .recording,
                createdAt: createdAt,
                screenshotName: nil,
                recordingPath: recordingPath,
                thumbnailName: storedThumbnail,
                scale: nil,
                anchorX: nil,
                anchorY: nil,
                anchorWidth: nil,
                anchorHeight: nil)
            self.prepend(entry)
        }
    }

    func remove(_ entry: RecentCaptureEntry) {
        queue.async { [weak self] in
            guard let self else { return }
            guard self.store.loadIfNeeded() else { return }
            guard self.store.entries.contains(where: { $0.id == entry.id }) else { return }
            self.store.entries.removeAll { $0.id == entry.id }
            self.store.persist()
            self.publish()
            if entry.kind == .recording, let recordingURL = entry.recordingURL {
                RecorderTakeStore.removeCachedDragRender(for: recordingURL)
            }

            if let name = entry.screenshotName {
                let parts = name.split(separator: "/")
                let prefix = parts.count > 1 ? "\(parts[0])/" : ""
                let baseName = "\(prefix)\(entry.id.uuidString)-base.png"
                let annoName = "\(prefix)\(entry.id.uuidString)-annotations.json"
                if let thumbnailRoot = self.thumbnailRoot {
                    try? self.manager.removeItem(at: thumbnailRoot.appendingPathComponent(baseName))
                    try? self.manager.removeItem(at: thumbnailRoot.appendingPathComponent(annoName))
                    if let thumbName = entry.thumbnailName {
                        try? self.manager.removeItem(at: thumbnailRoot.appendingPathComponent(thumbName))
                        let flatName = URL(fileURLWithPath: thumbName).lastPathComponent
                        if flatName != thumbName {
                            try? self.manager.removeItem(at: thumbnailRoot.appendingPathComponent(flatName))
                        }
                    }
                }
                if let storeRoot = self.capturesRoot {
                    try? self.manager.removeItem(at: storeRoot.appendingPathComponent(baseName))
                    try? self.manager.removeItem(at: storeRoot.appendingPathComponent(annoName))
                }
            } else if let recordingURL = entry.recordingURL {
                self.removeRecordingSidecars(for: recordingURL)
            }
        }
    }

    private func removeRecordingSidecars(for recordingURL: URL) {
        try? manager.removeItem(at: RecorderTakeStore.sidecarPointerURL(for: recordingURL))
        try? manager.removeItem(at: RecorderTakeStore.sidecarTypingURL(for: recordingURL))
        RecorderTakeStore.removeCachedDragRender(for: recordingURL)
    }

    /// Delete a screenshot's Application Support copy and history index on
    /// the history queue. Persisting the new index invokes the store's existing
    /// orphan cleanup for the rendered PNG, editable document and thumbnails.
    /// Call back only when the indexed removal has completed.
    func deleteScreenshot(id: UUID, completion: @escaping (Bool) -> Void) {
        queue.async { [weak self] in
            var succeeded = false
            defer {
                let result = succeeded
                DispatchQueue.main.async { completion(result) }
            }
            guard let self, self.store.loadIfNeeded() else { return }
            guard let entry = self.store.entries.first(where: { $0.id == id }) else {
                // A fresh unsaved draft may not have been indexed.
                succeeded = true
                return
            }
            guard entry.kind == .screenshot,
                  let name = entry.screenshotName,
                  Self.isSafeRelativePath(name),
                  self.capturesRoot != nil else { return }
            let prior = self.store.entries
            self.store.entries.removeAll { $0.id == id }
            guard self.store.persist() else {
                self.store.entries = prior
                return
            }
            // The store normally removes these during persist. If an owned
            // image survives cleanup (e.g. a filesystem permission failure),
            // restore the history entry so the user can retry deletion.
            guard !self.store.hasManagedCaptureFiles(for: id) else {
                self.store.entries = prior
                if let index = self.store.entries.firstIndex(where: { $0.id == id }) {
                    self.store.entries[index].deletionFailed = true
                }
                _ = self.store.persist()
                self.publish()
                return
            }
            if let thumb = entry.thumbnailName {
                self.thumbnailCache.removeObject(forKey: thumb as NSString)
            }
            self.publish()
            succeeded = true
        }
    }

    /// Remove a recording's history entry after a confirmed move to Trash.
    /// The file operation belongs to the caller, so a failed Trash action
    /// cannot silently erase history while leaving the movie on disk.
    func removeRecording(at url: URL) {
        let path = url.standardizedFileURL.path
        queue.async { [weak self] in
            guard let self, self.store.loadIfNeeded() else { return }
            let matches = self.store.entries.filter {
                $0.kind == .recording && $0.recordingURL?.standardizedFileURL.path == path
            }
            guard !matches.isEmpty else { return }
            let ids = Set(matches.map(\.id))
            let previous = self.store.entries
            self.store.entries.removeAll { ids.contains($0.id) }
            guard self.store.persist() else {
                self.store.entries = previous
                return
            }
            for match in matches {
                if let recordingURL = match.recordingURL {
                    self.removeRecordingSidecars(for: recordingURL)
                }
            }
            self.publish()
        }
    }

    struct CaptureDeletionResult {
        let historySaved: Bool
        let failedRecordings: Int
        let managedFilesRemain: Bool

        var succeeded: Bool {
            historySaved && failedRecordings == 0 && !managedFilesRemain
        }
    }

    /// Clear the carousel AND the files behind it. Persisting an empty index
    /// invokes RecentCaptureStore's symlink-safe cleanup of Application Support
    /// images, editable documents, cached thumbnails and stashed recordings.
    /// Recordings indexed by an absolute path live outside that private cache;
    /// move those original movies to Trash instead of silently leaving them.
    /// This is deliberately separate from clear(), whose history-only semantics
    /// are used by settings and other features.
    func clearAndDeleteCaptureFiles(completion: @escaping (CaptureDeletionResult) -> Void) {
        RecorderTakeStore.removeAllCachedDragRenders()
        generationLock.lock()
        clearGeneration &+= 1
        generationLock.unlock()
        queue.async { [weak self] in
            func finish(_ result: CaptureDeletionResult) {
                DispatchQueue.main.async { completion(result) }
            }
            guard let self, self.store.loadIfNeeded() else {
                finish(CaptureDeletionResult(historySaved: false, failedRecordings: 0,
                                             managedFilesRemain: false))
                return
            }
            let previous = self.store.entries
            // Keep absolute-path recordings durably indexed until the Trash
            // operation confirms success. A crash during Trash must not orphan
            // external recordings after history was emptied.
            self.store.entries = previous.filter {
                $0.kind == .recording && $0.recordingPath?.hasPrefix("/") == true
            }
            guard self.store.persist() else {
                self.store.entries = previous
                finish(CaptureDeletionResult(historySaved: false, failedRecordings: 0,
                                             managedFilesRemain: false))
                return
            }
            // The store's cleanup only owns its private capture and cache roots.
            // Older / externally saved recordings are represented by absolute
            // URLs and need an explicit, recoverable move to macOS Trash.
            let absoluteRecordings = Set(previous.compactMap { entry -> String? in
                guard entry.kind == .recording,
                      let path = entry.recordingPath, path.hasPrefix("/") else { return nil }
                return URL(fileURLWithPath: path).standardizedFileURL.path
            })
            var failedPaths = Set<String>()
            for path in absoluteRecordings {
                let file = URL(fileURLWithPath: path)
                guard self.manager.fileExists(atPath: path) else { continue }
                // Do not follow symlinks or delete arbitrary files from a
                // corrupted history.json: only regular movie files qualify.
                guard ["mov", "mp4", "gif"].contains(file.pathExtension.lowercased()),
                      RecentCaptureStore.isRegularFile(file) else {
                    failedPaths.insert(path)
                    continue
                }
                do {
                    try self.manager.trashItem(at: file, resultingItemURL: nil)
                } catch {
                    failedPaths.insert(path)
                }
            }
            // Keep both failed recording moves and screenshots whose owned
            // pixels could not be erased. An error must never leave a private
            // image on disk without a history entry for the retry action.
            let failedImages = Set(previous.compactMap { entry -> UUID? in
                guard entry.kind == .screenshot,
                      self.store.hasManagedCaptureFiles(for: entry.id) else { return nil }
                return entry.id
            })
            self.store.entries = previous.compactMap { entry in
                if entry.kind == .screenshot {
                    guard failedImages.contains(entry.id) else { return nil }
                    var retry = entry
                    retry.deletionFailed = true
                    return retry
                }
                return entry.kind == .recording && entry.recordingPath.map {
                    failedPaths.contains(URL(fileURLWithPath: $0).standardizedFileURL.path)
                } == true ? entry : nil
            }
            let historySaved = self.store.persist()
            let managedFilesRemain = self.store.hasManagedCaptureFiles()
            self.thumbnailCache.removeAllObjects()
            self.publish()
            finish(CaptureDeletionResult(historySaved: historySaved,
                                         failedRecordings: failedPaths.count,
                                         managedFilesRemain: managedFilesRemain))
        }
    }

    func clear() {
        generationLock.lock()
        clearGeneration &+= 1
        generationLock.unlock()
        queue.async { [weak self] in
            guard let self else { return }
            guard self.store.loadIfNeeded() else { return }
            self.store.entries.removeAll()
            self.store.persist()
            self.thumbnailCache.removeAllObjects()
            self.publish()
        }
    }

    func thumbnail(for entry: RecentCaptureEntry) -> NSImage? {
        guard let name = entry.thumbnailName, Self.isSafeRelativePath(name) else { return nil }
        let key = name as NSString
        if let cached = thumbnailCache.object(forKey: key) { return cached }
        if let thumbnailRoot {
            let fileURL = thumbnailRoot.appendingPathComponent(name)
            if let image = NSImage(contentsOf: fileURL) {
                thumbnailCache.setObject(image, forKey: key)
                return image
            }
            let flatName = URL(fileURLWithPath: name).lastPathComponent
            let flatURL = thumbnailRoot.appendingPathComponent(flatName)
            if flatURL != fileURL, let image = NSImage(contentsOf: flatURL) {
                thumbnailCache.setObject(image, forKey: key)
                return image
            }
        }
        if entry.kind == .screenshot, let screenshotName = entry.screenshotName,
           Self.isSafeRelativePath(screenshotName), let capturesRoot,
           let rendered = RecentCaptureEditableImage.renderedImage(at: capturesRoot.appendingPathComponent(screenshotName)),
           let smallCG = Self.thumbnail(from: rendered) {
            let image = NSImage(cgImage: smallCG, size: NSSize(width: smallCG.width, height: smallCG.height))
            thumbnailCache.setObject(image, forKey: key)
            if let thumbnailRoot,
               let data = ScreenshotRenderer.pngData(from: smallCG, scale: 1) {
                try? RecentCaptureStore.write(data, to: thumbnailRoot.appendingPathComponent(name))
            }
            return image
        }
        return nil
    }

    /// The image card is only a preview. Drag from the authoritative rendered
    /// contents when an editable document exists, never a stale PNG mirror.
    static func screenshotDragURL(for entry: RecentCaptureEntry, capturesRoot: URL?) -> URL? {
        guard entry.kind == .screenshot,
              let name = entry.screenshotName, isSafeRelativePath(name),
              name.lowercased().hasSuffix(".png"),
              let capturesRoot else { return nil }
        let url = capturesRoot.appendingPathComponent(name)
        return RecentCaptureStore.isRegularFile(url) ? url : nil
    }

    func prewarmDragRender(for entry: RecentCaptureEntry) {
        guard entry.kind == .recording,
              let url = entry.recordingURL,
              RecentCaptureStore.isRegularFile(url) else { return }
        RecorderTakeStore.prewarmDragRender(for: url)
    }

    func dragItemProvider(for entry: RecentCaptureEntry) -> NSItemProvider? {
        // A recording drags as its file.
        if entry.kind == .recording {
            guard let url = entry.recordingURL, RecentCaptureStore.isRegularFile(url) else { return nil }
            return RecorderTakeStore.dragItemProvider(for: url)
        }
        guard let name = entry.screenshotName, Self.isSafeRelativePath(name),
              entry.kind == .screenshot, let root = capturesRoot else { return nil }
        let rendered = root.appendingPathComponent(name)
        let document = RecentCaptureEditableImage.documentURL(for: rendered)
        guard manager.fileExists(atPath: document.path) else {
            guard let url = Self.screenshotDragURL(for: entry, capturesRoot: root) else { return nil }
            return NSItemProvider(contentsOf: url)
        }
        // `saveEditedCapture` already mirrors the rendered PNG to `rendered` on
        // the background queue. Reuse it directly when up to date so dragging
        // edited screenshots has 0 ms main-thread cost and zero extra temp files.
        if RecentCaptureStore.isRegularFile(rendered),
           let pngDate = (try? manager.attributesOfItem(atPath: rendered.path))?[.modificationDate] as? Date,
           let docDate = (try? manager.attributesOfItem(atPath: document.path))?[.modificationDate] as? Date,
           pngDate >= docDate,
           let provider = NSItemProvider(contentsOf: rendered) {
            return provider
        }
        // Fallback if the mirror PNG is missing or stale.
        if let image = RecentCaptureEditableImage.renderedImage(at: rendered),
           let data = ScreenshotRenderer.pngData(from: image, scale: CGFloat(entry.scale ?? 1)),
           let tempURL = try? ScreenshotSupport.temporaryDragFile(data: data, name: "Capture-\(entry.id.uuidString).png"),
           let provider = NSItemProvider(contentsOf: tempURL) {
            let folder = tempURL.deletingLastPathComponent()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3600) {
                try? FileManager.default.removeItem(at: folder)
            }
            return provider
        }
        // Never fall back to a stale pre-edit PNG when the editable document is newer.
        return nil
    }

    enum HistoryAction { case copy, save, pin, edit, copyText }

    /// Runs a quick action on a stored capture from the list itself, without
    /// opening a preview first.
    func perform(_ action: HistoryAction, on entry: RecentCaptureEntry) {
        switch entry.kind {
        case .screenshot:
            queue.async { [weak self] in
                guard let self else { return }
                let capture = self.loadScreenshot(entry)
                DispatchQueue.main.async {
                    guard let capture else { NSSound.beep(); return }
                    // The editor opens over the desktop, not behind the Hub,
                    // and the Hub comes back where it was when it closes.
                    let restoreHub = action == .edit
                        ? LatticeHubService.shared.hideForEditor(revealing: entry.id) : nil
                    let mapped: ScreenshotQuickPreviewController.Action
                    switch action {
                    case .copy: mapped = .copy
                    case .save: mapped = .save
                    case .pin: mapped = .pin
                    case .edit: mapped = .edit
                    case .copyText:
                        guard AppFeature.screenOCR.isAvailable else { return }
                        ScreenTextService.shared.copyText(from: capture.image)
                        return
                    }
                    ScreenshotService.shared.performHistoryAction(mapped, on: capture, onEditorClose: restoreHub)
                }
            }
        case .recording:
            guard let url = entry.recordingURL, RecentCaptureStore.isRegularFile(url) else {
                remove(entry)
                NSSound.beep()
                return
            }
            switch action {
            case .copy: RecordingFileActions.copy(url)
            case .save: RecordingFileActions.save(url)
            case .edit:
                RecordingFileActions.edit(url, onEditorClose: LatticeHubService.shared.hideForEditor(revealing: entry.id))
            case .pin, .copyText: break
            }
        }
    }

    /// Whether the rendered PNG shows the latest edit: there is no editable
    /// document, or the PNG was written no earlier than it.
    static func renderedMirrorIsCurrent(_ rendered: URL) -> Bool {
        let document = RecentCaptureEditableImage.documentURL(for: rendered)
        let manager = FileManager.default
        guard manager.fileExists(atPath: document.path) else { return true }
        func modified(_ url: URL) -> Date? {
            (try? manager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }
        guard let mirror = modified(rendered), let authority = modified(document) else { return false }
        return mirror >= authority
    }

    /// Opens a stored capture in the system's Quick Look, over the floating
    /// Hub or the island, which stays open meanwhile and afterwards.
    func quickLook(_ entry: RecentCaptureEntry) {
        let hub = LatticeHubService.shared
        let floating = hub.isVisible ? hub.panel : nil
        let owner: NSWindow? = floating ?? NotchService.shared.windowForQuickLook()
        func present(_ show: (@escaping () -> Void) -> Bool) {
            // Close an open preview first: its dismissal puts the Hub's monitors
            // back, and they would then read the new preview as leaving.
            if ScreenshotQuickLookController.shared.isVisible { ScreenshotQuickLookController.shared.close() }
            // Quick Look takes focus; the Hub must not read that as leaving.
            if floating != nil { hub.removeMonitors() }
            let shown = show {
                if let floating, floating.isVisible { hub.installMonitors(for: floating) }
            }
            if !shown {
                if let floating, floating.isVisible { hub.installMonitors(for: floating) }
                NSSound.beep()
            }
        }
        switch entry.kind {
        case .screenshot:
            // The stored rendered PNG carries the edits when it is current:
            // Quick Look then opens it at once, with nothing decoded or
            // re-encoded first. The editable document is the authority, so a
            // mirror older than it goes through the render path instead.
            if let name = entry.screenshotName, Self.isSafeRelativePath(name),
               let rendered = capturesRoot?.appendingPathComponent(name),
               RecentCaptureStore.isRegularFile(rendered),
               Self.renderedMirrorIsCurrent(rendered) {
                present { done in ScreenshotQuickLookController.shared.show(url: rendered, owner: owner, onDismiss: done) }
                return
            }
            queue.async { [weak self] in
                let capture = self?.loadScreenshot(entry)?.presentationCapture
                DispatchQueue.main.async {
                    guard let capture else { NSSound.beep(); return }
                    present { done in
                        ScreenshotQuickLookController.shared.show(image: capture.image, scale: capture.scale,
                                                                  owner: owner, onDismiss: done)
                    }
                }
            }
        case .recording:
            guard let url = entry.recordingURL, RecentCaptureStore.isRegularFile(url) else {
                remove(entry)
                NSSound.beep()
                return
            }
            present { done in ScreenshotQuickLookController.shared.show(url: url, owner: owner, onDismiss: done) }
        }
    }

    /// A file to hand to the share sheet: the recording with its pointer, or the
    /// screenshot as it would be saved, written to a temporary file.
    func shareFile(for entry: RecentCaptureEntry, completion: @escaping (URL?) -> Void) {
        switch entry.kind {
        case .recording:
            guard let url = entry.recordingURL, RecentCaptureStore.isRegularFile(url) else { completion(nil); return }
            if let ready = RecorderTakeStore.finishedRecordingIfReady(for: url) { completion(ready); return }
            Task { @MainActor in completion(await RecorderTakeStore.finishedRecording(for: url)) }
        case .screenshot:
            let strings = FeatureStrings.screenshot(L10n.shared.language)
            queue.async { [weak self] in
                let capture = self?.loadScreenshot(entry)?.presentationCapture
                let url = capture.flatMap {
                    ScreenshotService.temporaryExportFile(image: $0.image, scale: $0.scale, strings: strings)
                }
                DispatchQueue.main.async { completion(url) }
            }
        }
    }

    func open(_ entry: RecentCaptureEntry, inNotch: Bool = false) {
        let destinationIsland = CapturePresentationRouting.opensInIsland(
            origin: inNotch ? .dynamicIsland : .floatingWindow)
        if LatticeHubService.shared.isVisible { LatticeHubService.shared.hide() }
        if inNotch && !destinationIsland && NotchService.shared.expanded,
           NotchService.shared.selected == .hub {
            NotchService.shared.collapse()
        }
        switch entry.kind {
        case .screenshot:
            restoreScreenshot(entry, inNotch: destinationIsland)
        case .recording:
            guard let url = entry.recordingURL, RecentCaptureStore.isRegularFile(url) else {
                remove(entry)
                NSSound.beep()
                return
            }
            appDelegate()?.closePopover(preservingNotch: destinationIsland)
            let thumb = thumbnail(for: entry)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + (destinationIsland ? 0 : 0.12)) {
                RecorderQuickPreviewController.shared.show(url: url, initialThumbnail: thumb,
                                                           inNotch: destinationIsland, openedFromHistory: true)
            }
        }
    }

    private func restoreScreenshot(_ entry: RecentCaptureEntry, inNotch: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            guard let capture = self.loadScreenshot(entry) else {
                let incomplete = self.store.hasManagedCaptureFiles(for: entry.id)
                DispatchQueue.main.async { [weak self] in
                    if incomplete {
                        // A thumbnail or document can survive a failed cleanup:
                        // keep its index entry as the retry handle.
                        // The Island/Hub history is still the active view:
                        // no preview was installed, so do not navigate away.
                        if !inNotch { self?.showHistoryWindow(origin: .floatingWindow) }
                    } else {
                        self?.remove(entry)
                    }
                    NSSound.beep()
                }
                return
            }
            DispatchQueue.main.async {
                appDelegate()?.closePopover(preservingNotch: inNotch)
                DispatchQueue.main.asyncAfter(deadline: .now() + (inNotch ? 0 : 0.12)) {
                    ScreenshotService.shared.restorePreview(capture, inNotch: inNotch)
                }
            }
        }
    }

    private func loadScreenshot(_ entry: RecentCaptureEntry)
        -> ScreenshotSelectionController.Capture? {
        guard entry.kind == .screenshot,
              let name = entry.screenshotName,
              Self.isSafeRelativePath(name),
              let capturesRoot,
              let scale = entry.scale,
              scale.isFinite, scale > 0
        else { return nil }

        let parts = name.split(separator: "/")
        let prefix = parts.count > 1 ? "\(parts[0])/" : ""
        let baseName = "\(prefix)\(entry.id.uuidString)-base.png"
        let annoName = "\(prefix)\(entry.id.uuidString)-annotations.json"
        guard let restored = RecentCaptureEditableImage.load(
            rendered: capturesRoot.appendingPathComponent(name),
            original: capturesRoot.appendingPathComponent(baseName),
            annotations: capturesRoot.appendingPathComponent(annoName),
            legacyOriginal: thumbnailRoot?.appendingPathComponent(baseName),
            legacyAnnotations: thumbnailRoot?.appendingPathComponent(annoName)) else { return nil }

        let anchor = CGRect(
            x: entry.anchorX ?? 0,
            y: entry.anchorY ?? 0,
            width: entry.anchorWidth ?? 0,
            height: entry.anchorHeight ?? 0)
        return ScreenshotSelectionController.Capture(
            id: entry.id,
            image: restored.image,
            scale: CGFloat(restored.scale ?? scale),
            anchorRect: anchor,
            annotations: restored.annotations,
            renderedImage: RecentCaptureEditableImage.renderedImage(at: capturesRoot.appendingPathComponent(name))
        )
    }

    private func pruneMissingEntries() {
        let days = CleanerPolicy.sanitizedScreenshotAgeDays(
            UserDefaults.standard.integer(forKey: DefaultsKey.cleanerScreenshotAgeDays))
        let cutoff = days > 0 ? Date().addingTimeInterval(-Double(days) * 86_400) : nil
        // Failed deletion can leave a readable PNG past the age cutoff, or
        // only a thumbnail. Preserve either as a recoverable history entry.
        let retry = store.entries.filter { entry in
            entry.kind == .screenshot && store.hasManagedCaptureFiles(for: entry.id)
                && (entry.deletionFailed == true || !entryExists(entry))
        }
        let retryIDs = Set(retry.map(\.id))
        let retained = RecentCaptureRetention.entries(
            store.entries.filter { entry in
                guard !retryIDs.contains(entry.id) else { return false }
                // Managed recordings have a durable index and a file in
                // RecentCaptures. A single transient failed file check must
                // never erase that index and trigger orphan-file deletion.
                // Users can still explicitly remove a missing history item.
                if entry.kind == .recording, let path = entry.recordingPath,
                   !path.hasPrefix("/"), RecentCaptureStore.isSafeRelativePath(path) {
                    return true
                }
                return entryExists(entry)
            },
            screenshotCutoff: cutoff,
            recordingLimit: UserDefaults.standard.integer(forKey: DefaultsKey.recentRecordingLimit))
        store.entries = (retained + retry).sorted { $0.createdAt > $1.createdAt }
    }

    private func prepend(_ entry: RecentCaptureEntry) {
        if let path = entry.recordingPath,
           let previous = store.entries.first(where: { $0.recordingPath == path }) {
            store.entries.removeAll { $0.id == previous.id }
        }
        store.entries.append(entry)
        store.entries.sort { $0.createdAt > $1.createdAt }
        pruneMissingEntries()
        store.persist()
        publish()
    }

    private func entryExists(_ entry: RecentCaptureEntry) -> Bool {
        switch entry.kind {
        case .screenshot:
            guard let name = entry.screenshotName, Self.isSafeRelativePath(name), let capturesRoot else { return false }
            let rendered = capturesRoot.appendingPathComponent(name)
            return RecentCaptureStore.isRegularFile(rendered)
                || RecentCaptureStore.isRegularFile(RecentCaptureEditableImage.documentURL(for: rendered))
        case .recording:
            guard let url = entry.recordingURL else { return false }
            return RecentCaptureStore.isRegularFile(url)
        }
    }

    private static func isSafeRelativePath(_ name: String) -> Bool {
        RecentCaptureStore.isSafeRelativePath(name)
    }

    private func publish() {
        // The history carousel/list always shows every retained capture.
        // File Cache is a separate File Cache feature and never filters history.
        let value = store.entries
        DispatchQueue.main.async { [weak self] in
            self?.entries = value
        }
    }

    private func currentClearGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        return clearGeneration
    }

    private static func thumbnail(from image: CGImage) -> CGImage? {
        let maximum = CGFloat(360)
        let longest = CGFloat(max(image.width, image.height))
        let factor = min(1, maximum / max(1, longest))
        let width = max(1, Int((CGFloat(image.width) * factor).rounded()))
        let height = max(1, Int((CGFloat(image.height) * factor).rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func recordingThumbnail(at url: URL) async -> CGImage? {
        if url.pathExtension.lowercased() == "gif" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 360,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 360, height: 360)
        return try? await generator.image(at: .zero).image
    }
}
