// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation
import UniformTypeIdentifiers

enum FileCacheSelectionSupport {
    /// Escape clears the File Cache selection only when pressed on its own. Keeping
    /// modifier-bearing variants available avoids swallowing future shortcuts.
    static func isClearSelectionShortcut(keyCode: UInt16,
                                         hasSelectionModifiers: Bool) -> Bool {
        keyCode == 53 && !hasSelectionModifiers
    }

    /// The visible ids covered by a shift-click, from the last tile the user
    /// touched to the clicked tile, inclusive and in either direction.
    static func rangeSelectionIDs<ID: Equatable>(allIDs: [ID],
                                                 anchorID: ID?,
                                                 targetID: ID) -> [ID] {
        guard let target = allIDs.firstIndex(of: targetID) else { return [] }
        let anchor = anchorID.flatMap { allIDs.firstIndex(of: $0) } ?? target
        let bounds = min(anchor, target)...max(anchor, target)
        return Array(allIDs[bounds])
    }
}

/// Tracks the shelf shortcut's asynchronous Finder selection read. Every press
/// takes a new ticket, and a later press, clearing the File Cache or turning it off
/// retires the older one, so a slow Finder or a permission prompt answering late
/// can neither add a stale selection nor toggle the File Cache after the fact.
struct FileCacheShortcutSelectionRequests {
    enum Outcome: Equatable {
        case discard
        case toggle
        case add([URL])
    }

    private var lastTicket: UInt64 = 0
    private var pendingTicket: UInt64?

    var hasPending: Bool { pendingTicket != nil }

    mutating func begin() -> UInt64 {
        lastTicket &+= 1
        pendingTicket = lastTicket
        return lastTicket
    }

    mutating func invalidate() {
        pendingTicket = nil
    }

    /// Settles a reply once. `stillAllowed` is the feature state rechecked when
    /// the reply arrives, not the state from when the shortcut was pressed.
    /// Files the shelf already holds are left out, so pressing the shortcut
    /// again on the same selection toggles the shelf instead of shelving the
    /// same files twice. Finder stays in front while the shelf is up, so that
    /// second press is the ordinary way to close it.
    mutating func resolve(_ ticket: UInt64, urls: [URL], stillAllowed: Bool,
                          shelvedPaths: Set<String> = []) -> Outcome {
        guard ticket == pendingTicket else { return .discard }
        pendingTicket = nil
        guard stillAllowed else { return .discard }
        let fresh = urls.filter { !shelvedPaths.contains($0.standardizedFileURL.path) }
        return fresh.isEmpty ? .toggle : .add(fresh)
    }
}

/// A File Cache item reduced to what revealing needs: identity and nesting. A pure
/// stand-in for the service's item tree, like FileCacheEdgeScreen is for NSScreen,
/// so the rules below stay in the unit harness.
struct FileCacheRevealNode: Equatable {
    let id: UUID
    let children: [FileCacheRevealNode]

    init(id: UUID, children: [FileCacheRevealNode] = []) {
        self.id = id
        self.children = children
    }
}

enum FileCacheRevealSupport {
    /// The item the File Cache should scroll to when `target` is added. A merged
    /// file becomes a child of a pile, and a collapsed pile draws no tile for
    /// its children, so the answer is the deepest ancestor that is drawn:
    /// the item itself when every ancestor is expanded, the outermost
    /// collapsed pile otherwise, and nothing when the id is not on the shelf.
    static func visibleAncestorID(of target: UUID,
                                  in nodes: [FileCacheRevealNode],
                                  expanded: Set<UUID>) -> UUID? {
        for node in nodes {
            if node.id == target { return node.id }
            guard !node.children.isEmpty else { continue }
            guard let deeper = visibleAncestorID(of: target,
                                                 in: node.children,
                                                 expanded: expanded) else { continue }
            return expanded.contains(node.id) ? deeper : node.id
        }
        return nil
    }

    /// Whether this add is one the File Cache hasn't already scrolled to. Keyed
    /// on the add serial rather than the resolved target: the target alone
    /// changes when a pile is expanded or collapsed with nothing added,
    /// and repeats when two files land in the same collapsed pile back to
    /// back, either of which would misfire a target-keyed dedup.
    static func shouldReveal(serial: Int, lastHonored: Int?) -> Bool {
        serial != lastHonored
    }
}

enum FileCacheTileLayout {
    static let tileSize = CGSize(width: 98, height: 98)
    static let spacing: CGFloat = 5
    static let inset: CGFloat = 2
    /// Where a tile draws its picture.
    static let pictureArea = CGRect(x: 9, y: 9, width: 80, height: 50)

    /// How many tile columns fit a given width, never fewer than one so a
    /// narrow panel still lays out.
    static func columnCount(contentWidth: CGFloat,
                            tileWidth: CGFloat,
                            spacing: CGFloat,
                            inset: CGFloat) -> Int {
        let usable = contentWidth - inset * 2 + spacing
        return max(1, Int(usable / (tileWidth + spacing)))
    }

    /// How many tile rows fit a given height, for a strip that flows sideways.
    static func rowCount(contentHeight: CGFloat,
                         tileHeight: CGFloat,
                         spacing: CGFloat,
                         inset: CGFloat) -> Int {
        let usable = contentHeight - inset * 2 + spacing
        return max(1, Int(usable / (tileHeight + spacing)))
    }

    /// Where the tile at `index` sits when tiles fill each column top to
    /// bottom and continue to the right.
    static func sidewaysTileFrame(index: Int,
                                  rows: Int,
                                  tileSize: CGSize,
                                  spacing: CGFloat,
                                  inset: CGFloat) -> CGRect {
        let safeRows = max(1, rows)
        let column = index / safeRows
        let row = index % safeRows
        return CGRect(x: inset + CGFloat(column) * (tileSize.width + spacing),
                      y: inset + CGFloat(row) * (tileSize.height + spacing),
                      width: tileSize.width,
                      height: tileSize.height)
    }

    /// The document size for a sideways strip: wide enough for every column
    /// and tall enough for every row, and never smaller than the visible area.
    static func sidewaysDocumentSize(itemCount: Int,
                                     rows: Int,
                                     visibleSize: CGSize,
                                     tileSize: CGSize,
                                     spacing: CGFloat,
                                     inset: CGFloat) -> CGSize {
        let safeRows = max(1, rows)
        let columns = max(1, Int(ceil(Double(itemCount) / Double(safeRows))))
        let filledRows = min(safeRows, max(1, itemCount))
        let width = inset * 2 + CGFloat(columns) * tileSize.width + CGFloat(columns - 1) * spacing
        let height = inset * 2 + CGFloat(filledRows) * tileSize.height + CGFloat(filledRows - 1) * spacing
        return CGSize(width: max(width, visibleSize.width), height: max(height, visibleSize.height))
    }

    /// Where the tile at `index` sits in the flipped document view.
    static func tileFrame(index: Int,
                          columns: Int,
                          tileSize: CGSize,
                          spacing: CGFloat,
                          inset: CGFloat) -> CGRect {
        let safeColumns = max(1, columns)
        let column = index % safeColumns
        let row = index / safeColumns
        return CGRect(x: inset + CGFloat(column) * (tileSize.width + spacing),
                      y: inset + CGFloat(row) * (tileSize.height + spacing),
                      width: tileSize.width,
                      height: tileSize.height)
    }

    /// `size` as large as it goes in the middle of `bounds`, in proportion.
    static func fitted(_ size: CGSize, in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let width = size.width * scale, height = size.height * scale
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
    }
}

/// The floating window's two forms: a small pile to drag out of, and the grid
/// it opens into. Sizes only, so the window and its contents cannot disagree.
enum FileCacheWindowLayout {
    static let compact = CGSize(width: 196, height: 204)
    static let gridWidth: CGFloat = 326
    static let headerHeight: CGFloat = 56
    /// Room under the last row for the controls that float over the grid.
    static let footerRoom: CGFloat = 48
    static let cornerRadius: CGFloat = 28
    static let gridPadding: CGFloat = 9
    static let columns = 3
    static let visibleRows = 3
    /// How many of the newest files the pile shows.
    static let pileDepth = 4

    static func gridSize(tileCount: Int) -> CGSize {
        let rows = min(visibleRows, max(1, (tileCount + columns - 1) / columns))
        let tiles = FileCacheTileLayout.inset * 2 + CGFloat(rows) * FileCacheTileLayout.tileSize.height
            + CGFloat(rows - 1) * FileCacheTileLayout.spacing
        return CGSize(width: gridWidth, height: headerHeight + tiles + footerRoom)
    }

    /// Where a card of `size` goes when it takes the place of one at `frame`:
    /// its top edge and middle stay put unless the screen has no room there.
    static func frame(size: CGSize, from frame: CGRect, visible: CGRect) -> CGRect {
        let x = min(max(visible.minX + 8, frame.midX - size.width / 2), max(visible.minX + 8, visible.maxX - size.width - 8))
        let top = max(min(visible.maxY - 8, frame.maxY), min(visible.maxY - 8, visible.minY + 8 + size.height))
        return CGRect(x: x.rounded(), y: (top - size.height).rounded(), width: size.width, height: size.height)
    }

    /// How the picture at `depth` lies in the pile, the newest being 0.
    static func pilePose(depth: Int) -> (angle: Double, offset: CGSize) {
        switch depth {
        case 0: return (0, .zero)
        case 1: return (-8, CGSize(width: -9, height: 3))
        case 2: return (7, CGSize(width: 10, height: 1))
        default: return (-3, CGSize(width: 1, height: -7))
        }
    }
}

/// Which cache each top-level item is in. The items themselves are one list,
/// so a file is kept, counted and saved the same whichever cache holds it.
struct FileCaches: Equatable {
    /// In the order they were started; never empty.
    private(set) var ids: [UUID]
    /// The one both the window and the Dynamic Island show.
    private(set) var current: UUID
    private var members: [UUID: UUID] = [:]

    init() {
        current = UUID()
        ids = [current]
    }

    func cache(of item: UUID) -> UUID {
        members[item].flatMap { ids.contains($0) ? $0 : nil } ?? ids[0]
    }

    mutating func put(_ items: [UUID], in cache: UUID) {
        for item in items { members[item] = ids.contains(cache) ? cache : current }
    }

    /// Starts an empty cache and shows it, unless one is waiting already.
    mutating func start(items: [UUID]) {
        guard items.contains(where: { cache(of: $0) == current }) else { return }
        let id = UUID()
        ids.append(id)
        current = id
    }

    /// Shows a cache. One left behind with nothing in it goes away.
    mutating func open(_ cache: UUID, items: [UUID], receiving: Set<UUID> = []) {
        guard ids.contains(cache) else { return }
        current = cache
        settle(items: items, receiving: receiving)
    }

    /// Forgets items that are gone, and the caches they leave empty. The
    /// current one stays, as it may be waiting for its first file.
    mutating func settle(items: [UUID], receiving: Set<UUID> = []) {
        members = Dictionary(items.map { ($0, cache(of: $0)) }, uniquingKeysWith: { first, _ in first })
        let held = Set(members.values).union(receiving)
        ids.removeAll { $0 != current && !held.contains($0) }
    }

    /// Shows a neighbor in place of an empty cache, if any other has files.
    mutating func leaveEmpty(items: [UUID], receiving: Set<UUID> = []) {
        let held = Set(items.map { cache(of: $0) })
        if !receiving.contains(current), !held.contains(current), let index = ids.firstIndex(of: current),
           let neighbor = ids[..<index].last(where: held.contains) ?? ids[index...].first(where: held.contains) {
            current = neighbor
        }
        settle(items: items, receiving: receiving)
    }

    /// Brings saved caches back. Whatever arrived before they were read joins
    /// the last of them, which is the one shown.
    mutating func restore(_ saved: [(item: UUID, cache: UUID?)], live: [UUID], receiving: Set<UUID> = []) {
        guard !saved.isEmpty else { return }
        let loose = ids[0]
        ids = saved.reduce(into: []) { ids, entry in
            let cache = entry.cache ?? loose
            if !ids.contains(cache) { ids.append(cache) }
        }
        current = ids[ids.count - 1]
        for id in receiving where !ids.contains(id) { ids.append(id) }
        for entry in saved { members[entry.item] = entry.cache ?? loose }
        put(live, in: current)
    }

    /// What is saved with an item: nothing while there is one cache only.
    func tag(for item: UUID) -> UUID? { ids.count > 1 ? cache(of: item) : nil }
}

enum FileCacheInteractionSupport {
    /// App exclusions only suppress automatic File Cache appearances. A deliberate
    /// shortcut or "Open now" action remains an escape hatch everywhere.
    static func allowsAutomaticOpen(sourceBundleIdentifier: String?,
                                    excludedBundleIdentifiers: Set<String>) -> Bool {
        guard let sourceBundleIdentifier, !sourceBundleIdentifier.isEmpty else { return true }
        return !excludedBundleIdentifiers.contains(sourceBundleIdentifier)
    }

    /// Whether the gesture in flight drags real content, as opposed to moving
    /// or resizing a window. The drag pasteboard retains the previous drag's
    /// items indefinitely, so retained content alone proves nothing: only a
    /// change-count bump during the current gesture makes it current. Dock
    /// stacks can publish the contents before the mouse-down is seen, so a
    /// gesture in the Dock counts from the end of the previous gesture
    /// instead. It still needs a bump, so holding or dragging a Dock icon over
    /// content an earlier drag left behind is not a content drag (#2212).
    /// Either way the pasteboard must hold something the File Cache can keep; the
    /// check stays lazy because most dragged events resolve on the cheap
    /// change count alone.
    static func isContentDrag(gestureChangeCount: Int,
                              restingChangeCount: Int,
                              changeCount: Int,
                              beganInDock: Bool,
                              hasDroppableContent: () -> Bool) -> Bool {
        let baseline = beganInDock ? restingChangeCount : gestureChangeCount
        guard changeCount != baseline else { return false }
        return hasDroppableContent()
    }

    /// A successful drag that really left the File Cache can dismiss it. Cancelled
    /// drags and internal merges never do, and pinning always wins.
    static func shouldCloseAfterDrag(dropAccepted: Bool,
                                     draggedItemCount: Int,
                                     closeAfterDrop: Bool,
                                     pinned: Bool) -> Bool {
        dropAccepted && draggedItemCount > 0 && closeAfterDrop && !pinned
    }

    /// Keeping an item after it was dragged out is safe only when the source
    /// offers copy semantics; the live AppKit source uses this preference to
    /// avoid a target moving the underlying file away from its persisted URL.
    static func shouldRemoveAfterDrag(dropAccepted: Bool,
                                      draggedItemCount: Int,
                                      removeAfterDrop: Bool) -> Bool {
        dropAccepted && draggedItemCount > 0 && removeAfterDrop
    }

    /// The dragged tiles that may leave the File Cache after a drop. A pinned item,
    /// or anything inside a pinned pile, is reused across sessions and stays.
    static func removableAfterDrag(_ draggedIDs: [UUID], protectedIDs: Set<UUID>) -> [UUID] {
        draggedIDs.filter { !protectedIDs.contains($0) }
    }

    /// A pinned item is dragged out again and again, so a destination must
    /// never be offered a move: it would take the file away from the File Cache.
    /// Package contents belong to their owning app and must stay in place too.
    static func offersMoveOutside(removeAfterDrop: Bool, dragIncludesPinned: Bool,
                                  dragIncludesPackageContent: Bool) -> Bool {
        removeAfterDrop && !dragIncludesPinned && !dragIncludesPackageContent
    }

    /// Only ancestors count: a whole package or a symlink itself can move.
    /// Resolve the parent so a directory symlink cannot hide package contents.
    static func isInsidePackage(_ url: URL, isPackage: (URL) -> Bool) -> Bool {
        var directory = url.standardizedFileURL.deletingLastPathComponent().resolvingSymlinksInPath()
        while directory.path != "/", !directory.path.isEmpty {
            if isPackage(directory) { return true }
            directory = directory.deletingLastPathComponent()
        }
        return false
    }

    /// The picture a tile menu can open in the screenshot editor. The editor
    /// takes one picture, so the menu must act on a single image file.
    static func editableImage(in urls: [URL]) -> URL? {
        guard urls.count == 1, let url = urls.first,
              UTType(filenameExtension: url.pathExtension.lowercased())?.conforms(to: .image) == true
        else { return nil }
        return url
    }
}

/// Types accepted by the native shelf drop targets.
enum FileCachePasteboardSupport {
    /// Carried by this app's own reorder drags (menu panel sections), whose
    /// plain text would otherwise read as a note to drop on the File Cache.
    static let reorderDragType = "io.github.sam32j.lattice.reorder-drag"

    /// A drag that only moves something within this app, not content.
    static func isReorderDrag(_ types: [String]) -> Bool {
        types.contains(reorderDragType)
    }

    /// Orders a mixed drop by pasteboard position. Receivers follow the
    /// promised pasteboard items in order; a receiver without one goes last.
    static func mergedItemIndices(companionPositions: [Int], receiverIndices: [Int],
                                  promisePositions: [Int]) -> [Int] {
        let positions = companionPositions + receiverIndices.map { index in
            promisePositions.indices.contains(index) ? promisePositions[index] : Int.max
        }
        return positions.indices.sorted {
            positions[$0] == positions[$1] ? $0 < $1 : positions[$0] < positions[$1]
        }
    }

    static let filePromiseTypeIdentifiers: Set<String> = {
        var ids = Set(NSFilePromiseReceiver.readableDraggedTypes)
        ids.formUnion(["Apple files promise pasteboard type",
                       "com.apple.pasteboard.promised-file-url",
                       "com.apple.pasteboard.promised-file-content-type"])
        return ids
    }()

    private static let directDroppableTypes: Set<String> = [
        NSPasteboard.PasteboardType.fileURL.rawValue,
        NSPasteboard.PasteboardType.string.rawValue,
        NSPasteboard.PasteboardType.tiff.rawValue,
        NSPasteboard.PasteboardType.png.rawValue,
        UTType.gif.identifier,
        UTType.fileURL.identifier,
        UTType.image.identifier,
        UTType.url.identifier,
        UTType.text.identifier,
        UTType.plainText.identifier,
        "NSFilenamesPboardType",
        "NSURLPboardType"
    ]

    private static let supportedUTTypes: [UTType] = [
        .fileURL, .gif, .image, .url, .text, .plainText
    ]

    static func isFilePromiseType(_ rawValue: String) -> Bool {
        filePromiseTypeIdentifiers.contains(rawValue)
    }

    static func isDroppablePasteboardType(_ rawValue: String) -> Bool {
        if isFilePromiseType(rawValue) { return true }
        if directDroppableTypes.contains(rawValue) { return true }
        guard let utType = UTType(rawValue) else { return false }
        return supportedUTTypes.contains { utType.conforms(to: $0) }
    }


}

/// A leaf item's kind, reduced to what the pile-breakdown tooltip needs. A
/// pure stand-in for FileCacheService.Item's payload, like FileCacheEdgeScreen is
/// for NSScreen, so this stays testable without depending on Item.
enum FileCacheTooltipLeafKind {
    case image, file, note, link
}

/// How many leaves of each kind a pile holds, for its tooltip breakdown.
struct FileCacheTooltipPileBreakdown: Equatable {
    var images = 0
    var files = 0
    var notes = 0
    var links = 0

    var total: Int { images + files + notes + links }
}

/// The localized words the pile breakdown needs (this app has no CLDR-style
/// pluralization, so each form is its own string): one for a count of one, one
/// for two through four where a language asks for it, and one for the rest.
/// The items count has no singular because a pile always holds two or more.
struct FileCacheTooltipStrings {
    let itemsFormat: String
    let itemsFew: String
    let imageSingular: String
    let imageFew: String
    let imagePlural: String
    let fileSingular: String
    let fileFew: String
    let filePlural: String
    let noteSingular: String
    let noteFew: String
    let notePlural: String
    let linkSingular: String
    let linkFew: String
    let linkPlural: String
    /// How the language agrees a counted noun with its number.
    let agreement: CountAgreement

    /// The form a count asks for. Russian agrees by the number's last digits:
    /// one for 1, 21, 31 but not 11; the middle form for 2 through 4, 22
    /// through 24 but not 12 through 14; the last for everything else.
    /// Slovak reads the whole number instead, so only 1 and only 2 through 4
    /// leave the last form, and 21 and 22 stay with it.
    enum Form { case one, few, many }

    func form(for count: Int) -> Form {
        let magnitude = abs(count)
        switch agreement {
        case .oneAndMany:
            return magnitude == 1 ? .one : .many
        case .byWholeNumber:
            if magnitude == 1 { return .one }
            return (2...4).contains(magnitude) ? .few : .many
        case .byLastDigits:
            if (11...14).contains(magnitude % 100) { return .many }
            switch magnitude % 10 {
            case 1: return .one
            case 2, 3, 4: return .few
            default: return .many
            }
        }
    }
}

enum FileCacheTooltipSupport {
    /// Long enough to show a real paragraph, short enough that a huge paste
    /// doesn't produce an unusably huge tooltip.
    static let textCap = 500

    /// A file tile's tooltip: its name, and the system's own Kind string on
    /// a second line when one was found. A blank or missing kind (the file
    /// went away, or the lookup failed for any reason) is not worth
    /// surfacing as an error to someone just hovering, so it falls back to
    /// the name alone rather than showing a blank second line.
    static func text(forFileNamed title: String, resolvedKind: String?) -> String {
        guard let resolvedKind, !resolvedKind.isEmpty else { return title }
        return "\(title)\n\(resolvedKind)"
    }

    /// A text tile's tooltip: the full content, not the truncated preview
    /// the tile's own title already shows. Trimmed the same way the title
    /// preview is, since the stored payload keeps the original whitespace
    /// verbatim but that whitespace carries no identifying information.
    static func text(forText string: String, cap: Int = textCap) -> String {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > cap else { return trimmed }
        return String(trimmed.prefix(cap)) + "…"
    }

    /// A link tile's tooltip: the full URL. The tile's own title is only
    /// the host, so this is where the rest of it becomes visible. Capped
    /// the same way pasted text is: an unbroken query token can otherwise
    /// produce an unusably tall popover with no line breaks to wrap on.
    static func text(forLink url: URL, cap: Int = textCap) -> String {
        let string = url.absoluteString
        guard string.count > cap else { return string }
        return String(string.prefix(cap)) + "…"
    }

    /// Counts a pile's flattened leaves by kind.
    static func breakdown(of kinds: [FileCacheTooltipLeafKind]) -> FileCacheTooltipPileBreakdown {
        var result = FileCacheTooltipPileBreakdown()
        for kind in kinds {
            switch kind {
            case .image: result.images += 1
            case .file: result.files += 1
            case .note: result.notes += 1
            case .link: result.links += 1
            }
        }
        return result
    }

    /// A pile's tooltip: the total, then a breakdown of only the kinds it
    /// actually has, each in the grammatically correct singular or plural
    /// form for its own count. A pile with nothing in it (should not occur
    /// in practice) still returns a plain string rather than crashing or
    /// leaving a dangling colon with nothing after it.
    static func text(forPile breakdown: FileCacheTooltipPileBreakdown, strings: FileCacheTooltipStrings) -> String {
        let parts = parts(of: breakdown, strings: strings)
        let itemsText = itemsText(breakdown.total, strings: strings)
        guard !parts.isEmpty else { return itemsText }
        return "\(itemsText): \(parts.joined(separator: ", "))"
    }

    /// How many there are, by what they are when they are all alike.
    static func count(of breakdown: FileCacheTooltipPileBreakdown, strings: FileCacheTooltipStrings) -> String {
        let parts = parts(of: breakdown, strings: strings)
        return parts.count == 1 ? parts[0] : itemsText(breakdown.total, strings: strings)
    }

    private static func itemsText(_ total: Int, strings: FileCacheTooltipStrings) -> String {
        // Items of more than one kind are two or more, so the count only ever
        // needs the middle form or the last one.
        String(format: strings.form(for: total) == .few ? strings.itemsFew : strings.itemsFormat, total)
    }

    private static func parts(of breakdown: FileCacheTooltipPileBreakdown, strings: FileCacheTooltipStrings) -> [String] {
        func worded(_ count: Int, _ one: String, _ few: String, _ many: String) -> String? {
            guard count > 0 else { return nil }
            switch strings.form(for: count) {
            case .one: return String(format: one, count)
            case .few: return String(format: few, count)
            case .many: return String(format: many, count)
            }
        }
        return [
            worded(breakdown.images, strings.imageSingular, strings.imageFew, strings.imagePlural),
            worded(breakdown.files, strings.fileSingular, strings.fileFew, strings.filePlural),
            worded(breakdown.notes, strings.noteSingular, strings.noteFew, strings.notePlural),
            worded(breakdown.links, strings.linkSingular, strings.linkFew, strings.linkPlural),
        ].compactMap { $0 }
    }
}

/// Which side of the screen a drag is being aimed at, for the "open near a
/// screen edge" trigger. Only left and right: top and bottom already belong
/// to the menu bar and the Dock, wherever it sits.
enum FileCacheEdge: Equatable {
    case left, right
}

/// A resolved edge match: which side, and the screen it belongs to, kept
/// together so a later retreat check tests the same edge instead of
/// accidentally resolving a different screen's edge.
struct FileCacheEdgeMatch: Equatable {
    let edge: FileCacheEdge
    let screen: CGRect
}

/// A screen's physical frame paired with its visible frame (the physical
/// frame minus the menu bar and Dock), so `FileCacheEdgeDragSupport.match` can
/// tell "near the physical edge" apart from "over the Dock's own reserved
/// space" when a Dock is mounted on the left or right. When nothing is
/// reserved there (Dock at the bottom or auto-hidden), `visibleFrame`'s
/// horizontal bounds equal `frame`'s and this carries no effect.
struct FileCacheEdgeScreen: Equatable {
    let frame: CGRect
    let visibleFrame: CGRect
}

enum FileCacheEdgeDragSupport {
    /// How close the pointer has to be to a screen's outer edge to count as
    /// heading for it.
    static let triggerDistance: CGFloat = 200
    /// Wider than the trigger distance on purpose: the boundary needs its
    /// own hysteresis, or hovering right at the edge would flicker between
    /// shown and retracted.
    static let retreatDistance: CGFloat = 330
    /// How long the pointer has to stay within the trigger distance before
    /// it counts as heading for the edge, so a fast pass through the zone
    /// (e.g. flicking the pointer past it on the way elsewhere) does not
    /// fire. `match`'s Dock-margin exclusion keeps parking on a Dock icon
    /// from triggering it at all; a slow approach through the rest of the
    /// zone before ever reaching the Dock can still dwell long enough to
    /// fire, the same as approaching any other point near the edge would.
    static let dwell: TimeInterval = 0.15

    /// The left or right edge of whichever screen the point is closest to,
    /// within `distance` of that edge, or nil when nothing qualifies. A
    /// seam shared by two adjacent displays never counts as either
    /// screen's own outer edge, so a drag crossing between displays there
    /// is never caught. A point resting inside a side-mounted Dock's own
    /// reserved margin (`frame` minus `visibleFrame`, horizontally) never
    /// counts either, so parking over a Dock icon to drop there doesn't
    /// also peek the shelf.
    static func match(at point: CGPoint, screens: [FileCacheEdgeScreen], distance: CGFloat) -> FileCacheEdgeMatch? {
        let ordered = screens.enumerated().sorted {
            distanceSquared(from: point, to: $0.element.frame) < distanceSquared(from: point, to: $1.element.frame)
        }
        for (index, screen) in ordered {
            let frame = screen.frame
            guard frame.width > 0, frame.height > 0,
                  point.x >= frame.minX - distance, point.x <= frame.maxX + distance,
                  point.y >= frame.minY - distance, point.y <= frame.maxY + distance
            else { continue }
            let others = screens.enumerated().compactMap { $0.offset == index ? nil : $0.element.frame }
            let nearLeft = point.x <= frame.minX + distance
                && point.x >= screen.visibleFrame.minX
                && !hasNeighbor(at: CGPoint(x: frame.minX - distance - 1, y: point.y), frames: others)
            if nearLeft { return FileCacheEdgeMatch(edge: .left, screen: frame) }
            let nearRight = point.x >= frame.maxX - distance
                && point.x <= screen.visibleFrame.maxX
                && !hasNeighbor(at: CGPoint(x: frame.maxX + distance + 1, y: point.y), frames: others)
            if nearRight { return FileCacheEdgeMatch(edge: .right, screen: frame) }
        }
        return nil
    }

    /// Whether the point is still within `distance` of the same edge and
    /// screen an earlier match resolved, without re-resolving which screen
    /// or edge is nearest now. Used to check retreat against the edge that
    /// is actually showing, not whichever edge happens to be closest.
    static func stillNear(_ match: FileCacheEdgeMatch, point: CGPoint, distance: CGFloat) -> Bool {
        let withinHeight = point.y >= match.screen.minY - distance && point.y <= match.screen.maxY + distance
        guard withinHeight else { return false }
        switch match.edge {
        case .left: return point.x <= match.screen.minX + distance
        case .right: return point.x >= match.screen.maxX - distance
        }
    }

    /// Whether a dwell that began at `since` has lasted long enough, given
    /// the current time, to count as heading for the edge rather than
    /// passing near it.
    static func hasDwelled(since: TimeInterval, now: TimeInterval, required: TimeInterval = dwell) -> Bool {
        now - since >= required
    }

    private static func distanceSquared(from point: CGPoint, to frame: CGRect) -> CGFloat {
        let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
        let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
        return dx * dx + dy * dy
    }

    private static func hasNeighbor(at point: CGPoint, frames: [CGRect]) -> Bool {
        frames.contains { $0.insetBy(dx: -1, dy: -1).contains(point) }
    }
}

/// Recognizes a shake: the pointer turning back on itself a few times in quick
/// succession, along either axis. Turns are measured from the furthest point
/// reached, so it makes no difference how many moves a stroke is reported in.
struct FileCacheShakeDetector {
    /// How far back the pointer comes before it counts as turned around.
    static let stroke: CGFloat = 30
    static let turns = 3
    /// A shake turns around within a third of a second. A file carried about
    /// in curves turns as often, only slower.
    static let window: TimeInterval = 0.65
    /// How long the pointer rests before another shake is a new one.
    static let rest: TimeInterval = 0.5

    private struct Axis {
        var low: CGFloat, high: CGFloat
        var direction = 0
        var turns: [TimeInterval] = []

        init(_ value: CGFloat) { low = value; high = value }

        /// Whether the pointer just turned around on this axis.
        mutating func move(to value: CGFloat, at time: TimeInterval) -> Bool {
            low = min(low, value)
            high = max(high, value)
            let next = value - low >= stroke && direction != 1 ? 1 : high - value >= stroke && direction != -1 ? -1 : 0
            guard next != 0 else { return false }
            let turned = direction != 0
            direction = next
            low = value
            high = value
            if turned { turns.append(time) }
            return turned
        }
    }

    private var axes: [Axis] = []
    private var lastTurn: TimeInterval?
    private var spent = false

    /// Whether this move completes a shake. One that goes on is still the same.
    mutating func add(_ point: CGPoint, at time: TimeInterval) -> Bool {
        if axes.isEmpty { axes = [Axis(point.x), Axis(point.y)] }
        if spent, let lastTurn, time - lastTurn > Self.rest { self = Self(); return add(point, at: time) }
        for (index, value) in [point.x, point.y].enumerated() {
            if axes[index].move(to: value, at: time) { lastTurn = time }
            axes[index].turns.removeAll { time - $0 > Self.window }
        }
        guard !spent, axes.contains(where: { $0.turns.count >= Self.turns }) else { return false }
        spent = true
        return true
    }

    mutating func reset() { self = Self() }
}

/// Where the menu bar drop zone docks the shelf.
enum FileCacheDockPlacement: String {
    case menuBar, topCenter

    static func current(in defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: DefaultsKey.shelfDockPlacement).flatMap(Self.init) ?? .menuBar
    }

    /// The docked panel's frame: its top edge just below the menu bar, either
    /// centered under the icon or centered on the screen, clamped on screen.
    /// `safeTop` is the screen's `frame.maxY - safeAreaInsets.top`: with a
    /// hidden menu bar or in full screen the visible frame reaches the very top,
    /// which would put the centered badge behind the camera housing.
    func frame(size: CGSize, visible: CGRect, safeTop: CGFloat, anchor: CGRect?) -> CGRect {
        var x = self == .topCenter
            ? visible.midX - size.width / 2
            : anchor.map { $0.midX - size.width / 2 } ?? (visible.maxX - size.width - 12)
        x = min(max(visible.minX + 8, x), visible.maxX - size.width - 8)
        let top = self == .topCenter ? min(visible.maxY - 4, safeTop) : visible.maxY - 4
        return CGRect(x: x, y: top - size.height, width: size.width, height: size.height)
    }
}

enum FileCacheDockDragSupport {
    /// How long the pointer has to stay within the collapsed pill trigger
    /// area before expanding into the full shelf card, so a fast pass
    /// across the menu bar does not fire unintentionally.
    static let dwell: TimeInterval = 0.15

    /// Margin around the collapsed pill and menu bar anchor that counts
    /// as aiming for the docked shelf.
    static let triggerMargin: CGFloat = 16

    /// Margin around the expanded card to keep it open while aiming for
    /// tiles or drop targets without jitter.
    static let retreatMargin: CGFloat = 32

    /// The hit target zone while the docked shelf is collapsed. Uses the
    /// pill frame when available, expanded by triggerMargin and unioned with
    /// the status item anchor in the menu bar.
    static func triggerFrame(pillFrame: CGRect?,
                             anchorFrame: CGRect?,
                             screenFrame: CGRect?) -> CGRect? {
        if let pillFrame, pillFrame.width > 0, pillFrame.height > 0 {
            let padded = pillFrame.insetBy(dx: -triggerMargin, dy: -triggerMargin)
            if let anchorFrame, anchorFrame.width > 0, anchorFrame.height > 0 {
                return padded.union(anchorFrame.insetBy(dx: -triggerMargin, dy: 0))
            }
            return padded
        }
        if let anchorFrame, anchorFrame.width > 0, anchorFrame.height > 0 {
            let fallbackHeight: CGFloat = 32
            let pillY = anchorFrame.minY - 4 - fallbackHeight
            let estimatedPill = CGRect(x: anchorFrame.midX - 36,
                                       y: pillY,
                                       width: 72,
                                       height: fallbackHeight)
            return estimatedPill.insetBy(dx: -triggerMargin, dy: -triggerMargin).union(anchorFrame)
        }
        return nil
    }

    /// Whether the pointer is inside the trigger zone (when collapsed)
    /// or inside the retreat zone (when expanded).
    static func isPointNearDock(point: CGPoint,
                                isProximate: Bool,
                                panelFrame: CGRect?,
                                anchorFrame: CGRect?,
                                screenFrame: CGRect?) -> Bool {
        if isProximate, let panelFrame, panelFrame.width > 0, panelFrame.height > 0 {
            return panelFrame.insetBy(dx: -retreatMargin, dy: -retreatMargin).contains(point)
        }
        guard let target = triggerFrame(pillFrame: panelFrame,
                                       anchorFrame: anchorFrame,
                                       screenFrame: screenFrame) else {
            return false
        }
        return target.contains(point)
    }

    /// Whether a dwell that began at `since` has lasted long enough to count
    /// as aiming to open the docked card.
    static func hasDwelled(since: TimeInterval, now: TimeInterval, required: TimeInterval = dwell) -> Bool {
        now - since >= required
    }
}

/// Persisted form of one shelf item, so the shelf survives relaunches (and app
/// updates, which relaunch the app). Payloads and titles are stored; icons and
/// image flags are rebuilt from the payload at load.
struct FileCachePersistedItem: Codable, Equatable {
    enum Kind: String, Codable {
        case file, text, link, batch
    }

    let id: UUID
    let kind: Kind
    let title: String
    var text: String?
    var url: String?
    var path: String?
    /// Lets a file item find its payload again after a move or rename. The
    /// field is optional on purpose: stores written before it decode fine,
    /// and older app versions simply ignore it.
    var bookmark: Data?
    var children: [FileCachePersistedItem]?
    /// Kept after a drag-out and a Clear all. Nil rather than false when
    /// unpinned, so the common case adds nothing to the saved blob.
    var pinned: Bool?
    /// Which cache a top-level item is in, while there are several. Older
    /// versions ignore it and show everything in one.
    var cache: UUID?

    init(id: UUID,
         kind: Kind,
         title: String,
         text: String? = nil,
         url: String? = nil,
         path: String? = nil,
         bookmark: Data? = nil,
         children: [FileCachePersistedItem]? = nil,
         pinned: Bool? = nil,
         cache: UUID? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.url = url
        self.path = path
        self.bookmark = bookmark
        self.children = children
        self.pinned = pinned == true ? true : nil
        self.cache = cache
    }
}

// The custom decoder lives in an extension so the memberwise initializer
// stays synthesized. It tolerates blobs written by other versions: absent
// fields fall back to their defaults, and an unknown kind fails just this
// item, which the lossy array decode in `FileCachePersistenceSupport.load` then
// drops instead of losing the whole shelf.
extension FileCachePersistedItem {
    private enum CodingKeys: String, CodingKey {
        case id, kind, title, text, url, path, bookmark, children, pinned, cache
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
                  kind: try container.decode(Kind.self, forKey: .kind),
                  title: try container.decodeIfPresent(String.self, forKey: .title) ?? "",
                  text: try container.decodeIfPresent(String.self, forKey: .text),
                  url: try container.decodeIfPresent(String.self, forKey: .url),
                  path: try container.decodeIfPresent(String.self, forKey: .path),
                  bookmark: try container.decodeIfPresent(Data.self, forKey: .bookmark),
                  children: try container.decodeIfPresent([FailableFileCachePersistedItem].self, forKey: .children)?
                      .compactMap(\.value),
                  pinned: try container.decodeIfPresent(Bool.self, forKey: .pinned),
                  // Only a grouping: an unreadable one is no reason to lose the item.
                  cache: (try? container.decodeIfPresent(String.self, forKey: .cache)).flatMap { $0 }
                      .flatMap(UUID.init(uuidString:)))
    }
}

private struct FailableFileCachePersistedItem: Decodable {
    let value: FileCachePersistedItem?

    init(from decoder: Decoder) throws {
        value = try? FileCachePersistedItem(from: decoder)
    }
}

/// What the saved shelf blob turned out to be. The outcomes are kept apart
/// because they need opposite handling, and collapsing them into a plain
/// item list is what lets a decode failure pass for an empty shelf: writing
/// that empty list back and sweeping the payload files behind it turns one
/// bad blob into permanent loss.
enum FileCacheStoreLoad: Equatable {
    /// No blob yet (first launch), or a blob that decoded whole — possibly to
    /// an empty list, which is a shelf the user emptied.
    case items([FileCachePersistedItem])
    /// A blob that decoded, but with entries this build could not read: an
    /// unknown kind written by a newer build, at the top level or inside a
    /// batch. Those entries still own payload files in the shelf's own
    /// directory, and the blob still points at them, so their files must
    /// survive to the launch that can read the store again.
    case partial([FileCachePersistedItem])
    /// A blob that is not a shelf list at all. Leave it, and the payload
    /// files it still references, alone until the next launch.
    case unreadable
}

enum FileCachePersistenceSupport {
    /// Ceilings so a stale or hand-edited blob cannot balloon startup: the
    /// shelf is a hand-curated surface, not an archive.
    static let maxLeaves = 200
    static let maxTextLength = 200_000
    static let maxDepth = 4

    /// The only way into the saved shelf. Callers get a case they have to
    /// answer for, so "the blob did not decode" cannot quietly become "the
    /// shelf is empty" the way decoding the array outright does. Entries are
    /// lossy on their own: one with an unknown kind or a missing required
    /// field drops itself instead of taking the rest with it, and a list that
    /// lost an entry that way comes back as `.partial`, not `.items`.
    static func load(_ data: Data?) -> FileCacheStoreLoad {
        guard let data else { return .items([]) }
        guard let decoded = try? JSONDecoder().decode([FailableFileCachePersistedItem].self,
                                                      from: data) else { return .unreadable }
        let items = decoded.compactMap(\.value)
        // A stored list where nothing survived is a shelf this build cannot
        // read (a downgrade past a format change), not one the user emptied.
        if !decoded.isEmpty, items.isEmpty { return .unreadable }
        // Counted rather than read off `decoded.count`: an entry can also drop
        // itself inside a batch, and its payload file is as real as a top-level
        // one's. The blob kept still points at every dropped entry's file.
        let stored = storedEntryCount(try? JSONSerialization.jsonObject(with: data))
        return stored == readEntryCount(items) ? .items(items) : .partial(items)
    }

    /// Entries the blob describes at every depth, readable or not.
    private static func storedEntryCount(_ json: Any?) -> Int {
        guard let entries = json as? [Any] else { return 0 }
        return entries.reduce(0) { total, entry in
            total + 1 + storedEntryCount((entry as? [String: Any])?["children"])
        }
    }

    /// Entries this build read at every depth.
    private static func readEntryCount(_ items: [FileCachePersistedItem]) -> Int {
        items.reduce(0) { $0 + 1 + readEntryCount($1.children ?? []) }
    }

    static func boundedLiveText(_ text: String) -> String? {
        let bounded = String(text.prefix(maxTextLength))
        guard !bounded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return bounded
    }

    static func canAdd(existingLeaves: Int, newLeaves: Int) -> Bool {
        existingLeaves >= 0 && newLeaves > 0 && existingLeaves <= maxLeaves - newLeaves
    }

    /// A stored attachment can have its own directory to preserve its name.
    /// Startup cleanup must keep that directory while a descendant is referenced.
    static func containsKeptFile(under path: String, keptPaths: Set<String>) -> Bool {
        let path = URL(fileURLWithPath: path).standardizedFileURL.path
        return keptPaths.contains(path) || keptPaths.contains { $0.hasPrefix(path + "/") }
    }

    /// A file another feature made for the shelf, written owner-only into its
    /// own folder in the store the way received promises are. It keeps its
    /// name beside another of the same name, and the startup sweep and
    /// `FileCacheFilePromiseTransfer.discard` treat it like any received file.
    /// Anything but a plain file name is refused.
    static func writeGeneratedFile(_ data: Data, named name: String, in store: URL,
                                   container: URL? = PrivateFileStore.containerURL) -> URL? {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { return nil }
        let directory = store.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard PrivateFileStore.createDirectory(at: directory, container: container) else { return nil }
        let url = directory.appendingPathComponent(name)
        guard PrivateFileStore.write(data, to: url) else {
            try? FileManager.default.removeItem(at: directory)
            return nil
        }
        return url
    }

    /// A large generated recording must be copied without ever holding its
    /// bytes in memory. Each copy lives in its own item directory, so an
    /// independently deleted history recording cannot invalidate the File Cache.
    static func copyGeneratedFile(from source: URL, named name: String, in store: URL,
                                  container: URL? = PrivateFileStore.containerURL) -> URL? {
        guard source.isFileURL, !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.contains(":") else { return nil }
        let fm = FileManager.default
        guard let values = try? source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
        let directory = store.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard PrivateFileStore.createDirectory(at: directory, container: container) else { return nil }
        let destination = directory.appendingPathComponent(name)
        do {
            try fm.copyItem(at: source, to: destination)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
            return destination
        } catch {
            try? fm.removeItem(at: directory)
            return nil
        }
    }

    static func discardablePayloadPaths(candidatePaths: [String],
                                        referencedPaths: Set<String>) -> Set<String> {
        Set(candidatePaths).subtracting(referencedPaths)
    }

    static func needsPersistAfterRestore(restoredIsEmpty: Bool, liveItemCount: Int) -> Bool {
        restoredIsEmpty || liveItemCount > 0
    }

    /// Drops entries that can no longer be honored (missing files, empty text,
    /// invalid links) and mirrors the live shelf's batch rules: an emptied
    /// batch disappears and a single-child batch collapses to its child, the
    /// same way removing items from a live batch behaves.
    ///
    /// `fileExists` decides whether a file item survives. Callers must answer
    /// true for files on volumes that are merely NOT MOUNTED right now (see
    /// unmountedVolumeRoot): the app can launch at login before an external
    /// or network drive appears, and dropping those items would lose them
    /// permanently the moment the pruned list is saved back.
    ///
    /// `resolveBookmark` gives a dead path one chance to heal: a file moved
    /// or renamed behind the app's back is found again through its bookmark,
    /// and the entry keeps living under its new path and name.
    static func sanitized(_ items: [FileCachePersistedItem],
                          fileExists: (String) -> Bool,
                          resolveBookmark: (Data) -> String? = { _ in nil }) -> [FileCachePersistedItem] {
        var remainingLeaves = maxLeaves
        return sanitized(items, depth: 0, remainingLeaves: &remainingLeaves,
                         fileExists: fileExists, resolveBookmark: resolveBookmark)
    }

    /// For a path under /Volumes, the volume root directory that must exist
    /// for the file's absence to be meaningful; nil for boot-volume paths.
    static func unmountedVolumeRoot(of path: String) -> String? {
        let components = (path as NSString).pathComponents
        guard components.count > 2, components[0] == "/", components[1] == "Volumes" else {
            return nil
        }
        return "/Volumes/" + components[2]
    }

    private static func sanitized(_ items: [FileCachePersistedItem],
                                  depth: Int,
                                  remainingLeaves: inout Int,
                                  fileExists: (String) -> Bool,
                                  resolveBookmark: (Data) -> String?) -> [FileCachePersistedItem] {
        guard depth < maxDepth else { return [] }
        var result: [FileCachePersistedItem] = []
        for item in items {
            guard remainingLeaves > 0 else { break }
            switch item.kind {
            case .file:
                guard let path = item.path, !path.isEmpty else { continue }
                var keptPath = path
                var keptTitle = item.title
                if !fileExists(path) {
                    guard let bookmark = item.bookmark,
                          let healed = resolveBookmark(bookmark),
                          fileExists(healed) else { continue }
                    keptPath = healed
                    keptTitle = (healed as NSString).lastPathComponent
                }
                remainingLeaves -= 1
                result.append(FileCachePersistedItem(id: item.id, kind: .file, title: keptTitle,
                                                 path: keptPath, bookmark: item.bookmark,
                                                 pinned: item.pinned, cache: item.cache))
            case .text:
                guard let text = item.text,
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                remainingLeaves -= 1
                result.append(FileCachePersistedItem(id: item.id, kind: .text, title: item.title,
                                                 text: String(text.prefix(maxTextLength)),
                                                 pinned: item.pinned, cache: item.cache))
            case .link:
                guard let raw = item.url, let url = URL(string: raw),
                      url.scheme != nil, !url.isFileURL else { continue }
                remainingLeaves -= 1
                result.append(FileCachePersistedItem(id: item.id, kind: .link, title: item.title, url: raw,
                                                 pinned: item.pinned, cache: item.cache))
            case .batch:
                let children = sanitized(item.children ?? [], depth: depth + 1,
                                         remainingLeaves: &remainingLeaves,
                                         fileExists: fileExists, resolveBookmark: resolveBookmark)
                if children.isEmpty { continue }
                if children.count == 1 {
                    // The survivor inherits the pile's pin, as it does live.
                    var survivor = children[0]
                    if item.pinned == true { survivor.pinned = true }
                    survivor.cache = item.cache
                    result.append(survivor)
                    continue
                }
                result.append(FileCachePersistedItem(id: item.id, kind: .batch, title: item.title,
                                                 children: children, pinned: item.pinned, cache: item.cache))
            }
        }
        return result
    }
}
