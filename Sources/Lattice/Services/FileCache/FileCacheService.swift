// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// A floating "shelf" that holds files, images, text and links you drop on it,
/// to drag back out into any app later. It's summoned at the cursor by a global
/// shortcut or, optionally, by shaking the mouse mid-drag. Items survive
/// relaunches (and updates): payloads persist in UserDefaults, and pasted
/// images and GIFs are stored next to the clipboard images in Application
/// Support.
///
/// No permissions required: the shortcut is a Carbon hot key, and the shake
/// detector is a passive global mouse monitor.
final class FileCacheService: ObservableObject {
    static let shared = FileCacheService()

    struct Item: Identifiable, Equatable {
        let id: UUID
        indirect enum Payload: Equatable {
            case file(URL)
            case text(String)
            case link(URL)
            case batch([Item])
        }
        let payload: Payload
        let title: String
        let icon: NSImage
        let isImage: Bool
        /// True once `icon` is a real decoded frame of the item's own
        /// content (an image thumbnail or a patched-in video frame), as
        /// opposed to a generic fallback icon. Purely a tile-sizing signal
        /// for FileCacheTilesView: unlike `isImage`, it does not gate any
        /// decoding or kind-classification behavior.
        let hasContentThumbnail: Bool
        /// Finds a file payload again after a move or rename; nil for
        /// non-file payloads and for files whose bookmark could not be made.
        let bookmark: Data?

        init(id: UUID = UUID(), payload: Payload, title: String, icon: NSImage,
             isImage: Bool, hasContentThumbnail: Bool = false, bookmark: Data? = nil) {
            self.id = id
            self.payload = payload
            self.title = title
            self.icon = icon
            self.isImage = isImage
            self.hasContentThumbnail = hasContentThumbnail
            self.bookmark = bookmark
        }

        static func == (lhs: Item, rhs: Item) -> Bool { lhs.id == rhs.id }

        /// Unlike `==`, which is id-only for selection and lookup purposes,
        /// this compares what actually determines a tile's appearance.
        /// Needed because replaceItem swaps in a same-id item with a
        /// healed URL/title after a moved or renamed file's bookmark
        /// resolves - an id-only comparison would call that unchanged.
        func hasSameContent(as other: Item, ignoringThumbnails: Bool = false) -> Bool {
            guard id == other.id, title == other.title, isImage == other.isImage,
                  ignoringThumbnails || (hasContentThumbnail == other.hasContentThumbnail && icon === other.icon)
            else { return false }
            switch (payload, other.payload) {
            case let (.file(lhs), .file(rhs)): return lhs == rhs
            case let (.text(lhs), .text(rhs)): return lhs == rhs
            case let (.link(lhs), .link(rhs)): return lhs == rhs
            case let (.batch(lhs), .batch(rhs)):
                return lhs.count == rhs.count && zip(lhs, rhs).allSatisfy {
                    $0.hasSameContent(as: $1, ignoringThumbnails: ignoringThumbnails)
                }
            default: return false
            }
        }

        var isBatch: Bool {
            if case .batch = payload { return true }
            return false
        }

        var batchItems: [Item] {
            if case let .batch(items) = payload { return items }
            return []
        }

        var leafCount: Int {
            switch payload {
            case .file, .text, .link: return 1
            case let .batch(items): return items.reduce(0) { $0 + $1.leafCount }
            }
        }

        /// This item flattened into the kinds FileCacheTooltipSupport's pile
        /// breakdown needs, recursing the same way leafCount does so a pile
        /// containing another pile still counts every real leaf.
        var tooltipLeafKinds: [FileCacheTooltipLeafKind] {
            switch payload {
            case .file: return [isImage ? .image : .file]
            case .text: return [.note]
            case .link: return [.link]
            case let .batch(items): return items.flatMap { $0.tooltipLeafKinds }
            }
        }

        /// Whether this item, or anything nested in it, is a file. Recurses
        /// the way leafCount does but stops at the first one it finds.
        var holdsFile: Bool {
            switch payload {
            case .file: return true
            case .text, .link: return false
            case let .batch(items): return items.contains(where: \.holdsFile)
            }
        }
    }

    @Published private(set) var items: [Item] = [] {
        didSet {
            contentRevision &+= 1
            scheduleRefit()
            schedulePersist()
            // Emptying the shelf (removing or dragging out the last item) always
            // dismisses the docked shelf; only an explicit open holds an empty
            // one, and that never runs through here.
            if items.isEmpty { dockedForcedOpen = false }
            scheduleDockedSync()
        }
    }
    /// How the items are split up. The window and the Dynamic Island both show
    /// the current cache.
    @Published private(set) var caches = FileCaches() {
        didSet {
            guard caches != oldValue else { return }
            contentRevision &+= 1
            scheduleRefit()
            schedulePersist()
        }
    }
    /// Ids of tiles the user has selected; a drag of any selected tile drags
    /// the whole selection out together.
    @Published private(set) var selection: Set<UUID> = []
    /// Last tile explicitly touched, used as the start of a Shift-click range.
    private var selectionAnchor: UUID?
    @Published private(set) var expandedBatches: Set<UUID> = []
    /// Items the user pinned: they stay after a drag-out and a Clear all, so
    /// files reused across sessions do not have to be shelved again. Saved
    /// with the items; a pinned pile protects everything inside it.
    @Published private(set) var pinnedIDs: Set<UUID> = [] {
        didSet { schedulePersist() }
    }
    /// The item most recently put on the shelf, so the tiles can scroll it
    /// into view. Not persisted: it means "just now", and a relaunch has no
    /// just now.
    @Published private var lastAddedID: UUID?
    /// Counts every mutation of `items`, including one that swaps an item for
    /// a same-id replacement. `Item.==` is id-only by design, so a SwiftUI
    /// view taking `[Item]` alone compares equal after such a swap and its
    /// `updateNSView` is never called: an async-patched video thumbnail would
    /// sit in `items` and never reach the screen. Feeding this to the tiles
    /// gives them a value that always differs, so the redraw is decided by
    /// `rebuildTiles`' own content check rather than by id equality.
    @Published private(set) var contentRevision = 0
    /// Counts adds so the tiles can tell a genuine arrival from a redraw.
    /// The resolved reveal target is not enough on its own: it changes when a
    /// pile is expanded, and it repeats when two files land in the same pile.
    @Published private(set) var addSerial = 0
    /// Pinning is intentionally session-only: it means "keep this open while
    /// I work", not "reopen a floating panel on every launch".
    @Published private(set) var isPinned = false
    @Published private(set) var automaticExclusions: [String] = []

    private var panel: NSPanel?
    /// Where the window's card is and what it is growing into.
    private let stage = FileCacheWindowStage()
    /// The window is fading away and counts as closed already.
    private var panelLeaving = false
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var registeredShortcut: GlobalShortcut?
    private var mouseMonitor: Any?
    private var shake = FileCacheShakeDetector()
    /// Shaking this drag brought the window up, so the island leaves the drop to it.
    private var windowTakesDrag = false
    /// The cache a shake started, until the drag that shook it is over.
    private var shakenCache: UUID?
    /// The cache a drop under way goes into, where that is not the current one.
    private var dropCache: UUID?
    /// Screen frame of the app's menu bar icon, set by the AppDelegate. The
    /// docked shelf hangs right under it, so this service can anchor there
    /// without reaching into the app layer. It lives on the type, not the
    /// instance: launch registers the anchor whether or not the shelf is
    /// installed, and assigning it must not bring this service — its saved
    /// items and their restore — to life for someone who has no shelf.
    static var statusItemFrameProvider: (() -> NSRect?)?
    /// The shelf docked under the menu bar icon (the "keep it in the menu bar"
    /// option). It stays put while the shelf has items and only shrinks to a
    /// pill or grows back to the full card in place, never a second window and
    /// never a new menu bar icon.
    private var dockedPanel: NSPanel?
    /// Collapsed means the small pill; expanded means the full card. A drag in
    /// flight forces it open so there is a real target to drop onto.
    @Published private(set) var dockedCollapsed = true
    @Published private(set) var dockedDragActive = false
    /// During a drag the card only opens once the pointer comes near; far away
    /// it stays a pill, so a drag across the screen never throws a big box open.
    @Published private(set) var dockedProximate = false
    /// Mirrors `FileCacheDockPlacement.current()` so the pill redraws as the badge.
    @Published private(set) var dockedPlacement = FileCacheDockPlacement.menuBar
    /// A brief green tick after a drop lands, shown on the pill.
    @Published private(set) var dockedJustCaught = false
    private var dockedFlashWork: DispatchWorkItem?
    private var dockedEndWork: DispatchWorkItem?
    private var dockDwellStart: TimeInterval?
    /// The global monitor cannot see every way a drag ends (drops on our own
    /// windows, cancelled drags, mouse-ups the drag machinery consumes), so a
    /// small timer watches the physical button and advances hover dwells after
    /// pointer movement stops. Alive only during a drag.
    private var dockedWatchdog: Timer?
    /// Set when the shortcut or a menu opens an empty shelf on purpose, so it
    /// shows even with nothing in it yet. Items keep it up on their own.
    private var dockedForcedOpen = false
    private let autoHideDelay: TimeInterval = 5
    private var autoHideTimer: Timer?
    private var pointerInsidePanel = false
    @Published private(set) var dropTargeted = false
    @Published private(set) var hotkeyRegistrationFailed = false
    private var shortcutSelectionRequests = FileCacheShortcutSelectionRequests()
    private var interactionDepth = 0
    /// Drag-pasteboard change count captured when the current gesture started.
    /// Finder bumps the count after this point. The drag pasteboard retains
    /// the previous drag's items indefinitely, so only a bump during the
    /// current gesture may read as content being dragged.
    private var dragBaselineChangeCount = 0
    /// Drag-pasteboard change count when the previous gesture ended, which is
    /// where a gesture in the Dock counts from: a Dock stack can publish its
    /// drag before the mouse-down reaches the monitor.
    private var dragRestingChangeCount = 0
    /// Whether the current gesture's start was observed. macOS 27 moves
    /// windows in the window server, and the title-bar mouse-down (sometimes
    /// the mouse-up too) never reaches global monitors while the dragged
    /// events still do. A gesture with an unseen start re-baselines on its
    /// first dragged event, so a stale baseline cannot misread a window move
    /// as a content drag (issue #240).
    private var sawGestureStart = false
    private var dragBeganInDock = false
    private var dockLookup: (window: Int, isDock: Bool)?
    private var dragSourceBundleIdentifier: String?
    private var activeInternalDragIDs: [UUID] = []
    private var internalDragHoldsPackageContent = false
    private weak var internalDragWindow: NSWindow?
    private var internalDragSource: NSDraggingSource?
    private var internalDragWasMerged = false
    private let dragTouches = DragTouchFilter()
    /// The edge (and screen) a drag is currently dwelling near, before it has
    /// dwelled long enough to trigger a peek. Reset whenever the pointer
    /// leaves every edge's hot zone, so a fresh dwell always starts from
    /// zero. Keeping the whole match, not just the edge, matters on a
    /// vertically stacked multi-monitor setup: two screens can both have a
    /// left edge, and crossing from one to the other should restart the
    /// dwell rather than carry it over.
    private var edgeDwellMatch: FileCacheEdgeMatch?
    private var edgeDwellStart: TimeInterval?
    /// Set while the panel is showing because of an edge-drag peek, so its
    /// own retreat rule can be told apart from an ordinary shake/shortcut
    /// opening (which uses the ordinary idle-timer auto-hide instead).
    private var edgePeekMatch: FileCacheEdgeMatch?
    private var edgePeekEndWork: DispatchWorkItem?
    private var promiseTransfers: [UUID: (target: UUID?, cache: UUID, transfer: FileCacheFilePromiseTransfer, additions: [Item])] = [:]

    private let tempDir: URL = {
        let id = Bundle.main.bundleIdentifier ?? DownstreamIdentity.bundleID
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LatticeShelf", isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Payload files for pasted images and GIFs, next to the clipboard images:
    /// Application Support/<bundle id>/ShelfFiles. They used to live in the
    /// system temp dir, but persistent items cannot (the OS, or our own
    /// startup sweep, could delete them at any point).
    private static let storeDirectory: URL? = PrivateFileStore.containerURL?
        .appendingPathComponent("ShelfFiles", isDirectory: true)

    /// Writes coalesce per mutation cycle already; the JSON encode itself
    /// also stays off the main thread (a full shelf of large texts is real
    /// work), serialized so blobs land in mutation order.
    private static let recordingCopyQueue = DispatchQueue(label: "io.github.sam32j.lattice.shelf-recording-copy", qos: .utility)
    private static let persistKey = DispatchSpecificKey<Bool>()
    private static let persistQueue: DispatchQueue = {
        let queue = DispatchQueue(label: "io.github.sam32j.lattice.shelf-persist", qos: .utility)
        queue.setSpecific(key: persistKey, value: true)
        return queue
    }()
    /// Whether the caller runs inside the saving of the items. They are kept
    /// with the settings, which are announced as changed on this very queue.
    static var isPersisting: Bool { DispatchQueue.getSpecific(key: persistKey) == true }

    // File providers may block for seconds. Keep all drag metadata reads off
    // the main thread and bound the number of outstanding reads on slow volumes.
    private static let dragFileQueue = DispatchQueue(label: "io.github.sam32j.lattice.shelf-drag-files",
                                                     qos: .userInitiated)

    private var persistScheduled = false
    /// Gates persistence until the restore has landed, so an early mutation
    /// cannot overwrite the saved shelf with a partial list.
    private var restoreCompleted = false

    private init() {
        automaticExclusions = Defaults.sanitizedBundleIdentifierList(
            UserDefaults.standard.stringArray(forKey: DefaultsKey.shelfAutomaticExclusions) ?? [])
        restoreItems()
    }

    var isVisible: Bool { panel?.isVisible == true && !panelLeaving }
    var itemCount: Int { items.reduce(0) { $0 + $1.leafCount } }
    /// What the current cache holds, which is what is on show.
    var currentItems: [Item] { items(in: caches.current) }
    var visibleItems: [Item] { visibleItems(in: currentItems) }

    func items(in cache: UUID) -> [Item] { items.filter { caches.cache(of: $0.id) == cache } }

    /// The tile the view should scroll into view, or nil when there is
    /// nothing to reveal. Resolved here because only the service knows the
    /// item tree and which piles are expanded.
    var revealTargetID: UUID? {
        guard let lastAddedID else { return nil }
        return FileCacheRevealSupport.visibleAncestorID(of: lastAddedID,
                                                    in: revealNodes(for: currentItems),
                                                    expanded: expandedBatches)
    }

    private func revealNodes(for items: [Item]) -> [FileCacheRevealNode] {
        items.map { item in
            guard case let .batch(children) = item.payload else {
                return FileCacheRevealNode(id: item.id)
            }
            return FileCacheRevealNode(id: item.id, children: revealNodes(for: children))
        }
    }

    static let tileDropTypes: [NSPasteboard.PasteboardType] = {
        var types: [NSPasteboard.PasteboardType] = [
            .fileURL,
            .URL,
            .string,
            .tiff,
            .png,
            NSPasteboard.PasteboardType(UTType.gif.identifier),
            NSPasteboard.PasteboardType("NSFilenamesPboardType"),
            NSPasteboard.PasteboardType("NSURLPboardType"),
            NSPasteboard.PasteboardType(UTType.fileURL.identifier),
            NSPasteboard.PasteboardType(UTType.image.identifier),
            NSPasteboard.PasteboardType(UTType.url.identifier),
            NSPasteboard.PasteboardType(UTType.text.identifier),
            NSPasteboard.PasteboardType(UTType.plainText.identifier),
            // File promises are received only after the drop is accepted.
            NSPasteboard.PasteboardType("Apple files promise pasteboard type"),
            NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url"),
            NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-content-type"),
        ]
        types.append(contentsOf: NSFilePromiseReceiver.readableDraggedTypes.map {
            NSPasteboard.PasteboardType($0)
        })
        return types
    }()

    // MARK: - Lifecycle

    func syncWithPreferences() {
        reloadAutomaticExclusions()
        if AppFeature.shelf.isAvailable, UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) {
            syncHotkey()
            syncDragMonitor()
        } else {
            shortcutSelectionRequests.invalidate()
            cancelPendingPromiseDeliveries()
            unregisterHotkey()
            stopDragMonitor()
            hide()
            hideDocked()
        }
        syncDockedShelf()
    }

    func addAutomaticExclusion(_ bundleIdentifier: String) {
        let updated = Defaults.sanitizedBundleIdentifierList(automaticExclusions + [bundleIdentifier])
        guard updated != automaticExclusions else { return }
        automaticExclusions = updated
        UserDefaults.standard.set(updated, forKey: DefaultsKey.shelfAutomaticExclusions)
    }

    func removeAutomaticExclusion(_ bundleIdentifier: String) {
        let updated = automaticExclusions.filter { $0 != bundleIdentifier }
        guard updated != automaticExclusions else { return }
        automaticExclusions = updated
        UserDefaults.standard.set(updated, forKey: DefaultsKey.shelfAutomaticExclusions)
    }

    private func reloadAutomaticExclusions() {
        let stored = UserDefaults.standard.stringArray(forKey: DefaultsKey.shelfAutomaticExclusions) ?? []
        let sanitized = Defaults.sanitizedBundleIdentifierList(stored)
        if stored != sanitized {
            UserDefaults.standard.set(sanitized, forKey: DefaultsKey.shelfAutomaticExclusions)
        }
        if automaticExclusions != sanitized { automaticExclusions = sanitized }
    }

    /// Re-reads the sub-preferences that need the global drag monitor (shake to
    /// open and the docked shelf); the monitor lives only while the shelf is on
    /// and at least one of them wants it.
    func syncDragMonitor() {
        let defaults = UserDefaults.standard
        let wanted = defaults.bool(forKey: DefaultsKey.shelfEnabled)
            && (defaults.bool(forKey: DefaultsKey.shelfShakeToOpen)
                || defaults.bool(forKey: DefaultsKey.shelfDropZoneEnabled)
                || defaults.bool(forKey: DefaultsKey.shelfEdgeDragEnabled)
                || NotchSupport.revealsShelfDrag())
        if wanted { startDragMonitor() } else { stopDragMonitor() }
        syncDockedShelf()
        if wanted, defaults.bool(forKey: DefaultsKey.shelfShakeToOpen) || defaults.bool(forKey: DefaultsKey.shelfEdgeDragEnabled) {
            scheduleWindowBuild()
        }
    }

    /// Building the window takes a few frames, which a drag that calls for it
    /// should not wait through.
    private func scheduleWindowBuild() {
        guard panel == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.panel == nil, self.mouseMonitor != nil else { return }
            _ = self.ensurePanel()
            self.stage.place(CGRect(origin: .zero, size: FileCacheWindowLayout.compact), expanded: false)
        }
    }

    // MARK: - Triggers

    func syncHotkey() {
        let wanted = UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled)
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfShortcutEnabled)
        if wanted { registerHotkey() } else { unregisterHotkey() }
    }

    private func registerHotkey() {
        guard !InputEventTap.isBlocked else { unregisterHotkey(); return }
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.shelfShortcut,
                                            fallback: .shelfDefault)
        if hotKeyRef != nil, registeredShortcut == shortcut { return }
        unregisterHotkey()
        if hotKeyHandler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                if let event {
                    GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                      EventParamType(typeEventHotKeyID), nil,
                                      MemoryLayout<EventHotKeyID>.size, nil, &id)
                }
                // Not our hotkey: hand it back so the keep-awake handler on the
                // same dispatch target still receives its shortcut. Returning noErr
                // would swallow it.
                guard id.signature == 0x5655_5348, id.id == 2
                else { return OSStatus(eventNotHandledErr) }
                let service = Unmanaged<FileCacheService>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { if !InputEventTap.isBlocked { service.handleShortcut() } }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &hotKeyHandler)
        }
        let id = EventHotKeyID(signature: 0x5655_5348, id: 2) // 'VUSH'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.carbonKeyCode,
                                         shortcut.carbonModifiers,
                                         id, GetEventDispatcherTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKeyRef = ref
            registeredShortcut = shortcut
            hotkeyRegistrationFailed = false
            SystemShortcutTakeover.claim(DefaultsKey.shelfShortcut, shortcut: shortcut)
        } else {
            hotKeyRef = nil
            registeredShortcut = nil
            hotkeyRegistrationFailed = true
        }
    }

    /// Lets go of the global key while a shortcut field is listening, so the
    /// user can record the very combination this feature uses. The next
    /// `syncWithPreferences` takes it back.
    func suspendShortcut() { unregisterHotkey() }

    private func unregisterHotkey() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            SystemShortcutTakeover.release(DefaultsKey.shelfShortcut)
        }
        hotKeyRef = nil
        registeredShortcut = nil
        hotkeyRegistrationFailed = false
    }

    private func startDragMonitor() {
        guard mouseMonitor == nil else { return }
        closeDragGesture()
        dragBeganInDock = false
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            guard let self else { return }
            switch event.type {
            case .leftMouseDown:
                self.beginDragGesture(with: event)
            case .leftMouseUp:
                self.closeDragGesture()
                self.endDockedDrag()
                self.endEdgePeekDrag()
            default:
                if !self.sawGestureStart {
                    // The press never got here, and what is dragged may be on
                    // the pasteboard already: count from the last drag's end.
                    self.beginDragGesture(with: event)
                    self.dragBaselineChangeCount = self.dragRestingChangeCount
                }
                self.dragBeganInDock = self.dragBeganInDock || self.eventBelongsToDock(event)
                self.followDrag(event)
                // Every open gesture gets the button watchdog, not just one
                // that engaged the drop zone: a mouse-up swallowed by the
                // drag machinery or one of our own windows would otherwise
                // leave the gesture open with a stale baseline, and the next
                // orphan window-move drag would read as fresh content.
                self.startDockedWatchdog()
            }
        }
    }

    /// The island offers itself and the window comes when it is called, both
    /// in one drag: a shake hands the drop over to the window.
    private func followDrag(_ event: NSEvent) {
        // A tile's own drag is followed by the view it left.
        guard !isInternalDragActive, automaticOpenAllowed, isContentDragActive() else { return }
        if !windowTakesDrag, NotchSupport.routesShelf() { NotchService.shared.fileDragChanged(true) }
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: DefaultsKey.shelfShakeToOpen), shake.add(NSEvent.mouseLocation, at: event.timestamp) {
            DispatchQueue.main.async { [weak self] in self?.dragWasShaken() }
        }
        handleDragForDock(event)
        handleDragForEdge(at: event.timestamp)
    }

    private func stopDragMonitor() {
        NotchService.shared.fileDragChanged(false)
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        shake.reset()
        dragSourceBundleIdentifier = nil
        dockedWatchdog?.invalidate()
        dockedWatchdog = nil
        dockedEndWork?.cancel()
        dockedEndWork = nil
        dockDwellStart = nil
        dockedDragActive = false
        dockedProximate = false
        edgeDwellMatch = nil
        edgeDwellStart = nil
        retractEdgePeek()
    }

    /// Brings the window to the pointer. Shaken again with the window up, it
    /// starts another cache.
    private func dragWasShaken() {
        let open = isVisible && edgePeekMatch == nil
        guard !(open && stage.frame.contains(NSEvent.mouseLocation)) else { return }
        windowTakesDrag = true
        NotchService.shared.makeWayForShelfWindow()
        if open {
            startCache()
            shakenCache = caches.current
        }
        showWindow()
    }

    /// A cache shaken up for a drop that never came goes away again.
    private func endShakenDrag() {
        shake.reset()
        windowTakesDrag = false
        guard let cache = shakenCache else { return }
        shakenCache = nil
        // The drop itself may still be on its way in.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            if self?.caches.current == cache { self?.leaveEmptyCache() }
        }
    }

    private func isContentDragActive() -> Bool {
        let pasteboard = NSPasteboard(name: .drag)
        return FileCacheInteractionSupport.isContentDrag(
            gestureChangeCount: dragBaselineChangeCount,
            restingChangeCount: dragRestingChangeCount,
            changeCount: pasteboard.changeCount,
            beganInDock: dragBeganInDock,
            hasDroppableContent: { pasteboardHasDroppableContent(pasteboard) })
    }

    /// Opens a gesture at its first observed event: the mouse-down when it
    /// reaches the global monitor, or the first dragged event when the window
    /// server consumed the down (window moves on macOS 27).
    private func beginDragGesture(with event: NSEvent) {
        sawGestureStart = true
        dockLookup = nil
        dragBaselineChangeCount = NSPasteboard(name: .drag).changeCount
        dragBeganInDock = eventBelongsToDock(event)
        dragSourceBundleIdentifier = sourceBundleIdentifier(for: event)
    }

    /// Closes the gesture and absorbs whatever a finished drag left retained
    /// on the drag pasteboard, so a later gesture with an unseen start cannot
    /// mistake it for fresh content.
    private func closeDragGesture() {
        if !isInternalDragActive { NotchService.shared.fileDragChanged(false); endShakenDrag() }
        sawGestureStart = false
        dragBaselineChangeCount = NSPasteboard(name: .drag).changeCount
        dragRestingChangeCount = dragBaselineChangeCount
    }

    /// A drag from one of our own windows never reaches the global monitor,
    /// so no gesture closes after it. What it left on the drag pasteboard is
    /// absorbed here, or the next press in the Dock would count it (#2212).
    func absorbOwnDrag() {
        internalDragSource = nil
        endShakenDrag()
        dragRestingChangeCount = NSPasteboard(name: .drag).changeCount
    }

    private func pasteboardHasDroppableContent(_ pasteboard: NSPasteboard) -> Bool {
        let types = (pasteboard.types ?? []).map(\.rawValue)
        guard !FileCachePasteboardSupport.isReorderDrag(types) else { return false }
        return types.contains(where: FileCachePasteboardSupport.isDroppablePasteboardType)
    }

    private func eventBelongsToDock(_ event: NSEvent) -> Bool {
        if let cgEvent = event.cgEvent {
            let pid = pid_t(cgEvent.getIntegerValueField(.eventSourceUnixProcessID))
            if isDockProcess(pid) { return true }
        }

        guard event.windowNumber > 0 else { return false }
        // Every move of a drag names the same window, and asking the window
        // server who owns it is the slowest part of following one.
        if let dockLookup, dockLookup.window == event.windowNumber { return dockLookup.isDock }
        guard let infos = CGWindowListCopyWindowInfo(.optionIncludingWindow,
                                                     CGWindowID(event.windowNumber)) as? [[String: Any]],
              let info = infos.first else { return false }
        let ownerPID = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
        let isDock = ownerPID.map { isDockProcess(pid_t($0)) } == true
            || (info[kCGWindowOwnerName as String] as? String) == "Dock"
        dockLookup = (event.windowNumber, isDock)
        return isDock
    }

    private func isDockProcess(_ pid: pid_t) -> Bool {
        guard pid > 0 else { return false }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock"
    }

    private var automaticOpenAllowed: Bool {
        FileCacheInteractionSupport.allowsAutomaticOpen(
            sourceBundleIdentifier: dragSourceBundleIdentifier,
            excludedBundleIdentifiers: Set(automaticExclusions))
    }

    /// Global NSEvents sometimes expose the owning window directly and
    /// sometimes only the foreground app. Prefer the concrete event owner,
    /// then fall back to the foreground process so Finder and browsers remain
    /// classifiable without Screen Recording.
    private func sourceBundleIdentifier(for event: NSEvent) -> String? {
        if event.windowNumber > 0,
           let infos = CGWindowListCopyWindowInfo(.optionIncludingWindow,
                                                  CGWindowID(event.windowNumber)) as? [[String: Any]],
           let pidNumber = infos.first?[kCGWindowOwnerPID as String] as? NSNumber,
           let bundleID = NSRunningApplication(processIdentifier: pid_t(pidNumber.int32Value))?.bundleIdentifier {
            return bundleID
        }
        if dragBeganInDock { return "com.apple.dock" }
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }

    // MARK: - Docked shelf (under the menu bar icon)

    /// True while the docked shelf should show its full card rather than the
    /// collapsed pill: either the user expanded it, or a drag needs a real
    /// target to aim at.
    /// Whether to show the full card rather than the pill. During a drag it is
    /// governed by pointer proximity; otherwise by the user's own collapse.
    var dockedExpanded: Bool {
        dockedDragActive ? dockedProximate : !dockedCollapsed
    }
    var dockedVisible: Bool { dockedPanel?.isVisible == true }

    private var dockedFeatureOn: Bool {
        !NotchSupport.routesShelf() && AppFeature.shelf.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled)
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfDropZoneEnabled)
    }

    private var edgeFeatureOn: Bool {
        AppFeature.shelf.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled)
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfEdgeDragEnabled)
    }

    /// A qualifying drag is in flight: keep the pill under the icon as a small,
    /// minimized target, and let the card open only when the pointer dwells near
    /// it. It never hides mid drag on its own account. If the classic shelf
    /// panel comes up instead (shake, shortcut, or now an edge peek), that
    /// panel is the target and `syncDockedShelf` steps the docked one aside
    /// for as long as the classic panel is visible, one shelf at a time.
    private func handleDragForDock(_ event: NSEvent) {
        guard dockedFeatureOn, automaticOpenAllowed, !isVisible,
              !isInternalDragActive, isContentDragActive() else { return }
        // Drag events still flowing means the drag is alive: a pending end
        // (queued by a mouse-up that turned out to start a new drag) is stale.
        dockedEndWork?.cancel()
        dockedEndWork = nil
        var changed = false
        if !dockedDragActive { dockedDragActive = true; changed = true }
        if updateDockedProximity(at: event.timestamp) { changed = true }

        startDockedWatchdog()
        if changed { scheduleDockedSync() }
    }

    /// Advances the hover dwell from both drag events and the drag watchdog.
    /// A user can stop moving immediately after entering the pill, so relying
    /// on another dragged event would leave the 150 ms dwell unfinished.
    private func updateDockedProximity(at now: TimeInterval) -> Bool {
        var changed = false
        let mouse = NSEvent.mouseLocation
        let anchor = Self.statusItemFrameProvider?()
        let screen = anchor.flatMap { rect in
            NSScreen.screens.first { $0.frame.intersects(rect) }
        }?.frame ?? NSScreen.main?.frame

        // A badge at the top center is its own target; joining it to a far
        // menu bar icon would make most of the menu bar open the card.
        let near = FileCacheDockDragSupport.isPointNearDock(
            point: mouse,
            isProximate: dockedProximate,
            panelFrame: dockedPanel?.frame,
            anchorFrame: dockedPlacement == .menuBar ? anchor : nil,
            screenFrame: screen)

        if dockedProximate {
            if !near {
                dockedProximate = false
                dockDwellStart = nil
                changed = true
            }
        } else {
            if near {
                if dockDwellStart == nil {
                    dockDwellStart = now
                }
                if let start = dockDwellStart, FileCacheDockDragSupport.hasDwelled(since: start, now: now) {
                    dockedProximate = true
                    changed = true
                }
            } else {
                dockDwellStart = nil
            }
        }
        return changed
    }

    /// The drag ended. Drop the drag state; if a drop landed the shelf now has
    /// items and settles to a pill, otherwise it goes away. The short delay
    /// lets a drop that is still landing on the card claim it first; scheduled
    /// as a single cancellable work item so the monitor and the watchdog can
    /// both call this without racing each other.
    private func endDockedDrag() {
        dockDwellStart = nil
        guard dockedDragActive, dockedEndWork == nil else { return }
        dockedWatchdog?.invalidate()
        dockedWatchdog = nil
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.dockedEndWork = nil
            self.dockedDragActive = false
            self.dockedProximate = false
            // A drop keeps the tick pill; a miss just collapses.
            if !self.dockedJustCaught { self.dockedCollapsed = true }
            self.syncDockedShelf()
        }
        dockedEndWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    /// Ends the drag state even when no mouse-up ever reaches the global
    /// monitor: the drag machinery can consume it, the drop may land on one of
    /// our own windows, or the drag may be cancelled. The physical button is
    /// the one truth that survives all of those. The same tick also completes
    /// a dock or edge dwell after the pointer comes to rest.
    private func startDockedWatchdog() {
        guard dockedWatchdog == nil else { return }
        dockedWatchdog = Timer.scheduledTimer(
            withTimeInterval: min(FileCacheDockDragSupport.dwell, FileCacheEdgeDragSupport.dwell),
            repeats: true
        ) { [weak self] _ in
            guard let self else { return }
            guard self.dockedDragActive || self.sawGestureStart else {
                self.dockedWatchdog?.invalidate()
                self.dockedWatchdog = nil
                return
            }
            guard CGEventSource.buttonState(.combinedSessionState, button: .left) else {
                self.closeDragGesture()
                self.endDockedDrag()
                self.endEdgePeekDrag()
                return
            }
            let now = ProcessInfo.processInfo.systemUptime
            if self.dockedDragActive, self.updateDockedProximity(at: now) {
                self.scheduleDockedSync()
            }
            self.handleDragForEdge(at: now)
        }
        dockedWatchdog?.tolerance = 0.05
    }

    /// A qualifying drag held near a screen's left or right edge for a short
    /// dwell peeks the classic panel in from that side, offset mostly off
    /// screen. Once peeking, this same function checks retreat on every drag
    /// event or watchdog tick instead of considering a new trigger, since by then
    /// `isVisible` is already true and would otherwise block the check.
    private func handleDragForEdge(at now: TimeInterval) {
        guard edgeFeatureOn, automaticOpenAllowed, !isInternalDragActive, isContentDragActive()
        else { return }
        let mouse = NSEvent.mouseLocation
        if let edgePeekMatch {
            // The panel's own on-screen strip sits well within retreatDistance
            // of the edge by construction (its width is a fraction of the
            // panel's full width, which is itself far smaller than
            // retreatDistance), so `stillNear` alone already covers hovering
            // over the visible panel; no separate frame check is needed.
            guard !FileCacheEdgeDragSupport.stillNear(edgePeekMatch, point: mouse,
                                                  distance: FileCacheEdgeDragSupport.retreatDistance)
            else { return }
            retractEdgePeek()
            return
        }
        guard !isVisible else { return }
        let screens = NSScreen.screens.map { FileCacheEdgeScreen(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        guard let matched = FileCacheEdgeDragSupport.match(at: mouse, screens: screens,
                                                       distance: FileCacheEdgeDragSupport.triggerDistance)
        else {
            edgeDwellMatch = nil
            edgeDwellStart = nil
            return
        }
        if edgeDwellMatch != matched {
            edgeDwellMatch = matched
            edgeDwellStart = now
        }
        guard let edgeDwellStart, FileCacheEdgeDragSupport.hasDwelled(since: edgeDwellStart, now: now)
        else { return }
        summonEdgePeek(matched, mouse: mouse)
    }

    /// Opens the classic panel peeking in from a screen edge, mostly off
    /// screen. Unlike `summon()`, this does not schedule the idle-timer
    /// auto-hide: the drag itself, not idleness, decides when it goes away,
    /// until a drop lands and `noteInteraction()` hands it back to the
    /// ordinary auto-hide behavior. `shouldHoldOpen` also treats a live
    /// `edgePeekMatch` as its own reason to hold open, so even a stray
    /// idle-timer reschedule during the peek (a drop-target or hover
    /// callback firing mid-drag, say) can't fade the panel out from under a
    /// still-live drag.
    private func summonEdgePeek(_ match: FileCacheEdgeMatch, mouse: CGPoint) {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else { return }
        edgePeekMatch = match
        edgeDwellMatch = nil
        edgeDwellStart = nil
        let panel = ensurePanel()
        cancelAutoHide()
        panelLeaving = false
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1
        let peek = edgePeekFrame(match: match, mouse: mouse)
        stage.settle()
        stage.place(peek.offsetBy(dx: match.edge == .left ? -peek.width / 3 - 8 : peek.width / 3 + 8, dy: 0), expanded: false)
        panel.orderFrontRegardless()
        stage.grow(into: peek, expanded: false)
        updatePointerInsidePanel()
        scheduleDockedSync()
    }

    /// Places the panel against the triggered edge's usable space (past a
    /// side-mounted Dock, if one sits there), vertically centered on the
    /// cursor, offset so only its inner third sits on screen and the rest
    /// extends past the boundary. Unlike `position(_:)`, this deliberately
    /// does not clamp fully on screen: going partly off it is the point.
    /// Both the horizontal offset and the vertical clamp measure from the
    /// visible frame, matching `revealEdgePeek`, so the peek and its later
    /// reveal never disagree about where the usable edge actually is.
    private func edgePeekFrame(match: FileCacheEdgeMatch, mouse: CGPoint) -> CGRect {
        let size = FileCacheWindowLayout.compact
        let visible = visibleFrame(for: match.screen)
        let onScreenWidth = (size.width / 3).rounded()
        let x: CGFloat
        switch match.edge {
        case .left: x = visible.minX - size.width + onScreenWidth
        case .right: x = visible.maxX - onScreenWidth
        }
        var y = mouse.y - size.height / 2
        y = min(max(visible.minY + 8, y), visible.maxY - size.height - 8)
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Slides a peek that just caught a drop the rest of the way onto
    /// screen, flush against the usable area of the edge it peeked in from
    /// (clear of the Dock, if one sits there), keeping its current vertical
    /// position. Called once, right as `noteInteraction()` graduates the peek
    /// to an ordinary panel.
    private func revealEdgePeek(match: FileCacheEdgeMatch) {
        let size = stage.frame.size
        let visible = visibleFrame(for: match.screen)
        let x: CGFloat
        switch match.edge {
        case .left: x = visible.minX + 8
        case .right: x = visible.maxX - size.width - 8
        }
        let y = min(max(visible.minY + 8, stage.frame.minY), visible.maxY - size.height - 8)
        stage.grow(into: CGRect(x: x, y: y, width: size.width, height: size.height), expanded: stage.expanded)
    }

    /// The visible frame (excluding the menu bar and Dock) of the screen a
    /// `FileCacheEdgeDragSupport` match resolved, so the edge-peek positioning
    /// stays clear of both instead of comparing against the full physical
    /// frame the way the trigger geometry itself needs to.
    private func visibleFrame(for screenFrame: CGRect) -> CGRect {
        NSScreen.screens.first { $0.frame == screenFrame }?.visibleFrame ?? screenFrame
    }

    /// Ends an edge peek from a drag that finished, with the same short
    /// grace window the docked shelf's own drag-end path uses, so a drop
    /// that is still landing on the panel gets to claim it (clearing
    /// `edgePeekMatch` via `noteInteraction()`) before this fires.
    private func endEdgePeekDrag() {
        guard edgePeekMatch != nil, edgePeekEndWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.edgePeekEndWork = nil
            self.retractEdgePeek()
        }
        edgePeekEndWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    /// Ends an edge peek: hides the panel and drops the tracked match. A
    /// no-op once a drop has already landed, since `noteInteraction()`
    /// clears `edgePeekMatch` the moment that happens, so a freshly caught
    /// item is never yanked away. Routes through `resetAutoHide()`, the same
    /// as `hide()` does, so `dropTargeted`/`pointerInsidePanel`/
    /// `interactionDepth` can't be left stale from mid-drag callbacks and
    /// silently hold every future opening of the classic panel open forever.
    private func retractEdgePeek() {
        edgePeekEndWork?.cancel()
        edgePeekEndWork = nil
        guard edgePeekMatch != nil else { return }
        resetAutoHide()
        dismissPanel()
        scheduleDockedSync()
    }

    /// Called by the docked view when a drop lands on it: settle back to the
    /// pill with a brief green tick, so the catch reads without the card
    /// staying in the way.
    func dockDidAccept() {
        dockDwellStart = nil
        dockedJustCaught = true
        dockedCollapsed = true
        dockedForcedOpen = false
        dockedFlashWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.dockedJustCaught = false
            self.scheduleDockedSync()
        }
        dockedFlashWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
        scheduleDockedSync()
    }

    func expandDocked() {
        guard dockedFeatureOn else { summon(); return }
        // One shelf at a time: an explicit docked open takes over from a
        // classic panel left on screen.
        if isVisible { hide() }
        // Items keep the shelf up on their own; only forcing an empty one open
        // (from a menu) needs the flag.
        if itemCount == 0 { dockedForcedOpen = true }
        dockedCollapsed = false
        scheduleDockedSync()
    }

    func collapseDocked() {
        FileCacheTooltipPopover.shared.hide()
        dockedCollapsed = true
        if itemCount == 0 { dockedForcedOpen = false }
        scheduleDockedSync()
    }

    /// Shows the docked shelf exactly when the option is on and there is a
    /// reason to (items to keep, a drag to catch, or an explicit open), keeps
    /// it anchored under the menu bar icon, and hides it the moment the shelf
    /// empties. While the classic panel is on screen (shake or shortcut) the
    /// docked one steps aside: one shelf at a time.
    func syncDockedShelf() {
        let wanted = dockedFeatureOn && !isVisible
            && (itemCount > 0 || dockedDragActive || dockedForcedOpen)
        guard wanted else { hideDocked(); return }
        let placement = FileCacheDockPlacement.current()
        if dockedPlacement != placement {
            // Reposition again once the view has redrawn at its new size.
            dockedPlacement = placement
            scheduleDockedSync()
        }
        let panel = ensureDockedPanel()
        if panel.contentViewController == nil {
            // Dark glass on either appearance, as the window's is.
            panel.appearance = NSAppearance(named: .darkAqua)
            let host = NSHostingController(rootView: DockedFileCacheView().environmentObject(self))
            host.sizingOptions = .preferredContentSize
            panel.contentViewController = host
        }
        positionDocked(panel)
    }

    private func hideDocked() {
        dockedForcedOpen = false
        guard let dockedPanel, dockedPanel.isVisible else { return }
        FileCacheTooltipPopover.shared.hide()
        dockedPanel.orderOut(nil)
    }

    /// Anchors the docked panel under the menu bar icon (or at the top center
    /// of that screen), its top edge just below the bar. The top edge stays put
    /// as it grows and shrinks, so it reads as hanging from the bar. No frame
    /// animation: the panel resize and the SwiftUI content swap cannot be kept
    /// in step, and half-synced frames read as lag.
    private func positionDocked(_ panel: NSPanel) {
        let view = panel.contentViewController!.view
        view.layoutSubtreeIfNeeded()
        let size = view.fittingSize
        let anchor = Self.statusItemFrameProvider?()
        let screen = anchor.flatMap { rect in
            NSScreen.screens.first { $0.frame.intersects(rect) }
        } ?? NSScreen.withMouse
        let visible = screen?.visibleFrame ?? NSScreen.pointerVisibleFrame
        let safeTop = screen.map { $0.frame.maxY - $0.safeAreaInsets.top } ?? visible.maxY
        panel.setFrame(dockedPlacement.frame(size: size, visible: visible, safeTop: safeTop, anchor: anchor),
                       display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    /// Borderless File Cache panels need key status after a tile click so standard
    /// keyboard selection commands can reach them without activating the app.
    private final class KeyableFileCachePanel: OverlayPanel, NSDraggingDestination {
        func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            let operation = FileCacheService.shared.dropOperation(for: sender.draggingPasteboard)
            FileCacheService.shared.setDropTargeted(operation != [])
            return operation
        }

        func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { draggingEntered(sender) }

        func draggingExited(_ sender: NSDraggingInfo?) { FileCacheService.shared.setDropTargeted(false) }

        func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { draggingEntered(sender) != [] }

        func concludeDragOperation(_ sender: NSDraggingInfo?) { FileCacheService.shared.setDropTargeted(false) }

        func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            defer { FileCacheService.shared.setDropTargeted(false) }
            return FileCacheService.shared.receive(sender)
        }

        override var canBecomeKey: Bool { true }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control])
            if FileCacheSelectionSupport.isClearSelectionShortcut(
                keyCode: event.keyCode,
                hasSelectionModifiers: !modifiers.isEmpty
            ) {
                FileCacheService.shared.clearSelection()
                return true
            }
            if modifiers == [.command], event.charactersIgnoringModifiers?.lowercased() == "a" {
                FileCacheService.shared.selectAllVisibleItems()
                return true
            }
            return super.performKeyEquivalent(with: event)
        }

        override func cancelOperation(_ sender: Any?) {
            FileCacheService.shared.clearSelection()
        }
    }

    private func ensureDockedPanel() -> NSPanel {
        if let dockedPanel { return dockedPanel }
        let panel = KeyableFileCachePanel(contentRect: .zero,
                                      styleMask: [.borderless, .nonactivatingPanel],
                                      backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.becomesKeyOnlyIfNeeded = true
        panel.registerForDraggedTypes(Self.tileDropTypes)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        dockedPanel = panel
        return panel
    }

    // MARK: - Items

    func removeItem(_ id: UUID) {
        var removed: [Item] = []
        let held = !currentItems.isEmpty
        removeItems(Set([id]), from: &items, removed: &removed)
        cleanSelectionState()
        if held, currentItems.isEmpty { leaveEmptyCache() }
        retireOwnedPayloads(in: removed)
        noteInteraction()
        // A tooltip already showing for the removed tile, or a sibling
        // whose pile just changed shape, has nothing left to describe.
        // None of these removal paths (the close button, the trash
        // button, a drag-out) go through a tile's own mouseDown, the
        // only other place a showing tooltip gets hidden.
        FileCacheTooltipPopover.shared.hide()
    }

    /// Removes several items at once — used after a successful drag-out so the
    /// tiles you dropped elsewhere leave the shelf.
    func removeItems(_ ids: [UUID]) {
        let set = Set(ids)
        var removed: [Item] = []
        let held = !currentItems.isEmpty
        removeItems(set, from: &items, removed: &removed)
        cleanSelectionState()
        if held, currentItems.isEmpty { leaveEmptyCache() }
        retireOwnedPayloads(in: removed)
        noteInteraction()
        FileCacheTooltipPopover.shared.hide()
    }

    /// Clears a cache except for its pinned items, the way the clipboard
    /// history keeps its pinned entries. The tile's own remove button still
    /// takes a pinned item away.
    func clear(_ cache: UUID? = nil) {
        shortcutSelectionRequests.invalidate()
        let cache = cache ?? caches.current
        cancelPendingPromiseDeliveries(in: cache)
        let removable = leafIDs(in: items(in: cache)).subtracting(protectedIDs)
        guard !removable.isEmpty else { return }
        removeItems(Array(removable))
    }

    // MARK: Caches

    func startCache() { showCache { $0.start(items: $1) } }

    private var receivingCaches: Set<UUID> { Set(promiseTransfers.values.map(\.cache)) }

    func openCache(_ cache: UUID) { showCache { $0.open(cache, items: $1, receiving: receivingCaches) } }

    /// Goes back to a cache with files in it from an empty one, unless
    /// something is still on its way there.
    func leaveEmptyCache() {
        guard currentItems.isEmpty, !promiseTransfers.values.contains(where: { $0.cache == caches.current }) else { return }
        showCache { $0.leaveEmpty(items: $1, receiving: receivingCaches) }
    }

    private func showCache(_ change: (inout FileCaches, [UUID]) -> Void) {
        var next = caches
        change(&next, items.map(\.id))
        guard next != caches else { return }
        FileCacheTooltipPopover.shared.hide()
        if next.current != caches.current { clearSelection() }
        caches = next
        noteInteraction()
    }

    /// Whether a tile on its way from another cache could move into this one.
    private func canMoveInternalDrag(to cache: UUID) -> Bool {
        let dragged = Set(activeInternalDragIDs)
        return items.contains { caches.cache(of: $0.id) != cache && !leafIDs(in: [$0]).isDisjoint(with: dragged) }
    }

    /// Moves the dragged files over: a pile taken whole stays one, and files
    /// taken out of a pile arrive on their own.
    private func moveInternalDrag(to cache: UUID) -> Bool {
        guard canMoveInternalDrag(to: cache) else { return false }
        let dragged = Set(activeInternalDragIDs)
        var staying = items.filter { caches.cache(of: $0.id) == cache || !leafIDs(in: [$0]).isSubset(of: dragged) }
        let whole = items.filter { item in !staying.contains { $0.id == item.id } }
        var loose: [Item] = []
        let already = leafIDs(in: items(in: cache))
        removeItems(dragged.subtracting(already), from: &staying, removed: &loose)
        let moved = whole + loose
        internalDragWasMerged = true
        items = staying + moved
        caches.put(moved.map(\.id), in: cache)
        cleanSelectionState()
        // Emptied this way, a cache is left for the one its files went to.
        if currentItems.isEmpty { openCache(cache) }
        noteInteraction()
        return true
    }

    /// Moves what an action on this tile speaks for into a cache of its own.
    func moveToNewCache(startingAt item: Item) {
        let moving = dragItems(for: selection.contains(item.id) ? selectedItems() : [item])
        guard !isInternalDragActive, moving.count < leaves.count else { return }
        activeInternalDragIDs = moving.map(\.id)
        startCache()
        _ = moveInternalDrag(to: caches.current)
        activeInternalDragIDs = []
        internalDragWasMerged = false
    }

    /// What a drag would do over a cache: a tile from another one moves in,
    /// and anything from outside is added.
    func dropOperation(for pasteboard: NSPasteboard, in cache: UUID? = nil) -> NSDragOperation {
        guard isInternalDragActive else { return canAcceptPasteboard(pasteboard) ? .copy : [] }
        return canMoveInternalDrag(to: cache ?? caches.current) ? .move : []
    }

    func receive(_ draggingInfo: NSDraggingInfo, in cache: UUID? = nil) -> Bool {
        if isInternalDragActive { return moveInternalDrag(to: cache ?? caches.current) }
        dropCache = cache
        defer { dropCache = nil }
        return accept(draggingInfo: draggingInfo)
    }

    // MARK: Pins and selection

    func toggleItemPin(_ id: UUID) {
        guard item(withID: id) != nil else { return }
        if pinnedIDs.contains(id) { pinnedIDs.remove(id) } else { pinnedIDs.insert(id) }
        noteInteraction()
    }

    /// Pinned items and everything nested in a pinned pile.
    private var protectedIDs: Set<UUID> {
        guard !pinnedIDs.isEmpty else { return [] }
        return items(withIDs: pinnedIDs, in: items).reduce(into: pinnedIDs) { ids, item in
            ids.formUnion(allIDs(in: item.batchItems))
        }
    }

    func toggleSelection(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        selectionAnchor = id
        noteInteraction()
    }

    /// Adds the visible range between the last tile touched and this tile.
    /// Unioning preserves any deliberately accumulated non-contiguous items.
    func extendSelection(to id: UUID) {
        let visibleIDs = visibleItems.map(\.id)
        let range = FileCacheSelectionSupport.rangeSelectionIDs(allIDs: visibleIDs,
                                                            anchorID: selectionAnchor,
                                                            targetID: id)
        guard !range.isEmpty else { return }
        selection.formUnion(range)
        selectionAnchor = id
        noteInteraction()
    }

    /// Selects every tile currently presented by the File Cache, including items
    /// exposed from expanded batches.
    func selectAllVisibleItems() {
        let visibleIDs = visibleItems.map(\.id)
        guard !visibleIDs.isEmpty else { return }
        selection.formUnion(visibleIDs)
        noteInteraction()
    }

    /// Returns every selection shape to a clean slate and discards the range
    /// anchor so the next Shift-click starts from the tile being clicked.
    func clearSelection() {
        guard !selection.isEmpty || selectionAnchor != nil else { return }
        selection.removeAll()
        selectionAnchor = nil
        noteInteraction()
    }

    func toggleBatchExpansion(_ id: UUID) {
        guard let batch = item(withID: id), batch.isBatch else { return }
        if expandedBatches.contains(id) {
            expandedBatches.remove(id)
            selection.subtract(allIDs(in: batch.batchItems))
        } else {
            expandedBatches.insert(id)
        }
        noteInteraction()
        scheduleRefit()
    }

    func selectedItems() -> [Item] {
        selectedItems(in: currentItems)
    }

    func dragItemsForTile(_ id: UUID) -> [Item] {
        guard let live = item(withID: id) else { return [] }
        return dragItems(for: selection.contains(id) ? selectedItems() : [live])
    }

    func dragItems(for item: Item) -> [Item] {
        dragItems(for: [item])
    }

    func dragItems(for items: [Item]) -> [Item] {
        var result: [Item] = []
        var seen = Set<UUID>()
        for item in items {
            appendDragLeaves(from: item, to: &result, seen: &seen)
        }
        return result
    }

    /// Drag leaves whose payload can actually land somewhere: text and links
    /// always qualify, and a file whose path died gets one chance to heal
    /// through its bookmark (the file may only have been moved or renamed).
    /// A healed tile is updated in place; what stays dead never joins a
    /// session, because every destination would refuse the dead URL.
    func livingDragItems(in items: [Item]) -> [Item] {
        items.compactMap { item in
            guard case let .file(url) = item.payload else { return item }
            if FileManager.default.fileExists(atPath: url.path) { return item }
            guard let healed = Self.rebookedItem(item) else { return nil }
            // The tile swap rebuilds the tiles view; deferring it keeps the
            // rebuild away from the drag session or context menu that is
            // being constructed around the old tile right now.
            DispatchQueue.main.async { [weak self] in self?.replaceItem(healed) }
            return healed
        }
    }

    /// Resolves a shelf bookmark without ever mounting drives or showing UI;
    /// nil when the file is truly gone.
    private static func resolvedBookmarkPath(_ bookmark: Data) -> String? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark,
                                 options: [.withoutUI, .withoutMounting],
                                 relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        return url.path
    }

    /// A fresh Item for a file found again through its bookmark, new name
    /// included; nil when there is no bookmark or the file is really gone.
    private static func rebookedItem(_ item: Item) -> Item? {
        guard case .file = item.payload, let bookmark = item.bookmark,
              let path = Self.resolvedBookmarkPath(bookmark),
              FileManager.default.fileExists(atPath: path) else { return nil }
        let resolved = URL(fileURLWithPath: path)
        return Item(id: item.id, payload: .file(resolved),
                    title: resolved.lastPathComponent,
                    icon: item.icon, isImage: item.isImage,
                    hasContentThumbnail: item.hasContentThumbnail,
                    bookmark: (try? resolved.bookmarkData()) ?? bookmark)
    }

    /// Swaps an item in place wherever it lives, top level or inside a
    /// batch, keeping order, selection and expansion untouched.
    private func replaceItem(_ replacement: Item) {
        func replace(in items: inout [Item]) -> Bool {
            for index in items.indices {
                if items[index].id == replacement.id {
                    items[index] = replacement
                    return true
                }
                if case let .batch(children) = items[index].payload {
                    var mutable = children
                    if replace(in: &mutable) {
                        // Re-derives the pile's face from its children the way
                        // batchItem does, so a pile whose first child just
                        // patched in a thumbnail shows it too instead of
                        // keeping the icon from when the batch was built.
                        // Title is intentionally left untouched here.
                        let face = Self.batchFace(of: mutable)
                        items[index] = Item(id: items[index].id, payload: .batch(mutable),
                                            title: items[index].title,
                                            icon: face.icon ?? symbol("doc.on.doc"),
                                            isImage: items[index].isImage,
                                            hasContentThumbnail: face.hasContentThumbnail)
                        return true
                    }
                }
            }
            return false
        }
        var current = items
        if replace(in: &current) { items = current }
    }

    /// Every grabbed payload is gone. Ghost-dragging dead URLs reads as "the
    /// drag is broken", so the grab says why and retires the corpses the same
    /// way a relaunch would. Files on unmounted volumes come back with their
    /// drive, so they only sit the drag out and are kept.
    func handleDeadDrag(_ items: [Item]) {
        QuickToolHUD.show(icon: "tray.full", message: L10n.shared.s.shelfFileMissing)
        let goneForever = items.filter { item in
            guard case let .file(url) = item.payload else { return false }
            let path = url.standardizedFileURL.path
            guard let volumeRoot = FileCachePersistenceSupport.unmountedVolumeRoot(of: path) else {
                return true
            }
            return FileManager.default.fileExists(atPath: volumeRoot)
        }
        guard !goneForever.isEmpty else { return }
        removeItems(goneForever.map(\.id))
    }

    /// File actions use the current multi-selection when the clicked tile is
    /// part of it; otherwise they stay scoped to that tile. Batches flatten to
    /// their leaves just like an external drag.
    func fileURLsForActions(startingAt item: Item) -> [URL] {
        fileURLs(in: selection.contains(item.id) ? selectedItems() : [item])
    }

    /// What the panel's own buttons act on: the selection when there is one,
    /// everything otherwise, the way its trash button already reads. A grab
    /// whose files have all died says so and retires them, exactly as a dead
    /// drag does, rather than leaving a button that quietly does nothing.
    func fileURLsForActions() -> [URL] {
        let candidates = selectionOrEverything
        let urls = fileURLs(in: candidates)
        guard urls.isEmpty else { return urls }
        let leaves = dragItems(for: candidates)
        if leaves.contains(where: \.holdsFile) {
            handleDeadDrag(leaves)
        }
        return []
    }

    /// Everything in the current cache, piles taken apart, in the order it arrived.
    var leaves: [Item] { dragItems(for: currentItems) }

    /// What the count and the buttons speak for: the selection, or all of it.
    var leavesForActions: [Item] { dragItems(for: selectionOrEverything) }

    /// Whether those same candidates hold a file at all. It never touches the
    /// disk and stops at the first one, so a button can ask on every redraw
    /// and stay disabled while the shelf holds only text and links.
    var hasFilesForActions: Bool {
        selectionOrEverything.contains(where: \.holdsFile)
    }

    private var selectionOrEverything: [Item] {
        selection.isEmpty ? currentItems : selectedItems()
    }

    private func fileURLs(in candidates: [Item]) -> [URL] {
        // Actions heal moved files the same way a drag does: Open or Reveal
        // on a renamed file should find it, not shrug.
        livingDragItems(in: dragItems(for: candidates)).compactMap { entry in
            guard case let .file(url) = entry.payload else { return nil }
            return url
        }
    }

    struct PreparedDrag {
        var living: [Item] = []
        var replacements: [(original: Item, healed: Item)] = []
        var missingIDs: [UUID] = []
        var containsPackageContent = false
    }

    /// Resolve each payload for this gesture. In particular, a cached permission
    /// to move a file must never survive a rename, symlink change or remount.
    func prepareDrag(_ items: [Item], completion: @escaping (PreparedDrag) -> Void) -> DispatchWorkItem? {
        guard items.contains(where: \.holdsFile) else {
            completion(PreparedDrag(living: items))
            return nil
        }
        let work = DispatchWorkItem {
            let prepared = Self.readDragFiles(items)
            DispatchQueue.main.async { completion(prepared) }
        }
        Self.dragFileQueue.async(execute: work)
        return work
    }

    private static func readDragFiles(_ items: [Item]) -> PreparedDrag {
        var prepared = PreparedDrag()
        var packageFlags: [URL: Bool] = [:]
        for item in items {
            guard case let .file(url) = item.payload else {
                prepared.living.append(item)
                continue
            }
            var living = item
            var file = url
            do {
                guard try url.checkResourceIsReachable() else { continue }
            } catch {
                if let healed = rebookedItem(item), case let .file(recovered) = healed.payload {
                    living = healed
                    file = recovered
                    prepared.replacements.append((item, healed))
                } else {
                    let error = error as NSError
                    let missing = error.domain == NSCocoaErrorDomain
                        && (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError)
                    let volume = FileCachePersistenceSupport.unmountedVolumeRoot(of: url.path)
                    if missing && (volume.map { FileManager.default.fileExists(atPath: $0) } ?? true) {
                        prepared.missingIDs.append(item.id)
                    }
                    continue
                }
            }
            prepared.living.append(living)
            if !prepared.containsPackageContent {
                prepared.containsPackageContent = FileCacheInteractionSupport.isInsidePackage(file) { ancestor in
                    if let flag = packageFlags[ancestor] { return flag }
                    // Unknown ancestry is copy-only. A later gesture retries it.
                    let flag = (try? ancestor.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? true
                    packageFlags[ancestor] = flag
                    return flag
                }
            }
        }
        return prepared
    }

    func finishPreparingDrag(_ prepared: PreparedDrag) {
        if prepared.living.isEmpty {
            QuickToolHUD.show(icon: "tray.full", message: L10n.shared.s.shelfFileMissing)
            if !prepared.missingIDs.isEmpty { removeItems(prepared.missingIDs) }
        }
        // Replacing a healed tile rebuilds the view. Let its drag start first.
        if !prepared.replacements.isEmpty {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for pair in prepared.replacements where self.item(withID: pair.original.id)?.payload == pair.original.payload {
                    self.replaceItem(pair.healed)
                }
            }
        }
    }

    func beginInternalDrag(items draggedItems: [Item], from window: NSWindow?,
                           containsPackageContent: Bool) {
        internalDragWindow = window
        if let window, window === NotchService.shared.presentationWindow {
            NotchService.shared.fileDragChanged(true, internalDrag: true)
        }
        activeInternalDragIDs = draggedItems.map(\.id)
        internalDragWasMerged = false
        internalDragHoldsPackageContent = containsPackageContent
        OutgoingDrag.begin()
        dragTouches.start()
#if LATTICE_DEVELOPMENT
        NotchTrace.watchMainThread("tile drag")
#endif
    }

    /// Where a tile drag is now, so the island can step aside once its
    /// tile leaves it.
    func internalDragMoved(to screenPoint: CGPoint) {
        guard !activeInternalDragIDs.isEmpty, let window = internalDragWindow,
              window === NotchService.shared.presentationWindow else { return }
        NotchService.shared.shelfDragMoved(to: screenPoint)
    }

    /// Every move of a tile drag, which the global monitor never sees. The
    /// view it began in is kept to hear how it ends: another cache may take
    /// its place on the way. A shake is for files on their way in: this one is
    /// kept already, and a window opening under it would hold the drag up.
    func followInternalDrag(to screenPoint: CGPoint, from source: NSDraggingSource) {
        internalDragSource = source
        internalDragMoved(to: screenPoint)
    }

    func finishInternalDrag(dropAccepted: Bool) -> [UUID] {
        defer {
            activeInternalDragIDs = []
            internalDragHoldsPackageContent = false
            internalDragWasMerged = false
            if let window = internalDragWindow, window === NotchService.shared.presentationWindow {
                NotchService.shared.fileDragChanged(false, internalDrag: true)
            }
            internalDragWindow = nil
            dragTouches.stop()
            OutgoingDrag.end()
#if LATTICE_DEVELOPMENT
            NotchTrace.endWatch("tile drag dropped=\(dropAccepted)")
#endif
        }
        guard dropAccepted, !internalDragWasMerged else { return [] }
        return activeInternalDragIDs
    }

    /// Completes a tile drag in one place so removal, dismissal, pinning and
    /// internal File Cache merges cannot drift apart across the AppKit views.
    func completeInternalDrag(dropAccepted: Bool) {
        let notch = NotchService.shared
        let source = internalDragWindow
        let fromNotch = source != nil && source === notch.presentationWindow
        let draggedIDs = finishInternalDrag(dropAccepted: dropAccepted)
        endInteraction()
        guard !draggedIDs.isEmpty else { return }

        let defaults = UserDefaults.standard
        let removableIDs = FileCacheInteractionSupport.removableAfterDrag(draggedIDs, protectedIDs: protectedIDs)
        if FileCacheInteractionSupport.shouldRemoveAfterDrag(
            dropAccepted: dropAccepted,
            draggedItemCount: removableIDs.count,
            removeAfterDrop: defaults.bool(forKey: DefaultsKey.shelfRemoveAfterDrop)) {
            removeItems(removableIDs)
        }
        if FileCacheInteractionSupport.shouldCloseAfterDrag(
            dropAccepted: dropAccepted,
            draggedItemCount: draggedIDs.count,
            closeAfterDrop: defaults.bool(forKey: DefaultsKey.shelfCloseAfterDrop),
            pinned: fromNotch ? notch.pinned : isPinned) {
            if fromNotch {
                if notch.expanded, notch.selected == .files, !notch.showingSections {
                    notch.collapse()
                }
            } else if isVisible, let source, source === panel {
                hide()
            } else if dockedVisible, let source, source === dockedPanel {
                collapseDocked()
            }
        }
    }

    /// Retaining a file in the File Cache after use must offer copy-only outside
    /// the app; otherwise a destination may move it and leave a stale saved
    /// URL. Internal drops remain moves so stacking still works naturally.
    func sourceOperationMask(for context: NSDraggingContext) -> NSDragOperation {
        if context == .withinApplication { return .move }
        let protected = protectedIDs
        return FileCacheInteractionSupport.offersMoveOutside(
            removeAfterDrop: UserDefaults.standard.bool(forKey: DefaultsKey.shelfRemoveAfterDrop),
            dragIncludesPinned: activeInternalDragIDs.contains(where: protected.contains),
            dragIncludesPackageContent: internalDragHoldsPackageContent)
            ? [.copy, .move]
            : .copy
    }

    var isInternalDragActive: Bool {
        !activeInternalDragIDs.isEmpty
    }

    /// Whether the tile being dragged is still inside `view`, which has to
    /// keep it there until the drag ends.
    func isDragging(from view: NSView) -> Bool {
        isInternalDragActive && (internalDragSource as? NSView)?.isDescendant(of: view) != false
    }

    func canMergePasteboard(_ pasteboard: NSPasteboard, into targetID: UUID) -> Bool {
        if !activeInternalDragIDs.isEmpty {
            return canMergeInternalDrag(into: targetID)
        }
        return pasteboardCanCreateItem(pasteboard)
    }

    func mergePasteboard(_ pasteboard: NSPasteboard, into targetID: UUID) -> Bool {
        if !activeInternalDragIDs.isEmpty {
            return mergeInternalDrag(into: targetID)
        }
        return mergeExternalItems(items(from: pasteboard), into: targetID)
    }

    private func mergeExternalItems(_ additions: [Item], into targetID: UUID) -> Bool {
        guard !additions.isEmpty else { return false }
        guard merge(additions, into: targetID) else {
            discardOwnedPayloads(in: additions)
            return false
        }
        // Only a genuinely external drop counts as an add: mergeInternalDrag
        // reaches the shared merge below too, but that path is a removal
        // plus a reparent of an existing tile, not new content arriving.
        // Thumbnails follow the same line: a reparented tile was enrolled
        // when it first arrived, and keeps its id, so a decode still in
        // flight finds it again through the batch it just moved into.
        startContentThumbnails(for: additions)
        lastAddedID = dragItems(for: additions).last?.id
        addSerial &+= 1
        return true
    }

    func canAcceptPasteboard(_ pasteboard: NSPasteboard) -> Bool {
        AppFeature.shelf.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled)
            && pasteboardCanCreateItem(pasteboard)
    }

    func accept(pasteboard: NSPasteboard) -> Bool {
        let additions = items(from: pasteboard)
        guard !additions.isEmpty else { return false }
        return appendEach(additions)
    }

    /// Native destinations call this synchronously from performDragOperation,
    /// while the sender can still fulfill legacy file promises.
    func acceptDrop(pasteboard: NSPasteboard) -> Bool {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else { return false }
        let receivers = filePromiseReceivers(from: pasteboard)
        return receivers.isEmpty
            ? accept(pasteboard: pasteboard)
            : beginPromisedFileReceive(receivers, additions: nonPromisedItems(from: pasteboard), mergeInto: nil)
    }

    func accept(draggingInfo: NSDraggingInfo) -> Bool {
        let accepted = acceptDrop(pasteboard: draggingInfo.draggingPasteboard)
        if accepted { noteAcceptedDrop(draggingInfo) }
        return accepted
    }

    func merge(draggingInfo: NSDraggingInfo, into targetID: UUID) -> Bool {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else { return false }
        let pasteboard = draggingInfo.draggingPasteboard
        let receivers = filePromiseReceivers(from: pasteboard)
        let accepted = receivers.isEmpty
            ? mergePasteboard(pasteboard, into: targetID)
            : beginPromisedFileReceive(receivers, additions: nonPromisedItems(from: pasteboard), mergeInto: targetID)
        if accepted { noteAcceptedDrop(draggingInfo) }
        return accepted
    }

    /// A promised file reaches `append`, and with it `noteInteraction()`, only
    /// once its asynchronous delivery completes, which can be after the grace
    /// window in `endEdgePeekDrag` has retracted an edge peek. Noting the drop
    /// here clears `edgePeekMatch` first, so that retract does nothing.
    private func noteAcceptedDrop(_ draggingInfo: NSDraggingInfo) {
        if draggingInfo.draggingDestinationWindow === dockedPanel { dockDidAccept() }
        noteInteraction()
    }

    private func filePromiseReceivers(from pasteboard: NSPasteboard) -> [NSFilePromiseReceiver] {
        pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil)
            as? [NSFilePromiseReceiver] ?? []
    }

    private func beginPromisedFileReceive(_ receivers: [NSFilePromiseReceiver],
                                          additions companions: (items: [Item], positions: [Int], promises: [Int]),
                                          mergeInto targetID: UUID?) -> Bool {
        let additions = companions.items
        // Each receiver promises at least one file. Some legacy receivers
        // promise more, so the actual count is checked again before adding.
        let available = FileCachePersistenceSupport.maxLeaves - itemCount - additions.reduce(0) { $0 + $1.leafCount }
        guard !receivers.isEmpty, receivers.count <= available,
              targetID.map({ item(withID: $0) != nil }) ?? true else {
            discardOwnedPayloads(in: additions)
            return false
        }
        let store = Self.storeDirectory ?? tempDir
        let id = UUID()
        let cache = dropCache ?? caches.current
        guard let transfer = FileCacheFilePromiseTransfer(temporaryDirectory: tempDir,
                                                      storeDirectory: store, maximumFiles: available,
                                                      completion: { [weak self] result in
            guard let self, self.promiseTransfers.removeValue(forKey: id) != nil else {
                FileCacheFilePromiseTransfer.discard(result.urls, in: store)
                return
            }
            defer { self.caches.settle(items: self.items.map(\.id), receiving: self.receivingCaches) }
            guard AppFeature.shelf.isAvailable,
                  UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else {
                FileCacheFilePromiseTransfer.discard(result.urls, in: store)
                self.discardOwnedPayloads(in: additions)
                return
            }
            if let targetID, self.item(withID: targetID) == nil {
                FileCacheFilePromiseTransfer.discard(result.urls, in: store)
                self.discardOwnedPayloads(in: additions)
                return
            }
            guard FileCachePersistenceSupport.canAdd(existingLeaves: self.itemCount,
                newLeaves: result.urls.count + additions.reduce(0) { $0 + $1.leafCount })
                || (result.urls.isEmpty && additions.isEmpty) else {
                FileCacheFilePromiseTransfer.discard(result.urls, in: store)
                self.discardOwnedPayloads(in: additions)
                let strings = FileCachePromiseDeliveryStrings.localized(L10n.shared.language)
                self.reportPromiseDeliveryProblem(title: strings.fullTitle, body: strings.fullBody)
                return
            }
            let combined = additions + result.urls.map { self.fileItem(for: $0) }
            let receivedItems = FileCachePasteboardSupport.mergedItemIndices(
                companionPositions: companions.positions, receiverIndices: result.receiverIndices,
                promisePositions: companions.promises).map { combined[$0] }
            let added: Bool
            if receivedItems.isEmpty {
                added = true
            } else if let targetID {
                added = self.mergeExternalItems(receivedItems, into: targetID)
            } else {
                added = self.appendEach(receivedItems, in: cache)
            }
            if !added { FileCacheFilePromiseTransfer.discard(result.urls, in: store) }
            let strings = FileCachePromiseDeliveryStrings.localized(L10n.shared.language)
            if !added {
                self.reportPromiseDeliveryProblem(title: strings.fullTitle, body: strings.fullBody)
            } else if result.failed {
                self.reportPromiseDeliveryProblem(title: strings.failedTitle, body: strings.failedBody)
            }
        }) else {
            discardOwnedPayloads(in: additions)
            let strings = FileCachePromiseDeliveryStrings.localized(L10n.shared.language)
            reportPromiseDeliveryProblem(title: strings.failedTitle, body: strings.failedBody)
            return false
        }
        promiseTransfers[id] = (targetID, cache, transfer, additions)
        guard transfer.receive(receivers) else {
            promiseTransfers.removeValue(forKey: id)
            discardOwnedPayloads(in: additions)
            return false
        }
        return true
    }

    private func cancelPendingPromiseDeliveries(in cache: UUID? = nil) {
        defer { caches.settle(items: items.map(\.id), receiving: receivingCaches) }
        for (id, entry) in promiseTransfers where cache == nil || entry.cache == cache {
            promiseTransfers.removeValue(forKey: id)
            entry.transfer.cancel()
            discardOwnedPayloads(in: entry.additions)
        }
    }

    private func cancelRemovedPromiseTargets() {
        let removed = promiseTransfers.filter { entry in
            entry.value.target.map { item(withID: $0) == nil } ?? false
        }
        for (id, entry) in removed {
            promiseTransfers.removeValue(forKey: id)
            entry.transfer.cancel()
            discardOwnedPayloads(in: entry.additions)
        }
    }

    private func reportPromiseDeliveryProblem(title: String, body: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = body
        alert.addButton(withTitle: FileCachePromiseDeliveryStrings.localized(L10n.shared.language).okButton)
        // A failed background delivery must not steal focus from another app.
        if let window = panel, window.isVisible {
            alert.beginSheetModal(for: window)
        } else if let window = dockedPanel, window.isVisible {
            alert.beginSheetModal(for: window)
        } else if let window = NotchService.shared.presentationWindow, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    /// Generated files reuse the shelf's ordinary acceptance, capacity and thumbnails.
    @discardableResult
    func addFiles(_ urls: [URL]) -> Bool {
        guard !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.writeObjects(urls.map { $0 as NSURL })
        return accept(pasteboard: pasteboard)
    }

    /// A picture another feature made, like a capture or an edited
    /// screenshot, kept in the shelf's own store under its name. It leaves
    /// with its item the way a pasted image does, so nothing is left behind
    /// in the person's folders. Nothing waits on its thumbnail, so that is
    /// decoded off the main thread. Answers the item's id, so the feature
    /// can take it back, as a discarded capture does.
    func shelveGeneratedFile(_ data: Data, named name: String) -> UUID? {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled),
              FileCachePersistenceSupport.canAdd(existingLeaves: itemCount, newLeaves: 1) else { return nil }
        let store = Self.storeDirectory ?? tempDir
        guard let url = FileCachePersistenceSupport.writeGeneratedFile(data, named: name, in: store) else {
            return nil
        }
        let item = fileItem(for: url)
        guard append(item) else {
            FileCacheFilePromiseTransfer.discard([url], in: store)
            return nil
        }
        return item.id
    }

    /// Give a completed recording its own File Cache-owned file. Unlike addFiles,
    /// this is independent of the Recent Captures source: removing a history
    /// entry cannot orphan an item in File Cache. Copy on a worker because a
    /// finished recording can be several gigabytes.
    func shelveRecordingCopy(from sourceURL: URL) {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else { return }
        let store = Self.storeDirectory ?? tempDir
        Self.recordingCopyQueue.async { [weak self] in
            guard let copied = FileCachePersistenceSupport.copyGeneratedFile(
                from: sourceURL, named: sourceURL.lastPathComponent, in: store) else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, AppFeature.shelf.isAvailable,
                      UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else {
                    FileCacheFilePromiseTransfer.discard([copied], in: store)
                    return
                }
                let item = self.fileItem(for: copied)
                // append handles capacity and removes an unaccepted owned file.
                _ = self.append(item)
            }
        }
    }

    /// The pasteboard representation used when dragging an item out of the shelf.
    func pasteboardWriter(for item: Item) -> NSPasteboardWriting {
        switch item.payload {
        case let .file(url): return url as NSURL
        case let .text(text): return text as NSString
        case let .link(url): return url as NSURL
        case let .batch(items):
            guard let first = dragItems(for: items).first else { return item.title as NSString }
            return pasteboardWriter(for: first)
        }
    }

    /// `ImageThumbnailer.defaultPointSize` (20pt) is sized for a small
    /// generic icon elsewhere in the app; the window's pile shows a picture
    /// up to this large (see `FileCacheWindowView`), and one decoded at the
    /// smaller default looks visibly soft once stretched to fill it.
    private static let contentThumbnailPointSize: CGFloat = 104

    private enum ContentThumbnailKind {
        case image
        case video
    }

    /// The tile starts out wearing the file's icon until `startContentThumbnails`
    /// gets to it: a drop, or launch restoring a whole shelf, never waits for a
    /// picture to be decoded.
    private func fileItem(for url: URL, id: UUID = UUID(), title: String? = nil, bookmark: Data? = nil) -> Item {
        let fallbackIcon = NSWorkspace.shared.icon(forFile: url.path)
        // The bookmark is made once when the item is shelved (or upgrading a
        // legacy entry), so a later move or rename of the file cannot orphan
        // the tile.
        return Item(id: id, payload: .file(url), title: title ?? url.lastPathComponent,
                    icon: ImageThumbnailer.thumbnail(for: fallbackIcon, pointSize: Self.contentThumbnailPointSize)
                        ?? fallbackIcon,
                    isImage: Self.contentThumbnailKind(for: url) == .image, hasContentThumbnail: false,
                    bookmark: bookmark ?? (try? url.bookmarkData()))
    }

    /// Starts a real thumbnail decode for anything shelved wearing a fallback
    /// icon. Called once an item is actually in `items`, never from
    /// `fileItem`: a mixed-provider batch (see acceptMixedBatch) does not
    /// append anything until its slowest provider resolves, so a decode
    /// started at build time can finish while its own item is still nowhere
    /// to be found and have nothing to patch.
    private func startContentThumbnails(for newItems: [Item]) {
        for item in newItems {
            switch item.payload {
            case let .batch(children):
                startContentThumbnails(for: children)
            case let .file(url):
                guard !item.hasContentThumbnail,
                      let kind = Self.contentThumbnailKind(for: url) else { continue }
                patchContentThumbnail(for: url, id: item.id, kind: kind)
            default:
                continue
            }
        }
    }

    /// Nil for anything with no frame worth decoding. Classified by UTType
    /// rather than an extension list: it is the same question NSWorkspace
    /// already answers to pick the fallback icon, and a hand-kept list both
    /// misses container types (m2ts, mxf, ogv) and has to be maintained.
    private static func contentThumbnailKind(for url: URL) -> ContentThumbnailKind? {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return nil }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) { return .video }
        return nil
    }

    /// Decodes a real thumbnail off the main thread and swaps it in when it
    /// lands. The item is already shelved wearing its fallback icon, so
    /// nothing waits on the decode.
    private func patchContentThumbnail(for url: URL, id: UUID, kind: ContentThumbnailKind) {
        Task { @MainActor [weak self] in
            let size = Self.contentThumbnailPointSize
            let decoded: NSImage?
            switch kind {
            case .image: decoded = await ImageThumbnailer.thumbnail(for: url, pointSize: size)
            case .video: decoded = await VideoThumbnailer.thumbnail(for: url, pointSize: size)
            }
            guard let decoded, let self, let current = self.item(withID: id) else { return }
            self.replaceItem(Item(id: current.id, payload: current.payload,
                                  title: current.title, icon: decoded,
                                  isImage: current.isImage, hasContentThumbnail: true,
                                  bookmark: current.bookmark))
        }
    }

    private func imageItem(for image: NSImage) -> Item? {
        let icon = ImageThumbnailer.thumbnail(for: image, pointSize: Self.contentThumbnailPointSize)
            ?? symbol("photo")
        if let png = autoreleasepool(invoking: { () -> Data? in
            guard let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff) else { return nil }
            return rep.representation(using: .png, properties: [:])
        }), let url = storePayloadData(png, fileExtension: "png") {
            return Item(payload: .file(url), title: L10n.shared.s.shelfItemImage, icon: icon,
                       isImage: true, hasContentThumbnail: true)
        }
        return nil
    }

    private func gifItem(for data: Data) -> Item? {
        guard let url = storePayloadData(data, fileExtension: "gif") else { return nil }
        let icon = ImageThumbnailer.thumbnail(for: url, pointSize: Self.contentThumbnailPointSize)
            ?? symbol("photo")
        return Item(payload: .file(url), title: "GIF", icon: icon, isImage: true, hasContentThumbnail: true)
    }

    /// Writes a pasted payload where it can outlive this run; only if the
    /// Application Support store is unavailable does it fall back to the temp
    /// dir (the item then works for this session, as it always did).
    private func storePayloadData(_ data: Data, fileExtension: String) -> URL? {
        let directory: URL
        if let store = Self.storeDirectory {
            PrivateFileStore.createDirectory(at: store)
            directory = store
        } else {
            directory = tempDir
        }
        let url = directory.appendingPathComponent("\(UUID().uuidString).\(fileExtension)")
        guard PrivateFileStore.write(data, to: url) else { return nil }
        return url
    }

    private func textItem(for string: String) -> Item? {
        guard let bounded = FileCachePersistenceSupport.boundedLiveText(string) else { return nil }
        let trimmed = bounded.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        let icon = symbol("doc.plaintext")
        return Item(payload: .text(bounded), title: String(firstLine.prefix(48)),
                    icon: icon, isImage: false)
    }

    private func linkItem(for url: URL) -> Item {
        Item(payload: .link(url), title: url.host ?? url.absoluteString, icon: symbol("link"), isImage: false)
    }

    /// Files dropped together each get their own tile; dropping one onto
    /// another is what makes a pile. All of them fit or none is taken.
    private func appendEach(_ additions: [Item], in cache: UUID? = nil) -> Bool {
        guard FileCachePersistenceSupport.canAdd(existingLeaves: itemCount,
                                             newLeaves: additions.reduce(0) { $0 + $1.leafCount }) else {
            discardOwnedPayloads(in: additions)
            return false
        }
        caches.put(additions.map(\.id), in: cache ?? dropCache ?? caches.current)
        items.append(contentsOf: additions)
        startContentThumbnails(for: additions)
        lastAddedID = additions.last?.id
        addSerial &+= 1
        noteInteraction()
        return true
    }

    private func append(_ item: Item) -> Bool { appendEach([item]) }

    /// What a pile shows: its first child's icon, and that child's thumbnail
    /// flag along with it. The two travel together because the flag drives
    /// the tile's image inset, and a real thumbnail drawn at the generic-icon
    /// inset is visibly undersized. Shared with `replaceItem`, which re-derives
    /// the same face after patching a child in place.
    private static func batchFace(of children: [Item]) -> (icon: NSImage?, hasContentThumbnail: Bool) {
        (children.first?.icon, children.first?.hasContentThumbnail ?? false)
    }

    private func batchItem(id: UUID = UUID(), children: [Item]) -> Item {
        let total = children.reduce(0) { $0 + $1.leafCount }
        let title = children.first.map { "\($0.title) +\(max(0, total - 1))" } ?? ""
        let face = Self.batchFace(of: children)
        return Item(id: id, payload: .batch(children), title: title,
                    icon: face.icon ?? symbol("doc.on.doc"), isImage: false,
                    hasContentThumbnail: face.hasContentThumbnail)
    }

    private func items(from pasteboard: NSPasteboard) -> [Item] {
        guard let entries = pasteboard.pasteboardItems, entries.count > 1 else {
            return singlePasteboardItems(from: pasteboard)
        }
        return entries.flatMap { items(from: $0) }
    }

    /// Positions are pasteboard item indexes, so promised files can be put
    /// back between the plain items they were dropped with.
    private func nonPromisedItems(from pasteboard: NSPasteboard) -> (items: [Item], positions: [Int], promises: [Int]) {
        var result: (items: [Item], positions: [Int], promises: [Int]) = ([], [], [])
        for (index, entry) in (pasteboard.pasteboardItems ?? []).enumerated() {
            if entry.types.contains(where: { FileCachePasteboardSupport.isFilePromiseType($0.rawValue) }) {
                result.promises.append(index)
            } else {
                let found = items(from: entry)
                result.items += found
                result.positions += Array(repeating: index, count: found.count)
            }
        }
        return result
    }

    /// Preserve each item's file/image/link/text preference in a mixed drop.
    /// A short-lived private board lets AppKit decode its existing formats;
    /// promised items are read from the original drag board, never cloned.
    private func items(from item: NSPasteboardItem) -> [Item] {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let copy = NSPasteboardItem()
        for type in item.types where FileCachePasteboardSupport.isDroppablePasteboardType(type.rawValue)
            && !FileCachePasteboardSupport.isFilePromiseType(type.rawValue) {
            if let data = item.data(forType: type) { copy.setData(data, forType: type) }
        }
        guard !copy.types.isEmpty, board.writeObjects([copy]) else { return [] }
        return singlePasteboardItems(from: board)
    }

    private func singlePasteboardItems(from pasteboard: NSPasteboard) -> [Item] {
        let fileURLs = fileURLs(from: pasteboard)
        if !fileURLs.isEmpty {
            return fileURLs.map { fileItem(for: $0) }
        }
        if let gif = gifData(from: pasteboard),
           let item = gifItem(for: gif) {
            return [item]
        }
        if let image = NSImage(pasteboard: pasteboard),
           let item = imageItem(for: image) {
            return [item]
        }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [NSURL],
           let url = urls.map({ $0 as URL }).first(where: { !$0.isFileURL }) {
            return [linkItem(for: url)]
        }
        if let string = pasteboard.string(forType: .string),
           let item = textItem(for: string) {
            return [item]
        }
        return []
    }

    func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        let fileOptions: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: fileOptions) as? [NSURL],
           !urls.isEmpty {
            return unique(urls.map { $0 as URL }.filter(\.isFileURL))
        }
        if let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String],
           !paths.isEmpty {
            return unique(paths.map { URL(fileURLWithPath: $0) })
        }
        return []
    }

    private func pasteboardCanCreateItem(_ pasteboard: NSPasteboard) -> Bool {
        if pasteboard.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil) {
            return FileCachePersistenceSupport.canAdd(existingLeaves: itemCount, newLeaves: 1)
        }
        if !fileURLs(from: pasteboard).isEmpty {
            return true
        }
        if pasteboardHasGIF(pasteboard) {
            return true
        }
        if pasteboardHasImage(pasteboard) {
            return true
        }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [NSURL],
           urls.contains(where: { !($0 as URL).isFileURL }) {
            return true
        }
        if let string = pasteboard.string(forType: .string),
           !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }

    private func gifData(from pasteboard: NSPasteboard) -> Data? {
        for type in pasteboard.types ?? [] {
            guard pasteboardTypeIsGIF(type),
                  let data = pasteboard.data(forType: type),
                  !data.isEmpty else {
                continue
            }
            return data
        }
        return nil
    }

    private func pasteboardHasGIF(_ pasteboard: NSPasteboard) -> Bool {
        (pasteboard.types ?? []).contains(where: pasteboardTypeIsGIF)
    }

    private func pasteboardHasImage(_ pasteboard: NSPasteboard) -> Bool {
        for type in pasteboard.types ?? [] {
            if pasteboardTypeIsGIF(type) { continue }
            if type == .png || type == .tiff { return true }
            if UTType(type.rawValue)?.conforms(to: .image) == true { return true }
        }
        return false
    }

    private func pasteboardTypeIsGIF(_ type: NSPasteboard.PasteboardType) -> Bool {
        type.rawValue == UTType.gif.identifier
            || UTType(type.rawValue)?.conforms(to: .gif) == true
    }

    private func unique(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        return urls.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    private func canMergeInternalDrag(into targetID: UUID) -> Bool {
        guard !activeInternalDragIDs.isEmpty,
              !activeInternalDragIDs.contains(targetID),
              let target = item(withID: targetID)
        else { return false }
        let active = Set(activeInternalDragIDs)
        guard allIDs(in: target.batchItems).isDisjoint(with: active) else { return false }
        return !items(withIDs: active, in: items).isEmpty
    }

    private func mergeInternalDrag(into targetID: UUID) -> Bool {
        guard canMergeInternalDrag(into: targetID) else { return false }
        let sourceIDs = Set(activeInternalDragIDs)
        let additions = dragItems(for: items(withIDs: sourceIDs, in: items))
        guard !additions.isEmpty else { return false }

        var moved: [Item] = []
        removeItems(sourceIDs, from: &items, removed: &moved)
        guard merge(additions, into: targetID) else { return false }
        internalDragWasMerged = true
        // Bypasses the public removeItem/removeItems wrappers (it's
        // reparenting, not a user-facing removal), so it doesn't get the
        // tooltip-hide those centralize. A drag always starts with
        // mouseDown on the source tile, which already hides any showing
        // tooltip, so this is defense in depth rather than a live gap.
        FileCacheTooltipPopover.shared.hide()
        return true
    }

    private func merge(_ additions: [Item], into targetID: UUID) -> Bool {
        let leaves = dragItems(for: additions)
        guard !leaves.isEmpty,
              FileCachePersistenceSupport.canAdd(existingLeaves: itemCount,
                                             newLeaves: leaves.count),
              leaves.allSatisfy({ $0.id != targetID }),
              merge(leaves, into: targetID, in: &items)
        else { return false }
        cleanSelectionState()
        noteInteraction()
        return true
    }

    private func merge(_ additions: [Item], into targetID: UUID, in items: inout [Item]) -> Bool {
        for index in items.indices {
            if items[index].id == targetID {
                switch items[index].payload {
                case let .batch(children):
                    items[index] = batchItem(id: items[index].id, children: children + additions)
                case .file, .text, .link:
                    items[index] = batchItem(id: items[index].id, children: [items[index]] + additions)
                }
                return true
            }

            guard case var .batch(children) = items[index].payload else { continue }
            if merge(additions, into: targetID, in: &children) {
                items[index] = batchItem(id: items[index].id, children: children)
                return true
            }
        }
        return false
    }

    private func retireOwnedPayloads(in removed: [Item]) {
        let urls = removed.flatMap { ownedPayloadURLs(in: $0) }
        guard !urls.isEmpty else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .seconds(10 * 60)) {
            let fm = FileManager.default
            for url in urls where self.isShelfOwnedFile(url) {
                try? fm.removeItem(at: url)
            }
        }
    }

    private func discardOwnedPayloads(in removed: [Item]) {
        let candidates = removed.flatMap { ownedPayloadURLs(in: $0) }
        let referencedPaths = Set(items.flatMap { ownedPayloadURLs(in: $0) }
            .map { $0.standardizedFileURL.path })
        let discardablePaths = FileCachePersistenceSupport.discardablePayloadPaths(
            candidatePaths: candidates.map { $0.standardizedFileURL.path },
            referencedPaths: referencedPaths)
        for url in candidates where discardablePaths.contains(url.standardizedFileURL.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Payload files the shelf itself wrote (pasted images and GIFs) and may
    /// therefore delete; files the user dropped are never touched.
    private func ownedPayloadURLs(in item: Item) -> [URL] {
        switch item.payload {
        case let .file(url):
            return isShelfOwnedFile(url) ? [url] : []
        case .text, .link:
            return []
        case let .batch(items):
            return items.flatMap { ownedPayloadURLs(in: $0) }
        }
    }

    private func removeItems(_ ids: Set<UUID>, from items: inout [Item], removed: inout [Item]) {
        var kept: [Item] = []
        for item in items {
            if ids.contains(item.id) {
                removed.append(item)
                continue
            }

            guard case var .batch(children) = item.payload else {
                kept.append(item)
                continue
            }

            removeItems(ids, from: &children, removed: &removed)
            if children.isEmpty {
                expandedBatches.remove(item.id)
            } else if children.count == 1 {
                expandedBatches.remove(item.id)
                // The pile dissolves into its last item, which keeps its pin.
                if pinnedIDs.contains(item.id) { pinnedIDs.insert(children[0].id) }
                caches.put([children[0].id], in: caches.cache(of: item.id))
                kept.append(children[0])
            } else {
                kept.append(batchItem(id: item.id, children: children))
            }
        }
        items = kept
    }

    private func visibleItems(in items: [Item]) -> [Item] {
        var result: [Item] = []
        for item in items {
            result.append(item)
            if expandedBatches.contains(item.id), case let .batch(children) = item.payload {
                result.append(contentsOf: visibleItems(in: children))
            }
        }
        return result
    }

    private func selectedItems(in items: [Item]) -> [Item] {
        var result: [Item] = []
        for item in items {
            if selection.contains(item.id) { result.append(item) }
            if case let .batch(children) = item.payload {
                result.append(contentsOf: selectedItems(in: children))
            }
        }
        return result
    }

    private func appendDragLeaves(from item: Item, to result: inout [Item], seen: inout Set<UUID>) {
        switch item.payload {
        case .file, .text, .link:
            guard seen.insert(item.id).inserted else { return }
            result.append(item)
        case let .batch(items):
            for child in items {
                appendDragLeaves(from: child, to: &result, seen: &seen)
            }
        }
    }

    private func item(withID id: UUID) -> Item? {
        item(withID: id, in: items)
    }

    private func item(withID id: UUID, in items: [Item]) -> Item? {
        for item in items {
            if item.id == id { return item }
            if case let .batch(children) = item.payload,
               let found = self.item(withID: id, in: children) {
                return found
            }
        }
        return nil
    }

    private func items(withIDs ids: Set<UUID>, in items: [Item]) -> [Item] {
        var result: [Item] = []
        for item in items {
            if ids.contains(item.id) { result.append(item) }
            if case let .batch(children) = item.payload {
                result.append(contentsOf: self.items(withIDs: ids, in: children))
            }
        }
        return result
    }

    private func allIDs(in items: [Item]) -> Set<UUID> {
        var ids = Set<UUID>()
        for item in items {
            ids.insert(item.id)
            if case let .batch(children) = item.payload {
                ids.formUnion(allIDs(in: children))
            }
        }
        return ids
    }

    private func batchIDs(in items: [Item]) -> Set<UUID> {
        var ids = Set<UUID>()
        for item in items {
            if case let .batch(children) = item.payload {
                ids.insert(item.id)
                ids.formUnion(batchIDs(in: children))
            }
        }
        return ids
    }

    private func cleanSelectionState() {
        cancelRemovedPromiseTargets()
        caches.settle(items: items.map(\.id), receiving: receivingCaches)
        let survivingIDs = allIDs(in: items)
        let visibleCacheIDs = allIDs(in: currentItems)
        selection.formIntersection(visibleCacheIDs)
        if let selectionAnchor, !visibleCacheIDs.contains(selectionAnchor) {
            self.selectionAnchor = nil
        }
        expandedBatches.formIntersection(batchIDs(in: items))
        let survivingPins = pinnedIDs.intersection(survivingIDs)
        if survivingPins != pinnedIDs { pinnedIDs = survivingPins }
    }

    private func leafIDs(in items: [Item]) -> Set<UUID> {
        var ids = Set<UUID>()
        for item in items {
            if case let .batch(children) = item.payload {
                ids.formUnion(leafIDs(in: children))
            } else {
                ids.insert(item.id)
            }
        }
        return ids
    }

    private func cleanTemporaryFiles(keeping keptPaths: Set<String>, writtenBefore cutoff: Date) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: tempDir,
                                                        includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for url in entries where isShelfOwnedFile(url)
            && !FileCachePersistenceSupport.containsKeptFile(under: url.path, keptPaths: keptPaths) {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            if modified < cutoff { try? fm.removeItem(at: url) }
        }
    }

    private func cleanLegacyTemporaryFiles() {
        let legacyDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LatticeShelf", isDirectory: true)
        guard legacyDir != tempDir,
              let entries = try? FileManager.default.contentsOfDirectory(at: legacyDir,
                                                                         includingPropertiesForKeys: nil)
        else { return }
        for url in entries where url.pathExtension.lowercased() == "png" {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func isShelfOwnedFile(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        if path.hasPrefix(tempDir.standardizedFileURL.path + "/") { return true }
        guard let store = Self.storeDirectory else { return false }
        return path.hasPrefix(store.standardizedFileURL.path + "/")
    }

    private func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    // MARK: - Persistence

    /// Coalesces the saves of one mutation cycle into a single write. Gated
    /// until the restore lands so an early mutation cannot overwrite the saved
    /// shelf with a partial list.
    private func schedulePersist() {
        guard restoreCompleted, !persistScheduled else { return }
        persistScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.persistScheduled = false
            self.persistItems()
        }
    }

    private func persistItems() {
        let pinned = pinnedIDs
        // Cache by cache, which is the order they come back in.
        let persisted = caches.ids.flatMap { items(in: $0) }.map { item in
            var saved = Self.persistedItem(from: item, pinnedIDs: pinned)
            saved.cache = caches.tag(for: item.id)
            return saved
        }
        Self.persistQueue.async {
            guard let data = try? JSONEncoder().encode(persisted) else { return }
            UserDefaults.standard.set(data, forKey: DefaultsKey.shelfItems)
        }
    }

    /// Restores the saved shelf off the main thread (file checks and image
    /// thumbnails touch the disk, and this runs at launch), merges it with
    /// anything added in the meantime, then sweeps payload files that lost
    /// their item (crash between write and save, or dropped at sanitizing).
    /// A blob this build cannot read whole — one that will not decode at all,
    /// and one that decoded with entries dropped — skips both the save-back
    /// and the sweep: it is a store this build cannot read, not a shelf the
    /// user emptied, and the entries it dropped still own payload files that
    /// the blob it kept still points at.
    private func restoreItems() {
        let sweepCutoff = Date()
        let data = UserDefaults.standard.data(forKey: DefaultsKey.shelfItems)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            // The disk work (decode, existence checks, unmounted-volume
            // handling) belongs off the main thread. Turning each entry into an
            // Item does not: it builds the icon with AppKit drawing,
            // NSWorkspace and SF Symbols, which are only safe on the main
            // thread, so that step waits for the hop below.
            var sanitized: [FileCachePersistedItem] = []
            let store = FileCachePersistenceSupport.load(data)
            switch store {
            case let .items(decoded), let .partial(decoded):
                sanitized = FileCachePersistenceSupport.sanitized(decoded, fileExists: { path in
                    if FileManager.default.fileExists(atPath: path) { return true }
                    // A file on an unmounted volume is not gone: the app can
                    // launch at login before an external or network drive
                    // appears, and dropping the item here would lose it the
                    // moment the pruned list is saved back.
                    if let volumeRoot = FileCachePersistenceSupport.unmountedVolumeRoot(of: path) {
                        return !FileManager.default.fileExists(atPath: volumeRoot)
                    }
                    return false
                }, resolveBookmark: Self.resolvedBookmarkPath)
            case .unreadable:
                break
            }
            DispatchQueue.main.async {
                let restored = sanitized.compactMap { self.restoredItem(from: $0) }
                let liveItemCount = self.itemCount
                self.restoreCompleted = true
                if !restored.isEmpty {
                    var remaining = max(0, FileCachePersistenceSupport.maxLeaves - self.itemCount)
                    let keptRestored = restored.filter { item in
                        guard item.leafCount <= remaining else { return false }
                        remaining -= item.leafCount
                        return true
                    }
                    let tags = Dictionary(sanitized.map { ($0.id, $0.cache) }, uniquingKeysWith: { first, _ in first })
                    self.caches.restore(keptRestored.map { ($0.id, tags[$0.id] ?? nil) }, live: self.items.map(\.id), receiving: self.receivingCaches)
                    self.items = keptRestored + self.items
                    let restoredPins = Self.pinnedIDs(in: sanitized)
                        .intersection(self.allIDs(in: keptRestored))
                    if !restoredPins.isEmpty { self.pinnedIDs.formUnion(restoredPins) }
                    self.startContentThumbnails(for: keptRestored)
                }
                // A store this build could not read whole is not an empty
                // shelf, and it is not the shelf either. Saving over it and
                // sweeping the payload files it still references would turn
                // entries this build cannot read into permanent loss — the
                // dropped entry's file is still there and still referenced,
                // unlike a `sanitized` drop, whose file is gone by definition.
                // Both wait for a launch that can read the store again.
                guard case .items = store else { return }
                if FileCachePersistenceSupport.needsPersistAfterRestore(
                    restoredIsEmpty: restored.isEmpty,
                    liveItemCount: liveItemCount) {
                    self.schedulePersist()
                }
                let keptPaths = Set(self.items.flatMap { self.ownedPayloadURLs(in: $0) }
                    .map(\.standardizedFileURL.path))
                DispatchQueue.global(qos: .utility).async {
                    self.sweepOwnedFiles(keeping: keptPaths, writtenBefore: sweepCutoff)
                }
            }
        }
    }

    private static func persistedItem(from item: Item, pinnedIDs: Set<UUID>) -> FileCachePersistedItem {
        let pinned = pinnedIDs.contains(item.id)
        switch item.payload {
        case let .file(url):
            return FileCachePersistedItem(id: item.id, kind: .file, title: item.title,
                                      path: url.path, bookmark: item.bookmark, pinned: pinned)
        case let .text(text):
            return FileCachePersistedItem(id: item.id, kind: .text, title: item.title, text: text,
                                      pinned: pinned)
        case let .link(url):
            return FileCachePersistedItem(id: item.id, kind: .link, title: item.title,
                                      url: url.absoluteString, pinned: pinned)
        case let .batch(children):
            return FileCachePersistedItem(id: item.id, kind: .batch, title: item.title,
                                      children: children.map { persistedItem(from: $0, pinnedIDs: pinnedIDs) },
                                      pinned: pinned)
        }
    }

    private static func pinnedIDs(in persisted: [FileCachePersistedItem]) -> Set<UUID> {
        persisted.reduce(into: Set<UUID>()) { ids, item in
            if item.pinned == true { ids.insert(item.id) }
            ids.formUnion(pinnedIDs(in: item.children ?? []))
        }
    }

    private func restoredItem(from persisted: FileCachePersistedItem) -> Item? {
        switch persisted.kind {
        case .file:
            guard let path = persisted.path else { return nil }
            return fileItem(for: URL(fileURLWithPath: path), id: persisted.id,
                            title: persisted.title.isEmpty ? nil : persisted.title,
                            bookmark: persisted.bookmark)
        case .text:
            guard let text = persisted.text else { return nil }
            let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
            let title = persisted.title.isEmpty ? String(firstLine.prefix(48)) : persisted.title
            return Item(id: persisted.id, payload: .text(text), title: title,
                        icon: symbol("doc.plaintext"), isImage: false)
        case .link:
            guard let raw = persisted.url, let url = URL(string: raw) else { return nil }
            let title = persisted.title.isEmpty ? (url.host ?? url.absoluteString) : persisted.title
            return Item(id: persisted.id, payload: .link(url), title: title,
                        icon: symbol("link"), isImage: false)
        case .batch:
            let children = (persisted.children ?? []).compactMap { restoredItem(from: $0) }
            guard !children.isEmpty else { return nil }
            guard children.count > 1 else { return children[0] }
            return batchItem(id: persisted.id, children: children)
        }
    }

    /// Deletes shelf-written payload files no restored item references, plus
    /// the temp dirs earlier versions used for pasted images. Only files
    /// written before the reference snapshot are touched: the sweep runs on a
    /// background queue, and a payload pasted between the snapshot and the
    /// enumeration must not be deleted out from under its fresh item.
    private func sweepOwnedFiles(keeping keptPaths: Set<String>, writtenBefore cutoff: Date) {
        let fm = FileManager.default
        if let store = Self.storeDirectory,
           let entries = try? fm.contentsOfDirectory(at: store,
                                                     includingPropertiesForKeys: [.contentModificationDateKey]) {
            for url in entries where !FileCachePersistenceSupport.containsKeptFile(under: url.path, keptPaths: keptPaths) {
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? .distantPast
                if modified < cutoff {
                    try? fm.removeItem(at: url)
                }
            }
        }
        cleanTemporaryFiles(keeping: keptPaths, writtenBefore: cutoff)
        cleanLegacyTemporaryFiles()
    }

    // MARK: - Panel

    /// The shortcut closes what it opened, in the island or in the window.
    func toggle() {
        if isVisible { hide() } else if !NotchService.shared.openShelf(toggle: true) { showWindow() }
    }

    /// With the option on and Finder in front, the shortcut brings the
    /// selected files along, like dragging them onto the shelf. Without a
    /// selection it keeps toggling, so the shortcut still closes the shelf.
    func handleShortcut() {
        guard shortcutMayAddFinderSelection,
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        else {
            shortcutSelectionRequests.invalidate()
            toggle()
            return
        }
        let ticket = shortcutSelectionRequests.begin()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let urls = FinderBridge.selectionURLs()
            DispatchQueue.main.async {
                guard let self else { return }
                switch self.shortcutSelectionRequests.resolve(
                    ticket, urls: urls, stillAllowed: self.shortcutMayAddFinderSelection,
                    shelvedPaths: self.shelvedFilePaths) {
                case .discard:
                    return
                case .toggle:
                    self.toggle()
                case let .add(urls):
                    // A selection larger than the shelf holds is refused before
                    // every file gets an icon, a thumbnail and a bookmark on the
                    // main thread only to be thrown away.
                    guard FileCachePersistenceSupport.canAdd(existingLeaves: self.itemCount,
                                                         newLeaves: urls.count) else {
                        NSSound.beep()
                        self.toggle()
                        return
                    }
                    if self.addFiles(urls) { self.summon() } else { self.toggle() }
                }
            }
        }
    }

    /// The paths of the files on the shelf, piles included.
    private var shelvedFilePaths: Set<String> {
        Set(dragItems(for: items).compactMap { item -> String? in
            guard case let .file(url) = item.payload else { return nil }
            return url.standardizedFileURL.path
        })
    }

    private var shortcutMayAddFinderSelection: Bool {
        let defaults = UserDefaults.standard
        return AppFeature.shelf.isAvailable
            && defaults.bool(forKey: DefaultsKey.shelfEnabled)
            && defaults.bool(forKey: DefaultsKey.shelfShortcutEnabled)
            && defaults.bool(forKey: DefaultsKey.shelfShortcutAddsFinderSelection)
    }

    func togglePin() {
        guard isVisible else { return }
        isPinned.toggle()
        if isPinned {
            cancelAutoHide()
        } else {
            scheduleAutoHideIfIdle()
        }
    }

    /// Opens File Cache where its settings say: on its page in the Dynamic
    /// Island, or in the window.
    func summon(origin: CapturePresentationRouting.Origin = .external) {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else { return }
        if NotchService.shared.openShelf(origin: origin) {
            if isVisible { hide() }
            return
        }
        showWindow()
    }

    /// Brings the window to the pointer. The drop zone under the menu bar
    /// steps aside while it is up and comes back when it closes.
    func showWindow() {
        guard AppFeature.shelf.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled) else { return }
        let panel = ensurePanel()
        cancelAutoHide()
        edgePeekEndWork?.cancel()
        edgePeekEndWork = nil
        edgePeekMatch = nil
        let arriving = !isVisible
        panelLeaving = false
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1
        let place = placeAtPointer()
        if arriving {
            stage.place(place, expanded: false)
            stage.arrive(from: NSEvent.mouseLocation)
            panel.orderFrontRegardless()
        } else {
            stage.grow(into: place, expanded: false)
        }
        updatePointerInsidePanel()
        scheduleAutoHideIfIdle()
        scheduleDockedSync()
    }

    func hide() {
        resetAutoHide()
        isPinned = false
        dismissPanel()
        scheduleDockedSync()
    }

    /// Lets the window fade as it goes. It counts as closed from here on, so
    /// a drag or the shortcut can bring it back at once.
    private func dismissPanel() {
        FileCacheTooltipPopover.shared.hide()
        guard let panel, isVisible else { return }
        guard !FileCacheWindowStage.reduceMotion else {
            panel.orderOut(nil)
            leaveEmptyCache()
            return
        }
        panelLeaving = true
        panel.ignoresMouseEvents = true
        stage.leave()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = FileCacheWindowStage.leaving
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, self.panelLeaving else { return }
            self.panelLeaving = false
            panel.orderOut(nil)
            panel.alphaValue = 1
            self.leaveEmptyCache()
        }
    }

    /// Opens the pile into the grid, or puts the grid away again.
    func setWindowExpanded(_ expanded: Bool) {
        guard isVisible, expanded != stage.expanded, !expanded || !currentItems.isEmpty else { return }
        noteInteraction()
        FileCacheTooltipPopover.shared.hide()
        if !expanded { clearSelection() }
        fitWindow(expanded: expanded)
    }

    /// Handles the floating panel's explicit close button. Automatic hiding,
    /// shortcut toggling and collapsing the docked shelf keep their contents.
    func close() {
        let cache = caches.current
        hide()
        guard UserDefaults.standard.bool(forKey: DefaultsKey.shelfClearOnClose) else { return }
        // Its files stay on it while it fades.
        DispatchQueue.main.asyncAfter(deadline: .now() + FileCacheWindowStage.leaving) { [weak self] in self?.clear(cache) }
    }

    func noteInteraction() {
        guard isVisible else { return }
        edgePeekEndWork?.cancel()
        edgePeekEndWork = nil
        // Anything landing during an edge peek (a drop, a paste, any other
        // addition that reaches here) graduates it to an ordinary panel,
        // clearing `edgePeekMatch` (which `shouldHoldOpen` also checks)
        // before the idle timer below is armed, so the timer evaluates the
        // post-graduation state, not the peek's own hold. It also slides
        // the rest of the way onto screen, so a caught item does not sit
        // two-thirds off screen for the whole auto-hide delay.
        if let match = edgePeekMatch {
            edgePeekMatch = nil
            revealEdgePeek(match: match)
        }
        scheduleAutoHideIfIdle()
    }

    func setPointerInsidePanel(_ inside: Bool) {
        pointerInsidePanel = inside
        if inside {
            cancelAutoHide()
        } else {
            scheduleAutoHideIfIdle()
        }
    }

    func setDropTargeted(_ targeted: Bool) {
        guard dropTargeted != targeted else { return }
        dropTargeted = targeted
        if targeted {
            cancelAutoHide()
        } else {
            scheduleAutoHideIfIdle()
        }
    }

    func beginInteraction() {
        interactionDepth += 1
        cancelAutoHide()
    }

    func endInteraction() {
        interactionDepth = max(0, interactionDepth - 1)
        scheduleAutoHideIfIdle()
    }

    private func resetAutoHide() {
        cancelAutoHide()
        pointerInsidePanel = false
        dropTargeted = false
        interactionDepth = 0
        // A peek can be dismissed by paths other than its own retreat rule
        // (an explicit hide, a settings toggle turning the feature off mid
        // peek); clearing its state here too keeps the panel from being
        // stranded in its off-screen peek position with no way back.
        edgePeekEndWork?.cancel()
        edgePeekEndWork = nil
        edgePeekMatch = nil
    }

    private func cancelAutoHide() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
    }

    private var shouldHoldOpen: Bool {
        isPinned || !items.isEmpty || pointerInsidePanel || dropTargeted || interactionDepth > 0
            || edgePeekMatch != nil
    }

    private func scheduleAutoHideIfIdle() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        guard isVisible, !shouldHoldOpen else { return }

        autoHideTimer = Timer.scheduledTimer(withTimeInterval: autoHideDelay, repeats: false) { [weak self] _ in
            self?.autoHideIfIdle()
        }
        autoHideTimer?.tolerance = 0.5
    }

    private func autoHideIfIdle() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        updatePointerInsidePanel()
        guard isVisible else { return }
        guard !shouldHoldOpen else {
            scheduleAutoHideIfIdle()
            return
        }
        hide()
    }

    private func updatePointerInsidePanel() {
        pointerInsidePanel = isVisible && stage.frame.contains(NSEvent.mouseLocation)
    }

    /// Re-fits the window to its content after items change while it's on
    /// screen, once for everything one turn changes.
    private func scheduleRefit() {
        DispatchQueue.main.async { [weak self] in self?.refitIfVisible() }
    }

    /// Keeps the docked shelf in step with the items: appears with the first
    /// one, re-anchors as its height changes, and hides when the last leaves.
    /// Deferred so SwiftUI has laid the new content out before we measure.
    private func scheduleDockedSync() {
        DispatchQueue.main.async { [weak self] in self?.syncDockedShelf() }
    }

    private func refitIfVisible() {
        guard isVisible, edgePeekMatch == nil else { return }
        // An empty cache keeps the grid while there are others to go back to.
        fitWindow(expanded: stage.expanded && (!currentItems.isEmpty || caches.ids.count > 1))
    }

    private func windowSize(expanded: Bool) -> CGSize {
        expanded
            ? FileCacheWindowLayout.gridSize(tileCount: visibleItems.count)
            : FileCacheWindowLayout.compact
    }

    private func fitWindow(expanded: Bool) {
        let current = stage.frame
        func overlap(_ screen: NSScreen) -> CGFloat {
            let shared = screen.frame.intersection(current)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        let screen = NSScreen.screens.max { overlap($0) < overlap($1) }
        stage.grow(into: FileCacheWindowLayout.frame(size: windowSize(expanded: expanded), from: current,
                                                 visible: screen?.visibleFrame ?? NSScreen.pointerVisibleFrame),
                   expanded: expanded)
    }

    /// Under the pointer, for the pile it always opens as.
    private func placeAtPointer() -> CGRect {
        let size = FileCacheWindowLayout.compact
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.pointerVisibleFrame
        let x = min(max(screen.minX + 8, mouse.x - size.width / 2), screen.maxX - size.width - 8)
        let y = min(max(screen.minY + 8, mouse.y - size.height - 16), screen.maxY - size.height - 8)
        return CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = KeyableFileCachePanel(contentRect: .zero,
                                      styleMask: [.borderless, .nonactivatingPanel],
                                      backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.becomesKeyOnlyIfNeeded = true
        panel.registerForDraggedTypes(Self.tileDropTypes)
        panel.hasShadow = false
        // Not movable by background: dragging a tile must start an item drag,
        // not move the whole panel.
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingController(rootView: FileCacheWindowView(stage: stage).environmentObject(self))
        host.sizingOptions = []
        panel.contentViewController = host
        self.panel = panel
        stage.panel = panel
        return panel
    }
}
