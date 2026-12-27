// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The production scan and completion methods run with the real filesystem
/// and progress observer. Only UI refreshes and file watchers are replaced.
enum NotchDownloadScanTests {
    class Fixture {
        let queue = DispatchQueue(label: "io.github.sam32j.lattice.tests.download-scan")
        var folder: URL?
        var generation = UUID()
        var progressObserver: NotchDownloadProgressObserver?
        var partials: [URL: NotchPartialDownload] = [:]
        var folderItems: [NotchDownloadItem] = []
        var fileSources: [URL: DispatchSourceFileSystemObject] = [:]
        var finished: [NotchDownloadItem] = []
        var completedAfterClear: [URL: Date] = [:]
        var expiry: DispatchWorkItem?
        var scanning = false
        var rescan = false
        var folderUnavailable = false
        var onArrival: ((NotchDownloadItem) -> Void)?
        var refreshes = 0
        func watch(_ url: URL, directory: Bool) -> DispatchSourceFileSystemObject? { nil }
        func scheduleScan() {}
        func refreshItems() { refreshes += 1 }
        func stop() {
            generation = UUID()
            expiry?.cancel()
            progressObserver?.stop()
            progressObserver = nil
            folder = nil
        }
    }

    static func run(_ suite: TestSuite, folder: URL) throws {
        try concurrentDownloads(suite, folder: folder)
    }

    private static func wait(timeout: TimeInterval = 3, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return condition()
    }

    private static func concurrentDownloads(_ suite: TestSuite, folder: URL) throws {
        let root = folder.appendingPathComponent("concurrent-downloads")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let success = root.appendingPathComponent("success.part")
        let cancelled = root.appendingPathComponent("cancelled.part")
        try Data([1]).write(to: success)
        try Data([2]).write(to: cancelled)
        let service = Service()
        service.folder = root
        service.partials = NotchDownloadSupport.scanFolder(root)?.partials ?? [:]
        var arrivals = 0
        service.onArrival = { _ in arrivals += 1 }
        defer { service.stop(); service.queue.sync {} }
        try FileManager.default.moveItem(at: success, to: success.deletingPathExtension())
        try FileManager.default.removeItem(at: cancelled)
        service.scan()
        suite.expect(wait { arrivals == 1 },
                     "only the completed download is announced when another is cancelled")
        suite.expect(service.partials.isEmpty && service.finished.count == 1,
                     "the scan retires both partials while retaining only the successful arrival")
    }

}
