// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Production destination methods run against controlled delivery results.
/// Native transport and payload integrity have separate transfer tests.
enum FileCacheDropRoutingContract {
    enum AppFeature {
        static var shelf = Feature()
        static var mediaTools = Feature()
        static var screenshot = Feature(isAvailable: false)
        static var screenRecorder = Feature(isAvailable: false)
        static var diskImageInstaller = Feature(isAvailable: false)
        static var uninstaller = Feature(isAvailable: false)
        struct Feature { var isAvailable = true }
    }
    enum MediaEditorFileOpener {
        static let shared = Opener()
        final class Opener {
            var opened: [URL] = []
            func canOpen(_ urls: [URL]) -> Bool {
                !urls.isEmpty && urls.allSatisfy {
                    guard let kind = MediaEditorFileSupport.kind(for: $0) else { return false }
                    return MediaEditorFileSupport.isEnabled(kind, image: AppFeature.screenshot.isAvailable,
                                                           video: AppFeature.screenRecorder.isAvailable)
                }
            }
            func open(_ urls: [URL]) -> Bool {
                guard canOpen(urls) else { return false }
                opened = urls
                return true
            }
        }
    }
    enum NotchSupport {
        static var enabled = true
        static var visibleModules: [NotchModule] = [.files]
        static func isEnabled() -> Bool { enabled }
        static func modules() -> [NotchModule] { visibleModules }
        static func showsFiles() -> Bool { isEnabled() && modules().contains(.files) }
    }
    enum UserDefaults {
        static var standard = Store()
        struct Store {
            var enabled = true
            func bool(forKey key: String) -> Bool { enabled }
        }
    }
    final class Window {}
    struct NSDraggingInfo {
        let draggingPasteboard: NSPasteboard
        let draggingDestinationWindow: Window?
        var draggingLocation = CGPoint.zero
        var draggingSource: AnyObject?
    }
    class FileCacheState {
        var dockedPanel = Window()
        var dockCompletions = 0
        var promises: [Int] = []
        var ordinaryItems: [String] = []
        var accepts = true
        var ordinaryAccepts = 0
        var promisedAccepts = 0
        var deliveredItems: [String] = []
        func filePromiseReceivers(from board: NSPasteboard) -> [Int] { promises }
        func nonPromisedItems(from board: NSPasteboard) -> [String] { ordinaryItems }
        func accept(pasteboard: NSPasteboard) -> Bool { ordinaryAccepts += 1; return accepts }
        func beginPromisedFileReceive(_ receivers: [Int], additions: [String], mergeInto target: UUID?) -> Bool {
            promisedAccepts += 1
            deliveredItems = additions
            return accepts
        }
        var interactionNotes = 0
        func dockDidAccept() { dockCompletions += 1 }
        func noteInteraction() { interactionNotes += 1 }
    }
    class NotchState {
        var acceptsUserInteraction = true
        var modules: [NotchModule] = [.files]
        var heldDrag = true
        var dragPlaceholder = true
        var pendingFileDrop: NSPasteboard?
        var expanded = false
        var pillsTaken = 0
        func takeSystemPillBeforeOpening() { pillsTaken += 1 }
        weak var directMediaDropWorkspace: AnyObject?
        var choosingFileDropDestination = false
        var targetsMediaDrop = false
        var targetsEditorDrop = false
        var editorDropAvailable = false
        var optimizationDropAvailable = false
        var appDrop: NotchAppDrop?
        var targetsAppDrop = false
        var performedAppDrops: [NotchAppDrop] = []
        func perform(_ drop: NotchAppDrop) { performedAppDrops.append(drop) }
        var pinned = false
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1440, height: 900), safeAreaTop: 32, cameraWidth: 180)
        var expandedGeometry: NotchGeometry { geometry }
        var surfaceSize: CGSize { geometry.expandedSize(module: .files) }
        var opened: [NotchModule] = []
        var offerChanges = 0
        var offeredFileDrop: Int? { didSet { offerChanges += 1 } }
        var softened: [Bool] = []
        enum ContentTransition { case replace }
        func refreshPresentation(transitionContent: ContentTransition) {}
        func open(_ module: NotchModule, pinned: Bool = false, takeFocus: Bool = true,
                  crossfadeContent: Bool = false) {
            opened.append(module)
            softened.append(crossfadeContent)
            if pinned { self.pinned = true }
        }
    }
    class DragHoldState {
        final class Swipe { var cancels = 0; func cancel() { cancels += 1 } }
        final class Touches {
            var calls: [Bool] = []
            func start() { calls.append(true) }
            func stop() { calls.append(false) }
        }
        let musicSwipe = Swipe()
        let dragTouches = Touches()
    }
    class GlassHostState {
        enum GlassPreparation { case needed, waiting, done }
        final class Panel { var isVisible = true; var alphaValue: CGFloat = 1 }
        final class Backdrop { var changes: [Bool] = []; var preparesGlass = false { didSet { changes.append(preparesGlass) } } }
        final class Canvas { var usesGlass = false; let backdropPresentation = Backdrop() }
        var glassPreparation = GlassPreparation.needed
        var targetUsesGlass = false
        var isAnimating = false
        let panel = Panel()
        let canvas = Canvas()
    }
    class FileToolsState {
        enum MediaState { case idle, running }
        final class Media { var state = MediaState.idle }
        let media = Media()
        var mediaSession: NotchMediaSession?
        var mediaContentHeight: CGFloat?
        var mediaPresented = false
        var isRunning = false
        var acceptsMedia = true
        var inputs: [URL] = []
        func openMedia(_ tool: MediaTool, inputs: [URL]) -> Bool {
            guard acceptsMedia else { return false }
            self.inputs = inputs
            mediaSession = NotchMediaSession(inputs: inputs, tool: tool)
            mediaPresented = true
            mediaContentHeight = nil
            return true
        }
    }
}

enum FileCacheDropRoutingTests {
    private typealias Context = FileCacheDropRoutingContract

    /// The page opens after the drag has its answer, unless the drag left or
    /// was let go first.
    private static func scheduling(_ suite: TestSuite) {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        board.writeObjects([URL(fileURLWithPath: "/tmp/a.txt") as NSURL])
        func settle() { for _ in 0..<4 { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) } }

        let entering = Context.Notch()
        entering.scheduleFileDrop(board)
        suite.expect(entering.opened.isEmpty, "a drag is answered before the page opens for it")
        settle()
        suite.expect(entering.opened == [.files] && entering.pillsTaken == 1 && entering.pendingFileDrop == nil,
                     "the page then opens once, after the island took its place")

        entering.expanded = true
        entering.beginFileDrop(board)
        suite.expect(entering.opened == [.files], "the same drag coming back leaves the open page as it is")
        board.clearContents()
        board.writeObjects([URL(fileURLWithPath: "/tmp/b.txt") as NSURL])
        entering.beginFileDrop(board)
        suite.expect(entering.opened == [.files, .files], "another drag is offered its own destinations")

        let passing = Context.Notch()
        passing.scheduleFileDrop(board)
        passing.pendingFileDrop = nil
        settle()
        suite.expect(passing.opened.isEmpty, "a drag that only crossed the island opens nothing")

        let quick = Context.Notch()
        quick.scheduleFileDrop(board)
        quick.beginPendingFileDrop()
        settle()
        suite.expect(quick.opened == [.files], "files let go at once open the page there and then, and only once")
    }

    /// What the island's own files do to it while they are dragged out.
    private static func draggingOut(_ suite: TestSuite) {
        let hold = Context.DragHold()
        hold.heldDrag = true
        hold.heldDrag = true
        hold.heldDrag = false
        suite.expect(hold.musicSwipe.cancels == 2 && hold.dragTouches.calls.isEmpty,
                     "a file held over the island cancels a swipe, and its own drag looks after the trackpad")
        hold.capturePreviewDragging = true
        hold.capturePreviewDragging = true
        suite.expect(hold.dragTouches.calls == [true], "a capture dragged out keeps the trackpad's raw touches out of the app")
        hold.capturePreviewDragging = false
        suite.expect(hold.dragTouches.calls == [true, false], "the trackpad's touches return as the drag ends")

        let canvas = Context.Canvas()
        var exits = 0
        canvas.dropActions = Context.NotchFileDropActions(
            canAccept: { _ in true }, enter: { _ in }, accept: { _ in true }, exit: { exits += 1 })
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        _ = canvas.beginDrop(board, localSource: true)
        canvas.draggingExited(nil)
        suite.expect(exits == 0, "the island's own file leaving ends no drop")
        _ = canvas.beginDrop(board, localSource: false)
        canvas.draggingExited(nil)
        canvas.draggingExited(nil)
        suite.expect(exits == 1, "a file from elsewhere leaving ends its drop once")
        var prepared = false, targeted = false
        let finalPoint = CGPoint(x: 100, y: 50)
        canvas.dropActions = Context.NotchFileDropActions(
            canAccept: { _ in true }, enter: { _ in }, accept: { _ in targeted }, exit: {},
            update: { point in targeted = prepared && point == finalPoint; return targeted },
            prepareAcceptance: { prepared = true })
        _ = canvas.beginDrop(board, localSource: false)
        suite.expect(canvas.finishDrop(board, at: finalPoint), "a fast drop targets the final point after opening")

        let notch = Context.Notch()
        notch.endFileDrop()
        suite.expect(notch.offerChanges == 0, "ending a drop that offered nothing lays nothing out again")
        notch.offeredFileDrop = 1
        notch.endFileDrop()
        suite.expect(notch.offeredFileDrop == nil && notch.offerChanges == 2, "an offered drop is withdrawn as it ends")
    }

    /// The first glass is drawn before anyone waits for it.
    private static func preparingGlass(_ suite: TestSuite) {
        func settle() { for _ in 0..<8 { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) } }
        let resting = Context.GlassHost()
        resting.prepareGlass()
        resting.prepareGlass()
        suite.expect(resting.canvas.backdropPresentation.changes.isEmpty, "the glass waits for the launch to finish")
        settle()
        resting.prepareGlass()
        settle()
        suite.expect(resting.canvas.backdropPresentation.changes == [true, false],
                     "a resting island draws its glass once, then puts it away")

        for busy: (Context.GlassHost, Bool) -> Void in [
            { $0.isAnimating = $1 }, { $0.panel.isVisible = !$1 }, { $0.canvas.usesGlass = $1 }, { $0.panel.alphaValue = $1 ? 0 : 1 },
        ] {
            let host = Context.GlassHost()
            host.prepareGlass()
            busy(host, true)
            settle()
            let drawn = host.canvas.backdropPresentation.changes
            busy(host, false)
            host.prepareGlass()
            settle()
            suite.expect(drawn.isEmpty && host.canvas.backdropPresentation.changes == [true, false],
                         "an island hidden or on the move draws its glass at the next rest")
        }

        let open = Context.GlassHost()
        open.targetUsesGlass = true
        open.prepareGlass()
        settle()
        suite.expect(open.canvas.backdropPresentation.changes.isEmpty && open.glassPreparation == .done,
                     "an island already open in glass has nothing to prepare")
    }

    static func run(_ suite: TestSuite) {
        scheduling(suite)
        draggingOut(suite)
        preparingGlass(suite)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        for promised in [false, true] {
            for accepted in [false, true] {
                Context.AppFeature.shelf.isAvailable = true
                Context.UserDefaults.standard.enabled = true
                Context.FileCacheService.shared = Context.FileCacheService()
                let shelf = Context.FileCacheService.shared
                shelf.promises = promised ? [1, 2] : []
                shelf.ordinaryItems = ["file", "note"]
                shelf.accepts = accepted
                let notch = Context.Notch()
                let canvas = Context.Canvas()
                canvas.dropActions = Context.NotchFileDropActions(
                    canAccept: notch.canAcceptFileDrop, enter: { _ in },
                    accept: { notch.accept($0) }, exit: {})
                suite.expect(canvas.beginDrop(board, localSource: true) == [],
                       "the island leaves internal tile drags to their merge destinations")
                suite.expect(!canvas.finishDrop(board) && shelf.promisedAccepts + shelf.ordinaryAccepts == 0,
                       "an unaccepted gesture never reaches file delivery")
                suite.expect(canvas.beginDrop(board, localSource: false) == .copy,
                       "an external drag remains accepted by the stable island destination")
                suite.expect(canvas.finishDrop(board) == accepted,
                       "the island reports the actual shelf admission result")
                suite.expect(shelf.promisedAccepts == (promised ? 1 : 0)
                       && shelf.ordinaryAccepts == (promised ? 0 : 1),
                       "promised attachments reach native delivery instead of their fallback text")
                suite.expect(!promised || shelf.deliveredItems == ["file", "note"],
                       "ordinary file and note companions remain attached to a promised delivery")
                suite.expect(notch.opened == (accepted ? [.files] : [])
                       && notch.heldDrag == !accepted && notch.dragPlaceholder == !accepted,
                       "only accepted deliveries open files and release the island placeholder")
                suite.expect(!canvas.finishDrop(board), "one gesture cannot deliver twice")

                let dockDrop = Context.NSDraggingInfo(draggingPasteboard: board,
                                                     draggingDestinationWindow: shelf.dockedPanel)
                suite.expect(shelf.accept(draggingInfo: dockDrop) == accepted
                       && shelf.dockCompletions == (accepted ? 1 : 0),
                       "the separate dock keeps its completion behavior through the shared receiver")

                // A promised file is delivered asynchronously; noteInteraction()
                // has to run at drop time or an edge peek can retract before it arrives.
                let notesBefore = shelf.interactionNotes
                let panelDrop = Context.NSDraggingInfo(draggingPasteboard: board,
                                                      draggingDestinationWindow: Context.Window())
                suite.expect(shelf.accept(draggingInfo: panelDrop) == accepted
                       && shelf.interactionNotes == notesBefore + (accepted ? 1 : 0)
                       && shelf.dockCompletions == (accepted ? 1 : 0),
                       "an accepted panel drop notes interaction at drop time, before delivery")
            }
        }
        for revoked in 0..<4 {
            Context.AppFeature.shelf.isAvailable = true
            Context.UserDefaults.standard.enabled = true
            Context.FileCacheService.shared = Context.FileCacheService()
            let shelf = Context.FileCacheService.shared
            shelf.promises = [1]
            let notch = Context.Notch()
            let canvas = Context.Canvas()
            canvas.dropActions = Context.NotchFileDropActions(
                canAccept: notch.canAcceptFileDrop, enter: { _ in },
                accept: { notch.accept($0) }, exit: {})
            _ = canvas.beginDrop(board, localSource: false)
            switch revoked {
            case 0: Context.AppFeature.shelf.isAvailable = false
            case 1: Context.UserDefaults.standard.enabled = false
            case 2: notch.modules = []
            case 3: notch.acceptsUserInteraction = false
            default: break
            }
            suite.expect(!canvas.finishDrop(board) && shelf.promisedAccepts == 0 && notch.opened.isEmpty,
                   "a destination disabled after hover cannot start an attachment delivery")
        }
        Context.AppFeature.shelf.isAvailable = true
        Context.UserDefaults.standard.enabled = true
        mediaDrops(suite)
    }

    private static func mediaDrops(_ suite: TestSuite) {
        let board = NSPasteboard.withUniqueName()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("notch-media-drop-\(UUID().uuidString)", isDirectory: true)
        func reset() {
            Context.AppFeature.shelf.isAvailable = true
            Context.AppFeature.mediaTools.isAvailable = true
            Context.UserDefaults.standard.enabled = true
            Context.NotchSupport.enabled = true
            Context.NotchSupport.visibleModules = [.files]
            Context.FileCacheService.shared = Context.FileCacheService()
            Context.NotchFileToolsService.shared = Context.NotchFileToolsService()
        }
        defer {
            board.releaseGlobally()
            try? FileManager.default.removeItem(at: folder)
            reset()
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let image = folder.appendingPathComponent("image.png")
            let secondImage = folder.appendingPathComponent("second.jpg")
            let video = folder.appendingPathComponent("video.mov")
            let note = folder.appendingPathComponent("note.txt")
            for url in [image, secondImage, video, note] { try Data([0]).write(to: url) }
            let inputs: [([URL], MediaTool?)] = [
                ([image], .imageCompressor), ([image, secondImage], .imageCompressor),
                ([video], .videoCompressor), ([video, image], nil), ([image, note], nil),
                ([video, video], nil), ([note], nil), ([folder], nil),
                ([folder.appendingPathComponent("missing.png")], nil),
                ([URL(string: "https://example.com/image.png")!], nil), ([], nil),
            ]
            for (urls, tool) in inputs {
                for optimize in [false, true] {
                    reset()
                    board.clearContents()
                    board.writeObjects(urls as [NSURL])
                    let notch = Context.Notch()
                    notch.beginFileDrop(board)
                    suite.expect(notch.choosingFileDropDestination == (tool != nil),
                           "only complete compatible file batches offer optimization: \(urls.map(\.lastPathComponent))")
                    let area = NotchFileToolsSupport.mediaDropArea(in: notch.geometry, size: notch.surfaceSize)
                    _ = notch.updateFileDrop(at: optimize ? CGPoint(x: area.midX, y: area.midY) : CGPoint(x: 40, y: area.midY))
                    let accepted = notch.accept(board)
                    let files = Context.NotchFileToolsService.shared
                    suite.expect(accepted && files.mediaSession?.tool == (optimize ? tool : nil),
                           "dropping in each destination opens exactly its selected tool or the shelf")
                    if optimize, tool != nil {
                        suite.expect(files.inputs == urls && !notch.pinned && Context.FileCacheService.shared.ordinaryAccepts == 0,
                               "optimization receives the full input batch without pinning the island or shelving source files")
                    } else {
                        suite.expect(Context.FileCacheService.shared.ordinaryAccepts == 1 && !notch.pinned,
                               "ordinary drops keep the original shelf delivery path")
                    }
                    suite.expect(!notch.choosingFileDropDestination && !notch.targetsMediaDrop,
                           "a finished drop removes its transient destinations")
                }
            }
            reset()
            board.clearContents()
            let text = NSPasteboardItem()
            text.setString("companion", forType: .string)
            board.writeObjects([image as NSURL, text])
            suite.expect(Context.NotchFileToolsService.shared.mediaDropContent(for: board) == nil,
                   "a text companion prevents partial optimization of a mixed drag")

            for revoked in 0..<8 {
                reset()
                board.clearContents()
                board.writeObjects([image as NSURL])
                let notch = Context.Notch()
                notch.beginFileDrop(board)
                let area = NotchFileToolsSupport.mediaDropArea(in: notch.geometry, size: notch.surfaceSize)
                _ = notch.updateFileDrop(at: CGPoint(x: area.midX, y: area.midY))
                let files = Context.NotchFileToolsService.shared
                switch revoked {
                case 0: Context.AppFeature.mediaTools.isAvailable = false
                case 1: Context.AppFeature.shelf.isAvailable = false
                case 2: Context.UserDefaults.standard.enabled = false
                case 3: Context.NotchSupport.enabled = false
                case 4: Context.NotchSupport.visibleModules = []
                case 5: files.media.state = .running
                case 6: files.isRunning = true
                case 7: notch.acceptsUserInteraction = false
                default: break
                }
                suite.expect(!notch.accept(board) && files.inputs.isEmpty && Context.FileCacheService.shared.ordinaryAccepts == 0,
                       "revoked access or running work rejects optimization without rerouting or replacing work")
                suite.expect(!notch.choosingFileDropDestination && !notch.targetsMediaDrop,
                       "a refused drop clears its transient presentation")
            }
            reset()
            let notch = Context.Notch()
            notch.beginFileDrop(board)
            notch.endFileDrop()
            suite.expect(!notch.choosingFileDropDestination && Context.NotchFileToolsService.shared.mediaSession == nil,
                   "leaving a drag never creates a media workspace")

            for initiallyPinned in [false, true] {
                reset()
                let repeatDrop = Context.Notch()
                repeatDrop.pinned = initiallyPinned
                let files = Context.NotchFileToolsService.shared
                for (input, optimize) in [(image, true), (secondImage, false), (secondImage, true), (video, true)] {
                    board.clearContents()
                    board.writeObjects([input as NSURL])
                    repeatDrop.beginFileDrop(board)
                    suite.expect(repeatDrop.choosingFileDropDestination,
                           "every new compatible drag offers both destinations even with an existing media workspace")
                    let area = NotchFileToolsSupport.mediaDropArea(in: repeatDrop.geometry, size: repeatDrop.surfaceSize)
                    _ = repeatDrop.updateFileDrop(at: CGPoint(x: optimize ? area.midX : 40, y: area.midY))
                    suite.expect(repeatDrop.accept(board) && files.mediaPresented == optimize && repeatDrop.pinned == initiallyPinned,
                           "each drop follows its new destination and leaves the user's pin choice untouched")
                    if optimize { suite.expect(files.inputs == [input], "a new optimization replaces only the deliberately selected input") }
                    else { suite.expect(files.inputs == [image], "choosing the shelf hides media without discarding its previous work") }
                }
                let id = files.mediaSession!.id
                files.updateMediaHeight(id: id, height: 321.3)
                suite.expect(files.mediaContentHeight == 322, "media records its actual content height at a stable whole-point boundary")
                for rejected in [CGFloat.nan, .infinity, 0, -1] { files.updateMediaHeight(id: id, height: rejected) }
                files.updateMediaHeight(id: UUID(), height: 900)
                suite.expect(files.mediaContentHeight == 322, "invalid sizes and callbacks from a replaced workspace cannot stretch the island")
                files.updateMediaHeight(id: id, height: 240)
                suite.expect(files.mediaContentHeight == 240, "hiding extra media controls shrinks the recorded content height")
                files.media.state = .running
                repeatDrop.beginFileDrop(board)
                let area = NotchFileToolsSupport.mediaDropArea(in: repeatDrop.geometry, size: repeatDrop.surfaceSize)
                suite.expect(repeatDrop.choosingFileDropDestination
                       && !repeatDrop.updateFileDrop(at: CGPoint(x: area.midX, y: area.midY)),
                       "running media keeps the chooser available but cannot be overwritten by another drop")
                suite.expect(repeatDrop.updateFileDrop(at: CGPoint(x: 40, y: area.midY)) && repeatDrop.accept(board)
                       && !files.mediaPresented && files.media.state == .running,
                       "the shelf remains usable while an optimization continues without interruption")
                files.showMedia()
                suite.expect(files.mediaPresented && files.mediaSession?.id == id,
                       "returning to media resumes the same work and results")
                files.media.state = .idle
                files.acceptsMedia = false
                suite.expect(!files.openMediaDrop(board) && files.mediaSession?.id == id,
                       "a late input validation failure cannot claim success using a previous media session")
            }

            for finishOutside in [false, true] {
                reset()
                board.clearContents()
                board.writeObjects([image as NSURL])
                let destination = Context.Notch()
                let canvas = Context.Canvas()
                canvas.visibleRect = CGRect(origin: .zero, size: destination.surfaceSize)
                canvas.dropActions = Context.NotchFileDropActions(
                    canAccept: destination.canAcceptFileDrop,
                    enter: { destination.beginFileDrop($0) },
                    accept: { destination.accept($0) },
                    exit: { destination.endFileDrop() },
                    update: { destination.updateFileDrop(at: $0) })
                let area = NotchFileToolsSupport.mediaDropArea(in: destination.geometry, size: destination.surfaceSize)
                var drag = Context.NSDraggingInfo(draggingPasteboard: board, draggingDestinationWindow: nil,
                                                  draggingLocation: CGPoint(x: 40, y: area.midY))
                suite.expect(canvas.draggingUpdated(drag) == .copy && !destination.targetsMediaDrop,
                       "native dragging starts on the shelf side")
                drag.draggingLocation = CGPoint(x: area.midX, y: area.midY)
                suite.expect(canvas.draggingUpdated(drag) == .copy && destination.targetsMediaDrop,
                       "moving across the island highlights the media destination")
                drag.draggingLocation = finishOutside ? CGPoint(x: -1, y: -1) : CGPoint(x: 40, y: area.midY)
                suite.expect(canvas.performDragOperation(drag) == !finishOutside
                       && Context.NotchFileToolsService.shared.mediaSession == nil,
                       "the release point is rechecked even when the last drag update targeted media")
                suite.expect(Context.FileCacheService.shared.ordinaryAccepts == (finishOutside ? 0 : 1)
                       && !destination.choosingFileDropDestination,
                       "releasing outside cancels cleanly and releasing over the shelf preserves its route")
            }
        } catch { suite.expect(false, "media drop fixtures failed: \(error)") }

        // A single app or disk image dragged in offers Uninstall or Install
        // beside the File Cache; the drop hands it over instead of shelving it.
        do {
            // Resolved, so the app is not reached through /var's link.
            let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
                .appendingPathComponent("vorss-app-drop-\(UUID())", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let app = folder.appendingPathComponent("Editor.app", isDirectory: true)
            let image = folder.appendingPathComponent("Editor.dmg")
            let contents = app.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.example.editor",
                                                                 "CFBundlePackageType": "APPL"],
                                               format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
            let broken = folder.appendingPathComponent("Broken.app", isDirectory: true)
            try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
            try Data([0]).write(to: image)
            Context.AppFeature.shelf.isAvailable = true
            Context.UserDefaults.standard.enabled = true
            Context.AppFeature.uninstaller.isAvailable = true
            Context.AppFeature.diskImageInstaller.isAvailable = true
            defer {
                Context.AppFeature.uninstaller.isAvailable = false
                Context.AppFeature.diskImageInstaller.isAvailable = false
            }
            for (url, expected) in [(app, Context.NotchAppDrop.uninstall(app)), (image, .install(image))] {
                Context.FileCacheService.shared = Context.FileCacheService()
                board.clearContents()
                board.writeObjects([url as NSURL])
                let notch = Context.Notch()
                notch.beginFileDrop(board)
                suite.expect(notch.choosingFileDropDestination && notch.appDrop == expected,
                             "a dragged \(url.pathExtension) offers its App Manager action")
                let area = NotchFileToolsSupport.mediaDropArea(in: notch.geometry, size: notch.surfaceSize)
                suite.expect(notch.updateFileDrop(at: CGPoint(x: area.midX, y: area.midY)) && notch.targetsAppDrop,
                             "the right-hand zone targets the App Manager action")
                suite.expect(notch.accept(board) && notch.performedAppDrops == [expected]
                             && Context.FileCacheService.shared.ordinaryAccepts == 0 && notch.appDrop == nil,
                             "dropping there hands the \(url.pathExtension) over instead of shelving it")
            }
            board.clearContents()
            board.writeObjects([broken as NSURL])
            let refused = Context.Notch()
            refused.beginFileDrop(board)
            suite.expect(refused.appDrop == nil && !refused.choosingFileDropDestination,
                         "an app the uninstaller refuses offers no Uninstall zone")
        } catch {
            suite.expect(false, "app drop fixture failed: \(error)")
        }
    }
}
