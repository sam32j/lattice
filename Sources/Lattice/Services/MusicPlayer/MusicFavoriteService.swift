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

    private var target: NotchMusicAutomation.Target?
    private var generation = UUID()
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.music-favorite", qos: .utility)

    private init() {}

    func refresh(for playback: NotchPlayback?) {
        let requested = UUID()
        generation = requested
        pending = false
        favorited = nil
        target = playback?.track.appBundleIdentifier == Self.bundleIdentifier ? playback.flatMap(NotchMusicAutomation.Target.init) : nil
        isOffered = target != nil
        guard let target else { return }
        queue.async { [weak self] in
            let state = Self.read(target)
            DispatchQueue.main.async {
                guard let self, self.generation == requested else { return }
                self.favorited = state
            }
        }
    }

    func toggle() {
        guard !pending, let target else { return }
        pending = true
        let requested = generation
        let before = favorited
        if let before { favorited = !before }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var state: Bool?
            // A star not read yet is read after consent and then left as it
            // is: the press that asked must not undo a mark made earlier.
            if NotchMusicAutomation.access(to: target) == .consent {
                if target.isCurrent { AppleScriptRunner.consentToAutomate(bundleID: target.bundleIdentifier) }
                state = Self.read(target)
            } else if let current = before ?? Self.read(target) {
                state = Self.write(!current, to: target) ? !current : Self.read(target)
            }
            DispatchQueue.main.async {
                guard let self, self.generation == requested else { return }
                self.pending = false
                self.favorited = state
            }
        }
    }

    // MARK: Apple Events

    private static let currentTrack: OSType = 0x7054_726B // pTrk
    private static let favorite: OSType = 0x704C_6F76 // pLov

    private static func property(_ code: OSType, of container: NSAppleEventDescriptor) -> NSAppleEventDescriptor? {
        let specifier = NSAppleEventDescriptor.record()
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: typeProperty), forKeyword: AEKeyword(keyAEDesiredClass))
        specifier.setDescriptor(NSAppleEventDescriptor(enumCode: OSType(formPropertyID)), forKeyword: AEKeyword(keyAEKeyForm))
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code), forKeyword: AEKeyword(keyAEKeyData))
        specifier.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        return specifier.coerce(toDescriptorType: typeObjectSpecifier)
    }

    private static func send(_ id: AEEventID, value: Bool? = nil, to target: NotchMusicAutomation.Target) -> NSAppleEventDescriptor? {
        guard target.isCurrent, NotchMusicAutomation.access(to: target) == .granted,
              let track = property(currentTrack, of: .null()), let mark = property(favorite, of: track) else { return nil }
        let event = NSAppleEventDescriptor(eventClass: kAECoreSuite, eventID: id,
                                           targetDescriptor: NSAppleEventDescriptor(processIdentifier: target.pid),
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(mark, forKeyword: keyDirectObject)
        if let value { event.setParam(NSAppleEventDescriptor(boolean: value), forKeyword: keyAEData) }
        guard let reply = try? event.sendEvent(options: [.waitForReply, .neverInteract, .dontRecord], timeout: 1.5),
              (reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value ?? 0) == 0 else { return nil }
        return reply
    }

    private static func read(_ target: NotchMusicAutomation.Target) -> Bool? {
        send(kAEGetData, to: target).flatMap(NotchMusicAutomation.shuffleState(in:))
    }

    private static func write(_ value: Bool, to target: NotchMusicAutomation.Target) -> Bool {
        send(kAESetData, value: value, to: target) != nil
    }
}
