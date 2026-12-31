// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import VMStatisticsCompat

enum FileCacheFeatureTests {
    static func run(_ suite: TestSuite) {
        func expectEqual(_ actual: String, _ expected: String, _ label: String,
                         file: StaticString = #filePath, line: UInt = #line) {
            suite.expect(actual == expected, "\(label): got \(actual), expected \(expected)",
                         file: file, line: line)
        }
        // MARK: File Cache shortcut Finder selection

        do {
            let file = URL(fileURLWithPath: "/tmp/a.txt")
            let other = URL(fileURLWithPath: "/tmp/b.txt")

            var requests = FileCacheShortcutSelectionRequests()
            let ticket = requests.begin()
            suite.expect(requests.resolve(ticket, urls: [file], stillAllowed: true) == .add([file]),
                   "a reply for the current shortcut press adds its Finder selection")
            suite.expect(requests.resolve(ticket, urls: [file], stillAllowed: true) == .discard,
                   "a reply is settled only once")

            requests = FileCacheShortcutSelectionRequests()
            let empty = requests.begin()
            suite.expect(requests.resolve(empty, urls: [], stillAllowed: true) == .toggle,
                   "an empty Finder selection keeps the ordinary shortcut toggle")

            requests = FileCacheShortcutSelectionRequests()
            let first = requests.begin()
            let second = requests.begin()
            suite.expect(requests.resolve(first, urls: [file], stillAllowed: true) == .discard,
                   "a delayed reply from an earlier press is dropped once the shortcut was pressed again")
            suite.expect(requests.resolve(second, urls: [other], stillAllowed: true) == .add([other]),
                   "the latest press still receives its reply after an older one arrived late")

            requests = FileCacheShortcutSelectionRequests()
            let beforeReset = requests.begin()
            requests.invalidate()
            suite.expect(!requests.hasPending
                    && requests.resolve(beforeReset, urls: [file], stillAllowed: true) == .discard,
                   "clearing or turning off the File Cache drops a reply that arrives afterwards")
            suite.expect(requests.resolve(beforeReset, urls: [], stillAllowed: true) == .discard,
                   "a dropped request cannot toggle the File Cache later either")

            requests = FileCacheShortcutSelectionRequests()
            let disabled = requests.begin()
            suite.expect(requests.resolve(disabled, urls: [file], stillAllowed: false) == .discard,
                   "a reply is rechecked against the feature state when it arrives")
            suite.expect(!requests.hasPending, "a rejected reply does not stay pending")

            requests = FileCacheShortcutSelectionRequests()
            let again = requests.begin()
            suite.expect(requests.resolve(again, urls: [file], stillAllowed: true,
                                          shelvedPaths: [file.standardizedFileURL.path]) == .toggle,
                   "pressing the shortcut again on files already shelved toggles the shelf instead of adding them twice")
            let mixed = requests.begin()
            suite.expect(requests.resolve(mixed, urls: [file, other], stillAllowed: true,
                                          shelvedPaths: [file.standardizedFileURL.path]) == .add([other]),
                   "only the selected files the shelf does not hold yet are added")
        }

        // MARK: File Cache persistence

        suite.expect(FileCacheSelectionSupport.rangeSelectionIDs(
            allIDs: ["a", "b", "c", "d"], anchorID: "b", targetID: "d") == ["b", "c", "d"],
               "shelf shift-click selects the forward visible range")
        suite.expect(FileCacheSelectionSupport.rangeSelectionIDs(
            allIDs: ["a", "b", "c", "d"], anchorID: "d", targetID: "b") == ["b", "c", "d"],
               "shelf shift-click selects the reverse visible range")
        suite.expect(FileCacheSelectionSupport.rangeSelectionIDs(
            allIDs: ["a", "b"], anchorID: nil, targetID: "b") == ["b"],
               "shelf shift-click without an anchor starts at the clicked tile")
        suite.expect(FileCacheSelectionSupport.rangeSelectionIDs(
            allIDs: ["a", "b"], anchorID: "a", targetID: "missing").isEmpty,
               "shelf shift-click ignores a tile outside the visible list")
        suite.expect(FileCacheSelectionSupport.isClearSelectionShortcut(
            keyCode: 53, hasSelectionModifiers: false),
               "shelf Escape clears the current selection")
        suite.expect(!FileCacheSelectionSupport.isClearSelectionShortcut(
            keyCode: 53, hasSelectionModifiers: true),
               "shelf keeps modified Escape available for other shortcuts")
        suite.expect(!FileCacheSelectionSupport.isClearSelectionShortcut(
            keyCode: 36, hasSelectionModifiers: false),
               "shelf does not clear selection for an unrelated key")

        suite.expect(FileCacheInteractionSupport.allowsAutomaticOpen(
            sourceBundleIdentifier: "com.example.Editor",
            excludedBundleIdentifiers: ["com.example.Browser"]),
               "shelf automatic opening allows apps outside the exclusion list")
        suite.expect(!FileCacheInteractionSupport.allowsAutomaticOpen(
            sourceBundleIdentifier: "com.example.Browser",
            excludedBundleIdentifiers: ["com.example.Browser"]),
               "shelf automatic opening stays off for an excluded source app")
        suite.expect(FileCacheInteractionSupport.allowsAutomaticOpen(
            sourceBundleIdentifier: nil,
            excludedBundleIdentifiers: ["com.example.Browser"]),
               "shelf automatic opening does not false-block an unknown drag source")
        suite.expect(FileCacheInteractionSupport.shouldCloseAfterDrag(
            dropAccepted: true, draggedItemCount: 2, closeAfterDrop: true, pinned: false),
               "shelf closes after a real accepted external drag")
        suite.expect(!FileCacheInteractionSupport.shouldCloseAfterDrag(
            dropAccepted: false, draggedItemCount: 2, closeAfterDrop: true, pinned: false),
               "shelf stays open after a cancelled drag")
        suite.expect(!FileCacheInteractionSupport.shouldCloseAfterDrag(
            dropAccepted: true, draggedItemCount: 0, closeAfterDrop: true, pinned: false),
               "shelf internal merges do not dismiss the panel")
        suite.expect(!FileCacheInteractionSupport.shouldCloseAfterDrag(
            dropAccepted: true, draggedItemCount: 2, closeAfterDrop: true, pinned: true),
               "shelf pin overrides close after drop")
        suite.expect(FileCacheInteractionSupport.shouldRemoveAfterDrag(
            dropAccepted: true, draggedItemCount: 1, removeAfterDrop: true),
               "shelf removes an accepted item when automatic removal is on")
        suite.expect(!FileCacheInteractionSupport.shouldRemoveAfterDrag(
            dropAccepted: true, draggedItemCount: 1, removeAfterDrop: false),
               "shelf retains an accepted item when automatic removal is off")
        let pinnedDragID = UUID(), looseDragID = UUID()
        suite.expect(FileCacheInteractionSupport.removableAfterDrag([pinnedDragID, looseDragID],
                                                                protectedIDs: [pinnedDragID]) == [looseDragID],
               "a pinned shelf item stays after a drag-out while the rest of the drag leaves")
        suite.expect(FileCacheInteractionSupport.offersMoveOutside(removeAfterDrop: true, dragIncludesPinned: false,
                                                               dragIncludesPackageContent: false)
                && !FileCacheInteractionSupport.offersMoveOutside(removeAfterDrop: true, dragIncludesPinned: true,
                                                              dragIncludesPackageContent: false)
                && !FileCacheInteractionSupport.offersMoveOutside(removeAfterDrop: false, dragIncludesPinned: false,
                                                              dragIncludesPackageContent: false),
               "a drag holding a pinned shelf item only offers a copy outside the app")
        suite.expect(!FileCacheInteractionSupport.offersMoveOutside(removeAfterDrop: true, dragIncludesPinned: false,
                                                                dragIncludesPackageContent: true),
               "a drag holding package content only offers a copy outside the app")
        let packages: (URL) -> Bool = { ["photoslibrary", "app"].contains($0.pathExtension) }
        suite.expect(FileCacheInteractionSupport.isInsidePackage(URL(fileURLWithPath:
            "/Users/me/Pictures/Photos Library.photoslibrary/resources/derivatives/E/photo.jpeg"),
                                                             isPackage: packages)
                && FileCacheInteractionSupport.isInsidePackage(URL(fileURLWithPath:
            "/Applications/Tool.app/Contents/Resources/icon.png"), isPackage: packages),
               "a file stored deep inside a package is package content")
        suite.expect(!FileCacheInteractionSupport.isInsidePackage(URL(fileURLWithPath:
            "/Users/me/Desktop/Exports/photo.jpeg"), isPackage: packages)
                && !FileCacheInteractionSupport.isInsidePackage(URL(fileURLWithPath:
            "/Users/me/Pictures/Photos Library.photoslibrary"), isPackage: packages)
                && !FileCacheInteractionSupport.isInsidePackage(URL(fileURLWithPath:
            "/Applications/Tool.app"), isPackage: packages),
               "ordinary files and whole packages may still be moved")

        suite.expect(!FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: 5, restingChangeCount: 5, changeCount: 5, beganInDock: false,
            hasDroppableContent: { true }),
               "moving a window past retained pasteboard content is not a content drag")
        suite.expect(!FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: 5, restingChangeCount: 5, changeCount: 6, beganInDock: false,
            hasDroppableContent: { false }),
               "a pasteboard bump without droppable content is not a content drag")
        suite.expect(FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: 5, restingChangeCount: 5, changeCount: 6, beganInDock: false,
            hasDroppableContent: { true }),
               "content published during the gesture is a content drag")
        suite.expect(FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: 6, restingChangeCount: 5, changeCount: 6, beganInDock: true,
            hasDroppableContent: { true }),
               "a Dock stack drag published before the mouse-down was seen is a content drag")
        suite.expect(!FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: 5, restingChangeCount: 5, changeCount: 5, beganInDock: true,
            hasDroppableContent: { true }),
               "holding or dragging a Dock icon over retained content is not a content drag (#2212)")
        suite.expect(!FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: 6, restingChangeCount: 5, changeCount: 6, beganInDock: false,
            hasDroppableContent: { true }),
               "outside the Dock, content published before the gesture began is not a content drag")
        for beganInDock in [false, true] {
            suite.expect(!FileCacheInteractionSupport.isContentDrag(
                gestureChangeCount: 5, restingChangeCount: 5, changeCount: 5, beganInDock: beganInDock,
                hasDroppableContent: { fatalError("droppable check must stay lazy") }),
                   "an unchanged pasteboard skips the content inspection (Dock: \(beganInDock))")
        }

        // MARK: File Cache pasteboard / file promises (#1554)
        // Promises must activate the shelf before a concrete file exists.

        suite.expect(FileCachePasteboardSupport.isFilePromiseType(
            "Apple files promise pasteboard type"),
               "legacy Apple files promise type is a file promise")
        suite.expect(FileCachePasteboardSupport.isFilePromiseType(
            "com.apple.pasteboard.promised-file-content-type"),
               "modern promised-file-content-type is a file promise")
        suite.expect(FileCachePasteboardSupport.isFilePromiseType(
            "com.apple.pasteboard.promised-file-url"),
               "promised-file-url is a file promise")
        for type in NSFilePromiseReceiver.readableDraggedTypes {
            suite.expect(FileCachePasteboardSupport.isFilePromiseType(type),
                   "NSFilePromiseReceiver type \(type) is recognized as a file promise")
        }
        // Pasteboard: text (0), promise with two files (1), link (2), and a
        // receiver with no promised item behind it.
        let mixedDropOrder = FileCachePasteboardSupport.mergedItemIndices(
            companionPositions: [0, 2], receiverIndices: [0, 0, 1], promisePositions: [1])
        suite.expect(mixedDropOrder == [0, 2, 3, 1, 4],
               "a mixed drop keeps promised files where they were dropped (got \(mixedDropOrder))")
        suite.expect(!FileCachePasteboardSupport.isFilePromiseType("public.file-url"),
               "ordinary file URLs are not classified as file promises")
        suite.expect(FileCachePasteboardSupport.isDroppablePasteboardType(
            "Apple files promise pasteboard type"),
               "file promises count as droppable shelf content")
        suite.expect(FileCachePasteboardSupport.isDroppablePasteboardType("public.file-url"),
               "file URLs still count as droppable shelf content")
        suite.expect(FileCachePasteboardSupport.isDroppablePasteboardType(
            NSPasteboard.PasteboardType.string.rawValue),
               "plain text still counts as droppable shelf content")
        suite.expect(!FileCachePasteboardSupport.isDroppablePasteboardType(
            "io.github.sam32j.lattice.tests.not-a-real-pasteboard-type"),
               "unrelated pasteboard types do not activate the shelf")
        suite.expect(FileCachePasteboardSupport.isReorderDrag(
            [NSPasteboard.PasteboardType.string.rawValue, FileCachePasteboardSupport.reorderDragType]),
               "an in-app reorder drag is recognized even though it carries text")
        suite.expect(!FileCachePasteboardSupport.isReorderDrag([NSPasteboard.PasteboardType.string.rawValue]),
               "dragged text from elsewhere is not a reorder")
        FileCacheFilePromiseTests.run(suite)
        FileCacheDropRoutingTests.run(suite)
        NotchEditorDropTests.run(suite)

        // MARK: File Cache and the screenshot editor (#2812)

        do {
            let fm = FileManager.default
            let root = fm.temporaryDirectory.appendingPathComponent("vorss-generated-tests-\(UUID())")
            defer { try? fm.removeItem(at: root) }
            let store = root.appendingPathComponent("store")
            let data = Data("edited capture".utf8)
            let name = "Screenshot 2026-10-07 at 21.47.24.png"
            let first = FileCachePersistenceSupport.writeGeneratedFile(data, named: name, in: store, container: root)
            let second = FileCachePersistenceSupport.writeGeneratedFile(data, named: name, in: store, container: root)
            suite.expect(first?.lastPathComponent == name && second?.lastPathComponent == name
                    && first != second && first.flatMap { try? Data(contentsOf: $0) } == data,
                   "a generated file keeps its name, and another with the same name gets its own folder")
            if let first {
                let folder = first.deletingLastPathComponent()
                let fileMode = (try? fm.attributesOfItem(atPath: first.path))?[.posixPermissions] as? Int
                let folderMode = (try? fm.attributesOfItem(atPath: folder.path))?[.posixPermissions] as? Int
                suite.expect(folder.deletingLastPathComponent().standardizedFileURL.path == store.standardizedFileURL.path
                        && UUID(uuidString: folder.lastPathComponent) != nil
                        && fileMode == 0o600 && folderMode == 0o700,
                       "a generated file is owner-only, in a private folder right inside the store")
                suite.expect(FileCachePersistenceSupport.containsKeptFile(under: folder.path, keptPaths: [first.path]),
                       "the startup sweep keeps a generated file's folder while its item is on the shelf")
                FileCacheFilePromiseTransfer.discard([first], in: store)
                suite.expect(!fm.fileExists(atPath: folder.path),
                       "discarding a generated file takes its folder with it")
            }
            for unsafe in ["", ".", "..", "../outside.png", "nested/name.png"] {
                suite.expect(FileCachePersistenceSupport.writeGeneratedFile(data, named: unsafe, in: store,
                                                                        container: root) == nil,
                       "a generated file named \(unsafe.debugDescription) is refused")
            }
            let unwritableName = String(repeating: "x", count: 300) + ".png"
            suite.expect(FileCachePersistenceSupport.writeGeneratedFile(data, named: unwritableName, in: store,
                                                                    container: root) == nil,
                   "a file-system write failure refuses the generated file")
            let recordingSource = root.appendingPathComponent("recording.mov")
            let recording = Data("a standalone recorded movie".utf8)
            try? recording.write(to: recordingSource)
            let shelvedRecording = FileCachePersistenceSupport.copyGeneratedFile(
                from: recordingSource, named: "recording.mov", in: store, container: root)
            suite.expect(shelvedRecording != nil && shelvedRecording != recordingSource
                         && shelvedRecording.flatMap { try? Data(contentsOf: $0) } == recording,
                         "recordings are copied into a separately owned File Cache item")
            try? fm.removeItem(at: recordingSource)
            suite.expect(shelvedRecording.flatMap { try? Data(contentsOf: $0) } == recording,
                         "deleting the original recording does not delete the File Cache copy")
            if let shelvedRecording { FileCacheFilePromiseTransfer.discard([shelvedRecording], in: store) }
            for unsafe in ["../outside.mov", "subfolder/recording.mov", ":stream.mov"] {
                suite.expect(FileCachePersistenceSupport.copyGeneratedFile(
                    from: store, named: unsafe, in: store, container: root) == nil,
                    "a malformed recording filename is not shelved")
            }
            let storeEntries = (try? fm.contentsOfDirectory(atPath: store.path)) ?? []
            suite.expect(storeEntries.count == 1,
                   "refused names and failed writes leave no folder behind, found \(storeEntries.count) entries")
        }
        let shotURL = URL(fileURLWithPath: "/tmp/shot.png")
        suite.expect(FileCacheInteractionSupport.editableImage(in: [shotURL]) == shotURL
                && FileCacheInteractionSupport.editableImage(in: [URL(fileURLWithPath: "/tmp/PHOTO.JPG")]) != nil,
               "a single image on the shelf can open in the screenshot editor")
        suite.expect(FileCacheInteractionSupport.editableImage(in: [shotURL, URL(fileURLWithPath: "/tmp/b.png")]) == nil
                && FileCacheInteractionSupport.editableImage(in: []) == nil
                && FileCacheInteractionSupport.editableImage(in: [URL(fileURLWithPath: "/tmp/notes.txt")]) == nil
                && FileCacheInteractionSupport.editableImage(in: [URL(fileURLWithPath: "/tmp/clip.mov")]) == nil,
               "the editor is offered for exactly one image, never for several items or other files")

        // MARK: File Cache reveal

        let revealChildA = UUID()
        let revealChildB = UUID()
        let revealNested = UUID()
        let revealPile = UUID()
        let revealDeepPile = UUID()
        let revealLoose = UUID()
        let revealTree = [
            FileCacheRevealNode(id: revealLoose),
            FileCacheRevealNode(id: revealPile, children: [
                FileCacheRevealNode(id: revealChildA),
                FileCacheRevealNode(id: revealDeepPile, children: [
                    FileCacheRevealNode(id: revealNested),
                ]),
            ]),
            FileCacheRevealNode(id: revealChildB),
        ]

        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: revealLoose,
                                                    in: revealTree,
                                                    expanded: []) == revealLoose,
               "a top level item reveals itself")
        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: revealChildA,
                                                    in: revealTree,
                                                    expanded: []) == revealPile,
               "a child of a collapsed pile reveals the pile, since the child has no tile")
        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: revealChildA,
                                                    in: revealTree,
                                                    expanded: [revealPile]) == revealChildA,
               "a child of an expanded pile reveals the child itself")
        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: revealNested,
                                                    in: revealTree,
                                                    expanded: []) == revealPile,
               "an item two levels down reveals the outermost collapsed ancestor")
        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: revealNested,
                                                    in: revealTree,
                                                    expanded: [revealPile]) == revealDeepPile,
               "expanding only the outer pile reveals the inner pile, not the item inside it")
        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: revealNested,
                                                    in: revealTree,
                                                    expanded: [revealPile, revealDeepPile]) == revealNested,
               "expanding every ancestor reveals the item itself")
        suite.expect(FileCacheRevealSupport.visibleAncestorID(of: UUID(),
                                                    in: revealTree,
                                                    expanded: []) == nil,
               "an id that is not on the shelf reveals nothing")

        suite.expect(FileCacheRevealSupport.shouldReveal(serial: 1, lastHonored: nil),
               "the shelf's first ever add is always revealed")
        suite.expect(!FileCacheRevealSupport.shouldReveal(serial: 1, lastHonored: 1),
               "an already honored serial does not reveal again, e.g. a pile expanding with nothing added")
        suite.expect(FileCacheRevealSupport.shouldReveal(serial: 2, lastHonored: 1),
               "a new serial reveals even when the resolved target repeats, e.g. two drops into the same collapsed pile")

        suite.expect(FileCacheTileLayout.columnCount(contentWidth: 276,
                                           tileWidth: 78,
                                           spacing: 10,
                                           inset: 4) == 3,
               "the shelf's own width fits three tile columns")
        suite.expect(FileCacheTileLayout.columnCount(contentWidth: 40,
                                           tileWidth: 78,
                                           spacing: 10,
                                           inset: 4) == 1,
               "a width too small for one tile still reports a single column")

        let revealTile = CGSize(width: 78, height: 88)
        suite.expect(FileCacheTileLayout.tileFrame(index: 0,
                                         columns: 3,
                                         tileSize: revealTile,
                                         spacing: 10,
                                         inset: 4) == CGRect(x: 4, y: 4, width: 78, height: 88),
               "the first tile sits at the inset")
        suite.expect(FileCacheTileLayout.tileFrame(index: 2,
                                         columns: 3,
                                         tileSize: revealTile,
                                         spacing: 10,
                                         inset: 4) == CGRect(x: 180, y: 4, width: 78, height: 88),
               "the last tile of the first row advances by the column stride")
        suite.expect(FileCacheTileLayout.tileFrame(index: 3,
                                         columns: 3,
                                         tileSize: revealTile,
                                         spacing: 10,
                                         inset: 4) == CGRect(x: 4, y: 102, width: 78, height: 88),
               "the fourth tile wraps to the second row")
        suite.expect(FileCacheTileLayout.tileFrame(index: 6,
                                         columns: 3,
                                         tileSize: revealTile,
                                         spacing: 10,
                                         inset: 4) == CGRect(x: 4, y: 200, width: 78, height: 88),
               "the seventh tile lands on the third row, the case this change exists for")
        suite.expect(FileCacheTileLayout.tileFrame(index: 2,
                                         columns: 1,
                                         tileSize: revealTile,
                                         spacing: 10,
                                         inset: 4) == CGRect(x: 4, y: 200, width: 78, height: 88),
               "a single column puts every tile in its own row")
        suite.expect(FileCacheTileLayout.rowCount(contentHeight: 140, tileHeight: 88, spacing: 10, inset: 4) == 1
               && FileCacheTileLayout.rowCount(contentHeight: 194, tileHeight: 88, spacing: 10, inset: 4) == 2
               && FileCacheTileLayout.rowCount(contentHeight: 0, tileHeight: 88, spacing: 10, inset: 4) == 1,
               "a sideways shelf fits as many rows as the island's height holds, never fewer than one")
        suite.expect(FileCacheTileLayout.sidewaysTileFrame(index: 1, rows: 2, tileSize: revealTile, spacing: 10, inset: 4)
               == CGRect(x: 4, y: 102, width: 78, height: 88)
               && FileCacheTileLayout.sidewaysTileFrame(index: 2, rows: 2, tileSize: revealTile, spacing: 10, inset: 4)
               == CGRect(x: 92, y: 4, width: 78, height: 88)
               && FileCacheTileLayout.sidewaysTileFrame(index: 3, rows: 1, tileSize: revealTile, spacing: 10, inset: 4)
               == CGRect(x: 268, y: 4, width: 78, height: 88),
               "a sideways shelf fills each column top to bottom before starting the next")
        suite.expect(FileCacheTileLayout.sidewaysDocumentSize(itemCount: 3, rows: 1, visibleSize: .zero,
                                                          tileSize: revealTile, spacing: 10, inset: 4)
               == CGSize(width: 262, height: 96)
               && FileCacheTileLayout.sidewaysDocumentSize(itemCount: 3, rows: 2, visibleSize: CGSize(width: 424, height: 240),
                                                       tileSize: revealTile, spacing: 10, inset: 4)
               == CGSize(width: 424, height: 240),
               "a sideways strip laid out before it has a size still covers its tiles, and fills the visible area once it has one")

        let singleScreen = [FileCacheEdgeScreen(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080))]
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 10, y: 500), screens: singleScreen,
                                          distance: 24)?.edge == .left,
               "a point near the left edge of the only screen is a left-edge match")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 1910, y: 500), screens: singleScreen,
                                          distance: 24)?.edge == .right,
               "a point near the right edge of the only screen is a right-edge match")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 960, y: 500), screens: singleScreen,
                                          distance: 24) == nil,
               "a point in the middle of the screen matches no edge")

        let sideBySide = [FileCacheEdgeScreen(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                          visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080)),
                          FileCacheEdgeScreen(frame: CGRect(x: 1920, y: 0, width: 1920, height: 1080),
                                          visibleFrame: CGRect(x: 1920, y: 0, width: 1920, height: 1080))]
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 1918, y: 500), screens: sideBySide,
                                          distance: 24) == nil,
               "a seam shared by two adjacent screens counts as neither screen's own edge")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 10, y: 500), screens: sideBySide,
                                          distance: 24)?.edge == .left,
               "the true outer left edge of the first screen still matches with a second screen present")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 3830, y: 500), screens: sideBySide,
                                          distance: 24)?.edge == .right,
               "the true outer right edge of the second screen still matches")

        let leftDockScreen = [FileCacheEdgeScreen(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                              visibleFrame: CGRect(x: 70, y: 0, width: 1850, height: 1080))]
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 30, y: 500), screens: leftDockScreen,
                                          distance: 200) == nil,
               "a point resting inside a left-mounted Dock's reserved margin does not trigger a peek")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 150, y: 500), screens: leftDockScreen,
                                          distance: 200)?.edge == .left,
               "a point past the Dock's margin, still within the trigger distance, matches normally")
        let rightDockScreen = [FileCacheEdgeScreen(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                               visibleFrame: CGRect(x: 0, y: 0, width: 1850, height: 1080))]
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 1890, y: 500), screens: rightDockScreen,
                                          distance: 200) == nil,
               "a point resting inside a right-mounted Dock's reserved margin does not trigger a peek")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 1770, y: 500), screens: rightDockScreen,
                                          distance: 200)?.edge == .right,
               "a point past the right Dock's margin, still within the trigger distance, matches normally")
        let noDockScreen = [FileCacheEdgeScreen(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                            visibleFrame: CGRect(x: 0, y: 40, width: 1920, height: 1040))]
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 10, y: 500), screens: noDockScreen,
                                          distance: 200)?.edge == .left,
               "a Dock or menu bar that only narrows the visible frame vertically (bottom Dock, menu bar) leaves left/right matching unaffected")

        let leftMatch = FileCacheEdgeMatch(edge: .left, screen: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        suite.expect(FileCacheEdgeDragSupport.stillNear(leftMatch, point: CGPoint(x: 30, y: 500), distance: 40),
               "a point within the wider retreat distance of the peeking edge is still near it")
        suite.expect(!FileCacheEdgeDragSupport.stillNear(leftMatch, point: CGPoint(x: 960, y: 500), distance: 40),
               "a point back in the middle of the screen is no longer near the peeking edge")
        suite.expect(!FileCacheEdgeDragSupport.stillNear(leftMatch, point: CGPoint(x: 1910, y: 500), distance: 40),
               "a point near the right side of the same screen does not count as still near a left-edge peek")

        suite.expect(FileCacheEdgeDragSupport.hasDwelled(since: 100.0, now: 100.16, required: 0.15),
               "a dwell longer than the required duration counts as sustained")
        suite.expect(!FileCacheEdgeDragSupport.hasDwelled(since: 100.0, now: 100.05, required: 0.15),
               "a dwell shorter than the required duration does not count yet")

        suite.expect(FileCacheEdgeDragSupport.triggerDistance == 200 && FileCacheEdgeDragSupport.retreatDistance == 330
               && FileCacheEdgeDragSupport.dwell == 0.15,
               "the shipped trigger distance, retreat distance, and dwell are pinned, so a future retune has to update this test")
        suite.expect(FileCacheEdgeDragSupport.match(at: CGPoint(x: 1918, y: 500), screens: sideBySide,
                                          distance: FileCacheEdgeDragSupport.triggerDistance) == nil,
               "the seam stays safe at the shipped trigger distance, not just the smaller distance the earlier cases use")
        let shippedLeftMatch = FileCacheEdgeMatch(edge: .left, screen: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        // x: 100 sits safely inside the peeking panel's own on-screen strip
        // (FileCacheView.panelWidth / 3, rounded: 304 / 3 ≈ 101), which the
        // retreat check relies on covering instead of a separate panel-frame
        // check.
        suite.expect(FileCacheEdgeDragSupport.stillNear(shippedLeftMatch, point: CGPoint(x: 100, y: 500),
                                              distance: FileCacheEdgeDragSupport.retreatDistance),
               "the shipped retreat distance comfortably covers the peeking panel's own on-screen strip")

        // MARK: File Cache dock drag support

        suite.expect(FileCacheDockDragSupport.dwell == 0.15, "dock drag dwell is 150ms")
        suite.expect(FileCacheDockDragSupport.triggerMargin == 16, "dock trigger margin is 16pt")
        suite.expect(FileCacheDockDragSupport.retreatMargin == 32, "dock retreat margin is 32pt")

        let testAnchor = CGRect(x: 1200, y: 954, width: 28, height: 28)
        let testPill = CGRect(x: 1178, y: 920, width: 72, height: 30)
        let testCard = CGRect(x: 1094, y: 690, width: 240, height: 260)
        let testScreen = CGRect(x: 0, y: 0, width: 1512, height: 982)

        let resolvedTrigger = FileCacheDockDragSupport.triggerFrame(pillFrame: testPill,
                                                               anchorFrame: testAnchor,
                                                               screenFrame: testScreen)
        suite.expect(resolvedTrigger != nil, "trigger frame resolves with pill and anchor")
        if let trigger = resolvedTrigger {
            suite.expect(trigger.minX == testPill.minX - 16, "trigger frame left margin")
            suite.expect(trigger.maxX == testPill.maxX + 16, "trigger frame right margin")
            suite.expect(trigger.minY == testPill.minY - 16, "trigger frame bottom margin")
            suite.expect(trigger.maxY == testAnchor.maxY, "trigger frame top margin covers menu bar anchor")
        }

        let fallbackTrigger = FileCacheDockDragSupport.triggerFrame(pillFrame: nil,
                                                                anchorFrame: testAnchor,
                                                                screenFrame: testScreen)
        suite.expect(fallbackTrigger != nil, "trigger frame resolves with anchor alone")

        suite.expect(FileCacheDockDragSupport.triggerFrame(pillFrame: nil, anchorFrame: nil, screenFrame: testScreen) == nil,
               "trigger frame returns nil when neither pill nor anchor is available")

        // MARK: File Cache dock placement

        let placementDomain = "io.github.sam32j.lattice.tests.shelf-dock-placement"
        let placementDefaults = UserDefaults(suiteName: placementDomain)!
        placementDefaults.removePersistentDomain(forName: placementDomain)
        defer { placementDefaults.removePersistentDomain(forName: placementDomain) }
        for (key, value) in AppFeature.availabilityDefaults { placementDefaults.set(value, forKey: key) }
        placementDefaults.set(false, forKey: DefaultsKey.notchEnabled)
        suite.expect(FileCacheDockPlacement.current(in: placementDefaults) == .menuBar,
                     "an unset placement keeps the shelf under the menu bar icon")
        placementDefaults.set("elsewhere", forKey: DefaultsKey.shelfDockPlacement)
        suite.expect(FileCacheDockPlacement.current(in: placementDefaults) == .menuBar,
                     "an unknown placement falls back to the menu bar icon")
        placementDefaults.set(FileCacheDockPlacement.topCenter.rawValue, forKey: DefaultsKey.shelfDockPlacement)
        suite.expect(FileCacheDockPlacement.current(in: placementDefaults) == .topCenter,
                     "the top center placement applies while the Dynamic Island is off")
        placementDefaults.set(true, forKey: DefaultsKey.notchEnabled)
        suite.expect(NotchSupport.isEnabled(in: placementDefaults)
                     && FileCacheDockPlacement.current(in: placementDefaults) == .topCenter,
                     "the chosen placement holds with the Dynamic Island on")
        shaking(suite)
        outgoingDrag(suite)
        caches(suite)

        let dockVisible = CGRect(x: 0, y: 0, width: 1512, height: 950)
        let badgeSize = CGSize(width: 180, height: 40)
        let dockAnchor = CGRect(x: 1200, y: 954, width: 28, height: 28)
        let underIcon = FileCacheDockPlacement.menuBar.frame(size: badgeSize, visible: dockVisible, safeTop: 950, anchor: dockAnchor)
        suite.expect(underIcon == CGRect(x: 1124, y: 906, width: 180, height: 40),
                     "menu bar placement centers under the icon, got \(underIcon)")
        let topCenter = FileCacheDockPlacement.topCenter.frame(size: badgeSize, visible: dockVisible, safeTop: 950, anchor: dockAnchor)
        suite.expect(topCenter == CGRect(x: 666, y: 906, width: 180, height: 40),
                     "top center placement ignores the icon and centers on the screen, got \(topCenter)")
        let noIcon = FileCacheDockPlacement.menuBar.frame(size: badgeSize, visible: dockVisible, safeTop: 950, anchor: nil)
        suite.expect(noIcon.minX == 1320, "without an icon the menu bar placement keeps the right corner, got \(noIcon)")
        let edgeIcon = FileCacheDockPlacement.menuBar.frame(size: badgeSize, visible: dockVisible, safeTop: 950,
                                                        anchor: CGRect(x: 1500, y: 954, width: 28, height: 28))
        suite.expect(edgeIcon.maxX == 1504, "an icon at the edge is clamped on screen, got \(edgeIcon)")
        // Full screen or a hidden menu bar: the visible frame reaches the top of
        // a notched 982-point screen whose safe area starts 32 points down.
        let fullVisible = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let notchedBadge = FileCacheDockPlacement.topCenter.frame(size: badgeSize, visible: fullVisible, safeTop: 950,
                                                              anchor: dockAnchor)
        suite.expect(notchedBadge.maxY == 950, "the top center badge stays below the notch, got \(notchedBadge)")
        let fullPill = FileCacheDockPlacement.menuBar.frame(size: badgeSize, visible: fullVisible, safeTop: 950,
                                                        anchor: dockAnchor)
        suite.expect(fullPill.maxY == 978, "the pill under the icon keeps its place, got \(fullPill)")

        suite.expect(FileCacheDockDragSupport.isPointNearDock(point: CGPoint(x: 1200, y: 930),
                                                   isProximate: false,
                                                   panelFrame: testPill,
                                                   anchorFrame: testAnchor,
                                                   screenFrame: testScreen),
               "point over the collapsed pill is near dock")

        suite.expect(!FileCacheDockDragSupport.isPointNearDock(point: CGPoint(x: 1200, y: 800),
                                                    isProximate: false,
                                                    panelFrame: testPill,
                                                    anchorFrame: testAnchor,
                                                    screenFrame: testScreen),
               "point 120pt below the pill is outside the calibrated trigger area")
        suite.expect(!FileCacheDockDragSupport.isPointNearDock(point: CGPoint(x: 1050, y: 930),
                                                    isProximate: false,
                                                    panelFrame: testPill,
                                                    anchorFrame: testAnchor,
                                                    screenFrame: testScreen),
               "point 150pt to the left of the pill is outside the calibrated trigger area")

        suite.expect(FileCacheDockDragSupport.isPointNearDock(point: CGPoint(x: 1200, y: 800),
                                                   isProximate: true,
                                                   panelFrame: testCard,
                                                   anchorFrame: testAnchor,
                                                   screenFrame: testScreen),
               "point inside the expanded card is near dock when proximate")
        suite.expect(FileCacheDockDragSupport.isPointNearDock(point: CGPoint(x: 1080, y: 800),
                                                   isProximate: true,
                                                   panelFrame: testCard,
                                                   anchorFrame: testAnchor,
                                                   screenFrame: testScreen),
               "point within retreat margin of expanded card remains near dock")
        suite.expect(!FileCacheDockDragSupport.isPointNearDock(point: CGPoint(x: 1000, y: 800),
                                                    isProximate: true,
                                                    panelFrame: testCard,
                                                    anchorFrame: testAnchor,
                                                    screenFrame: testScreen),
               "point outside retreat margin of expanded card leaves near dock")

        suite.expect(!FileCacheDockDragSupport.hasDwelled(since: 100.0, now: 100.08, required: 0.15),
               "short drag pass under 150ms does not count as dwelled")
        suite.expect(FileCacheDockDragSupport.hasDwelled(since: 100.0, now: 100.16, required: 0.15),
               "sustained hover over 150ms counts as dwelled")
        let shelfServiceSource = (try? String(
            contentsOfFile: "Sources/Lattice/Services/FileCache/FileCacheService.swift",
            encoding: .utf8)) ?? ""
        let dockedWatchdog = shelfServiceSource
            .components(separatedBy: "private func startDockedWatchdog()")
            .dropFirst().first?.components(separatedBy: "\n    private func ").first ?? ""
        suite.expect(dockedWatchdog.contains("updateDockedProximity(")
                && dockedWatchdog.contains("handleDragForEdge(at:"),
               "the drag watchdog finishes dock and edge dwells after pointer movement stops")
        let explicitShelfClose = shelfServiceSource
            .components(separatedBy: "func close()")
            .dropFirst().first?.components(separatedBy: "\n    func noteInteraction").first ?? ""
        let ordinaryShelfHide = shelfServiceSource
            .components(separatedBy: "func hide()")
            .dropFirst().first?.components(separatedBy: "\n    func close").first ?? ""
        let shelfWindowSource = (try? String(
            contentsOfFile: "Sources/Lattice/UI/FileCache/FileCacheWindowView.swift",
            encoding: .utf8)) ?? ""
        let dockedShelfViewSource = (try? String(
            contentsOfFile: "Sources/Lattice/UI/FileCache/FileCacheDropZoneView.swift",
            encoding: .utf8)) ?? ""
        suite.expect(explicitShelfClose.contains("DefaultsKey.shelfClearOnClose")
                && explicitShelfClose.contains("clear(cache)")
                && explicitShelfClose.contains("hide()")
                && !ordinaryShelfHide.contains("DefaultsKey.shelfClearOnClose"),
               "only an explicit shelf close consults the optional clearing preference")
        suite.expect(shelfWindowSource.contains("onDismiss: { shelf.close() }")
                && dockedShelfViewSource.contains("onDismiss: { shelf.collapseDocked() }"),
               "the floating close clears when requested while docked collapse keeps items")

        let shelfFile = FileCachePersistedItem(id: UUID(), kind: .file, title: "notes.pdf",
                                           path: "/tmp/notes.pdf")
        let shelfText = FileCachePersistedItem(id: UUID(), kind: .text, title: "Hello", text: "Hello world")
        let shelfLink = FileCachePersistedItem(id: UUID(), kind: .link, title: "example.com",
                                           url: "https://example.com/page")
        let shelfRoundTrip = [shelfFile, shelfText, shelfLink,
                              FileCachePersistedItem(id: UUID(), kind: .batch, title: "batch",
                                                 children: [shelfFile, shelfText])]
        if let encoded = try? JSONEncoder().encode(shelfRoundTrip),
           let decoded = try? JSONDecoder().decode([FileCachePersistedItem].self, from: encoded) {
            suite.expect(decoded == shelfRoundTrip, "shelf items survive an encode and decode round trip")
        } else {
            suite.expect(false, "shelf items must encode and decode")
        }

        // Every field at once, none left at its default. `CodingKeys` is written
        // out by hand next to the stored properties, and a property missing from
        // it is silently dropped by both the custom decoder and the synthesized
        // encoder, so a ninth field added without a case would stop being saved
        // and read with nothing else complaining.
        let shelfFullItem = FileCachePersistedItem(id: UUID(), kind: .file, title: "t", text: "x",
                                               url: "https://example.com/u", path: "/tmp/p",
                                               bookmark: Data([1]), children: [], pinned: true)
        let shelfFullRound = (try? JSONEncoder().encode(shelfFullItem))
            .flatMap { try? JSONDecoder().decode(FileCachePersistedItem.self, from: $0) }
        suite.expect(shelfFullRound == shelfFullItem,
               "every persisted shelf field survives an encode and decode round trip")

        suite.expect(FileCachePersistedItem(id: UUID(), kind: .text, title: "t", text: "t", pinned: false).pinned == nil
                && (try? JSONDecoder().decode(FileCachePersistedItem.self,
                                              from: Data(#"{"kind":"text","text":"t"}"#.utf8)))?.pinned == nil,
               "an unpinned shelf item and a store written before pins both read as unpinned")
        let pinnedShelfText = FileCachePersistedItem(id: UUID(), kind: .text, title: "Hello",
                                                 text: "Hello world", pinned: true)
        suite.expect(FileCachePersistenceSupport.sanitized([pinnedShelfText]) { _ in true } == [pinnedShelfText],
               "a pinned shelf item keeps its pin through restore")
        let pinnedShelfBatch = FileCachePersistedItem(id: UUID(), kind: .batch, title: "batch",
                                                  children: [shelfFile, shelfText], pinned: true)
        suite.expect(FileCachePersistenceSupport.sanitized([pinnedShelfBatch]) { _ in true } == [pinnedShelfBatch]
                && FileCachePersistenceSupport.sanitized([pinnedShelfBatch]) { _ in false }.first?.pinned == true,
               "a pinned shelf pile keeps its pin, and passes it to the item it collapses to")
        suite.expect(FileCachePersistenceSupport.sanitized([shelfFile, shelfText, shelfLink]) { _ in true }
                   == [shelfFile, shelfText, shelfLink],
               "healthy shelf items pass sanitizing untouched")
        suite.expect(FileCachePersistenceSupport.sanitized([shelfFile, shelfText]) { _ in false } == [shelfText],
               "shelf files that no longer exist are dropped at load")
        let bookmarkedShelfFile = FileCachePersistedItem(id: shelfFile.id, kind: .file,
                                                     title: "notes.pdf", path: "/tmp/notes.pdf",
                                                     bookmark: Data([1, 2, 3]))
        let healedShelf = FileCachePersistenceSupport.sanitized(
            [bookmarkedShelfFile],
            fileExists: { $0 == "/tmp/moved/renamed.pdf" },
            resolveBookmark: { _ in "/tmp/moved/renamed.pdf" })
        suite.expect(healedShelf.count == 1
                && healedShelf.first?.path == "/tmp/moved/renamed.pdf"
                && healedShelf.first?.title == "renamed.pdf"
                && healedShelf.first?.id == shelfFile.id
                && healedShelf.first?.bookmark == bookmarkedShelfFile.bookmark,
               "a moved shelf file heals through its bookmark with its new path and name")
        suite.expect(FileCachePersistenceSupport.sanitized(
                   [bookmarkedShelfFile],
                   fileExists: { _ in false },
                   resolveBookmark: { _ in "/tmp/also-gone.pdf" })
                   .isEmpty,
               "a bookmark that resolves to another dead path still drops the item")
        suite.expect(FileCachePersistenceSupport.sanitized(
                   [bookmarkedShelfFile],
                   fileExists: { $0 == "/tmp/notes.pdf" },
                   resolveBookmark: { _ in
                       suite.expect(false, "a living shelf path never pays for bookmark resolution")
                       return nil
                   }).first?.path == "/tmp/notes.pdf",
               "a living shelf file keeps its path without touching the bookmark")
        suite.expect(FileCachePersistenceSupport.unmountedVolumeRoot(of: "/Volumes/NAS/docs/a.txt") == "/Volumes/NAS",
               "files under /Volumes report their volume root")
        suite.expect(FileCachePersistenceSupport.unmountedVolumeRoot(of: "/Users/me/a.txt") == nil,
               "boot volume files have no volume root to wait for")
        suite.expect(FileCachePersistenceSupport.sanitized(
                   [FileCachePersistedItem(id: UUID(), kind: .text, title: "", text: "  \n ")]) { _ in true }
                   .isEmpty,
               "whitespace-only shelf text is dropped at load")
        suite.expect(FileCachePersistenceSupport.sanitized(
                   [FileCachePersistedItem(id: UUID(), kind: .link, title: "x", url: "not a url##"),
                    FileCachePersistedItem(id: UUID(), kind: .link, title: "x", url: "file:///etc/hosts"),
                    FileCachePersistedItem(id: UUID(), kind: .link, title: "x", url: "relative/path")]) { _ in true }
                   .isEmpty,
               "invalid, file and schemeless shelf links are dropped at load")
        let shelfBatch = FileCachePersistedItem(id: UUID(), kind: .batch, title: "batch",
                                            children: [shelfFile, shelfText])
        suite.expect(FileCachePersistenceSupport.sanitized([shelfBatch]) { _ in false } == [shelfText],
               "a shelf batch left with one child collapses to that child")
        suite.expect(FileCachePersistenceSupport.sanitized(
                   [FileCachePersistedItem(id: UUID(), kind: .batch, title: "batch",
                                       children: [shelfFile])]) { _ in false }
                   .isEmpty,
               "a shelf batch left empty is dropped")
        let oversizedShelf = (0..<(FileCachePersistenceSupport.maxLeaves + 20)).map { index in
            FileCachePersistedItem(id: UUID(), kind: .text, title: "t\(index)", text: "t\(index)")
        }
        suite.expect(FileCachePersistenceSupport.sanitized(oversizedShelf) { _ in true }.count
                   == FileCachePersistenceSupport.maxLeaves,
               "shelf restore caps the number of items")
        suite.expect(FileCachePersistenceSupport.boundedLiveText(
            String(repeating: "x", count: FileCachePersistenceSupport.maxTextLength + 1))?.count
                == FileCachePersistenceSupport.maxTextLength
                && FileCachePersistenceSupport.boundedLiveText("  \n") == nil
                && FileCachePersistenceSupport.boundedLiveText(
                    String(repeating: " ", count: FileCachePersistenceSupport.maxTextLength) + "x") == nil,
               "live shelf text follows the same bound and empty policy as restore")
        suite.expect(FileCachePersistenceSupport.canAdd(existingLeaves: 199, newLeaves: 1)
                && !FileCachePersistenceSupport.canAdd(existingLeaves: 200, newLeaves: 1)
                && !FileCachePersistenceSupport.canAdd(existingLeaves: 199, newLeaves: 2),
               "live shelf additions cannot cross the persisted leaf ceiling")
        suite.expect(FileCachePersistenceSupport.discardablePayloadPaths(
            candidatePaths: ["/owned/current.png", "/owned/new.png"],
            referencedPaths: ["/owned/current.png"]) == ["/owned/new.png"],
               "a rejected shelf drop never deletes a payload still referenced by a live item")
        suite.expect(FileCachePersistenceSupport.needsPersistAfterRestore(
            restoredIsEmpty: false, liveItemCount: 1)
                && FileCachePersistenceSupport.needsPersistAfterRestore(
                    restoredIsEmpty: true, liveItemCount: 0)
                && !FileCachePersistenceSupport.needsPersistAfterRestore(
                    restoredIsEmpty: false, liveItemCount: 0),
               "shelf additions made during restore schedule the merged state for persistence")

        suite.expect(ClipboardHistoryBatch.listOwnsCopyShortcut(batchCount: 2)
                   && !ClipboardHistoryBatch.listOwnsCopyShortcut(batchCount: 0),
               "the list only claims command-C over an explicit selection")
        suite.expect(ClipboardHistoryBatch.listOwnsSelectAllShortcut(batchCount: 0, queryIsEmpty: true)
                   && !ClipboardHistoryBatch.listOwnsSelectAllShortcut(batchCount: 0, queryIsEmpty: false)
                   && ClipboardHistoryBatch.listOwnsSelectAllShortcut(batchCount: 1, queryIsEmpty: false),
               "the list claims command-A over a selection or an empty search field")
        suite.expect(ClipboardHistoryBatch.listOwnsDeleteShortcut(batchCount: 2)
                   && !ClipboardHistoryBatch.listOwnsDeleteShortcut(batchCount: 0),
               "the list only claims command-delete over an explicit selection")
        suite.expect(String(format: FeatureStrings.clipboard(.enUS).deleteSelectedFormat, 3) == "Delete 3",
               "English bulk delete string formats count correctly")
        suite.expect(String(format: FeatureStrings.clipboard(.ptBR).deleteSelectedFormat, 3) == "Apagar 3",
               "Portuguese bulk delete string formats count correctly")

        // The switcher's header names the app and then the window under it. A
        // window titled after its own app made that header say the same word
        // twice, which reads as a bug. The model already knew the rule the
        // other way round, in displaySubtitle, and now the header asks it too.
        func switcherItem(title: String, appName: String, windowID: CGWindowID?) -> SwitcherItem {
            SwitcherItem(id: "\(appName).\(title)", title: title, appName: appName,
                         pid: 1, windowOwnerPID: 1, windowID: windowID,
                         isOnScreen: true, isAppHidden: false, isMinimized: false,
                         isFullscreen: false, isOnHiddenSpace: false, frame: .zero)
        }
        let sameName = switcherItem(title: "Example App", appName: "Example App", windowID: 7)
        suite.expect(sameName.windowDetail(noOpenWindow: "No window") == nil,
               "the header says nothing under an app whose window carries the app's own name")
        let realTitle = switcherItem(title: "Untitled.txt", appName: "TextEdit", windowID: 7)
        suite.expect(realTitle.windowDetail(noOpenWindow: "No window") == "Untitled.txt",
               "a window with a name of its own still gets its line")
        let noWindow = switcherItem(title: "", appName: "Finder", windowID: nil)
        suite.expect(noWindow.windowDetail(noOpenWindow: "No window") == "No window",
               "an app with nothing open still says so")
        let cased = switcherItem(title: "example app", appName: "Example App", windowID: 7)
        suite.expect(cased.windowDetail(noOpenWindow: "No window") == nil,
               "the same name in another case is still the same name")


        // MARK: File Cache tile tooltip

        let tooltipStrings = FileCacheTooltipStrings(itemsFormat: "%d items", itemsFew: "%d items",
                                                 imageSingular: "%d image", imageFew: "%d images",
                                                 imagePlural: "%d images",
                                                 fileSingular: "%d file", fileFew: "%d files",
                                                 filePlural: "%d files",
                                                 noteSingular: "%d note", noteFew: "%d notes",
                                                 notePlural: "%d notes",
                                                 linkSingular: "%d link", linkFew: "%d links",
                                                 linkPlural: "%d links",
                                                 agreement: .oneAndMany)
        // Russian agrees a noun with the number in front of it three ways, and
        // the rule is the number's last digits, not its size: 1 and 21 take the
        // first, 2 and 22 the middle, 11 and 25 the last. A two-way choice put
        // "2 файлов" on screen, which a reader sees as a mistake.
        let slavicStrings = FileCacheTooltipStrings(itemsFormat: "many", itemsFew: "few",
                                                imageSingular: "one", imageFew: "few",
                                                imagePlural: "many",
                                                fileSingular: "one", fileFew: "few",
                                                filePlural: "many",
                                                noteSingular: "one", noteFew: "few",
                                                notePlural: "many",
                                                linkSingular: "one", linkFew: "few",
                                                linkPlural: "many",
                                                agreement: .byLastDigits)
        for (count, wanted) in [(1, FileCacheTooltipStrings.Form.one), (2, .few), (4, .few), (5, .many),
                                (11, .many), (12, .many), (14, .many), (15, .many),
                                (21, .one), (22, .few), (25, .many), (101, .one), (111, .many)] {
            suite.expect(slavicStrings.form(for: count) == wanted,
                   "a language with a middle form asks for the right one at \(count)")
        }
        for count in [1, 2, 5, 11, 21, 22] {
            let wanted: FileCacheTooltipStrings.Form = count == 1 ? .one : .many
            suite.expect(tooltipStrings.form(for: count) == wanted,
                   "a language without a middle form still only chooses between one and many at \(count)")
        }
        // Slovak has the same three forms but reads the whole number, not its
        // last digits: 21 and 22 stay with the last form, where Russian moves
        // them back to the first and the middle. Borrowing the Russian rule
        // put "21 súbor" and "22 súbory" on screen.
        let slovakStrings = FileCacheTooltipStrings(itemsFormat: "many", itemsFew: "few",
                                                imageSingular: "one", imageFew: "few",
                                                imagePlural: "many",
                                                fileSingular: "one", fileFew: "few",
                                                filePlural: "many",
                                                noteSingular: "one", noteFew: "few",
                                                notePlural: "many",
                                                linkSingular: "one", linkFew: "few",
                                                linkPlural: "many",
                                                agreement: .byWholeNumber)
        for (count, wanted) in [(1, FileCacheTooltipStrings.Form.one), (2, .few), (4, .few), (5, .many),
                                (11, .many), (14, .many), (21, .many), (22, .many),
                                (25, .many), (101, .many), (111, .many)] {
            suite.expect(slovakStrings.form(for: count) == wanted,
                   "a language that reads the whole number asks for the right form at \(count)")
        }
        suite.expect(AppLanguage.allCases.filter { $0.countAgreement != .oneAndMany } == [.ru, .sk, .uk]
               && AppLanguage.ru.countAgreement == .byLastDigits
               && AppLanguage.uk.countAgreement == .byLastDigits
               && AppLanguage.sk.countAgreement == .byWholeNumber,
               "Russian, Slovak and Ukrainian are the three languages of the fifteen that ask for the middle form, each by its own rule")

        expectEqual(FileCacheTooltipSupport.text(forFileNamed: "risaPOGCHAMP.gif", resolvedKind: "GIF Image"),
                    "risaPOGCHAMP.gif\nGIF Image",
                    "file tooltip shows the name and the resolved kind on separate lines")
        expectEqual(FileCacheTooltipSupport.text(forFileNamed: "mystery.xyz", resolvedKind: nil),
                    "mystery.xyz",
                    "file tooltip falls back to the name alone when the kind lookup failed")
        expectEqual(FileCacheTooltipSupport.text(forFileNamed: "mystery.xyz", resolvedKind: ""),
                    "mystery.xyz",
                    "an empty resolved kind is treated the same as no kind at all")

        expectEqual(FileCacheTooltipSupport.text(forText: "hello world"),
                    "hello world",
                    "text under the cap is shown unchanged")
        expectEqual(FileCacheTooltipSupport.text(forText: "  padded on both sides  "),
                    "padded on both sides",
                    "text tooltip trims the surrounding whitespace the stored payload keeps verbatim")
        let longText = String(repeating: "a", count: 600)
        expectEqual(FileCacheTooltipSupport.text(forText: longText),
                    String(repeating: "a", count: FileCacheTooltipSupport.textCap) + "…",
                    "text over the cap is truncated to exactly the cap length with a trailing ellipsis")

        expectEqual(FileCacheTooltipSupport.text(forLink: URL(string: "https://example.com/a/b?q=1")!),
                    "https://example.com/a/b?q=1",
                    "link tooltip shows the full URL, not just the host the tile's own title shows")

        // MARK: File Cache window

        do {
            typealias Layout = FileCacheWindowLayout
            suite.expect(Layout.gridSize(tileCount: 0) == Layout.gridSize(tileCount: 3)
                   && Layout.gridSize(tileCount: 4).height - Layout.gridSize(tileCount: 3).height
                       == FileCacheTileLayout.tileSize.height + FileCacheTileLayout.spacing
                   && Layout.gridSize(tileCount: 9) == Layout.gridSize(tileCount: 90),
                   "the grid grows by whole rows and scrolls past the third")
            suite.expect(FileCacheTileLayout.columnCount(contentWidth: Layout.gridWidth - Layout.gridPadding * 2,
                                                     tileWidth: FileCacheTileLayout.tileSize.width,
                                                     spacing: FileCacheTileLayout.spacing, inset: FileCacheTileLayout.inset) == Layout.columns,
                   "the grid is as wide as the columns the pictures fly to")
            let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
            let grid = Layout.gridSize(tileCount: 9)
            let middle = CGRect(origin: CGPoint(x: 600, y: 600), size: Layout.compact)
            let opened = Layout.frame(size: grid, from: middle, visible: screen)
            suite.expect(opened.maxY == middle.maxY && opened.midX == middle.midX && opened.size == grid,
                   "the window opens downward from where it is")
            suite.expect(Layout.frame(size: Layout.compact, from: opened, visible: screen) == middle,
                   "closing the grid puts the pile back in its place")
            for corner in [CGPoint(x: 0, y: 0), CGPoint(x: 1300, y: 0), CGPoint(x: 0, y: 800), CGPoint(x: 1300, y: 800)] {
                let frame = Layout.frame(size: grid, from: CGRect(origin: corner, size: Layout.compact), visible: screen)
                suite.expect(screen.contains(frame), "the opened window stays on the screen from \(corner)")
            }
            suite.expect(Layout.pilePose(depth: 0).angle == 0, "the newest picture on the pile lies straight")

            let room = CGRect(x: 10, y: 10, width: 80, height: 50)
            suite.expect(FileCacheTileLayout.fitted(CGSize(width: 400, height: 100), in: room)
                       == CGRect(x: 10, y: 25, width: 80, height: 20)
                   && FileCacheTileLayout.fitted(CGSize(width: 100, height: 200), in: room)
                       == CGRect(x: 37.5, y: 10, width: 25, height: 50)
                   && FileCacheTileLayout.fitted(.zero, in: room) == room,
                   "a picture keeps its shape in the middle of its room")
        }

        let emptyBreakdown = FileCacheTooltipSupport.breakdown(of: [])
        suite.expect(emptyBreakdown.total == 0,
               "an empty leaf list breaks down to all zero counts")
        expectEqual(FileCacheTooltipSupport.text(forPile: emptyBreakdown, strings: tooltipStrings),
                    "0 items",
                    "an empty pile's tooltip does not crash and carries no trailing colon with nothing after it")

        let oneOfEachBreakdown = FileCacheTooltipSupport.breakdown(of: [.image, .file, .note, .link])
        suite.expect(oneOfEachBreakdown.images == 1 && oneOfEachBreakdown.files == 1
                   && oneOfEachBreakdown.notes == 1 && oneOfEachBreakdown.links == 1
                   && oneOfEachBreakdown.total == 4,
               "one leaf of each kind counts one of each and totals four")
        expectEqual(FileCacheTooltipSupport.text(forPile: oneOfEachBreakdown, strings: tooltipStrings),
                    "4 items: 1 image, 1 file, 1 note, 1 link",
                    "a pile with one of each kind lists all four in a fixed order, each in its singular form")

        let sameKindBreakdown = FileCacheTooltipSupport.breakdown(of: [.image, .image, .image])
        expectEqual(FileCacheTooltipSupport.text(forPile: sameKindBreakdown, strings: tooltipStrings),
                    "3 items: 3 images",
                    "a pile of only one kind omits the other three from the breakdown entirely")

        let singularPluralBoundary = FileCacheTooltipSupport.breakdown(of: [.image, .file, .file, .file])
        expectEqual(FileCacheTooltipSupport.text(forPile: singularPluralBoundary, strings: tooltipStrings),
                    "4 items: 1 image, 3 files",
                    "singular and plural forms are chosen per kind, not for the pile as a whole")

        expectEqual(FileCacheTooltipSupport.count(of: sameKindBreakdown, strings: tooltipStrings), "3 images",
                    "items of one kind are counted by its name")
        expectEqual(FileCacheTooltipSupport.count(of: singularPluralBoundary, strings: tooltipStrings), "4 items",
                    "items of several kinds are counted together")

        // Loading the saved shelf keeps "nothing saved", "decoded whole",
        // "decoded with entries dropped" and "will not decode" apart. Only a
        // store read whole may be saved over and swept behind.
        suite.expect(FileCachePersistenceSupport.load(nil) == .items([]),
               "no saved shelf blob restores as an empty shelf")
        suite.expect(FileCachePersistenceSupport.load(Data("[]".utf8)) == .items([]),
               "a saved empty shelf restores as an empty shelf")
        suite.expect(FileCachePersistenceSupport.load(Data("not json".utf8)) == .unreadable,
               "an unreadable shelf blob is not an empty shelf")
        suite.expect(FileCachePersistenceSupport.load(Data(#"{"items":[]}"#.utf8)) == .unreadable,
               "a shelf blob that is not a list is not an empty shelf")

        // One bad entry drops only itself: an unknown kind (written by a newer
        // build) and a missing optional field must not cost the whole shelf.
        // The list that comes back is `.partial`, never `.items`: the dropped
        // entry's payload file is still on disk and the blob still points at
        // it, so the caller must not save over the store or sweep behind it.
        let mixedShelfBlob = Data("""
        [{"id":"8B3E1C2A-0000-4000-8000-000000000001","kind":"text","title":"keep","text":"body"},
         {"id":"8B3E1C2A-0000-4000-8000-000000000002","kind":"telepathy","title":"unknown kind"},
         {"kind":"link","title":"no id","url":"https://example.com"}]
        """.utf8)
        var mixedShelfTitles: [String] = []
        if case let .partial(loaded) = FileCachePersistenceSupport.load(mixedShelfBlob) {
            mixedShelfTitles = loaded.map(\.title)
        }
        suite.expect(mixedShelfTitles == ["keep", "no id"],
               "an entry with an unknown kind drops itself and the rest load as "
               + "partial, found \(mixedShelfTitles)")
        suite.expect(FileCachePersistenceSupport.load(Data(#"[{"kind":"telepathy"}]"#.utf8)) == .unreadable,
               "a stored list where no entry survives is unreadable, not empty")

        let wholeShelfBlob = Data("""
        [{"id":"8B3E1C2A-0000-4000-8000-000000000007","kind":"text","title":"a","text":"a"},
         {"id":"8B3E1C2A-0000-4000-8000-000000000008","kind":"batch","title":"pile","children":[
           {"id":"8B3E1C2A-0000-4000-8000-000000000009","kind":"text","title":"b","text":"b"}]}]
        """.utf8)
        var wholeShelfTitles: [String] = []
        if case let .items(loaded) = FileCachePersistenceSupport.load(wholeShelfBlob) {
            wholeShelfTitles = loaded.map(\.title)
        }
        suite.expect(wholeShelfTitles == ["a", "pile"],
               "a store every entry of which decodes loads whole, found \(wholeShelfTitles)")

        // A child that drops itself costs its payload file the same way a
        // top-level entry does, so the depth it sits at must not change the
        // answer: the batch survives with its readable children, and the load
        // is still partial.
        let batchShelfBlob = Data("""
        [{"id":"8B3E1C2A-0000-4000-8000-000000000003","kind":"batch","title":"pile","children":[
           {"id":"8B3E1C2A-0000-4000-8000-000000000004","kind":"text","title":"a","text":"a"},
           {"id":"8B3E1C2A-0000-4000-8000-000000000005","kind":"telepathy","title":"b"},
           {"id":"8B3E1C2A-0000-4000-8000-000000000006","kind":"text","title":"c","text":"c"}]}]
        """.utf8)
        var batchShelfChildTitles: [String] = []
        if case let .partial(loaded) = FileCachePersistenceSupport.load(batchShelfBlob) {
            batchShelfChildTitles = (loaded.first?.children ?? []).map(\.title)
        }
        suite.expect(batchShelfChildTitles == ["a", "c"],
               "a bad child drops itself, its batch survives and the store loads as "
               + "partial, found \(batchShelfChildTitles)")

        // The sweep decision lives in FileCacheService, which `--test` does not
        // compile, so it is pinned by shape: restore may reach the payload
        // sweep only past the guard that a store read whole has to pass. A
        // `.partial` store's dropped entries still own files in that
        // directory, and the blob it kept still points at them.
        let restoreItemsBody = ((try? String(
            contentsOfFile: "Sources/Lattice/Services/FileCache/FileCacheService.swift",
            encoding: .utf8)) ?? "")
            .components(separatedBy: "private func restoreItems()")
            .dropFirst().first?
            .components(separatedBy: "\n    private func ").first ?? ""
        let pastRestoreGuard = restoreItemsBody
            .components(separatedBy: "guard case .items = store else { return }")
        suite.expect(pastRestoreGuard.count == 2
                && !pastRestoreGuard[0].contains("sweepOwnedFiles(")
                && pastRestoreGuard[1].contains("sweepOwnedFiles("),
               "restore sweeps the shelf's payload files only for a store it read whole")

        // Dragging selected text brings the File Cache's pill in. A window a tiling
        // window manager tracks would list this app on the current space.
        let overlay = OverlayPanel(contentRect: CGRect(x: 0, y: 0, width: 200, height: 40),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        suite.expect(overlay.accessibilitySubrole() == .unknown,
               "a floating overlay describes itself as an undescribed window, so window managers skip it")
        suite.expect(overlay.accessibilityRole() == .window && overlay.isAccessibilityElement(),
               "a floating overlay stays an accessible window for assistive technology")
        let tooltipSource = (try? String(
            contentsOfFile: "Sources/Lattice/UI/FileCache/FileCacheTooltipPopover.swift", encoding: .utf8)) ?? ""
        suite.expect(shelfServiceSource.contains("class KeyableFileCachePanel: OverlayPanel")
                && !shelfServiceSource.contains("NSPanel(contentRect")
                && tooltipSource.contains("OverlayPanel(contentRect") && !tooltipSource.contains("NSPanel(contentRect"),
               "every File Cache window, the pill, card, edge peek and item tooltip, is a floating overlay")
    }

    /// Strokes of a pointer, reported every `step` seconds.
    private static func drag(_ strokes: [CGVector], stroke: TimeInterval, step: TimeInterval,
                             into shake: inout FileCacheShakeDetector, from start: TimeInterval = 0) -> Int {
        var point = CGPoint(x: 400, y: 400), time = start, shakes = 0
        for vector in strokes {
            let moves = max(1, Int((stroke / step).rounded()))
            for _ in 0..<moves {
                point.x += vector.dx / CGFloat(moves)
                point.y += vector.dy / CGFloat(moves)
                time += stroke / Double(moves)
                if shake.add(point, at: time) { shakes += 1 }
            }
        }
        return shakes
    }

    /// What can wait does while a file is dragged out, and runs once after.
    private static func outgoingDrag(_ suite: TestSuite) {
        var ran: [String] = []
        // A slow Mac can run what waited well after its time.
        func waitUntilRun(_ expected: () -> Bool) {
            let limit = Date().addingTimeInterval(3)
            while !expected(), Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        }
        suite.expect(!OutgoingDrag.postpones("a") { ran.append("a") } && ran.isEmpty,
                     "without a drag the work goes on where it is")
        OutgoingDrag.begin()
        for name in ["first", "second"] {
            suite.expect(OutgoingDrag.postpones("a") { ran.append(name) }, "work waits while a file is dragged out")
        }
        suite.expect(OutgoingDrag.postpones("b") { ran.append("b") }, "each kind of work waits by itself")
        OutgoingDrag.end()
        suite.expect(ran.isEmpty && !OutgoingDrag.isActive, "the drop goes before what waited for it")
        waitUntilRun { ran.count >= 2 }
        suite.expect(ran == ["second", "b"], "afterwards the latest of each kind runs, once")
        OutgoingDrag.begin()
        _ = OutgoingDrag.postpones("a") { ran.append("late") }
        OutgoingDrag.end()
        OutgoingDrag.begin()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        suite.expect(!ran.contains("late"), "another drag right after keeps it waiting")
        OutgoingDrag.end()
        waitUntilRun { ran.last == "late" }
        suite.expect(ran.last == "late", "and it still runs in the end")

        ran = []
        OutgoingDrag.islandMoves(true)
        suite.expect(OutgoingDrag.postpones("a") { ran.append("a") } && !OutgoingDrag.isActive,
                     "the same work waits while the island opens or closes")
        OutgoingDrag.islandMoves(true)
        OutgoingDrag.islandMoves(false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        suite.expect(ran.isEmpty, "one of two islands standing still does not end the wait")
        OutgoingDrag.islandMoves(false)
        suite.expect(ran.isEmpty, "the motion's last frame goes first")
        waitUntilRun { !ran.isEmpty }
        suite.expect(ran == ["a"] && !OutgoingDrag.postpones("a") {}, "and it runs as soon as they rest")
    }

    private static func shaking(_ suite: TestSuite) {
        let sideways = (0..<6).map { CGVector(dx: $0.isMultiple(of: 2) ? 70 : -70, dy: 3) }
        for step in [1.0 / 240, 1.0 / 120, 1.0 / 60, 1.0 / 30] {
            var shake = FileCacheShakeDetector()
            suite.expect(drag(sideways, stroke: 0.12, step: step, into: &shake) == 1,
                         "a shake is one shake however often the pointer reports, at \(step) s")
        }
        for (name, strokes) in [("up and down", sideways.map { CGVector(dx: $0.dy, dy: $0.dx) }),
                                ("diagonal", sideways.map { CGVector(dx: $0.dx * 0.6, dy: $0.dx * 0.6) })] {
            var shake = FileCacheShakeDetector()
            suite.expect(drag(strokes, stroke: 0.12, step: 1.0 / 120, into: &shake) == 1, "a shake \(name) counts")
        }
        for (name, strokes, stroke) in [
            ("a straight drag", [CGVector(dx: 900, dy: 200)], 1.0),
            ("there and back once", Array(sideways.prefix(2)), 0.15),
            ("overshooting a target twice", Array(sideways.prefix(3)), 0.12),
            ("a trembling hand", (0..<20).map { CGVector(dx: $0.isMultiple(of: 2) ? 12 : -12, dy: 0) }, 0.05),
            ("looking around slowly", sideways, 0.6),
            ("a file carried about in curves", sideways, 0.35),
        ] {
            var shake = FileCacheShakeDetector()
            suite.expect(drag(strokes, stroke: stroke, step: 1.0 / 120, into: &shake) == 0, "\(name) is no shake")
        }
        for stroke in [0.08, 0.2, 0.3] {
            var shake = FileCacheShakeDetector()
            suite.expect(drag(sideways, stroke: stroke, step: 1.0 / 120, into: &shake) == 1,
                         "a shake counts from hurried to leisurely, at \(stroke) s a stroke")
        }
        var shake = FileCacheShakeDetector()
        let long = (0..<16).map { CGVector(dx: $0.isMultiple(of: 2) ? 70 : -70, dy: 0) }
        suite.expect(drag(long, stroke: 0.12, step: 1.0 / 120, into: &shake) == 1, "a long shake is still one")
        suite.expect(drag(sideways, stroke: 0.12, step: 1.0 / 120, into: &shake, from: 3) == 1,
                     "after a rest another shake is a new one")
    }

    private static func caches(_ suite: TestSuite) {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        var caches = FileCaches()
        let first = caches.current
        caches.start(items: [])
        suite.expect(caches.ids == [first], "an empty cache is not joined by another")
        caches.put([a, b], in: first)
        suite.expect(caches.tag(for: a) == nil, "a single cache leaves the saved items as they always were")
        caches.start(items: [a, b])
        let second = caches.current
        suite.expect(caches.ids == [first, second] && second != first && caches.cache(of: a) == first,
                     "a new cache is shown and leaves the files where they are")
        caches.settle(items: [a, b])
        suite.expect(caches.current == second, "a cache waiting for its first file stays")
        var backedOut = caches
        backedOut.leaveEmpty(items: [a, b])
        suite.expect(backedOut.ids == [first] && backedOut.current == first, "leaving it empty goes back to the files")
        caches.put([c], in: caches.current)
        suite.expect(caches.tag(for: a) == first && caches.tag(for: c) == second, "several caches are saved with the items")
        caches.open(first, items: [a, b, c])
        suite.expect(caches.current == first && caches.ids == [first, second], "opening a cache keeps the others")
        caches.put([a, b], in: second)
        caches.leaveEmpty(items: [a, b, c])
        suite.expect(caches.ids == [second] && caches.cache(of: a) == second, "a cache whose files moved out goes away")
        caches.put([d], in: UUID())
        suite.expect(caches.cache(of: d) == second, "a file for a cache that is gone joins the one on show")

        var restored = FileCaches()
        restored.restore([(a, first), (b, second), (c, first)], live: [])
        suite.expect(restored.ids == [first, second] && restored.current == second
                     && restored.cache(of: c) == first, "saved caches come back in their order")
        var older = FileCaches()
        older.restore([(a, nil), (b, nil)], live: [d])
        suite.expect(older.ids.count == 1 && older.cache(of: d) == older.cache(of: a),
                     "files saved without a cache share one, with whatever arrived meanwhile")
        var busy = FileCaches()
        busy.put([d], in: busy.current)
        busy.restore([(a, first), (b, second)], live: [d])
        suite.expect(busy.ids == [first, second] && busy.cache(of: d) == second, "a launch never leaves a stray cache")

        let file = FileCachePersistedItem(id: a, kind: .file, title: "a", path: "/tmp/a", cache: first)
        let pile = FileCachePersistedItem(id: b, kind: .batch, title: "b", children: [
            FileCachePersistedItem(id: c, kind: .text, title: "c", text: "c"),
            FileCachePersistedItem(id: d, kind: .file, title: "d", path: "/gone")], cache: second)
        let data = (try? JSONEncoder().encode([file, pile])) ?? Data()
        guard case let .items(read) = FileCachePersistenceSupport.load(data) else {
            return suite.expect(false, "saved caches can be read")
        }
        let kept = FileCachePersistenceSupport.sanitized(read, fileExists: { $0 == "/tmp/a" })
        suite.expect(read == [file, pile] && kept.map(\.cache) == [first, second] && kept.map(\.id) == [a, c],
                     "a file and what is left of a pile keep their cache")
        let odd = Data("[{\"id\":\"\(a.uuidString)\",\"kind\":\"text\",\"title\":\"t\",\"text\":\"t\",\"cache\":7}]".utf8)
        guard case let .items(survivors) = FileCachePersistenceSupport.load(odd) else {
            return suite.expect(false, "an unreadable cache is no reason to lose the item")
        }
        suite.expect(survivors.map(\.id) == [a] && survivors[0].cache == nil, "the item stays without its cache")
    }
}
