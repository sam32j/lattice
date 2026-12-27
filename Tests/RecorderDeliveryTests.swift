// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Uses production delivery methods extracted by generate_sources.py with
/// lightweight file, preview, clipboard and preference doubles.
enum RecorderDeliveryTests {
    enum DefaultsKey {
        static let recorderAddToFileCache = "recorderAddToFileCache"
        static let shelfEnabled = "shelfEnabled"
        static let recorderSaveAutomatically = "recorderSaveAutomatically"
        static let recorderOpenEditor = "recorderOpenEditor"
        static let recorderCopyAfterRecording = "recorderCopyAfterRecording"
    }
    enum AppFeature {
        enum shelf { static let isAvailable = true }
    }
    final class RecorderQuickPreviewModel {
        enum Handover { case copy, save }
        var handover: Handover?
    }
    class PreviewState {
        let model = RecorderQuickPreviewModel()
        var dismissWork: DispatchWorkItem?
        var closed = false, resumed = false
        var url: URL?
        var presentationID = UUID()
        func completeQuickAction() { closed = true }
        func scheduleAutoDismiss() { resumed = true }
    }
    final class RecorderTakeStore {
        struct Take {
            let id: UUID; let videoURL: URL; let startedAt: Date = Date()
            var pointerURL = URL(fileURLWithPath: "/no-pointer.bin")
        }
        /// Recordings whose pointer is still being drawn, and who waits for it.
        static var drawing: [URL: URL] = [:]
        static var waiting: [CheckedContinuation<Void, Never>] = []
        static func finishedRecordingIfReady(for url: URL) -> URL? { drawing[url] == nil ? url : nil }
        @MainActor static func finishedRecording(for url: URL) async -> URL {
            guard let finished = drawing[url] else { return url }
            await withCheckedContinuation { waiting.append($0) }
            return finished
        }
        static func finishDrawing() { let ready = waiting; waiting = []; ready.forEach { $0.resume() } }
        static let shared = RecorderTakeStore()
        private let lock = NSLock()
        private var owned: Set<UUID>?
        var deleted: [UUID] = []
        func delete(_ take: Take) { deleted.append(take.id) }
        var sidecars: [URL] = []
        func saveSidecars(from take: Take, alongside videoURL: URL) { sidecars.append(videoURL) }
        static func prewarmDragRender(for url: URL) {}
        func sweep(keeping ids: Set<UUID>) { lock.lock(); owned = ids; lock.unlock() }
        func result() -> Set<UUID>? { lock.lock(); defer { lock.unlock() }; return owned }
        func reset() { lock.lock(); owned = nil; lock.unlock() }
    }
    final class RecentCaptureService {
        static let shared = RecentCaptureService()
        var replies: [(URL?) -> Void] = []
        var prefersHardLink: [Bool] = []
        func stashRecording(from url: URL, preferHardLink: Bool = false,
                            completion: @escaping (URL?) -> Void) {
            prefersHardLink.append(preferHardLink)
            replies.append(completion)
        }
    }
    final class FileCacheService {
        static let shared = FileCacheService()
        var copies: [URL] = []
        func shelveRecordingCopy(from source: URL) { copies.append(source) }
    }
    enum RecorderFileCopy {
        static var copies: [(from: URL, to: URL)] = []
        static func save(from: URL, to: URL, replacing: Bool) throws {
            copies.append((from, to))
        }
    }
    enum CaptureSaveLocation {
        enum Failure: Error { case notSelected, notWritable }
        static func presentSaveError(_ error: Error) {}
        static func withFolder<T>(_ operation: (URL) throws -> T) throws -> T {
            try operation(URL(fileURLWithPath: "/exports", isDirectory: true))
        }
    }
    enum CaptureSaveNaming {
        enum Media { case recording }
        static func copyFile(from source: URL, in folder: URL, date: Date,
                             media: Media, ext: String) throws -> URL {
            let destination = folder.appendingPathComponent("recording.\(ext)")
            try RecorderFileCopy.save(from: source, to: destination, replacing: false)
            return destination
        }
    }
    final class RecorderQuickPreviewController {
        static let shared = RecorderQuickPreviewController()
        var previews: [URL] = []
        func show(url: URL) { previews.append(url) }
    }
    final class NSPasteboard {
        static let general = NSPasteboard()
        var copied: [NSURL] = []
        var changeCount = 0
        func clearContents() { copied = []; changeCount += 1 }
        func writeObjects(_ urls: [NSURL]) -> Bool { copied = urls; return true }
        func declareLatticeSource() {}
    }
    enum NSSound { static func beep() {} }
    struct HUDStrings {
        let exportFailed = "failed", exportingLabel = "saving", copiedHUD = "copied", savedHUDFormat = "Saved in %@"
    }
    enum FeatureStrings { static func recorder(_ language: Int) -> HUDStrings { HUDStrings() } }
    final class L10n { static let shared = L10n(); let language = 0 }
    enum QuickToolHUD {
        static var messages = 0
        static func show(icon: String, message: String) { messages += 1 }
    }
    class State {
        struct Editor { let takeID: UUID }
        struct Session { let take: RecorderTakeStore.Take }
        struct Strings {
            let exportFailed = "failed"
            let recordFailed = "failed to save"
            let savedHUDFormat = "Saved in %@"
        }
        let defaults: UserDefaults
        var strings = Strings()
        var editors: [Editor] = []
        var session: Session?
        var pendingDeliveryTakeIDs = Set<UUID>()
        var editorSucceeds = true
        var preserved: URL?

        init() {
            defaults = UserDefaults(suiteName: "io.github.sam32j.lattice.tests.recorder.delivery.\(UUID())")!
        }
        class func saveDestination(strings: Strings, fileExtension: String) -> URL {
            URL(fileURLWithPath: "/exports/recording.\(fileExtension)")
        }
        func openEditor(with take: RecorderTakeStore.Take, preservedRecordingURL: URL?) -> Bool {
            if editorSucceeds { editors.append(Editor(takeID: take.id)); preserved = preservedRecordingURL }
            return editorSucceeds
        }
    }
    static func run(_ suite: TestSuite) {
        let stash = RecentCaptureService.shared
        let preview = RecorderQuickPreviewController.shared
        defer {
            stash.replies = []
            FileCacheService.shared.copies = []
            stash.prefersHardLink = []
            preview.previews = []
            RecorderFileCopy.copies = []
            NSPasteboard.general.clearContents()
            QuickToolHUD.messages = 0
            RecorderTakeStore.drawing = [:]
            RecorderTakeStore.shared.sidecars = []
        }
        let take = RecorderTakeStore.Take(id: UUID(), videoURL: URL(fileURLWithPath: "/take.mov"))
        let preserved = URL(fileURLWithPath: "/history/preserved.mov")
        let service = Service()
        service.deliver(take, reason: nil)
        suite.expect(service.pendingDeliveryTakeIDs.contains(take.id)
                     && stash.replies.count == 1 && service.editors.isEmpty,
                     "delivery owns its take throughout asynchronous preservation")
        RecorderTakeStore.shared.reset()
        service.sweepTakes()
        RecordingStashTests.wait { RecorderTakeStore.shared.result() != nil }
        suite.expect(RecorderTakeStore.shared.result()?.contains(take.id) == true,
                     "orphan cleanup keeps a take while its preservation callback is pending")
        stash.replies.removeFirst()(preserved)
        suite.expect(service.pendingDeliveryTakeIDs.isEmpty && service.editors.first?.takeID == take.id
                     && service.preserved == preserved && preview.previews.isEmpty,
                     "cache delivery opens editor without unwanted quick preview")
        RecorderTakeStore.shared.reset()
        service.sweepTakes()
        RecordingStashTests.wait { RecorderTakeStore.shared.result() != nil }
        suite.expect(RecorderTakeStore.shared.result()?.contains(take.id) == true,
                     "editor retains the take after asynchronous delivery completes")

        let lowSpace = Service()
        lowSpace.deliver(take, reason: "disk full")
        suite.expect(stash.replies.count == 1 && stash.prefersHardLink.last == true
                     && lowSpace.pendingDeliveryTakeIDs.contains(take.id),
                     "low-space stops preserve a take without allocating another movie")
        stash.replies.removeFirst()(preserved)
        suite.expect(RecorderFileCopy.copies.isEmpty && lowSpace.editors.count == 1
                     && lowSpace.pendingDeliveryTakeIDs.isEmpty,
                     "low-space completion presents editor after private preservation")

        let failedEditor = Service()
        failedEditor.editorSucceeds = false
        failedEditor.deliver(take, reason: nil)
        stash.replies.removeFirst()(nil)
        suite.expect(RecorderFileCopy.copies.isEmpty && failedEditor.pendingDeliveryTakeIDs.isEmpty
                     && preview.previews.last == take.videoURL,
                     "failed history preservation or editor opening falls back to the take preview")

        NSPasteboard.general.clearContents()
        let noDurableCopy = Service()
        noDurableCopy.editorSucceeds = false
        noDurableCopy.defaults.set(true, forKey: DefaultsKey.recorderCopyAfterRecording)
        noDurableCopy.deliver(take, reason: nil)
        stash.replies.removeFirst()(nil)
        suite.expect(NSPasteboard.general.copied.isEmpty,
                     "failed history and export preservation never put a private take URL on the clipboard")

        preview.previews = []
        let directPreview = Service()
        directPreview.defaults.set(false, forKey: DefaultsKey.recorderOpenEditor)
        directPreview.defaults.set(false, forKey: DefaultsKey.recorderAddToFileCache)
        directPreview.deliver(take, reason: nil)
        suite.expect(stash.replies.count == 1,
                     "File Cache off never skips Recent Captures preservation")
        stash.replies.removeFirst()(preserved)
        suite.expect(RecorderFileCopy.copies.isEmpty && preview.previews == [preserved]
                     && FileCacheService.shared.copies.isEmpty
                     && RecorderTakeStore.shared.deleted.contains(take.id),
                     "without File Cache, history persists and the redundant private take is released")

        preview.previews = []
        let saved = Service()
        saved.defaults.set(false, forKey: DefaultsKey.recorderOpenEditor)
        saved.defaults.set(false, forKey: DefaultsKey.recorderAddToFileCache)
        saved.defaults.set(true, forKey: DefaultsKey.recorderSaveAutomatically)
        saved.defaults.set(true, forKey: DefaultsKey.recorderCopyAfterRecording)
        saved.deliver(take, reason: nil)
        suite.expect(stash.replies.count == 1,
                     "automatic export never prevents the private recording copy")
        stash.replies.removeFirst()(preserved)
        RecordingStashTests.wait { !saved.pendingDeliveryTakeIDs.contains(take.id) }
        let destination = URL(fileURLWithPath: "/exports/recording.mov")
        suite.expect(RecorderFileCopy.copies.count == 1
                     && RecorderFileCopy.copies[0].from == take.videoURL
                     && RecorderFileCopy.copies[0].to == destination
                     && preview.previews == [preserved]
                     && NSPasteboard.general.copied.first == (preserved as NSURL)
                     && FileCacheService.shared.copies.isEmpty,
                     "auto export and clipboard are independent; File Cache remains disabled")

        // A recording with a pointer track: the movie itself never shows it.
        stash.replies = []
        preview.previews = []
        RecorderFileCopy.copies = []
        FileCacheService.shared.copies = []
        NSPasteboard.general.clearContents()
        let pointerTrack = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).bin")
        try? Data([1]).write(to: pointerTrack)
        defer { try? FileManager.default.removeItem(at: pointerTrack) }
        var pointed = RecorderTakeStore.Take(id: UUID(), videoURL: URL(fileURLWithPath: "/pointed.mov"))
        pointed.pointerURL = pointerTrack
        let drawn = URL(fileURLWithPath: "/drawn/preserved.mp4")
        RecorderTakeStore.drawing = [preserved: drawn]
        RecorderTakeStore.shared.sidecars = []
        let everything = Service()
        everything.defaults.set(false, forKey: DefaultsKey.recorderOpenEditor)
        for key in [DefaultsKey.recorderSaveAutomatically, DefaultsKey.recorderCopyAfterRecording,
                    DefaultsKey.recorderAddToFileCache, DefaultsKey.shelfEnabled] {
            everything.defaults.set(true, forKey: key)
        }
        everything.deliver(pointed, reason: nil)
        stash.replies.removeFirst()(preserved)
        suite.expect(preview.previews == [preserved] && RecorderTakeStore.shared.sidecars == [preserved]
                     && !everything.pendingDeliveryTakeIDs.contains(pointed.id),
                     "a recording shows at once while its pointer is still being drawn")
        RecordingStashTests.wait { RecorderTakeStore.waiting.count == 3 }
        suite.expect(RecorderFileCopy.copies.isEmpty && FileCacheService.shared.copies.isEmpty
                     && NSPasteboard.general.copied.isEmpty,
                     "no movie without its pointer is saved, copied or added to File Cache meanwhile")
        RecorderTakeStore.finishDrawing()
        RecordingStashTests.wait { !RecorderFileCopy.copies.isEmpty && !FileCacheService.shared.copies.isEmpty
            && !NSPasteboard.general.copied.isEmpty }
        suite.expect(RecorderFileCopy.copies.map(\.from) == [drawn]
                     && RecorderFileCopy.copies.first?.to.pathExtension == "mp4"
                     && FileCacheService.shared.copies == [drawn] && NSPasteboard.general.copied == [drawn as NSURL],
                     "automatic save, clipboard and File Cache all get the movie with the pointer in it")

        RecorderFileCopy.copies = []
        var outcomes: [Bool] = []
        RecordingFileActions.save(preserved) { outcomes.append($0) }
        RecordingFileActions.copy(preserved)
        RecordingStashTests.wait { RecorderTakeStore.waiting.count == 2 }
        NSPasteboard.general.clearContents()
        suite.expect(NSPasteboard.general.writeObjects([NSURL(fileURLWithPath: "/newer")]) && outcomes.isEmpty,
                     "Save waits for the pointer before it says that the recording is saved")
        RecorderTakeStore.finishDrawing()
        RecordingStashTests.wait { !outcomes.isEmpty }
        suite.expect(outcomes == [true] && RecorderFileCopy.copies.map(\.from) == [drawn],
                     "the Save button writes the movie with the pointer in it")
        suite.expect(NSPasteboard.general.copied == [NSURL(fileURLWithPath: "/newer")],
                     "something copied while the pointer was being drawn stays on the clipboard")

        RecorderFileCopy.copies = []
        let panel = Preview()
        panel.url = preserved
        panel.performCopy()
        RecordingStashTests.wait { RecorderTakeStore.waiting.count == 1 }
        NSPasteboard.general.clearContents()
        _ = NSPasteboard.general.writeObjects([NSURL(fileURLWithPath: "/fresh")])
        RecorderTakeStore.finishDrawing()
        RecordingStashTests.wait { panel.model.handover == nil }
        suite.expect(NSPasteboard.general.copied == [NSURL(fileURLWithPath: "/fresh")] && panel.resumed,
                     "preview copy respects a newer clipboard and resumes dismissal")
        for saving in [false, true] {
            let reopened = Preview()
            reopened.url = preserved
            if saving { reopened.performDownload() } else { reopened.performCopy() }
            RecordingStashTests.wait { RecorderTakeStore.waiting.count == 1 }
            reopened.presentationID = UUID()
            reopened.model.handover = .copy
            RecorderTakeStore.finishDrawing()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            suite.expect(!reopened.closed && reopened.model.handover == .copy,
                         "an old completion cannot dismiss a reopened recording")
        }

        let rendered = FileManager.default.temporaryDirectory
            .appendingPathComponent("Lattice-Drag-Cache/\(UUID())/recording.mp4")
        do {
            try FileManager.default.createDirectory(at: rendered.deletingLastPathComponent(), withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: rendered.deletingLastPathComponent()) }
            try Data([7]).write(to: rendered)
            suite.expect(RecordingFileActions.place(rendered), "a rendered recording copies")
            let copied = NSPasteboard.general.copied.first as URL?
            try FileManager.default.removeItem(at: rendered)
            suite.expect(copied?.lastPathComponent == "recording.mp4" && copied.flatMap { try? Data(contentsOf: $0) } == Data([7]),
                         "evicting the render does not break a copied recording")
            if let copied, copied.deletingLastPathComponent().lastPathComponent.hasPrefix("Lattice-Clipboard-") {
                try? FileManager.default.removeItem(at: copied.deletingLastPathComponent())
            }
        } catch { suite.expect(false, "recording clipboard fixture: \(error)") }

        RecorderFileCopy.copies = []
        let full = Service()
        full.defaults.set(false, forKey: DefaultsKey.recorderOpenEditor)
        full.defaults.set(true, forKey: DefaultsKey.recorderSaveAutomatically)
        full.deliver(pointed, reason: "disk full")
        stash.replies.removeFirst()(preserved)
        RecordingStashTests.wait { !full.pendingDeliveryTakeIDs.contains(pointed.id) }
        suite.expect(RecorderFileCopy.copies.map(\.from) == [pointed.videoURL],
                     "a recording stopped by a full disk is saved as recorded, with nothing left to draw into")
        RecorderTakeStore.drawing = [:]
        FileCacheService.shared.copies = []

        let cached = Service()
        cached.defaults.set(false, forKey: DefaultsKey.recorderOpenEditor)
        cached.defaults.set(true, forKey: DefaultsKey.recorderAddToFileCache)
        cached.defaults.set(true, forKey: DefaultsKey.shelfEnabled)
        cached.deliver(take, reason: nil)
        suite.expect(stash.replies.count == 1,
                     "File Cache on still creates the Recent Captures entry")
        stash.replies.removeFirst()(preserved)
        suite.expect(FileCacheService.shared.copies == [preserved],
                     "File Cache on adds exactly one File Cache-owned recording copy")

        FileCacheService.shared.copies.removeAll()
        let disabledShelf = Service()
        disabledShelf.defaults.set(false, forKey: DefaultsKey.recorderOpenEditor)
        disabledShelf.defaults.set(true, forKey: DefaultsKey.recorderAddToFileCache)
        disabledShelf.defaults.set(false, forKey: DefaultsKey.shelfEnabled)
        disabledShelf.deliver(take, reason: nil)
        stash.replies.removeFirst()(preserved)
        suite.expect(FileCacheService.shared.copies.isEmpty,
                     "globally disabled File Cache does not receive hidden new files")
    }
}
