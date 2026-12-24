// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import CoreServices

/// Apple Music's own favourite mark for the song playing. Other players
/// declare no such thing, so the star shows for Apple Music alone. It uses
/// the Automation consent the other playback controls share, and asks for it
/// only when the star is pressed.
final class MusicFavoriteService: ObservableObject {
    static let shared = MusicFavoriteService()
    static let bundleIdentifier = "com.apple.Music"

    @Published private(set) var isOffered = false
    /// Nil until Apple Music has answered, or while it may not be asked.
    @Published private(set) var favorited: Bool?
    @Published private(set) var pending = false

    private struct State {
        let song: String
        let favorited: Bool
    }
    private var state: State? { didSet { favorited = state?.favorited } }

    private var target: NotchMusicAutomation.Target?
    private var generation = UUID()
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.music-favorite", qos: .utility)

    private init() {}

    func refresh(for playback: NotchPlayback?) {
        let requested = UUID()
        generation = requested
        pending = false
        state = nil
        target = playback?.track.appBundleIdentifier == Self.bundleIdentifier ? playback.flatMap(NotchMusicAutomation.Target.init) : nil
        isOffered = target != nil
        guard let target else { return }
        queue.async { [weak self] in
            let state = Self.read(target)
            DispatchQueue.main.async {
                guard let self, self.generation == requested else { return }
                self.state = state
            }
        }
    }

    func toggle() {
        guard !pending, let target else { return }
        pending = true
        let requested = generation
        let before = state
        if let before { favorited = !before.favorited }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var state: State?
            // A star not read yet is read after consent and then left as it
            // is: the press that asked must not undo a mark made earlier.
            let asks = NotchMusicAutomation.access(to: target) == .consent
            if asks {
                if target.isCurrent { AppleScriptRunner.consentToAutomate(bundleID: target.bundleIdentifier) }
                state = Self.read(target)
            } else if let current = before ?? Self.read(target),
                      DispatchQueue.main.sync(execute: { self?.generation == requested }) {
                let marked = State(song: current.song, favorited: !current.favorited)
                state = Self.write(marked, to: target) ? marked : Self.read(target)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                if self.generation == requested {
                    self.pending = false
                    self.state = state
                } else if asks {
                    // The next song was read before the answer.
                    self.refresh(for: NotchMusicService.shared.playback)
                }
                guard asks else { return }
                // The other controls share this consent.
                NotchMusicService.shared.refreshAutomation()
                NotchShuffleService.shared.accessChanged()
                NotchRepeatService.shared.accessChanged()
            }
        }
    }

    // MARK: Apple Events

    private static let currentTrack: OSType = 0x7054_726B // pTrk
    private static let favorite: OSType = 0x704C_6F76 // pLov
    private static let persistentID: OSType = 0x7050_4953 // pPIS
    private static let name: OSType = 0x706E_616D // pnam

    private static func property(_ code: OSType, of container: NSAppleEventDescriptor) -> NSAppleEventDescriptor? {
        let specifier = NSAppleEventDescriptor.record()
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: typeProperty), forKeyword: AEKeyword(keyAEDesiredClass))
        specifier.setDescriptor(NSAppleEventDescriptor(enumCode: OSType(formPropertyID)), forKeyword: AEKeyword(keyAEKeyForm))
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code), forKeyword: AEKeyword(keyAEKeyData))
        specifier.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        return specifier.coerce(toDescriptorType: typeObjectSpecifier)
    }

    private static func send(_ id: AEEventID, _ object: NSAppleEventDescriptor?, value: Bool? = nil,
                             to target: NotchMusicAutomation.Target) -> NSAppleEventDescriptor? {
        guard target.isCurrent, NotchMusicAutomation.access(to: target) == .granted, let object else { return nil }
        let event = NSAppleEventDescriptor(eventClass: kAECoreSuite, eventID: id,
                                           targetDescriptor: NSAppleEventDescriptor(processIdentifier: target.pid),
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(object, forKeyword: keyDirectObject)
        if let value { event.setParam(NSAppleEventDescriptor(boolean: value), forKeyword: keyAEData) }
        guard let reply = try? event.sendEvent(options: [.waitForReply, .neverInteract, .dontRecord], timeout: 1.5),
              (reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value ?? 0) == 0 else { return nil }
        return reply
    }

    /// One property of a song, or of the current one.
    private static func property(_ code: OSType, ofSong song: NSAppleEventDescriptor?) -> NSAppleEventDescriptor? {
        (song ?? property(currentTrack, of: .null())).flatMap { property(code, of: $0) }
    }

    /// The same for one song every time, and for no other. A song without an
    /// identifier goes by its name.
    private static func identity(of song: NSAppleEventDescriptor?, in target: NotchMusicAutomation.Target) -> String? {
        for code in [persistentID, name] {
            if let text = send(kAEGetData, property(code, ofSong: song), to: target)?
                .paramDescriptor(forKeyword: keyDirectObject)?.stringValue, !text.isEmpty { return text }
        }
        return nil
    }

    private static func read(_ target: NotchMusicAutomation.Target) -> State? {
        guard let song = identity(of: nil, in: target),
              let favorited = send(kAEGetData, property(favorite, ofSong: nil), to: target)
                .flatMap(NotchMusicAutomation.shuffleState(in:)) else { return nil }
        return State(song: song, favorited: favorited)
    }

    private static func write(_ state: State, to target: NotchMusicAutomation.Target) -> Bool {
        MusicFavoriteSupport.mark(state.song, current: {
            send(kAEGetData, property(currentTrack, of: .null()), to: target)?.paramDescriptor(forKeyword: keyDirectObject)
        }, identity: { identity(of: $0, in: target) }, set: {
            send(kAESetData, property(favorite, ofSong: $0), value: state.favorited, to: target) != nil
        })
    }
}
