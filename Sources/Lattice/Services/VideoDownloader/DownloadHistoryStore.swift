// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Foundation

struct RecentDownloadItem: Identifiable, Codable, Equatable {
    let id: UUID
    let fileURL: URL
    let title: String
    let qualityTag: String
    let fileSize: Int64
    let date: Date

    private static let formatterLock = NSLock()
    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f
    }()
    /// "Today" and "Yesterday" in the app's language, then the short date.
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        f.doesRelativeDateFormatting = true
        return f
    }()

    var formattedSubtitle: String {
        let sizeStr = Self.byteFormatter.string(fromByteCount: fileSize)
        let locale = L10n.shared.language.formattingLocale()
        let dateStr: String = Self.formatterLock.withLock {
            // Cached, so it follows a language or time zone changed while the app runs.
            let zone = TimeZone.current
            if Self.dateFormatter.timeZone != zone { Self.dateFormatter.timeZone = zone }
            if Self.dateFormatter.locale != locale { Self.dateFormatter.locale = locale }
            return Self.dateFormatter.string(from: date)
        }
        return "\(qualityTag) · \(sizeStr) · \(dateStr)"
    }
}

final class DownloadHistoryStore: ObservableObject {
    static let shared = DownloadHistoryStore()
    @Published private(set) var items: [RecentDownloadItem] = []

    private let storeURL: URL

    init(storeURL: URL? = nil) {
        if let storeURL {
            self.storeURL = storeURL
        } else {
            let appSupport = VideoDownloadDependencies.appSupportDirectory
            self.storeURL = appSupport.appendingPathComponent("VideoDownloader/history.json")
        }
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([RecentDownloadItem].self, from: data) else {
            return
        }
        items = decoded
    }

    func showInFinder(_ item: RecentDownloadItem) {
        if FileManager.default.fileExists(atPath: item.fileURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([item.fileURL])
        } else {
            let alert = NSAlert()
            alert.messageText = VideoDownloaderStrings.fileNotFoundTitle
            alert.informativeText = VideoDownloaderStrings.fileNotFoundDetail + "\n" + item.fileURL.path
            alert.alertStyle = .informational
            alert.addButton(withTitle: VideoDownloaderStrings.removeFromHistory)
            alert.runModal()
            remove(item)
        }
    }

    func remove(_ item: RecentDownloadItem) {
        items.removeAll(where: { $0.id == item.id })
        save()
    }

    func record(fileURL: URL, title: String, qualityTag: String) {
        let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap(Int64.init) ?? 0
        let item = RecentDownloadItem(
            id: UUID(),
            fileURL: fileURL,
            title: title,
            qualityTag: qualityTag,
            fileSize: size,
            date: Date()
        )

        var current = items.filter { $0.fileURL != fileURL }
        current.insert(item, at: 0)
        if current.count > 5 {
            current = Array(current.prefix(5))
        }
        items = current
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func save() {
        let manager = FileManager.default
        let folder = storeURL.deletingLastPathComponent()
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }
}
