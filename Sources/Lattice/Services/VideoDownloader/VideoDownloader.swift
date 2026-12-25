// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import ImageIO

/// UI state is main-thread owned; each asynchronous job carries a generation.
final class VideoDownloader: ObservableObject {
    static let shared = VideoDownloader()

    @Published var link = "" {
        didSet { if link != oldValue { linkChanged() } }
    }
    @Published var selectedQuality: VideoDownloadQuality = .best
    @Published var selectedHeight: Int = 0

    @Published var dependencies: VideoDownloadDependencies
    @Published var info: VideoDownloadInfo?
    @Published var destination: URL?
    @Published var busy = false
    @Published var isFetching = false
    @Published var isDownloading = false
    @Published var isPaused = false
    @Published var phase = ""
    @Published var progress: Double?
    @Published var downloadProgress: DownloadProgress?
    @Published var error: String?
    @Published var output: URL?
    @Published var thumbnailImage: NSImage?
    @Published var isCompletedSustaining = false
    @Published var showWebsiteSessions = false
    @Published var websiteFailure: VideoWebsiteFailure?
    let websiteSessions: VideoWebsiteSessions
    var inspectedSession: VideoWebsiteSession?

    var completionSustainTimer: DispatchWorkItem?
    var inspectedURL: URL?
    private var lastHandledLink = ""
    var job: VideoDownloadProcess?
    var terminatingJobs: [VideoDownloadProcess] = []
    var generation = UUID()
    let queue = DispatchQueue(label: "com.lattice.video-downloader", qos: .userInitiated)
    let discover: () -> VideoDownloadDependencies
    let historyStore: DownloadHistoryStore
    let completionFeedback: () -> Void
    let readClipboard: () -> String?
    /// Changes with whatever is copied, so an open page need not read the
    /// clipboard to know that nothing new is there.
    let clipboardChangeCount: () -> Int
    var terminationObserver: NSObjectProtocol?

    init(discover: @escaping () -> VideoDownloadDependencies = { .discover() },
         historyStore: DownloadHistoryStore = .shared,
         completionFeedback: @escaping () -> Void = VideoDownloader.playCompletionSound,
         readClipboard: @escaping () -> String? = { NSPasteboard.general.string(forType: .string) },
         clipboardChangeCount: @escaping () -> Int = { NSPasteboard.general.changeCount },
         websiteSessions: VideoWebsiteSessions = .shared) {
        self.discover = discover
        self.dependencies = discover()
        self.historyStore = historyStore
        self.completionFeedback = completionFeedback
        self.readClipboard = readClipboard
        self.clipboardChangeCount = clipboardChangeCount
        self.websiteSessions = websiteSessions

        DispatchQueue.global(qos: .utility).async { VideoBrowserCookies.removeLeftovers() }

        // Load saved destination or default to ~/Downloads
        if let savedPath = UserDefaults.standard.string(forKey: DefaultsKey.videoDownloaderDestination) {
            let url = URL(fileURLWithPath: (savedPath as NSString).expandingTildeInPath)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                self.destination = url
            }
        }
        if self.destination == nil {
            self.destination = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        }

        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.job?.cancel(immediately: true)
            self?.terminatingJobs.forEach { $0.cancel(immediately: true) }
        }
    }

    deinit {
        if let terminationObserver { NotificationCenter.default.removeObserver(terminationObserver) }
        job?.cancel(immediately: true)
        terminatingJobs.forEach { $0.cancel(immediately: true) }
    }

    func refreshDependencies() {
        guard !busy else { return }
        dependencies = discover()
        ToolchainManager.shared.checkHealth()
    }

    func linkChanged() {
        guard link != lastHandledLink else { return }
        lastHandledLink = link
        if isFetching { cancel() }
        inspectedURL = nil
        inspectedSession = nil
        websiteFailure = nil
        guard !busy else { return } // An edited draft must not cancel an active download.
        generation = UUID() // Invalidate any thumbnail request from the old inspected link.
        cancelCompletionSustain()
        info = nil
        output = nil
        error = nil
        thumbnailImage = nil
        progress = nil
        downloadProgress = nil
        phase = ""
        isFetching = false
        isDownloading = false
    }

    var hasCurrentSearchResult: Bool { inspectedURL != nil && (info != nil || output != nil) }

    var isSearchInputEnabled: Bool { !isDownloading && !isPaused }

    /// A video is being looked up, or found and waiting for a yes: a click
    /// elsewhere, to copy a title or answer a message, must not put it away.
    /// Once it downloads, or nothing came of it, there is nothing to hold.
    var holdsSurface: Bool {
        isFetching || (info != nil && !busy && output == nil && error == nil)
    }

    /// What went wrong, in words for the person rather than the tool's own.
    var notice: String? {
        guard let error else { return nil }
        if websiteFailure == .authentication {
            return websiteSessions.hasSession ? VideoDownloaderStrings.noAccessNotice : VideoDownloaderStrings.loginRequiredNotice
        }
        if info == nil, error.contains("Command failed") || error.contains("ERROR:") {
            return VideoDownloaderStrings.fetchFailedNotice
        }
        return VideoDownloadRequest.cleanErrorMessage(error)
    }
    /// The notice wraps here in the island and the floating Hub alike.
    static let noticeWidth: CGFloat = 320

    /// The link field in the island and the floating Hub.
    static let fieldHeight: CGFloat = 36

    /// How tall its page stands in the island and the floating Hub: the
    /// field, and under it only what there is to show.
    var panelHeight: CGFloat {
        let below: CGFloat
        if !dependencies.ready {
            below = 4
        } else if output != nil || isCompletedSustaining || (info != nil && error != nil) {
            below = 124
        } else if info != nil || isDownloading || isPaused {
            below = 98
        } else if let notice {
            // 14 above, the glyph and its gap, then the button and its own.
            let words = NSAttributedString(string: notice, attributes: [.font: NSFont.systemFont(ofSize: 11)])
                .boundingRect(with: NSSize(width: Self.noticeWidth, height: 200), options: .usesLineFragmentOrigin)
            below = 14 + 30 + min(28, ceil(words.height)) + (websiteFailure != nil ? 34 : 0)
        } else {
            below = 0
        }
        return 12 + Self.fieldHeight + below
    }

    func pasteFromClipboard() {
        guard isSearchInputEnabled,
              let text = VideoDownloadRequest.validClipboardURL(read: readClipboard) else { return }
        link = text
    }

    func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose folder"
        panel.directoryURL = destination ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.begin { [weak self] response in
            if response == .OK, let url = panel.url {
                self?.selectDestination(url)
            }
        }
    }

    func selectDestination(_ url: URL) {
        guard !busy, url.isFileURL,
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return }
        destination = url
        UserDefaults.standard.set(url.path, forKey: DefaultsKey.videoDownloaderDestination)
    }

    func pause() {
        guard busy, !isPaused, let job else { return }
        job.pause()
        isPaused = true
        phase = VideoDownloaderStrings.paused
    }

    func resume() {
        guard busy, isPaused, let job else { return }
        job.resume()
        isPaused = false
        phase = VideoDownloaderStrings.downloading
    }

    func cancel() {
        generation = UUID()
        if let job {
            terminatingJobs.append(job)
            job.cancel()
        }
        job = nil
        busy = false
        isFetching = false
        isDownloading = false
        isPaused = false
        progress = nil
        downloadProgress = nil
        phase = output == nil ? "Cancelled. Partial files will be removed." : "Download complete."
    }

    func teardown() {
        cancel()
        link = ""
        info = nil
        inspectedURL = nil
        thumbnailImage = nil
        output = nil
        error = nil
        phase = ""
    }

    var isExpandedFocused: () -> Bool = { false }

    func startCompletionSustain() {
        completionSustainTimer?.cancel()
        isCompletedSustaining = true
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.isCompletedSustaining = false
            if !self.isExpandedFocused() {
                self.resetDownloadState()
            }
            self.objectWillChange.send()
        }
        completionSustainTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: item)
    }

    func cancelCompletionSustain() {
        completionSustainTimer?.cancel()
        completionSustainTimer = nil
        if isCompletedSustaining {
            isCompletedSustaining = false
        }
    }

    func resetDownloadState() {
        let shouldClearLink = hasCurrentSearchResult || error != nil
        cancelCompletionSustain()
        output = nil
        info = nil
        inspectedURL = nil
        inspectedSession = nil
        websiteFailure = nil
        if shouldClearLink { link = "" }
        progress = nil
        downloadProgress = nil
        thumbnailImage = nil
        phase = ""
        error = nil
        isDownloading = false
        isPaused = false
    }
}
