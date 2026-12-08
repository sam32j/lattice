// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import UniformTypeIdentifiers

/// The provider owns its immutable capture, and its delegate outlives all pins.
/// Closing a pin after dropping cannot invalidate a deferred export request.
enum ScreenshotPinFilePromise {
    static func make(image: CGImage,
                     scale: CGFloat,
                     fileName: String,
                     prewrittenURL: URL? = nil) -> NSFilePromiseProvider {
        let provider = ImageFilePromiseProvider(fileType: UTType.png.identifier, delegate: Writer.shared)
        provider.userInfo = Capture(image: image, scale: scale, fileName: fileName)
        if let prewrittenURL, FileManager.default.fileExists(atPath: prewrittenURL.path) {
            provider.exportedURL = prewrittenURL
        }
        return provider
    }

    private struct Capture {
        let image: CGImage
        let scale: CGFloat
        let fileName: String
    }

    /// Advertises an eager `public.file-url` and `public.png` alongside the
    /// file promise so drops work in browsers, Electron/chat apps (Slack, T3 Code,
    /// Discord, Chrome, Safari, Messages), and editors in addition to Finder.
    ///
    /// Note: `NSFilePromiseProvider`'s internal `NSPasteboardItemDataProvider`
    /// only fulfills file-promise types — returning `.promised` for `.fileURL`
    /// or `.png` causes AppKit to never call `pasteboardPropertyList(forType:)`
    /// for those types, breaking drops into non-Finder apps. Returning `[]`
    /// ensures AppKit populates `.fileURL` and `.png` eagerly on drag start.
    private final class ImageFilePromiseProvider: NSFilePromiseProvider {
        var exportedURL: URL?
        private var cachedPNGData: Data?

        override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
            var types = super.writableTypes(for: pasteboard)
            for extra: NSPasteboard.PasteboardType in [.fileURL, .png] where !types.contains(extra) {
                types.append(extra)
            }
            return types
        }

        override func writingOptions(forType type: NSPasteboard.PasteboardType,
                                     pasteboard: NSPasteboard) -> NSPasteboard.WritingOptions {
            if type == .fileURL || type == .png {
                return []
            }
            return super.writingOptions(forType: type, pasteboard: pasteboard)
        }

        override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
            if type == .png, let capture = userInfo as? Capture {
                if let cachedPNGData { return cachedPNGData }
                if let exportedURL, let diskData = try? Data(contentsOf: exportedURL) {
                    cachedPNGData = diskData
                    return diskData
                }
                let data = ScreenshotRenderer.pngData(from: capture.image, scale: capture.scale)
                cachedPNGData = data
                return data
            }
            if type == .fileURL, let capture = userInfo as? Capture {
                let url = exportedURL ?? writeTemporaryPNG(capture: capture)
                exportedURL = url
                return (url as NSURL?)?.pasteboardPropertyList(forType: .fileURL)
            }
            return super.pasteboardPropertyList(forType: type)
        }

        private func writeTemporaryPNG(capture: Capture) -> URL? {
            let data = cachedPNGData ?? ScreenshotRenderer.pngData(from: capture.image, scale: capture.scale)
            guard let data else { return nil }
            cachedPNGData = data
            let fileName = capture.fileName.isEmpty ? "Screenshot.png" : capture.fileName
            guard let url = try? ScreenshotSupport.temporaryDragFile(data: data, name: fileName) else {
                return nil
            }
            let folder = url.deletingLastPathComponent()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3600) {
                try? FileManager.default.removeItem(at: folder)
            }
            return url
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
