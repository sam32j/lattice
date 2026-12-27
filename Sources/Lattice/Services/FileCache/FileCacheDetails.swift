// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import ImageIO

/// A file's size, for under its name, and a picture's dimensions, for its
/// tooltip. Read once per item and off the main thread, so a slow disk
/// never holds up a drop.
final class FileCacheDetails: ObservableObject {
    static let shared = FileCacheDetails()

    struct Detail: Equatable {
        var bytes: Int64?
        var pixels: CGSize?
        /// What a folder is, having no size to give.
        var kind: String?
    }

    @Published private(set) var details: [UUID: Detail] = [:]
    /// Counts the arrivals, for views that only need to know there was one.
    private(set) var revision = 0
    private var reading: Set<UUID> = []
    private static let queue = DispatchQueue(label: "lattice.shelf.details", qos: .userInitiated)

    /// Reads what is not known yet and forgets what is no longer kept.
    func load(_ leaves: [FileCacheService.Item]) {
        let ids = Set(leaves.map(\.id))
        if details.keys.contains(where: { !ids.contains($0) }) { details = details.filter { ids.contains($0.key) } }
        let missing = leaves.compactMap { item -> (UUID, URL)? in
            guard case let .file(url) = item.payload, details[item.id] == nil,
                  reading.insert(item.id).inserted else { return nil }
            return (item.id, url)
        }
        guard !missing.isEmpty else { return }
        Self.queue.async {
            let read = missing.map { ($0.0, Self.detail(for: $0.1)) }
            DispatchQueue.main.async {
                self.reading.subtract(read.map(\.0))
                self.revision &+= 1
                self.details.merge(read) { $1 }
            }
        }
    }

    static func detail(for url: URL) -> Detail {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey, .localizedTypeDescriptionKey])
        if values?.isDirectory == true { return Detail(kind: values?.localizedTypeDescription) }
        var detail = Detail(bytes: values?.fileSize.map(Int64.init))
        if let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
           let height = properties[kCGImagePropertyPixelHeight] as? CGFloat {
            // Orientations 5 to 8 lie on their side in the file.
            let turned = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
            detail.pixels = turned ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        }
        return detail
    }

    func text(for item: FileCacheService.Item) -> String {
        switch item.payload {
        case .file:
            guard let detail = details[item.id] else { return "" }
            return detail.bytes.map(Self.size) ?? detail.kind ?? ""
        case .text: return FileCacheCountText.text(for: [.note])
        case let .link(url): return url.host() ?? ""
        case .batch: return FileCacheCountText.text(for: item.tooltipLeafKinds)
        }
    }

    func dimensions(of item: FileCacheService.Item) -> String? {
        details[item.id]?.pixels.map { "\(Int($0.width)) × \(Int($0.height))" }
    }

    /// The files' sizes together, once all of them are known.
    func totalSize(of leaves: [FileCacheService.Item]) -> String? {
        var total: Int64 = 0
        for item in leaves where item.holdsFile {
            guard let detail = details[item.id] else { return nil }
            total += detail.bytes ?? 0
        }
        return total > 0 ? Self.size(total) : nil
    }

    private static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

/// "5 images", or "5 items" once they are not all alike.
enum FileCacheCountText {
    static var strings: FileCacheTooltipStrings {
        let s = L10n.shared.s
        return FileCacheTooltipStrings(itemsFormat: s.shelfTooltipItemsFormat,
                                   itemsFew: s.shelfTooltipItemsFew,
                                   imageSingular: s.shelfTooltipImageSingular,
                                   imageFew: s.shelfTooltipImageFew,
                                   imagePlural: s.shelfTooltipImagePlural,
                                   fileSingular: s.shelfTooltipFileSingular,
                                   fileFew: s.shelfTooltipFileFew,
                                   filePlural: s.shelfTooltipFilePlural,
                                   noteSingular: s.shelfTooltipNoteSingular,
                                   noteFew: s.shelfTooltipNoteFew,
                                   notePlural: s.shelfTooltipNotePlural,
                                   linkSingular: s.shelfTooltipLinkSingular,
                                   linkFew: s.shelfTooltipLinkFew,
                                   linkPlural: s.shelfTooltipLinkPlural,
                                   agreement: L10n.shared.language.countAgreement)
    }

    static func text(for kinds: [FileCacheTooltipLeafKind]) -> String {
        FileCacheTooltipSupport.count(of: FileCacheTooltipSupport.breakdown(of: kinds), strings: strings)
    }
}
