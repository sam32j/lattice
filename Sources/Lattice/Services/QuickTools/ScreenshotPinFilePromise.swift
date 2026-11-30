// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import UniformTypeIdentifiers

/// The provider owns its immutable capture, and its delegate outlives all pins.
/// Closing a pin after dropping cannot invalidate a deferred export request.
enum ScreenshotPinFilePromise {
    static func make(image: CGImage, scale: CGFloat, fileName: String) -> NSFilePromiseProvider {
        let provider = ImageFilePromiseProvider(fileType: UTType.png.identifier, delegate: Writer.shared)
        provider.userInfo = Capture(image: image, scale: scale, fileName: fileName)
        return provider
    }

    private struct Capture {
        let image: CGImage
        let scale: CGFloat
        let fileName: String
    }

    /// Advertises PNG, TIFF, and lazy file-URL representations alongside the
    /// file promise so drops work in browsers, chat apps, and editors in
    /// addition to Finder — while keeping drag startup zero-cost via `.promised`.
    private final class ImageFilePromiseProvider: NSFilePromiseProvider {
        private var exportedURL: URL?

        override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
            var types = super.writableTypes(for: pasteboard)
            for extra: NSPasteboard.PasteboardType in [.fileURL, .png, .tiff] where !types.contains(extra) {
                types.append(extra)
            }
            return types
        }

        override func writingOptions(forType type: NSPasteboard.PasteboardType,
                                     pasteboard: NSPasteboard) -> NSPasteboard.WritingOptions {
            if type == .fileURL || type == .png || type == .tiff {
                return .promised
            }
            return super.writingOptions(forType: type, pasteboard: pasteboard)
        }

        override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
            if type == .png, let capture = userInfo as? Capture {
                return ScreenshotRenderer.pngData(from: capture.image, scale: capture.scale)
            }
            if type == .tiff, let capture = userInfo as? Capture {
                let scale = max(capture.scale, 1)
                let image = NSImage(cgImage: capture.image,
                                    size: NSSize(width: CGFloat(capture.image.width) / scale,
                                                 height: CGFloat(capture.image.height) / scale))
                return image.tiffRepresentation
            }
            if type == .fileURL, let capture = userInfo as? Capture {
                let url = exportedURL ?? Self.writeTemporaryPNG(capture: capture)
                exportedURL = url
                return (url as NSURL?)?.pasteboardPropertyList(forType: .fileURL)
            }
            return super.pasteboardPropertyList(forType: type)
        }

        private static func writeTemporaryPNG(capture: Capture) -> URL? {
            guard let data = ScreenshotRenderer.pngData(from: capture.image, scale: capture.scale) else {
                return nil
            }
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("lattice-drag-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let fileName = capture.fileName.isEmpty ? "Screenshot.png" : capture.fileName
                let url = folder.appendingPathComponent(fileName)
                try data.write(to: url, options: .atomic)
                return url
            } catch {
                try? FileManager.default.removeItem(at: folder)
                return nil
            }
        }
    }

    private final class Writer: NSObject, NSFilePromiseProviderDelegate {
        static let shared = Writer()
        private let queue: OperationQueue = {
            let queue = OperationQueue()
            queue.qualityOfService = .utility
            queue.maxConcurrentOperationCount = 2
            return queue
        }()

        func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { queue }

        func filePromiseProvider(_ provider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
            (provider.userInfo as? Capture)?.fileName ?? "Screenshot.png"
        }

        func filePromiseProvider(_ provider: NSFilePromiseProvider, writePromiseTo url: URL,
                                 completionHandler: @escaping (Error?) -> Void) {
            do {
                guard let capture = provider.userInfo as? Capture,
                      let data = ScreenshotRenderer.pngData(from: capture.image, scale: capture.scale) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: url, options: .withoutOverwriting)
                completionHandler(nil)
            } catch { completionHandler(error) }
        }
    }
}
