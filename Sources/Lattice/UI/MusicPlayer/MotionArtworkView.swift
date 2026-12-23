// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AVFoundation
import SwiftUI

/// An album's moving cover, looping without sound. It stands still while the
/// song is paused, and is not drawn at all where motion or power is to be
/// saved; the still cover beneath it shows instead.
struct MotionArtworkView: View {
    let cover: MotionArtworkService.Cover?
    let isPlaying: Bool
    /// For a window over the lock screen.
    var ignoresOcclusion = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        ZStack {
            if let cover, !reduceMotion, !lowPower {
                MotionArtworkSurface(file: cover.file, isPlaying: isPlaying, ignoresOcclusion: ignoresOcclusion)
                    .id(cover.file)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.5), value: cover)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MotionArtworkSurface: NSViewRepresentable {
    let file: URL
    let isPlaying: Bool
    let ignoresOcclusion: Bool

    func makeNSView(context: Context) -> MotionArtworkLayerView {
        MotionArtworkLayerView(file: file, ignoresOcclusion: ignoresOcclusion)
    }
    func updateNSView(_ view: MotionArtworkLayerView, context: Context) { view.isPlaying = isPlaying }
    static func dismantleNSView(_ view: MotionArtworkLayerView, coordinator: ()) { view.stop() }
}

final class MotionArtworkLayerView: NSView {
    private let player = AVQueuePlayer()
    private let surface = AVPlayerLayer()
    /// Over the lock screen macOS may count a window as covered while it is
    /// in plain sight.
    private let ignoresOcclusion: Bool
    private var looper: AVPlayerLooper?
    private var ready: NSKeyValueObservation?
    private var occlusion: NSObjectProtocol?

    var isPlaying = false { didSet { if isPlaying != oldValue { sync() } } }

    /// `composition` lays each frame out for a place of another shape.
    init(file: URL, ignoresOcclusion: Bool = false, composition: AVVideoComposition? = nil) {
        self.ignoresOcclusion = ignoresOcclusion
        super.init(frame: .zero)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        let item = AVPlayerItem(url: file)
        item.videoComposition = composition
        looper = AVPlayerLooper(player: player, templateItem: item)
        surface.player = player
        surface.videoGravity = .resizeAspectFill
        surface.opacity = 0
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(surface)
        // Before its first frame the layer is black; the still cover shows
        // until there is something to put over it.
        ready = surface.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { layer.opacity = 1 }
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        // The cover is resized every frame while the player changes form, and
        // must not trail behind its own outline.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surface.frame = bounds
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
        occlusion = window.map { window in
            NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                self?.sync()
            }
        }
        sync()
    }

    private func sync() {
        // A cover no one can see decodes nothing.
        if isPlaying, let window, ignoresOcclusion || window.occlusionState.contains(.visible) { player.play() } else { player.pause() }
    }

    func stop() {
        if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
        occlusion = nil
        ready = nil
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
        surface.player = nil
    }
}
