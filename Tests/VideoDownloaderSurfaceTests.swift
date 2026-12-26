// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// How long the island and the floating Hub stay for the Video Downloader.
/// The island's and the Hub's own code runs here on made-up surroundings.
enum VideoDownloaderSurfaceTests {
    struct Model { var holdsSurface = false, isDownloading = false }
    enum VideoDownloader { static var shared = Model() }
    enum AppManagerPanelState { static var keepsSurfaceOpenOnOutsideClick = false }
    enum Page { case hub, music, videoDownloader }
    enum Utility { case appManager, videoDownloader }

    class IslandState {
        var expanded = true, showingSections = false, pinned = false, closed = 0
        var selected = Page.videoDownloader
        func collapse() { closed += 1; expanded = false }
    }
    class HubState {
        static var shared = Hub()
        var activeUtility: Utility? = .videoDownloader
        var isPinned = false
    }
    enum LatticeHubService { static var shared: Hub { Hub.shared } }

    static func run(_ suite: TestSuite) {
        model(suite)
        island(suite)
        hub(suite)
    }

    private static func model(_ suite: TestSuite) {
        let model = Lattice.model()
        suite.expect(!model.holdsSurface, "an empty field holds nothing open")
        model.busy = true; model.isFetching = true
        suite.expect(model.holdsSurface, "a video being looked up holds its page open")
        model.busy = false; model.isFetching = false
        let searching = model.panelHeight
        model.info = VideoDownloadInfo(title: "Video", creator: "", duration: nil, thumbnailURL: nil, sourceLabel: "",
                                       qualities: [], hasAudio: false, estimatedSizeBytes: [:])
        suite.expect(model.holdsSurface, "a video found waits for its yes with the page open")
        suite.expect(searching == 48 && model.panelHeight == 146, "the page grows only for what there is to show")
        model.busy = true; model.isDownloading = true
        suite.expect(!model.holdsSurface, "a download needs no open page")
        model.busy = false; model.isDownloading = false; model.error = "ERROR: broken"
        suite.expect(!model.holdsSurface, "a failed download holds nothing open")
        model.error = nil; model.output = URL(fileURLWithPath: "/tmp/video.mkv")
        suite.expect(!model.holdsSurface, "a finished download holds nothing open")
        model.output = nil; model.info = nil; model.error = "Command failed: ERROR: unsupported"
        suite.expect(!model.holdsSurface && model.notice == VideoDownloaderStrings.fetchFailedNotice,
                     "a lookup that failed is told in plain words and holds nothing open")
        let short = model.panelHeight
        model.error = String(repeating: "A long story about what went wrong. ", count: 4)
        suite.expect(model.panelHeight > short, "a notice of two lines gets the room for both")
    }

    private enum Lattice {
        static func model() -> VideoDownloaderModel {
            VideoDownloaderModel(discover: { VideoDownloadDependencies(
                                     tools: Dictionary(uniqueKeysWithValues: VideoDownloadDependencies.required.map { ($0, "/usr/bin/true") }),
                                     environment: [:]) },
                                 historyStore: DownloadHistoryStore(storeURL: URL(fileURLWithPath: "/dev/null/none")),
                                 completionFeedback: {}, readClipboard: { nil },
                                 websiteSessions: VideoWebsiteSessions(
                                     defaults: UserDefaults(suiteName: "io.github.sam32j.lattice.tests.surface-\(UUID())")!,
                                     cookies: VideoBrowserCookies(hasKey: { _ in false })))
        }
    }

    private static func island(_ suite: TestSuite) {
        defer { VideoDownloader.shared = Model() }
        VideoDownloader.shared.holdsSurface = true
        let island = Island()
        suite.expect(island.holdsVideoDownloader, "the island stays while a video is looked up or waits")
        island.selected = .hub
        suite.expect(island.holdsVideoDownloader, "it stays as well for the page opened from the Hub")
        HubState.shared.activeUtility = .appManager
        suite.expect(!island.holdsVideoDownloader, "another tool in the Hub is not held for a video")
        HubState.shared.activeUtility = .videoDownloader
        island.selected = .music
        suite.expect(!island.holdsVideoDownloader, "nor is another page")
        island.selected = .videoDownloader; island.expanded = false
        suite.expect(!island.holdsVideoDownloader, "a closed island is not held at all")

        VideoDownloader.shared = Model(holdsSurface: false, isDownloading: true)
        for page in [Page.videoDownloader, .hub] {
            let island = Island(); island.selected = page
            island.videoDownloadBegan()
            suite.expect(island.closed == 1, "the island closes once the download began (\(page))")
        }
        let pinned = Island(); pinned.pinned = true; pinned.videoDownloadBegan()
        let elsewhere = Island(); elsewhere.selected = .music; elsewhere.videoDownloadBegan()
        VideoDownloader.shared.isDownloading = false
        let refused = Island(); refused.videoDownloadBegan()
        suite.expect(pinned.closed == 0 && elsewhere.closed == 0 && refused.closed == 0,
                     "a pinned island, another page and a download that did not begin stay as they are")
    }

    private static func hub(_ suite: TestSuite) {
        defer { VideoDownloader.shared = Model(); AppManagerPanelState.keepsSurfaceOpenOnOutsideClick = false }
        let hub = Hub()
        suite.expect(!hub.effectivelyPinned, "the floating Hub closes on a click elsewhere")
        VideoDownloader.shared.holdsSurface = true
        suite.expect(hub.effectivelyPinned && !hub.isPinned, "it stays for a video without pressing its pin")
        hub.activeUtility = .appManager
        suite.expect(!hub.effectivelyPinned, "and only on the Video Downloader's page")
        AppManagerPanelState.keepsSurfaceOpenOnOutsideClick = true
        suite.expect(hub.effectivelyPinned, "the App Manager still holds it for its own work")
    }
}

/// The real model, out of reach of the made-up one's name.
private typealias VideoDownloaderModel = VideoDownloader
