// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Exercises the adapter's production reply closure with its main-thread
/// delivery held back, as when a stop or source change wins the race.
enum NotchMusicArtworkReplyTests {
    typealias NotchMusicService = Service

    enum ImageThumbnailer {
        static func thumbnail(data: Data, pointSize: CGFloat, scale: CGFloat) -> NSImage? { nil }
    }

    final class Queue {
        var work: [() -> Void] = []
        func async(execute: @escaping () -> Void) { work.append(execute) }
        func drain() { while !work.isEmpty { work.removeFirst()() } }
    }

    enum DispatchQueue {
        static let main = Queue()
    }

    final class NotchMusicPipeReader {
        let receive: (Data) -> Void
        init(receive: @escaping (Data) -> Void) { self.receive = receive }
    }

    class Fixture {
        var generation = UUID()
        var commandFailed = false
        var acceptsSource = true
        var received = 0
        func receiveValidation(_ reply: [String: Any]) {}
        func receiveQueue(_ reply: [String: Any]) {}
        func acceptsSourceReply(automatic: Bool?, sources: [NotchPlaybackSource]) -> Bool { acceptsSource }
        func receive(_ reading: Service.Reading) { received += 1 }
        static func artworkTint(of image: NSImage) -> NotchArtworkTint? { nil }
    }

    static func run(_ suite: TestSuite) {
        let data = Data(#"{"pid":42,"kMRMediaRemoteNowPlayingInfoTitle":"First"}"#.utf8)
        let current = Service()
        let reader = current.makeReader()
        reader.receive(data)
        suite.expect(current.received == 0,
                     "an adapter reply waits for main-thread acceptance before delivery")
        DispatchQueue.main.drain()
        suite.expect(current.received == 1,
                     "an accepted current adapter reply is delivered once")

        let stopped = Service()
        let oldReader = stopped.makeReader()
        // disconnect() invalidates the adapter's generation before stopping it.
        stopped.generation = UUID()
        oldReader.receive(data)
        DispatchQueue.main.drain()
        suite.expect(stopped.received == 0,
                     "a reply still decoding after the player stops is discarded")

        let pending = Service()
        let pendingReader = pending.makeReader()
        pendingReader.receive(data)
        pending.generation = UUID()
        DispatchQueue.main.drain()
        suite.expect(pending.received == 0,
                     "a stop before main-thread delivery also discards the queued reading")

        let rejected = Service()
        rejected.acceptsSource = false
        rejected.makeReader().receive(data)
        DispatchQueue.main.drain()
        suite.expect(rejected.received == 0,
                     "an automatic source reply rejected while restoring another player is discarded")
    }
}
