// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import UniformTypeIdentifiers

struct NotchDownloadItem: Identifiable, Equatable {
    let id: String
    let url: URL
    let name: String
    let receivedBytes: Int64?
    let fraction: Double?
    let completed: Bool
    var active = true
    var date: Date = .distantPast
    /// The size the browser announced, when it did.
    var totalBytes: Int64? = nil
    /// The browser itself reports the transfer paused.
    var paused = false
}

/// What a row of the Downloads page says about its file.
enum NotchDownloadRowState: Equatable {
    /// Bytes are arriving.
    case downloading
    /// The browser reports it paused.
    case paused
    /// A partial file that stopped growing a little while ago. The folder
    /// cannot tell a pause from a stall, so the row only says what it sees.
    case stalled
    /// A partial file left alone long enough to be abandoned.
    case stale
    case saved

    var inProgress: Bool { self == .downloading || self == .paused || self == .stalled }
}

/// Bytes a second for each transfer, smoothed so the reading holds still
/// between ticks, and forgotten once a transfer stops moving.
struct NotchDownloadRateMeter {
    private struct Sample {
        var bytes: Int64
        var time: TimeInterval
        var changed: TimeInterval
    }

    private var samples: [String: Sample] = [:]
    private(set) var rates: [String: Double] = [:]
    /// Closer readings than this are noise from one write to the next.
    static let minimumInterval: TimeInterval = 0.5
    /// A transfer silent this long has no speed to show.
    static let silence: TimeInterval = 3
    /// The share each new reading takes from the smoothed one.
    static let smoothing = 0.4

    /// Returns whether any rate changed.
    @discardableResult
    mutating func record(_ items: [NotchDownloadItem], at time: TimeInterval) -> Bool {
        let before = rates
        var seen = Set<String>()
        for item in items where !item.completed && item.active {
            guard let bytes = item.receivedBytes else { continue }
            seen.insert(item.id)
            guard var sample = samples[item.id] else {
                samples[item.id] = Sample(bytes: bytes, time: time, changed: time)
                continue
            }
            if bytes < sample.bytes {
                // Restarted from the beginning: measure anew.
                samples[item.id] = Sample(bytes: bytes, time: time, changed: time)
                rates[item.id] = nil
                continue
            }
            let interval = time - sample.time
            guard interval >= Self.minimumInterval else { continue }
            let instant = Double(bytes - sample.bytes) / interval
            if bytes > sample.bytes { sample.changed = time }
            rates[item.id] = rates[item.id].map { $0 * (1 - Self.smoothing) + instant * Self.smoothing } ?? instant
            sample.bytes = bytes
            sample.time = time
            samples[item.id] = sample
        }
        samples = samples.filter { seen.contains($0.key) }
        rates = rates.filter { seen.contains($0.key) }
        prune(at: time)
        return rates != before
    }

    /// Returns whether a silent transfer lost its speed.
    @discardableResult
    mutating func prune(at time: TimeInterval) -> Bool {
        let silent = samples.filter { time - $0.value.changed >= Self.silence }.keys
        let dropped = silent.filter { rates[$0] != nil }
        for id in dropped { rates[id] = nil }
        return !dropped.isEmpty
    }
}

struct NotchPartialDownload: Equatable {
    let url: URL
    let expectedURL: URL
    let bytes: Int64
    let resourceID: String?
    let modified: Date
    var contentURL: URL? = nil
    var source: NotchDownloadSource? = nil
}

/// The original partial itself, including Safari's wrapper directory. The
/// payload can move or be extracted without changing which transfer ended.
struct NotchDownloadSource: Hashable {
    let url: URL
    let identity: String
}

/// Capture native progress values once before validating paths on the file queue.
struct NotchDownloadProgressSnapshot {
    let fileURL: URL?
    let fileOperationKind: Progress.FileOperationKind?
    let isFile: Bool
    let isFinished: Bool
    let isPaused: Bool
    let isCancelled: Bool
    let completedUnitCount: Int64
    let totalUnitCount: Int64
    let fractionCompleted: Double
    let isIndeterminate: Bool

    init(_ progress: Progress) {
        fileURL = progress.fileURL
        fileOperationKind = progress.fileOperationKind
        isFile = progress.kind == .file
        isFinished = progress.isFinished
        isPaused = progress.isPaused
        isCancelled = progress.isCancelled
        completedUnitCount = progress.completedUnitCount
        totalUnitCount = progress.totalUnitCount
        fractionCompleted = progress.fractionCompleted
        isIndeterminate = progress.isIndeterminate
    }
}

/// A publisher can change its URL while a transfer is running. Keep the first
/// observed state of each destination so an unrelated existing file cannot
/// become a successful download just because the reported count reaches 100%.
struct NotchDownloadPublication {
    private var url: URL
    private var initialFile: NotchDownloadSupport.FileSnapshot?
    private var lastFileIdentity: String?
    private let date = Date()

    init?(_ progress: NotchDownloadProgressSnapshot, folder: URL) {
        guard !progress.isFinished, let url = NotchDownloadSupport.publishedURL(progress, folder: folder) else { return nil }
        self.url = url
        initialFile = NotchDownloadSupport.fileSnapshot(at: url)
        lastFileIdentity = initialFile?.identity
    }

    mutating func item(_ progress: NotchDownloadProgressSnapshot, folder: URL) -> NotchDownloadItem? {
        guard let current = NotchDownloadSupport.publishedURL(progress, folder: folder) else { return nil }
        let file = NotchDownloadSupport.fileSnapshot(at: current)
        if current != url {
            // A moved file is new evidence at its final destination, even if
            // the URL and finished count arrive together. Existing aliases or
            // unrelated files must still establish their own baseline.
            let renamed = file != nil && file?.identity == lastFileIdentity
                && !FileManager.default.fileExists(atPath: url.path)
            initialFile = renamed ? nil : file
            url = current
            lastFileIdentity = file?.identity
        } else if let file {
            lastFileIdentity = file.identity
        }
        let completed = progress.isFinished && file != nil && file != initialFile
            && NotchDownloadSupport.expectedURL(for: current) == nil
        // Safari publishes its .download folder. Name the file it becomes.
        return NotchDownloadItem(id: current.path, url: current,
            name: (NotchDownloadSupport.expectedURL(for: current) ?? current).lastPathComponent,
            receivedBytes: completed ? file?.bytes : progress.isFile ? max(0, progress.completedUnitCount) : nil,
            fraction: completed ? 1 : progress.isFinished ? nil : NotchDownloadSupport.fraction(
                completed: progress.completedUnitCount, total: progress.totalUnitCount,
                reportedFraction: progress.fractionCompleted, indeterminate: progress.isIndeterminate),
            completed: completed, active: !progress.isFinished && !progress.isPaused, date: date,
            totalBytes: progress.isFile && !progress.isIndeterminate && progress.totalUnitCount > 0
                ? progress.totalUnitCount : nil,
            paused: !progress.isFinished && progress.isPaused)
    }
}

enum NotchDownloadSupport {
    struct FolderSnapshot {
        let partials: [URL: NotchPartialDownload]
        let files: [NotchDownloadItem]
    }

    static let keys: Set<URLResourceKey> = [
        .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey,
        .contentModificationDateKey, .creationDateKey, .addedToDirectoryDateKey,
    ]

    static func scanFolder(_ folder: URL) -> FolderSnapshot? {
        var readFailed = false
        guard let entries = FileManager.default.enumerator(at: folder,
            includingPropertiesForKeys: Array(keys), options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles],
            errorHandler: { _, _ in readFailed = true; return false }) else { return nil }
        var result: [URL: NotchPartialDownload] = [:]
        var files: [NotchDownloadItem] = []
        for case let entry as URL in entries {
            let url = entry.standardizedFileURL
            guard let values = try? entry.resourceValues(forKeys: keys),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true || values.isDirectory == true else { continue }
            guard let expected = expectedURL(for: url) else {
                files.append(NotchDownloadItem(id: url.path, url: url, name: url.lastPathComponent,
                    receivedBytes: values.fileSize.map(Int64.init), fraction: 1, completed: true,
                    active: false, date: values.addedToDirectoryDate ?? values.creationDate
                        ?? values.contentModificationDate ?? .distantPast))
                continue
            }
            guard result.count < maximumObservedFiles else { continue }
            var payloadValues = values
            var contentURL: URL?
            if values.isDirectory == true {
                // A partial package can hold the real file. Inspect only its
                // expected payload, never traverse other folders or resume data.
                let payload = url.appendingPathComponent(expected.lastPathComponent)
                if let found = try? payload.resourceValues(forKeys: keys),
                   found.isRegularFile == true, found.isSymbolicLink != true {
                    payloadValues = found
                    contentURL = payload
                }
            }
            result[url] = NotchPartialDownload(url: url, expectedURL: expected,
                bytes: payloadValues.isRegularFile == true ? Int64(payloadValues.fileSize ?? 0) : 0,
                resourceID: NotchDownloadSupport.fileIdentity(at: contentURL ?? url),
                modified: payloadValues.contentModificationDate ?? .distantPast,
                contentURL: contentURL, source: partialSource(at: url))
        }
        // The main queue merges, sorts and compares this list on every
        // progress tick, so a crowded folder hands it only its newest entries.
        if files.count > maximumListedFiles {
            files.sort { $0.date != $1.date ? $0.date > $1.date : $0.url.path < $1.url.path }
            files.removeSubrange(maximumListedFiles...)
        }
        return readFailed ? nil : FolderSnapshot(partials: result, files: files)
    }

    /// Published progress owns its destination until it finishes. Folder files
    /// remain visible after the short completion notice expires.
    static func mergedItems(active: [NotchDownloadItem], files: [NotchDownloadItem],
                            finished: [NotchDownloadItem]) -> [NotchDownloadItem] {
        var seen = Set<URL>()
        let represented = Set(active.flatMap { [$0.url.standardizedFileURL,
            (expectedURL(for: $0.url) ?? $0.url).standardizedFileURL] })
        let candidates = active + files.filter { !represented.contains($0.url.standardizedFileURL) }
            + finished.filter { !represented.contains($0.url.standardizedFileURL) }
        return candidates.filter { seen.insert($0.url.standardizedFileURL).inserted }.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.url.path < $1.url.path
        }
    }

    /// A partial file untouched this long has been left behind.
    static let staleInterval: TimeInterval = 60 * 60
    /// Files taken off the list one by one, remembered by digest.
    static let maximumHiddenFiles = 500

    static func rowState(_ item: NotchDownloadItem, now: Date) -> NotchDownloadRowState {
        if item.completed { return .saved }
        if item.active { return .downloading }
        if item.paused { return .paused }
        return now.timeIntervalSince(item.date) >= staleInterval ? .stale : .stalled
    }

    /// How a file is remembered as taken off the list: a digest of its path
    /// and file identity (timestamp + size), so no file name is written to the
    /// preferences and a later re-download at the same path still appears.
    static func hiddenKey(_ item: NotchDownloadItem) -> String {
        let stamp = Int64(item.date.timeIntervalSince1970.rounded())
        let size = item.receivedBytes ?? item.totalBytes ?? -1
        let identity = "\(item.url.standardizedFileURL.path)|\(stamp)|\(size)"
        return SHA256.hash(data: Data(identity.utf8))
            .prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Transfers under way always show. A finished or abandoned file leaves
    /// the list once it is cleared through or taken off on its own.
    static func visibleItems(_ items: [NotchDownloadItem], clearedThrough: Date?, hidden: Set<String>,
                             now: Date) -> [NotchDownloadItem] {
        items.filter { item in
            if rowState(item, now: now).inProgress { return true }
            if let clearedThrough, item.date <= clearedThrough { return false }
            return hidden.isEmpty || !hidden.contains(hiddenKey(item))
        }
    }

    /// Seconds until a transfer of known size finishes at its current speed.
    static func timeLeft(_ item: NotchDownloadItem, rate: Double?) -> TimeInterval? {
        guard let rate, rate > 0, let total = item.totalBytes, let received = item.receivedBytes,
              total > received else { return nil }
        return Double(total - received) / rate
    }

    /// A short duration in the language's own units: "18 s", "4 min", "2 h".
    static func durationText(_ seconds: TimeInterval, locale: Locale) -> String {
        let seconds = max(1, seconds.rounded(.up))
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds < 60 ? [.seconds]
            : seconds < 3600 ? [.minutes] : [.hours]
        return Duration.seconds(seconds).formatted(.units(allowed: units, width: .abbreviated,
            maximumUnitCount: 1, fractionalPart: .hide(rounded: .up)).locale(locale))
    }

    static func byteText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }

    static func rateText(_ rate: Double) -> String {
        byteText(Int64(rate.rounded())) + "/s"
    }

    /// What kind of file a row's tile stands for, by its extension.
    enum FileKind: Equatable { case installer, archive, document, code, image, media, other }

    static func fileKind(_ name: String) -> FileKind {
        switch (name as NSString).pathExtension.lowercased() {
        case "dmg", "pkg", "mpkg", "iso", "app", "exe", "msi": return .installer
        case "zip", "rar", "7z", "tar", "gz", "tgz", "xz", "bz2", "zst": return .archive
        case "pdf", "doc", "docx", "pages", "key", "ppt", "pptx", "xls", "xlsx", "numbers", "rtf", "epub":
            return .document
        case "patch", "diff", "json", "swift", "js", "ts", "py", "sh", "html", "css", "xml", "yml", "yaml",
             "csv", "md", "txt", "log": return .code
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "svg", "tiff", "bmp", "psd", "sketch", "fig":
            return .image
        case "mp3", "m4a", "wav", "aiff", "flac", "mp4", "mov", "m4v", "mkv", "webm", "avi": return .media
        default: return .other
        }
    }

    /// The extension the tile shows: at most four letters, or none.
    static func tileLabel(_ name: String) -> String {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, ext.count <= 4 else { return "" }
        return ext.uppercased()
    }

    /// The name split so its end, the extension and a little before it, stays
    /// in view while the middle gives way.
    static func nameParts(_ name: String) -> (head: String, tail: String) {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, ext.count <= 8 else { return (name, "") }
        let keep = min(ext.count + 1 + 3, name.count / 2)
        guard keep > ext.count else { return (name, "") }
        return (String(name.dropLast(keep)), String(name.suffix(keep)))
    }

    /// The line under a row's name: sizes, speed and time left for a
    /// transfer, size and when for a saved file.
    static func statLine(_ item: NotchDownloadItem, state: NotchDownloadRowState, rate: Double?, now: Date,
                         text: NotchDownloadsPageStrings, locale: Locale) -> String {
        let received = item.receivedBytes.map(byteText)
        let amount: String? = {
            guard let received else { return nil }
            guard let total = item.totalBytes else { return received }
            return String(format: text.sizeOfTotalFormat, locale: locale, received, byteText(total))
        }()
        var parts: [String] = []
        switch state {
        case .downloading:
            parts = [amount].compactMap { $0 }
            if let rate, rate > 0 { parts.append(rateText(rate)) }
            if let left = timeLeft(item, rate: rate) {
                parts.append(String(format: text.timeLeftFormat, locale: locale, durationText(left, locale: locale)))
            }
        case .paused, .stalled:
            parts = [state == .paused ? text.paused : text.notGrowing] + [amount].compactMap { $0 }
        case .stale:
            parts = [text.incomplete] + [received].compactMap { $0 }
                + [String(format: text.noActivityFormat, locale: locale,
                          durationText(now.timeIntervalSince(item.date), locale: locale))]
        case .saved:
            parts = [received].compactMap { $0 } + [savedText(item.date, now: now, text: text, locale: locale)]
        }
        return parts.joined(separator: " · ")
    }

    static func savedText(_ date: Date, now: Date, text: NotchDownloadsPageStrings, locale: Locale) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return text.savedJustNow }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        formatter.formattingContext = .middleOfSentence
        return String(format: text.savedFormat, locale: locale, formatter.localizedString(for: date, relativeTo: now))
    }

    /// Beside In progress: how many files arrive and how many wait. Each
    /// row reads its own speed.
    static func summary(_ items: [NotchDownloadItem], now: Date,
                        text: NotchDownloadsPageStrings, language: AppLanguage) -> String {
        let states = items.map { rowState($0, now: now) }
        let moving = states.filter { $0 == .downloading }.count
        let waiting = states.filter { $0 == .paused || $0 == .stalled }.count
        var parts: [String] = []
        if moving > 0 { parts.append(text.downloading(moving, language)) }
        if waiting > 0 { parts.append(text.pausedCount(waiting, language)) }
        return parts.joined(separator: " · ")
    }

    static let maximumObservedFiles = 32
    /// Folder entries the page lists, newest first.
    static let maximumListedFiles = 200
    /// Each wing beside the camera: the file's icon on one side, the ring
    /// on the other, both small and the same width.
    static let compactWing: CGFloat = 48

    static func percentFormat(_ language: AppLanguage) -> FloatingPointFormatStyle<Double>.Percent {
        .percent.precision(.fractionLength(0)).locale(Locale(identifier: language.rawValue))
    }

    /// The kind of file a download will be, read from its name once the
    /// browser's partial extension (.download, .crdownload, .part) is off.
    static func fileType(for name: String) -> UTType {
        var base = name as NSString
        if isPartialExtension(base.pathExtension) { base = base.deletingPathExtension as NSString }
        let ext = base.pathExtension
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return .data }
        return type
    }

    struct FileSnapshot: Equatable {
        let identity: String
        let bytes: Int64
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int
    }

    static func publishedURL(_ progress: NotchDownloadProgressSnapshot, folder: URL) -> URL? {
        guard !progress.isCancelled, let url = progress.fileURL,
              progress.fileOperationKind == .downloading || progress.fileOperationKind == .receiving,
              isDirectChild(url, of: folder),
              isDirectChild(url.resolvingSymlinksInPath(), of: folder.resolvingSymlinksInPath()) else { return nil }
        return url.standardizedFileURL
    }

    static func fraction(completed: Int64, total: Int64, reportedFraction: Double,
                         indeterminate: Bool) -> Double? {
        guard !indeterminate, total > 0, completed >= 0,
              reportedFraction.isFinite else { return nil }
        return min(1, max(0, reportedFraction))
    }

    /// A browser's file in progress: Chrome's .crdownload, Safari's
    /// .download, Opera's .opdownload, Yab's .yabdownload, Firefox's .part.
    static func isPartialExtension(_ ext: String) -> Bool {
        let ext = ext.lowercased()
        return ext.hasSuffix("download") || ["part", "partial", "filepart"].contains(ext)
    }

    static func expectedURL(for partialURL: URL) -> URL? {
        guard partialURL.isFileURL, isPartialExtension(partialURL.pathExtension) else { return nil }
        let output = partialURL.deletingPathExtension()
        return output.lastPathComponent.isEmpty ? nil : output
    }

    static func isDirectChild(_ url: URL, of folder: URL) -> Bool {
        url.isFileURL && folder.isFileURL
            && url.standardizedFileURL.deletingLastPathComponent() == folder.standardizedFileURL
    }

    static func fileIdentity(at url: URL) -> String? {
        fileSnapshot(at: url)?.identity
    }

    static func partialSource(at url: URL) -> NotchDownloadSource? {
        guard expectedURL(for: url) != nil else { return nil }
        var info = stat()
        guard url.withUnsafeFileSystemRepresentation({ path in
            path.map { lstat($0, &info) == 0 } ?? false
        }), [S_IFREG, S_IFDIR].contains(info.st_mode & S_IFMT) else { return nil }
        return NotchDownloadSource(url: url.standardizedFileURL,
                                   identity: "\(info.st_dev):\(info.st_ino)")
    }

    static func fileSnapshot(at url: URL) -> FileSnapshot? {
        guard url.isFileURL else { return nil }
        var info = stat()
        guard url.withUnsafeFileSystemRepresentation({ path in
            path.map { lstat($0, &info) == 0 } ?? false
        }), (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        return FileSnapshot(identity: "\(info.st_dev):\(info.st_ino)", bytes: info.st_size,
                            modifiedSeconds: info.st_mtimespec.tv_sec,
                            modifiedNanoseconds: info.st_mtimespec.tv_nsec)
    }

    /// Browsers tell the Dock about each finished download with its final
    /// path. Safari moves the file out of its .download folder just before,
    /// often too quickly for a folder scan to see the folder at all, and an
    /// archive it opens arrives as the folder it held.
    static let finishedNotification = Notification.Name("com.apple.DownloadFileFinished")

    static func announcedItem(atPath path: String, folder: URL) -> NotchDownloadItem? {
        let announced = URL(fileURLWithPath: path)
        guard path.hasPrefix("/"),
              isDirectChild(announced.resolvingSymlinksInPath(), of: folder.resolvingSymlinksInPath()) else { return nil }
        let url = folder.appendingPathComponent(announced.lastPathComponent).standardizedFileURL
        guard expectedURL(for: url) == nil, let values = try? url.resourceValues(forKeys: keys),
              values.isSymbolicLink != true,
              values.isRegularFile == true || values.isDirectory == true else { return nil }
        return NotchDownloadItem(id: url.path, url: url, name: url.lastPathComponent,
            receivedBytes: values.fileSize.map(Int64.init), fraction: 1, completed: true,
            active: false, date: Date())
    }

    static func didFinish(_ partial: NotchPartialDownload, at finalURL: URL,
                          resourceID: String?) -> Bool {
        guard partial.expectedURL.standardizedFileURL == finalURL.standardizedFileURL,
              let previousID = partial.resourceID, let resourceID else { return false }
        return previousID == resourceID
    }
}
