// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Combine
import Foundation

/// Finds the moving cover of the album playing, once a player that can show
/// it is on screen. Nothing is asked for while its option is off. A cover is
/// fetched whole, once, and loops from a temporary folder that is emptied
/// when the app starts; an album without one is remembered until it quits.
final class MotionArtworkService: ObservableObject {
    static let shared = MotionArtworkService()

    struct Cover: Equatable {
        let file: URL
        let shape: MotionArtworkSupport.Shape
    }

    @Published private(set) var cover: Cover?

    private struct Key: Hashable {
        let artist: String
        let album: String
        /// The shape asked for first; an album may have only the other.
        let shape: MotionArtworkSupport.Shape
    }

    /// A viewer as wide as a display is better filled by a square cover.
    static let wideViewer = NotchLockScreenService.viewer

    /// Skipping through songs must not send a request for each.
    private static let settleDelay: TimeInterval = 0.8
    private static let keptFiles = 6
    private static let retryDelay: TimeInterval = 120

    private var viewers: Set<String> = []
    private var subscription: AnyCancellable?
    private var current: Key?
    private var task: Task<Void, Never>?
    private var covers: [Key: Cover] = [:]
    private var order: [Key] = []
    private var without: Set<Key> = []
    private var failed: [Key: Date] = [:]
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(MotionArtworkSupport.folderPrefix)\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    private init() {
        // Covers of an earlier run that never got to clean up.
        let temporary = FileManager.default.temporaryDirectory
        DispatchQueue.global(qos: .utility).async {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: temporary.path)) ?? []
            for name in MotionArtworkSupport.abandonedFolders(among: names, isRunning: { kill($0, 0) == 0 || errno == EPERM }) {
                try? FileManager.default.removeItem(at: temporary.appendingPathComponent(name))
            }
        }
    }

    func setVisible(_ visible: Bool, for viewer: String) {
        if visible { viewers.insert(viewer) } else { viewers.remove(viewer) }
        sync()
    }

    func syncWithPreferences() { sync() }

    private func sync() {
        guard !viewers.isEmpty, MotionArtworkSupport.isEnabled() else {
            subscription = nil
            stopLookup()
            current = nil
            if cover != nil { cover = nil }
            if !MotionArtworkSupport.isEnabled() { forget() }
            return
        }
        guard subscription == nil else {
            playbackChanged(NotchMusicService.shared.playback)
            return
        }
        subscription = NotchMusicService.shared.$playback
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.playbackChanged($0) }
    }

    private func forget() {
        guard !covers.isEmpty || !without.isEmpty || !failed.isEmpty else { return }
        covers = [:]
        order = []
        without = []
        failed = [:]
        try? FileManager.default.removeItem(at: folder)
    }

    private func stopLookup() {
        task?.cancel()
        task = nil
    }

    private func playbackChanged(_ playback: NotchPlayback?) {
        guard let playback, let artist = playback.track.artist, let album = playback.track.album,
              !artist.isEmpty, !album.isEmpty else {
            // A gap between two songs keeps the cover, as the still one does,
            // but nothing is looked up for a song no longer there.
            guard playback != nil else {
                if task != nil {
                    stopLookup()
                    current = nil
                }
                return
            }
            stopLookup()
            current = nil
            if cover != nil { cover = nil }
            return
        }
        let key = Key(artist: artist, album: album, shape: viewers.contains(Self.wideViewer) ? .square : .tall)
        guard key != current else { return }
        stopLookup()
        current = key
        let known = covers[key]
        if cover != known { cover = known }
        guard known == nil, !without.contains(key),
              failed[key].map({ Date().timeIntervalSince($0) > Self.retryDelay }) ?? true else { return }
        let folder = folder, title = playback.track.title
        task = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: UInt64(Self.settleDelay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            let result: Result<Cover?, Error>
            do { result = .success(try await Self.find(key, title: title, in: folder)) } catch { result = .failure(error) }
            guard !Task.isCancelled else {
                if case .success(let cover?) = result { try? FileManager.default.removeItem(at: cover.file) }
                return
            }
            await MainActor.run { Self.shared.finish(key, result) }
        }
    }

    private func finish(_ key: Key, _ result: Result<Cover?, Error>) {
        switch result {
        case .failure:
            // One more try if the album is still on by then. After that it
            // waits for the album to come round again.
            let again = failed[key] == nil
            failed[key] = Date()
            guard again else { break }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay + 1) { [weak self] in
                guard let self, self.subscription != nil, self.current == key, self.task == nil, self.covers[key] == nil else { return }
                self.current = nil
                self.playbackChanged(NotchMusicService.shared.playback)
            }
        case .success(nil): without.insert(key)
        case .success(let found?):
            guard subscription != nil else {
                try? FileManager.default.removeItem(at: found.file)
                return
            }
            covers[key] = found
            order.append(key)
            while order.count > Self.keptFiles {
                let oldest = order.removeFirst()
                if let dropped = covers.removeValue(forKey: oldest) { try? FileManager.default.removeItem(at: dropped.file) }
            }
            if current == key { cover = found }
        }
        if current == key { task = nil }
    }

    /// Nil when the album has no moving cover; a request that fails throws.
    private static func find(_ key: Key, title: String?, in folder: URL) async throws -> Cover? {
        let country = Locale.current.region?.identifier ?? "US"
        func albums(_ title: String?) async throws -> [MotionArtworkSupport.Album] {
            guard let search = MotionArtworkSupport.searchURL(artist: key.artist, album: key.album, title: title, country: country) else { return [] }
            let results = try await MotionArtworkDownload.load(search, accept: "application/json",
                limit: MotionArtworkSupport.maximumSearchBytes, allows: MotionArtworkSupport.isSearch)
            return MotionArtworkSupport.albums(in: results, artist: key.artist, album: key.album)
        }
        var matches = try await albums(nil)
        if matches.isEmpty, let title { matches = try await albums(title) }
        for album in matches {
            try Task.checkCancellation()
            // The address the search gives leads to the album's own through a
            // redirect, which stays on the same host.
            let page = try await MotionArtworkDownload.load(album.page, accept: "text/html",
                limit: MotionArtworkSupport.maximumPageBytes, allows: MotionArtworkSupport.isPage)
            let playlists = MotionArtworkSupport.playlists(inPage: String(decoding: page, as: UTF8.self))
            for shape in MotionArtworkSupport.Shape.allCases.sorted(by: { $0 == key.shape && $1 != key.shape }) {
                guard let master = playlists[shape], let file = try await video(master, width: shape == .square ? 1080 : 800, in: folder) else { continue }
                return Cover(file: file, shape: shape)
            }
        }
        return nil
    }

    private static func video(_ master: URL, width: CGFloat, in folder: URL) async throws -> URL? {
        func playlist(_ url: URL) async throws -> String {
            String(decoding: try await MotionArtworkDownload.load(url, accept: "application/vnd.apple.mpegurl",
                limit: MotionArtworkSupport.maximumPlaylistBytes, allows: MotionArtworkSupport.isVideo), as: UTF8.self)
        }
        guard let variant = MotionArtworkSupport.variant(from: MotionArtworkSupport.variants(inMaster: try await playlist(master), base: master), width: width),
              let source = MotionArtworkSupport.file(inMedia: try await playlist(variant.url), base: variant.url) else { return nil }
        let data = try await MotionArtworkDownload.load(source, accept: "video/mp4",
            limit: MotionArtworkSupport.maximumVideoBytes, allows: MotionArtworkSupport.isVideo)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        try data.write(to: file, options: .atomic)
        return file
    }
}

/// One ephemeral request without cookies or cache, bounded while its bytes
/// arrive. It follows a redirect only to a host its caller allows.
private final class MotionArtworkDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct Refused: Error {}
    private var data = Data()
    private var accepted = false
    private let limit: Int
    private let allows: (URL?) -> Bool
    private var continuation: CheckedContinuation<Data, Error>?

    private init(limit: Int, allows: @escaping (URL?) -> Bool, continuation: CheckedContinuation<Data, Error>) {
        self.limit = limit
        self.allows = allows
        self.continuation = continuation
    }

    static func load(_ url: URL, accept: String, limit: Int, allows: @escaping (URL?) -> Bool) async throws -> Data {
        guard allows(url) else { throw Refused() }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 60
        configuration.allowsConstrainedNetworkAccess = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpAdditionalHeaders = ["User-Agent": "Lattice", "Accept": accept]
        let running = Running()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let delegate = MotionArtworkDownload(limit: limit, allows: allows, continuation: continuation)
                let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
                session.dataTask(with: url).resume()
                running.adopt(session)
                session.finishTasksAndInvalidate()
            }
        } onCancel: { running.cancel() }
    }

    /// The session a cancelled task has to end, whichever comes first.
    private final class Running: @unchecked Sendable {
        private let lock = NSLock()
        private var session: URLSession?
        private var cancelled = false

        func adopt(_ session: URLSession) {
            let stop = lock.withLock { () -> Bool in
                self.session = session
                return cancelled
            }
            if stop { session.invalidateAndCancel() }
        }

        func cancel() {
            let session = lock.withLock { () -> URLSession? in
                cancelled = true
                return self.session
            }
            session?.invalidateAndCancel()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        accepted = (response as? HTTPURLResponse)?.statusCode == 200 && allows(response.url)
            && response.expectedContentLength <= Int64(limit)
        completionHandler(accepted ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        guard accepted, chunk.count <= limit - data.count else {
            accepted = false
            dataTask.cancel()
            return
        }
        data.append(chunk)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(allows(request.url) ? request : nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let result: Result<Data, Error> = error == nil && accepted ? .success(data) : .failure(error ?? Refused())
        continuation?.resume(with: result)
        continuation = nil
    }
}
