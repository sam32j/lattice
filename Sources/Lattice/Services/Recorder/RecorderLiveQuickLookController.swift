// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import AVFoundation
import AVKit
import CryptoKit
import UniformTypeIdentifiers

/// Instant Quick Look player for screen recordings that carry a `-pointer.bin`
/// sidecar. Uses `RecorderComposer`'s live `AVVideoComposition` to draw the
/// pointer in real time with zero re-encoding and 1x disk usage, while keeping
/// the untouched master `.mov` clean for the Recorder Editor.
final class RecorderLiveQuickLookController: NSObject, NSWindowDelegate {
    static let shared = RecorderLiveQuickLookController()

    private var panel: NSPanel?
    private var player: AVPlayer?
    private var playerView: AVPlayerView?
    private var compositionTask: Task<Void, Never>?
    private var keyMonitor: Any?
    private var ownerClickMonitor: Any?
    private weak var owner: NSWindow?
    private var onDismiss: (() -> Void)?

    var presentationWindow: NSWindow? { panel }
    var isVisible: Bool { panel?.isVisible == true }
    func isOwned(by window: NSWindow) -> Bool { owner === window }
    var protectedWindowIDs: Set<CGWindowID> {
        guard let panel, panel.isVisible, panel.windowNumber > 0 else { return [] }
        return [CGWindowID(panel.windowNumber)]
    }

    private override init() { super.init() }

    @discardableResult
    func show(url: URL, pointerURL: URL, owner: NSWindow?, onDismiss: (() -> Void)?) -> Bool {
        close()
        self.owner = owner
        self.onDismiss = onDismiss

        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        self.player = player

        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
        view.videoGravity = .resizeAspect
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        self.playerView = view

        let screen = owner?.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let initialSize = Self.panelSize(for: CGSize(width: 16, height: 10), in: visible)
        let frame = NSRect(
            x: visible.midX - initialSize.width / 2,
            y: visible.midY - initialSize.height / 2,
            width: initialSize.width,
            height: initialSize.height
        )

        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .black
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.level = ScreenshotWindowLayering.previewLevel(above: owner)
        panel.contentView = view
        panel.delegate = self
        self.panel = panel

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let self, self.isVisible,
                  event.window === panel || (self.owner != nil && event.window === self.owner) else { return event }
            if event.keyCode == 53 || ScreenshotWindowLayering.isQuickLookShortcut(event) {
                self.close()
                return nil
            }
            return event
        }
        ownerClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self, weak owner] event in
            guard let self, self.isVisible, event.window === owner else { return event }
            NSApp.activate(ignoringOtherApps: true)
            self.close()
            return nil
        }

        // Attach the live pointer composition asynchronously (~30-50ms, zero
        // re-encoding) and resize the window to match the video's aspect ratio.
        compositionTask = Task { @MainActor [weak self, weak panel] in
            let pointerData = await Task.detached(priority: .userInitiated) {
                try? Data(contentsOf: pointerURL)
            }.value
            guard !Task.isCancelled, let self, self.panel === panel else { return }
            let track = RecorderPointerTrack.decoded(pointerData)

            guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first,
                  let durationTime = try? await asset.load(.duration),
                  !Task.isCancelled, self.panel === panel
            else {
                player.play()
                return
            }
            let duration = max(0, CMTimeGetSeconds(durationTime))
            let naturalSize = (try? await videoTrack.load(.naturalSize)) ?? .zero
            let preferredTransform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
            let sourceSize = RecorderSupport.videoGeometry(
                naturalSize: naturalSize,
                preferredTransform: preferredTransform).size
            let nominalRate = (try? await videoTrack.load(.nominalFrameRate)) ?? 60
            let frameRate = max(1, Int(nominalRate.rounded()))

            if sourceSize.width > 0, sourceSize.height > 0, let panel {
                let targetVisible = panel.screen?.visibleFrame ?? visible
                let fitted = Self.panelSize(for: sourceSize, in: targetVisible)
                let centered = NSRect(
                    x: targetVisible.midX - fitted.width / 2,
                    y: targetVisible.midY - fitted.height / 2,
                    width: fitted.width,
                    height: fitted.height
                )
                panel.setFrame(centered, display: true)
            }

            if !track.isEmpty, duration > 0, sourceSize.width > 0, sourceSize.height > 0,
               let plan = RecorderComposer.makePlan(
                   document: RecorderEditDocument().applying(.raw),
                   track: track,
                   sourceSize: sourceSize,
                   frameRate: frameRate,
                   duration: duration) {
                let composer = RecorderComposer(plan: plan)
                let composition = await RecorderComposer.videoComposition(
                    track: videoTrack,
                    asset: asset,
                    duration: CMTime(seconds: duration, preferredTimescale: 600),
                    frameRate: frameRate,
                    composer: composer,
                    sourceSize: sourceSize,
                    outputSize: composer.canvasSize)
                if !Task.isCancelled, self.panel === panel {
                    item.videoComposition = composition
                }
            }
            if !Task.isCancelled, self.panel === panel {
                player.play()
            }
        }

        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }

    func close() {
        let completion = onDismiss
        onDismiss = nil
        let returnFocus = panel?.isKeyWindow == true
        compositionTask?.cancel()
        compositionTask = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let ownerClickMonitor { NSEvent.removeMonitor(ownerClickMonitor) }
        ownerClickMonitor = nil

        player?.pause()
        if let panel {
            panel.delegate = nil
            fadeOut(panel, player: player, view: playerView)
        }
        player = nil
        playerView = nil
        panel = nil
        let ownerWindow = owner
        owner = nil
        if returnFocus, let ownerWindow, ownerWindow.isVisible {
            ownerWindow.makeKey()
        }
        completion?()
    }

    /// Leaves the way the system's own Quick Look does. The picture stays until
    /// the window is gone: taken out first, it left a black one behind.
    private func fadeOut(_ panel: NSPanel, player: AVPlayer?, view: AVPlayerView?) {
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
            panel.contentView = nil
            view?.player = nil
            player?.replaceCurrentItem(with: nil)
        })
    }

    private static func panelSize(for contentSize: CGSize, in visibleFrame: NSRect) -> CGSize {
        let maxW = max(360, visibleFrame.width * 0.78)
        let maxH = max(260, visibleFrame.height * 0.78)
        guard contentSize.width > 0, contentSize.height > 0 else {
            return CGSize(width: min(860, maxW), height: min(540, maxH))
        }
        let scale = min(1, min(maxW / contentSize.width, maxH / contentSize.height))
        let w = max(360, (contentSize.width * scale).rounded())
        let h = max(240, (contentSize.height * scale).rounded())
        return CGSize(width: w, height: h)
    }
}

private enum RecorderDragCacheState {
    static let lock = NSLock()
    static var inFlight: [String: Task<URL?, Never>] = [:]
    static var deletedGeneration: [String: UInt64] = [:]
    static var clearAllGeneration: UInt64 = 0
}

/// A stored recording never shows the pointer: it is kept beside the movie, so
/// the editor can still smooth or hide it, and drawn whenever the recording is
/// played. A file that leaves Lattice has no such player, so what is saved,
/// copied, shared, opened elsewhere or dragged out is a finished copy with the
/// pointer drawn into it.
extension RecorderTakeStore {
    static func keepsPointerApart(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: sidecarPointerURL(for: url).path)
    }

    /// The recording as a file for elsewhere, when nothing is left to draw.
    static func finishedRecordingIfReady(for url: URL) -> URL? {
        guard keepsPointerApart(url) else { return url }
        guard let rendered = cachedRenderedDragURL(for: url),
              FileManager.default.fileExists(atPath: rendered.path) else { return nil }
        return rendered
    }

    /// The recording as a file for elsewhere, waiting for the pointer to be
    /// drawn. The recording itself is the answer only when that fails: a movie
    /// without its pointer still beats no movie.
    static func finishedRecording(for url: URL) async -> URL {
        if let ready = finishedRecordingIfReady(for: url) { return ready }
        return await pointerRender(for: url)?.value ?? url
    }

    /// Returns an `NSItemProvider` backed by a real `public.file-url` so drags
    /// from the Recent Captures carousel and recording preview drop reliably
    /// into Finder, browsers, Electron/chat apps, and editors.
    ///
    /// When a recording carries a `-pointer.bin` sidecar, returns the
    /// pre-rendered pointer-composited `.mp4` from `Lattice-Drag-Cache`
    /// immediately on a cache hit, and falls back to deferred off-main-thread
    /// pointer composition on a cache miss so dragged recordings never drop
    /// their cursor overlay.
    static func dragItemProvider(for url: URL) -> NSItemProvider {
        if let ready = finishedRecordingIfReady(for: url) {
            return NSItemProvider(contentsOf: ready) ?? NSItemProvider()
        }
        let render = pointerRender(for: url)
        let provider = NSItemProvider()
        provider.suggestedName = "\(url.deletingPathExtension().lastPathComponent).mp4"
        provider.registerFileRepresentation(forTypeIdentifier: UTType.mpeg4Movie.identifier,
                                            fileOptions: [],
                                            visibility: .all) { completion in
            Task.detached(priority: .userInitiated) {
                if let rendered = await render?.value {
                    completion(rendered, false, nil)
                } else {
                    completion(nil, false, CocoaError(.fileWriteUnknown))
                }
            }
            return nil
        }
        return provider
    }

    /// Draws the pointer into a copy ahead of time, so that saving, copying
    /// and dragging a recording do not have to wait for it.
    static func prewarmDragRender(for url: URL) {
        guard finishedRecordingIfReady(for: url) == nil else { return }
        _ = pointerRender(for: url)
    }

    /// The one render of this recording: whoever asks while it runs waits for
    /// the same file instead of starting a second export.
    private static func pointerRender(for url: URL) -> Task<URL?, Never>? {
        guard keepsPointerApart(url), let cachedURL = cachedRenderedDragURL(for: url) else { return nil }
        let sourceKey = url.standardizedFileURL.path
        let jobKey = cachedURL.path
        return RecorderDragCacheState.lock.withLock {
            if let running = RecorderDragCacheState.inFlight[jobKey] { return running }
            let startClearGen = RecorderDragCacheState.clearAllGeneration
            let startPathGen = RecorderDragCacheState.deletedGeneration[sourceKey] ?? 0
            let task = Task.detached(priority: .userInitiated) { () -> URL? in
                defer {
                    RecorderDragCacheState.lock.withLock {
                        _ = RecorderDragCacheState.inFlight.removeValue(forKey: jobKey)
                    }
                }
                let manager = FileManager.default
                let cacheDir = dragCacheDirectory
                // The copy it is drawn from stays here too: among the private
                // takes it could be cleared away as nobody's while in use.
                let work = cacheDir.appendingPathComponent(".\(UUID().uuidString)", isDirectory: true)
                do {
                    try manager.createDirectory(at: work, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
                } catch { return nil }
                defer { try? manager.removeItem(at: work) }
                let renderTake = Take(id: UUID(), folder: work)
                guard RecorderTakeStore.shared.importVideo(at: url, into: renderTake) else { return nil }
                let rendered = work.appendingPathComponent("finished.mp4")
                let failure = await RecorderExporter().export(
                    take: renderTake,
                    document: RecorderEditDocument().applying(.raw),
                    output: .video,
                    to: rendered,
                    progress: { _ in }
                )
                guard failure == nil, manager.fileExists(atPath: rendered.path) else { return nil }
                let stillValid = RecorderDragCacheState.lock.withLock {
                    RecorderDragCacheState.clearAllGeneration == startClearGen
                        && (RecorderDragCacheState.deletedGeneration[sourceKey] ?? 0) == startPathGen
                }
                guard stillValid, manager.fileExists(atPath: url.path) else { return nil }
                let folder = cachedURL.deletingLastPathComponent()
                try? manager.removeItem(at: folder)
                do {
                    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
                    try manager.moveItem(at: rendered, to: cachedURL)
                } catch { return nil }
                pruneDragCache(in: cacheDir)
                return cachedURL
            }
            RecorderDragCacheState.inFlight[jobKey] = task
            return task
        }
    }

    /// Deletes any cached pointer-composited drag export for `url` and prevents
    /// any in-flight render for `url` from publishing after deletion.
    static func removeCachedDragRender(for url: URL) {
        let sourceKey = url.standardizedFileURL.path
        RecorderDragCacheState.lock.withLock {
            RecorderDragCacheState.deletedGeneration[sourceKey, default: 0] &+= 1
        }
        let prefix = cacheFilePrefix(for: url)
        let cacheDir = dragCacheDirectory
        DispatchQueue.global(qos: .utility).async {
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: cacheDir, includingPropertiesForKeys: nil
            ) else { return }
            for item in items where item.lastPathComponent.hasPrefix(prefix) {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }

    /// Removes all cached drag renders and invalidates all in-flight renders.
    static func removeAllCachedDragRenders() {
        RecorderDragCacheState.lock.withLock {
            RecorderDragCacheState.clearAllGeneration &+= 1
        }
        let cacheDir = dragCacheDirectory
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.removeItem(at: cacheDir)
        }
    }

    private static var dragCacheDirectory: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("Lattice-Drag-Cache", isDirectory: true)
    }

    private static func cacheFilePrefix(for url: URL) -> String {
        let stem = url.deletingPathExtension().lastPathComponent
        let hash = SHA256.hash(data: Data(url.standardizedFileURL.path.utf8))
            .prefix(6).map { String(format: "%02x", $0) }.joined()
        return "\(stem)-\(hash)-"
    }

    /// In a folder of its own, so the file goes out under the recording's name.
    private static func cachedRenderedDragURL(for url: URL) -> URL? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let mtime = attrs[.modificationDate] as? Date else {
            return nil
        }
        let stamp = Int(mtime.timeIntervalSince1970)
        return dragCacheDirectory
            .appendingPathComponent("\(cacheFilePrefix(for: url))\(stamp)", isDirectory: true)
            .appendingPathComponent("\(url.deletingPathExtension().lastPathComponent).mp4")
    }

    private static func pruneDragCache(in directory: URL, maxFiles: Int = 10, maxAge: TimeInterval = 86_400) {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-maxAge)
        let sorted = items.sorted { lhs, rhs in
            let d0 = (try? lhs.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            let d1 = (try? rhs.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            return d0 > d1
        }
        for (index, item) in sorted.enumerated() {
            let mtime = (try? item.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            if index >= maxFiles || mtime < cutoff {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }
}
