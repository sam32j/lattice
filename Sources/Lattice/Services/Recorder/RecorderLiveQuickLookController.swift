// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import AVFoundation
import AVKit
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

extension RecorderTakeStore {
    /// Returns an `NSItemProvider` that starts dragging immediately and, when
    /// the recording has a `-pointer.bin` sidecar, composes the raw pointer
    /// track on demand only when a drop destination requests the file.
    static func dragItemProvider(for url: URL) -> NSItemProvider {
        let pointerURL = sidecarPointerURL(for: url)
        guard FileManager.default.fileExists(atPath: pointerURL.path) else {
            return NSItemProvider(contentsOf: url) ?? NSItemProvider()
        }
        let type = UTType(filenameExtension: url.pathExtension.lowercased()) ?? .quickTimeMovie
        let provider = NSItemProvider()
        provider.suggestedName = url.deletingPathExtension().lastPathComponent
        provider.registerFileRepresentation(
            forTypeIdentifier: type.identifier,
            fileOptions: [],
            visibility: .all
        ) { completion in
            let progress = Progress(totalUnitCount: 100)
            Task.detached(priority: .userInitiated) {
                let tempDir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Lattice-Drag-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                let outputURL = tempDir.appendingPathComponent(url.lastPathComponent)
                guard let renderTake = RecorderTakeStore.shared.importVideo(at: url) else {
                    try? FileManager.default.removeItem(at: tempDir)
                    completion(url, false, nil)
                    return
                }
                defer { RecorderTakeStore.shared.delete(renderTake) }
                let rawDocument = RecorderEditDocument().applying(.raw)
                let exporter = RecorderExporter()
                let failure = await exporter.export(
                    take: renderTake,
                    document: rawDocument,
                    output: .video,
                    to: outputURL,
                    progress: { fraction in
                        progress.completedUnitCount = Int64((fraction * 100).rounded())
                    }
                )
                if failure == nil, FileManager.default.fileExists(atPath: outputURL.path) {
                    completion(outputURL, false, nil)
                    // NSItemProvider copies the yielded file synchronously before
                    // `completion` returns when `openInPlace` is false.
                    try? FileManager.default.removeItem(at: tempDir)
                } else {
                    try? FileManager.default.removeItem(at: tempDir)
                    completion(url, false, nil)
                }
            }
            return progress
        }
        return provider
    }
}
