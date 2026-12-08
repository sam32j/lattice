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
        player?.replaceCurrentItem(with: nil)
        player = nil
        playerView?.player = nil
        playerView = nil

        if let panel {
            panel.delegate = nil
            panel.orderOut(nil)
            panel.contentView = nil
        }
        panel = nil
        let ownerWindow = owner
        owner = nil
        if returnFocus, let ownerWindow, ownerWindow.isVisible {
            ownerWindow.makeKey()
        }
        completion?()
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
    static var inFlight: Set<String> = []
    static var deletedGeneration: [String: UInt64] = [:]
    static var clearAllGeneration: UInt64 = 0
}

extension RecorderTakeStore {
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
        let pointerURL = sidecarPointerURL(for: url)
        guard FileManager.default.fileExists(atPath: pointerURL.path) else {
            return NSItemProvider(contentsOf: url) ?? NSItemProvider()
        }
        if let cached = cachedRenderedDragURL(for: url),
           FileManager.default.fileExists(atPath: cached.path),
           let provider = NSItemProvider(contentsOf: cached) {
            return provider
        }
        prewarmDragRender(for: url)
        let provider = NSItemProvider()
        provider.suggestedName = "\(url.deletingPathExtension().lastPathComponent).mp4"
        provider.registerFileRepresentation(forTypeIdentifier: UTType.mpeg4Movie.identifier,
                                            fileOptions: [],
                                            visibility: .all) { completion in
            Task.detached(priority: .userInitiated) {
                if let cached = cachedRenderedDragURL(for: url),
                   FileManager.default.fileExists(atPath: cached.path) {
                    completion(cached, false, nil)
                    return
                }
                let cacheDir = dragCacheDirectory
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                let outURL = cacheDir.appendingPathComponent("\(UUID().uuidString).mp4")
                guard let renderTake = RecorderTakeStore.shared.importVideo(at: url) else {
                    completion(nil, false, CocoaError(.fileReadUnknown))
                    return
                }
                defer { RecorderTakeStore.shared.delete(renderTake) }
                let rawDocument = RecorderEditDocument().applying(.raw)
                let exporter = RecorderExporter()
                let failure = await exporter.export(
                    take: renderTake,
                    document: rawDocument,
                    output: .video,
                    to: outURL,
                    progress: { _ in }
                )
                guard failure == nil, FileManager.default.fileExists(atPath: outURL.path) else {
                    try? FileManager.default.removeItem(at: outURL)
                    completion(nil, false, CocoaError(.fileWriteUnknown))
                    return
                }
                completion(outURL, false, nil)
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3600) {
                    try? FileManager.default.removeItem(at: outURL)
                }
            }
            return nil
        }
        return provider
    }

    /// Pre-renders a pointer-composited `.mp4` into `Lattice-Drag-Cache` on a
    /// background task so subsequent drags carry both a real `public.file-url`
    /// and the cursor overlay with zero drag lag.
    static func prewarmDragRender(for url: URL) {
        let pointerURL = sidecarPointerURL(for: url)
        guard FileManager.default.fileExists(atPath: pointerURL.path),
              let cachedURL = cachedRenderedDragURL(for: url),
              !FileManager.default.fileExists(atPath: cachedURL.path) else {
            return
        }
        let sourceKey = url.standardizedFileURL.path
        let jobKey = cachedURL.path
        let (shouldStart, startClearGen, startPathGen) = RecorderDragCacheState.lock.withLock {
            let inserted = RecorderDragCacheState.inFlight.insert(jobKey).inserted
            return (inserted,
                    RecorderDragCacheState.clearAllGeneration,
                    RecorderDragCacheState.deletedGeneration[sourceKey] ?? 0)
        }
        guard shouldStart else { return }

        Task.detached(priority: .userInitiated) {
            defer {
                RecorderDragCacheState.lock.withLock {
                    _ = RecorderDragCacheState.inFlight.remove(jobKey)
                }
            }
            let cacheDir = cachedURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            let tmpURL = cacheDir.appendingPathComponent(".\(UUID().uuidString).tmp.mp4")
            defer { try? FileManager.default.removeItem(at: tmpURL) }

            guard let renderTake = RecorderTakeStore.shared.importVideo(at: url) else { return }
            defer { RecorderTakeStore.shared.delete(renderTake) }

            let rawDocument = RecorderEditDocument().applying(.raw)
            let exporter = RecorderExporter()
            let failure = await exporter.export(
                take: renderTake,
                document: rawDocument,
                output: .video,
                to: tmpURL,
                progress: { _ in }
            )
            guard failure == nil, FileManager.default.fileExists(atPath: tmpURL.path) else { return }
            let stillValid = RecorderDragCacheState.lock.withLock {
                RecorderDragCacheState.clearAllGeneration == startClearGen
                    && (RecorderDragCacheState.deletedGeneration[sourceKey] ?? 0) == startPathGen
            }
            guard stillValid, FileManager.default.fileExists(atPath: url.path) else { return }
            try? FileManager.default.removeItem(at: cachedURL)
            try? FileManager.default.moveItem(at: tmpURL, to: cachedURL)
            pruneDragCache(in: cacheDir)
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
            for item in items where item.lastPathComponent.hasPrefix(prefix) && item.pathExtension == "mp4" {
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

    private static func cachedRenderedDragURL(for url: URL) -> URL? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let mtime = attrs[.modificationDate] as? Date else {
            return nil
        }
        let stamp = Int(mtime.timeIntervalSince1970)
        return dragCacheDirectory.appendingPathComponent("\(cacheFilePrefix(for: url))\(stamp).mp4")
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
