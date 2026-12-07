// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import Darwin

final class NotchDownloadService: ObservableObject {
    static let shared = NotchDownloadService()

    /// Progress may unpublish on any queue. Only this main-actor boundary
    /// holds the weak UI owner; native callbacks carry a Sendable reference.
    @MainActor private final class ProgressCallbacks {
        weak var owner: NotchDownloadService?
        let generation: UUID

        init(owner: NotchDownloadService, generation: UUID) {
            self.owner = owner
            self.generation = generation
        }

        func published(_ progress: Progress, id: UUID) {
            guard let owner, owner.generation == generation else { return }
            owner.progressObserver?.add(progress, id: id)
        }

        func unpublished(_ id: UUID) {
            guard let owner, owner.generation == generation else { return }
            owner.progressObserver?.remove(id)
        }
    }
    @Published private(set) var items: [NotchDownloadItem] = []
    @Published private(set) var folderName: String?
    @Published private(set) var folderUnavailable = false
    /// Bytes a second for each transfer that is moving, by item id.
    @Published private(set) var rates: [String: Double] = [:]
    /// The page's Clear reached files saved up to this moment.
    @Published private(set) var clearedThrough: Date?
    /// Digests of the files taken off the page's list one by one.
    @Published private(set) var hidden: Set<String> = []
    var onArrival: ((NotchDownloadItem) -> Void)?
    /// A download went away unfinished: cancelled or failed.
    var onFailure: (() -> Void)?

    private var folder: URL?
    private var securityScope = false
    private var directorySource: DispatchSourceFileSystemObject?
    private var fileSources: [URL: DispatchSourceFileSystemObject] = [:]
    private var subscriber: Any?
    private var announcements: NSObjectProtocol?
    private var progressObserver: NotchDownloadProgressObserver?
    private var progressItems: [NotchDownloadItem] = []
    private var folderItems: [NotchDownloadItem] = []
    private var partials: [URL: NotchPartialDownload] = [:]
    private var finished: [NotchDownloadItem] = []
    private var expiry: DispatchWorkItem?
    private var inactivityExpiry: DispatchWorkItem?
    private var scanWork: DispatchWorkItem?
    private var generation = UUID()
    private var rateMeter = NotchDownloadRateMeter()
    private var rateTimer: Timer?
    private var scanning = false
    private var rescan = false
    private var chooser: NSOpenPanel?
    var isChoosingFolder: Bool { chooser != nil }
    private var chooserID = UUID()
    /// The pending chooser was begun from the island's Downloads page.
    private var chooserInNotch = false
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.notch.downloads", qos: .utility)

    private init() {
        let defaults = UserDefaults.standard
        let cleared = defaults.double(forKey: DefaultsKey.notchDownloadsClearedAt)
        clearedThrough = cleared > 0 ? Date(timeIntervalSince1970: cleared) : nil
        hidden = Set(defaults.stringArray(forKey: DefaultsKey.notchDownloadsHidden) ?? [])
    }

    /// Finished transfers recorded after `clearFinished()` so a transfer that
    /// was already in progress when cleared stays visible after its completion
    /// notice expires, even if its folder timestamp predates `clearedThrough`.
    private var completedAfterClear: [URL: Date] = [:]

    /// The rows the Downloads page lists.
    func visibleItems(now: Date = Date()) -> [NotchDownloadItem] {
        let adjusted = items.map { item -> NotchDownloadItem in
            guard let finishedAt = completedAfterClear[item.url.standardizedFileURL],
                  finishedAt > item.date else { return item }
            return NotchDownloadItem(id: item.id, url: item.url, name: item.name,
                                     receivedBytes: item.receivedBytes, fraction: item.fraction,
                                     completed: item.completed, active: item.active, date: finishedAt,
                                     totalBytes: item.totalBytes, paused: item.paused)
        }
        return NotchDownloadSupport.visibleItems(adjusted, clearedThrough: clearedThrough, hidden: hidden, now: now)
    }

    /// Takes every finished and abandoned file off the page's list. Files
    /// saved afterwards show as they arrive; nothing on disk changes.
    func clearFinished() {
        let now = Date()
        // A folder file's date is when it was added, which a clock skewed by
        // the browser can set slightly ahead; cover what is on show and never
        // move an earlier future cutoff backwards.
        let latest = visibleItems(now: now).filter { !NotchDownloadSupport.rowState($0, now: now).inProgress }
            .map(\.date).max() ?? now
        let through = max(now, max(latest, clearedThrough ?? .distantPast))
        clearedThrough = through
        completedAfterClear.removeAll()
        UserDefaults.standard.set(through.timeIntervalSince1970, forKey: DefaultsKey.notchDownloadsClearedAt)
    }

    /// Takes one file off the page's list, leaving it on disk.
    func removeFromList(_ item: NotchDownloadItem) {
        let key = NotchDownloadSupport.hiddenKey(item)
        guard !hidden.contains(key) else { return }
        var order = UserDefaults.standard.stringArray(forKey: DefaultsKey.notchDownloadsHidden) ?? []
        order.removeAll { $0 == key }
        order.append(key)
        if order.count > NotchDownloadSupport.maximumHiddenFiles {
            order.removeFirst(order.count - NotchDownloadSupport.maximumHiddenFiles)
        }
        UserDefaults.standard.set(order, forKey: DefaultsKey.notchDownloadsHidden)
        hidden = Set(order)
    }

    /// Moves an abandoned partial file to the Trash, where it can still be
    /// put back. Anything else stays where it is.
    func trashPartial(_ item: NotchDownloadItem) {
        guard let folder, NotchDownloadSupport.rowState(item, now: Date()) == .stale,
              let expected = NotchDownloadSupport.expectedURL(for: item.url),
              NotchDownloadSupport.isDirectChild(item.url, of: folder) else { NSSound.beep(); return }
        let requested = generation
        let expectedDate = item.date
        let expectedBytes = item.receivedBytes
        let itemPath = item.url.path
        queue.async { [weak self] in
            // Revalidate on the file queue so a resumed or replaced partial is
            // never moved to Trash. Match `scanFolder` for both flat partial
            // files and directory `.download` packages.
            let freshURL = URL(fileURLWithPath: itemPath)
            let stillStale: Bool = {
                guard let values = try? freshURL.resourceValues(forKeys: NotchDownloadSupport.keys),
                      values.isSymbolicLink != true,
                      values.isRegularFile == true || values.isDirectory == true else { return false }
                var payloadValues = values
                if values.isDirectory == true {
                    let payload = freshURL.appendingPathComponent(expected.lastPathComponent)
                    if let found = try? payload.resourceValues(forKeys: NotchDownloadSupport.keys),
                       found.isRegularFile == true, found.isSymbolicLink != true {
                        payloadValues = found
                    }
                }
                guard let mtime = payloadValues.contentModificationDate else { return false }
                let size = payloadValues.isRegularFile == true ? Int64(payloadValues.fileSize ?? 0) : 0
                let unchanged = abs(mtime.timeIntervalSince(expectedDate)) <= 1
                    && (expectedBytes == nil || size == expectedBytes)
                return unchanged && Date().timeIntervalSince(mtime) >= NotchDownloadSupport.staleInterval
            }()
            let moved = stillStale
                && (try? FileManager.default.trashItem(at: freshURL, resultingItemURL: nil)) != nil
            DispatchQueue.main.async {
                guard let self, self.generation == requested else { return }
                if !moved { NSSound.beep() }
                self.scheduleScan()
            }
        }
    }

    func openFolder() {
        guard let folder, NSWorkspace.shared.open(folder) else { NSSound.beep(); return }
    }

    /// A new folder, or none, starts a fresh list.
    private func resetListChoices() {
        clearedThrough = nil
        completedAfterClear.removeAll()
        hidden = []
        UserDefaults.standard.removeObject(forKey: DefaultsKey.notchDownloadsClearedAt)
        UserDefaults.standard.removeObject(forKey: DefaultsKey.notchDownloadsHidden)
    }

    func syncWithPreferences() {
        guard NotchSupport.isEnabled(), AppFeature.notchDownloads.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.notchDownloadsEnabled),
              NotchSupport.modules().contains(.downloads) else { stop(); return }
        guard folder == nil else { return }
        if let bookmark = UserDefaults.standard.data(forKey: DefaultsKey.notchDownloadsFolderBookmark) {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: bookmark,
                                  options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                  relativeTo: nil, bookmarkDataIsStale: &stale), !stale {
                start(url)
                return
            }
        }
        let defaultDownloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
        start(defaultDownloads)
    }

    func chooseFolder() {
        guard chooser == nil, AppFeature.notchDownloads.isAvailable else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.message = FeatureStrings.notchFiles(L10n.shared.language).downloadsHint
        let parent = folderPickerParent()
        let beganInNotch = parent != nil
        let requested = UUID()
        chooserID = requested
        chooser = panel
        chooserInNotch = beganInNotch
        let completed: (NSApplication.ModalResponse) -> Void = { [weak self, weak panel, weak parent] response in
            guard let self, let panel, self.chooser === panel, self.chooserID == requested else { return }
            self.chooser = nil
            self.chooserInNotch = false
            guard !beganInNotch || parent.map(self.canReturnToDownloads) == true else { return }
            if response == .OK, let url = panel.url, AppFeature.notchDownloads.isAvailable {
                do {
                    let data = try url.bookmarkData(options: .withSecurityScope,
                                                    includingResourceValuesForKeys: nil, relativeTo: nil)
                    self.stop()
                    self.resetListChoices()
                    UserDefaults.standard.set(data, forKey: DefaultsKey.notchDownloadsFolderBookmark)
                    UserDefaults.standard.set(true, forKey: DefaultsKey.notchDownloadsEnabled)
                    self.syncWithPreferences()
                    NotchService.shared.syncWithPreferences()
                } catch { self.folderUnavailable = true }
            }
            guard let parent else { return }
            let returnID = self.chooserID
            // Native panel dismissal restores its previous key window after the
            // completion callback. Return on the next turn without changing pin.
            DispatchQueue.main.async { [weak self, weak parent] in
                guard let self, let parent, self.chooserID == returnID, self.chooser == nil,
                      self.canReturnToDownloads(parent) else { return }
                NotchService.shared.open(.downloads, feedback: false)
            }
        }
        if let parent {
            // An attached sheet moves/reskins a borderless island. Keep the
            // chooser independent and above its parent instead, without
            // changing the pin; isChoosingFolder keeps the surface alive.
            panel.level = NSWindow.Level(rawValue: parent.level.rawValue + 1)
            // Like the sheet it replaces, it stays up while another app is active.
            panel.hidesOnDeactivate = false
            panel.begin(completionHandler: completed)
            NSApp.activate(ignoringOtherApps: true)
            // Activation alone can leave the nonactivating island holding focus.
            panel.makeKeyAndOrderFront(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            panel.begin(completionHandler: completed)
        }
    }

    private func folderPickerParent() -> NSWindow? {
        guard let window = NotchService.shared.presentationWindow, canReturnToDownloads(window),
              NSApp.currentEvent?.window === window || NSApp.keyWindow === window else { return nil }
        return window
    }

    private func canReturnToDownloads(_ window: NSWindow) -> Bool {
        let notch = NotchService.shared
        return AppFeature.notchDownloads.isAvailable && NotchSupport.isEnabled()
            && NotchSupport.modules().contains(.downloads) && notch.acceptsUserInteraction
            && notch.presentationWindow === window && window.isVisible
            && notch.expanded && notch.selected == .downloads
    }

    func forgetFolder() {
        stop()
        resetListChoices()
        UserDefaults.standard.removeObject(forKey: DefaultsKey.notchDownloadsFolderBookmark)
        UserDefaults.standard.set(false, forKey: DefaultsKey.notchDownloadsEnabled)
        folderName = nil
        folderUnavailable = false
    }

    private func cancelFolderChoice() {
        chooserID = UUID()
        chooserInNotch = false
        chooser?.cancel(nil)
        chooser = nil
    }

    /// The island's Downloads page went away: a folder chosen now could no
    /// longer return to it and would be dropped in silence, so its chooser
    /// ends with it. One begun in Settings stays up.
    func cancelNotchFolderChoice() {
        guard chooserInNotch, chooser != nil else { return }
        cancelFolderChoice()
    }

    func stop() {
        cancelFolderChoice()
        generation = UUID()
        scanWork?.cancel(); scanWork = nil
        expiry?.cancel(); expiry = nil
        inactivityExpiry?.cancel(); inactivityExpiry = nil
        directorySource?.cancel(); directorySource = nil
        fileSources.values.forEach { $0.cancel() }
        fileSources.removeAll()
        progressObserver?.stop(); progressObserver = nil
        progressItems = []
        if let subscriber { Progress.removeSubscriber(subscriber) }
        subscriber = nil
        if let announcements { DistributedNotificationCenter.default().removeObserver(announcements) }
        announcements = nil
        if let folder, securityScope {
            // Let an already-running file read finish before releasing its scope.
            queue.async { folder.stopAccessingSecurityScopedResource() }
        }
        folder = nil
        securityScope = false
        folderItems.removeAll()
        partials.removeAll()
        finished.removeAll()
        items = []
        rateTimer?.invalidate(); rateTimer = nil
        rateMeter = NotchDownloadRateMeter()
        rates = [:]
        scanning = false
        rescan = false
    }

    private func start(_ url: URL) {
        guard url.isFileURL else { folderUnavailable = true; return }
        securityScope = url.startAccessingSecurityScopedResource()
        guard let source = watch(url, directory: true) else {
            if securityScope { url.stopAccessingSecurityScopedResource() }
            securityScope = false
            folderUnavailable = true
            return
        }
        folder = url.standardizedFileURL
        folderName = url.lastPathComponent
        folderUnavailable = false
        directorySource = source
        let requested = generation
        progressObserver = NotchDownloadProgressObserver(folder: url.standardizedFileURL, queue: queue) { [weak self] items, completed in
            DispatchQueue.main.async {
                guard let self, self.generation == requested else { return }
                self.progressItems = items
                completed.forEach(self.recordCompletion)
                self.refreshItems()
            }
        }
        let callbacks = MainActor.assumeIsolated { ProgressCallbacks(owner: self, generation: generation) }
        subscriber = Progress.addSubscriber(forFileURL: url) { published in
            let id = UUID()
            DispatchQueue.main.async {
                callbacks.published(published, id: id)
            }
            return {
                DispatchQueue.main.async {
                    callbacks.unpublished(id)
                }
            }
        }
        announcements = DistributedNotificationCenter.default().addObserver(
            forName: NotchDownloadSupport.finishedNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, self.generation == requested, let folder = self.folder,
                  let path = note.object as? String else { return }
            self.queue.async { [weak self] in
                let item = NotchDownloadSupport.announcedItem(atPath: path, folder: folder)
                DispatchQueue.main.async {
                    guard let self, self.generation == requested, let item else { return }
                    self.recordCompletion(item)
                    self.refreshItems()
                }
            }
        }
        scheduleScan()
    }

    private func watch(_ url: URL, directory: Bool) -> DispatchSourceFileSystemObject? {
        let descriptor = open(url.path, O_EVTONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
            eventMask: [.write, .extend, .attrib, .rename, .delete, .revoke], queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            if directory, let source = self.directorySource,
               !source.data.intersection([.rename, .delete, .revoke]).isEmpty {
                self.stop()
                self.folderUnavailable = true
            } else { self.scheduleScan() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        return source
    }

    private func scheduleScan() {
        guard folder != nil, scanWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.scanWork = nil
            self?.scan()
        }
        scanWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func scan() {
        guard let folder else { return }
        guard !scanning else { rescan = true; return }
        scanning = true
        let id = generation
        let previous = partials
        let observer = progressObserver
        queue.async { [weak self] in
            let current = NotchDownloadSupport.scanFolder(folder)
            let completed = previous.values.compactMap { old -> NotchDownloadItem? in
                guard current?.partials[old.url] == nil,
                      !FileManager.default.fileExists(atPath: old.url.path),
                      let values = try? old.expectedURL.resourceValues(forKeys: NotchDownloadSupport.keys),
                      values.isRegularFile == true,
                      NotchDownloadSupport.didFinish(old, at: old.expectedURL,
                          resourceID: NotchDownloadSupport.fileIdentity(at: old.expectedURL)) else { return nil }
                return NotchDownloadItem(id: old.expectedURL.path, url: old.expectedURL,
                    name: old.expectedURL.lastPathComponent, receivedBytes: Int64(values.fileSize ?? 0),
                    fraction: 1, completed: true, active: false, date: Date())
            }
            // A partial gone with no file in its place and no other partial
            // taking it over did not finish.
            let failed = current.map { current in
                previous.values.filter { old in
                    current.partials[old.url] == nil
                        && !current.partials.values.contains { $0.expectedURL == old.expectedURL }
                        && !FileManager.default.fileExists(atPath: old.url.path)
                        && !FileManager.default.fileExists(atPath: old.expectedURL.path)
                        && observer?.didFinish(old) != true
                }
            } ?? []
            DispatchQueue.main.async {
                guard let self, self.generation == id else { return }
                self.scanning = false
                guard let current else {
                    self.stop(); self.folderUnavailable = true; return
                }
                self.partials = current.partials
                self.folderItems = current.files
                let watched = Set(current.partials.values.flatMap { [$0.url] + [$0.contentURL].compactMap { $0 } })
                let removed = Set(self.fileSources.keys).subtracting(watched)
                for url in removed { self.fileSources.removeValue(forKey: url)?.cancel() }
                for url in watched where self.fileSources[url] == nil {
                    self.fileSources[url] = self.watch(url, directory: false)
                }
                completed.forEach(self.recordCompletion)
                if !failed.isEmpty {
                    // The publisher may finish just after its partial vanishes.
                    // Wait for its evidence, never for an unrelated arrival.
                    self.queue.asyncAfter(deadline: .now() + 2) { [weak self] in
                        let unfinished = failed.contains { observer?.didFinish($0) != true }
                        DispatchQueue.main.async {
                            guard let self, self.generation == id, unfinished else { return }
                            self.onFailure?()
                        }
                    }
                }
                self.progressObserver?.requestRefresh()
                self.refreshItems()
                if self.rescan { self.rescan = false; self.scheduleScan() }
            }
        }
    }

    private func recordCompletion(_ item: NotchDownloadItem) {
        guard !finished.contains(where: { $0.id == item.id }) else { return }
        completedAfterClear[item.url.standardizedFileURL] = Date()
        finished.insert(item, at: 0)
        finished = Array(finished.prefix(5))
        onArrival?(item)
        expiry?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.finished.removeAll(); self?.expiry = nil; self?.refreshItems()
        }
        expiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    private func refreshItems() {
        guard folder != nil else { return }
        inactivityExpiry?.cancel(); inactivityExpiry = nil
        if let next = partials.values.map({ $0.modified.addingTimeInterval(120) })
            .filter({ $0 > Date() }).min() {
            let work = DispatchWorkItem { [weak self] in self?.refreshItems() }
            inactivityExpiry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.1, next.timeIntervalSinceNow), execute: work)
        }
        var active = progressItems
        var seen = Set<String>()
        active = active.filter { seen.insert($0.id).inserted }
        let represented = Set(active.map { $0.url.standardizedFileURL })
        for partial in partials.values where !represented.contains(partial.url.standardizedFileURL)
            && !represented.contains(partial.expectedURL.standardizedFileURL) {
            active.append(NotchDownloadItem(id: partial.url.path, url: partial.url,
                name: partial.expectedURL.lastPathComponent, receivedBytes: partial.bytes,
                fraction: nil, completed: false, active: Date().timeIntervalSince(partial.modified) < 120,
                date: partial.modified))
        }
        let updated = NotchDownloadSupport.mergedItems(active: active, files: folderItems, finished: finished)
        if items != updated { items = updated }
        measureRates()
    }

    /// Samples every moving transfer, and keeps a slow tick going while any
    /// does so a stalled one loses its speed even when nothing else changes.
    private func measureRates() {
        if rateMeter.record(items, at: ProcessInfo.processInfo.systemUptime) { rates = rateMeter.rates }
        let moving = items.contains { $0.active && !$0.completed }
        if moving, rateTimer == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                guard let self else { return }
                if self.rateMeter.record(self.items, at: ProcessInfo.processInfo.systemUptime) {
                    self.rates = self.rateMeter.rates
                }
            }
            timer.tolerance = 0.3
            RunLoop.main.add(timer, forMode: .common)
            rateTimer = timer
        } else if !moving, let timer = rateTimer {
            timer.invalidate()
            rateTimer = nil
        }
    }
}
