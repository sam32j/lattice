// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import CoreImage

/// The cover at the size the tall player and the lock screen draw it, and the
/// colours around it. The island's own copy is a thumbnail, too small for
/// either. Decoded once per cover, and only while something large shows it.
final class MusicPlayerArtwork: ObservableObject {
    static let shared = MusicPlayerArtwork()

    struct Colors {
        /// The cover blurred down to its colours, ready to be stretched.
        let image: NSImage
        /// The cover, soft, in the top left quarter, and its right and lower
        /// edges carried on over the rest. Behind the cover it continues
        /// every edge in the edge's own colours.
        let halo: NSImage
        /// How much black white type needs over it.
        let shade: Double
    }

    @Published private(set) var cover: NSImage?
    @Published private(set) var colors: Colors?

    private var viewers: Set<String> = []
    private var subscription: AnyCancellable?
    private var request = UUID()
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.music-artwork", qos: .userInitiated)

    private init() {}

    func setVisible(_ visible: Bool, for viewer: String) {
        if visible { viewers.insert(viewer) } else { viewers.remove(viewer) }
        guard !viewers.isEmpty else {
            subscription = nil
            request = UUID()
            cover = nil
            colors = nil
            return
        }
        guard subscription == nil else { return }
        // The song is published just after its cover, so the bytes are read
        // on the next turn, once both belong together.
        subscription = NotchMusicService.shared.$artwork
            .removeDuplicates { $0 === $1 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reload() }
    }

    private func reload() {
        let id = UUID()
        request = id
        let music = NotchMusicService.shared
        guard let thumbnail = music.artwork else {
            cover = nil
            colors = nil
            return
        }
        let data = music.playback.flatMap { NotchBrowserArtwork.shared.artwork(for: $0) ?? $0.track.artworkData }
        queue.async { [weak self] in
            let image = data.flatMap { ImageThumbnailer.thumbnail(data: $0, pointSize: 720, scale: 2) } ?? thumbnail
            let colors = Self.colors(of: thumbnail)
            DispatchQueue.main.async {
                guard let self, self.request == id else { return }
                self.cover = image
                self.colors = colors
            }
        }
    }

    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func colors(of image: NSImage) -> Colors? {
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil), source.width > 0, source.height > 0 else { return nil }
        let side = 72.0
        let small = CIImage(cgImage: source)
            .transformed(by: CGAffineTransform(scaleX: side / Double(source.width), y: side / Double(source.height)))
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let blurred = small.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 11])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.25])
            .cropped(to: bounds)
        let reach = CGRect(x: 0, y: -side, width: side * 2, height: side * 2)
        let halo = small.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 3.5]).cropped(to: reach)
        guard let result = context.createCGImage(blurred, from: bounds),
              let around = context.createCGImage(halo, from: reach) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(blurred.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: bounds)]),
                       toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let light = (0.2126 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.0722 * Double(pixel[2])) / 255
        return Colors(image: NSImage(cgImage: result, size: bounds.size), halo: NSImage(cgImage: around, size: reach.size), shade: shade(for: light))
    }

    /// A light cover is darkened until white type reads on it; a dark one is
    /// barely touched, so it keeps its colour.
    static func shade(for luminance: Double) -> Double {
        guard luminance.isFinite else { return 0.4 }
        return min(0.62, max(0.12, 0.12 + 0.62 * luminance))
    }
}

/// Several players can show lyrics or the queue at the same time. Each says
/// so for itself, and the reading stops with the last one.
final class MusicPlayerDetails {
    static let shared = MusicPlayerDetails()
    private var queueViewers: Set<String> = []
    private var lyricsViewers: Set<String> = []

    private init() {}

    func setQueue(_ visible: Bool, for viewer: String) {
        if visible { queueViewers.insert(viewer) } else { queueViewers.remove(viewer) }
        NotchMusicService.shared.setQueueVisible(!queueViewers.isEmpty)
    }

    func setLyrics(_ visible: Bool, playback: NotchPlayback?, for viewer: String) {
        if visible { lyricsViewers.insert(viewer) } else { lyricsViewers.remove(viewer) }
        NotchLyricsService.shared.update(playback: playback, visible: !lyricsViewers.isEmpty)
    }

    func leave(_ viewer: String) {
        queueViewers.remove(viewer)
        lyricsViewers.remove(viewer)
        if lyricsViewers.isEmpty { NotchLyricsService.shared.hide() }
        if queueViewers.isEmpty { NotchMusicService.shared.setQueueVisible(false) }
    }
}
