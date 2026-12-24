// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins

/// A cover laid out for a whole display and the room it needs to move aside:
/// the picture itself, carried on to both sides by its own mirror images,
/// softer the further they go. A moving
/// cover is laid out the same way frame by frame, so its sides move with it
/// and there is no edge where one ends and the other begins.
struct LockScreenStage {
    struct Source: Equatable {
        let cover: NSImage?
        let motion: MotionArtworkService.Cover?
        let size: CGSize

        static func == (a: Source, b: Source) -> Bool { a.cover === b.cover && a.motion == b.motion && a.size == b.size }
    }

    let picture: CGImage
    let motion: MotionArtworkService.Cover?
    /// Lays out each frame of the moving cover.
    let composition: AVVideoComposition?

    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func make(_ source: Source) async -> LockScreenStage? {
        // A moving cover is framed differently from the still one, so its
        // own first picture stands in for it until it plays.
        if let motion = source.motion, let made = await moving(motion, size: source.size) { return made }
        guard !Task.isCancelled, let image = source.cover?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        guard let picture = await still(image, size: source.size) else { return nil }
        return LockScreenStage(picture: picture, motion: nil, composition: nil)
    }

    private static func moving(_ cover: MotionArtworkService.Cover, size: CGSize) async -> LockScreenStage? {
        let asset = AVURLAsset(url: cover.file)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        guard let poster = try? await generator.image(at: .zero).image, let picture = await still(poster, size: size),
              size.width > 0, size.height > 0 else { return nil }
        // As tall as the video, so not a pixel of it is thrown away.
        let height = CGFloat(poster.height)
        let view = height * size.width / size.height
        let canvas = CGSize(width: (Self.canvas(for: size).width * height / size.height / 2).rounded() * 2, height: height)
        guard let composition = try? await AVMutableVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: { request in
            request.finish(with: layout(request.sourceImage, on: canvas, view: view), context: nil)
        }) else { return nil }
        composition.renderSize = canvas
        return LockScreenStage(picture: picture, motion: cover, composition: composition)
    }

    private static func still(_ image: CGImage, size: CGSize) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            // The cover keeps its own sharpness, up to two pixels a point.
            let height = min(size.height * 2, max(size.height, CGFloat(image.height)))
            let view = height * size.width / max(1, size.height)
            let canvas = CGSize(width: (Self.canvas(for: size).width * height / max(1, size.height)).rounded(), height: height.rounded())
            guard canvas.width >= 1, canvas.height >= 1 else { return nil }
            return context.createCGImage(layout(CIImage(cgImage: image), on: canvas, view: view), from: CGRect(origin: .zero, size: canvas))
        }.value
    }

    /// The display and the room to the right of it.
    static func canvas(for size: CGSize) -> CGSize {
        CGSize(width: size.width + LockScreenPlayerLayout.overscan(width: size.width), height: size.height)
    }

    /// The colours a list stands on: nothing where the cover is, and whole
    /// where the list is, with the way between them already in the picture.
    static func ground(_ colors: MusicPlayerArtwork.Colors?, size: CGSize) -> CGImage? {
        // Nothing in it is sharp, so a third of the size is plenty.
        let width = Int(size.width / 3), height = Int(size.height / 3)
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let area = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.fill(area)
        if let colors, let image = colors.image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            context.interpolationQuality = .high
            context.draw(image, in: area)
            context.setFillColor(CGColor(gray: 0, alpha: colors.shade * 0.8))
            context.fill(area)
        }
        let from = LockScreenPlayerLayout.fadeStart, to = LockScreenPlayerLayout.fadeEnd
        let steps = (0...16).map { CGFloat($0) / 16 }
        guard let fade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                    colors: steps.map { CGColor(gray: 0, alpha: $0 * $0 * (3 - 2 * $0)) } as CFArray,
                                    locations: steps.map { from + (to - from) * $0 }) else { return nil }
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(fade, start: .zero, end: CGPoint(x: width, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        return context.makeImage()
    }

    /// The cover in the middle of the first `view` points of `canvas`, and
    /// its mirror images over the rest.
    static func layout(_ image: CIImage, on canvas: CGSize, view: CGFloat) -> CIImage {
        let whole = CGRect(origin: .zero, size: canvas)
        guard image.extent.width >= 1, image.extent.height >= 1, !image.extent.isInfinite else { return CIImage(color: .black).cropped(to: whole) }
        let cover = LockScreenPlayerLayout.cover(in: CGSize(width: view, height: canvas.height), aspect: image.extent.width / image.extent.height).integral
        let placed = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        let sharp = placed.clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: cover.width / image.extent.width, y: cover.height / image.extent.height))
            .transformed(by: CGAffineTransform(translationX: cover.minX, y: 0))
            .cropped(to: cover.intersection(whole))
        guard cover.minX >= 1 || cover.maxX <= canvas.width - 1 else { return sharp }

        // The sides are soft, so a third of the size is plenty for them.
        let scale = 1 / 3.0
        let small = CGRect(x: 0, y: 0, width: (canvas.width * scale).rounded(.up), height: (canvas.height * scale).rounded(.up))
        let middle = CGRect(x: cover.minX * scale, y: 0, width: cover.width * scale, height: small.height)
        // Each copy reaches a little under its neighbour: two soft edges
        // side by side would leave a dark hairline between them.
        let tile = placed.clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: middle.width / image.extent.width, y: middle.height / image.extent.height))
            .cropped(to: CGRect(origin: .zero, size: middle.size).insetBy(dx: -1.5, dy: -1.5))
        var mirrored = CIImage.empty()
        let reach = Int((max(middle.minX, small.width - middle.maxX) / middle.width).rounded(.up))
        for step in -reach...reach {
            // Every other copy is turned over, so each edge meets itself.
            let turned = step % 2 == 0 ? tile : tile.transformed(by: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: middle.width, ty: 0))
            mirrored = turned.transformed(by: CGAffineTransform(translationX: middle.minX + CGFloat(step) * middle.width, y: 0))
                .composited(over: mirrored)
        }
        mirrored = mirrored.cropped(to: small)
        // Blurred in steps that hand over to each other, so the picture goes
        // soft gradually instead of at a line. The first begins inside the
        // cover, which is itself let go of over the same stretch.
        let gap = max(middle.minX, small.height * 0.2)
        let endless = mirrored.clampedToExtent()
        var sides = mirrored
        for step in [(radius: 0.012, from: -0.12, to: 0.08), (0.028, 0, 0.26), (0.05, 0.14, 0.56), (0.08, 0.36, 0.95)] as [(radius: CGFloat, from: CGFloat, to: CGFloat)] {
            let blurred = endless.applyingGaussianBlur(sigma: small.height * step.radius).cropped(to: small)
            sides = blend(blurred, over: sides, mask: outward(from: step.from * gap, to: step.to * gap, of: middle, in: small))
        }
        let spread = sides.clampedToExtent().transformed(by: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)).cropped(to: whole)
        let inner = gap / scale * 0.12
        return blend(spread, over: sharp.composited(over: spread), mask: outward(from: -inner, to: 0, of: cover, in: whole)).cropped(to: whole)
    }

    private static func blend(_ image: CIImage, over background: CIImage, mask: CIImage) -> CIImage {
        image.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: background, kCIInputMaskImageKey: mask])
    }

    /// Black in the middle and white to both sides, turning between two
    /// distances from the edges of `middle`.
    private static func outward(from: CGFloat, to: CGFloat, of middle: CGRect, in area: CGRect) -> CIImage {
        func ramp(_ start: CGFloat, _ end: CGFloat) -> CIImage {
            let filter = CIFilter.smoothLinearGradient()
            filter.point0 = CGPoint(x: start, y: 0)
            filter.point1 = CGPoint(x: end, y: 0)
            filter.color0 = .black
            filter.color1 = .white
            return (filter.outputImage ?? CIImage(color: .white)).cropped(to: area)
        }
        return ramp(middle.minX - from, middle.minX - to).applyingFilter("CIMaximumCompositing", parameters: [
            kCIInputBackgroundImageKey: ramp(middle.maxX + from, middle.maxX + to)])
    }
}
