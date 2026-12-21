// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Combine
import Foundation

final class NotchMusicSwipeState: ObservableObject {
    static let shared = NotchMusicSwipeState()
    struct Frame: Equatable {
        var direction: NotchMusicTrackSwipe.Direction?
        var progress = 0.0
        var expanded = false
    }
    @Published private(set) var frame = Frame()
    private(set) var completionPending = false
    /// The last explicit next/previous request (swipe, transport button or media key).
    private var lastSwitch: (direction: NotchMusicTrackSwipe.Direction, at: Date)?
    /// FIFO queue of in-flight adapter skip commands awaiting their `sent` replies.
    private var pendingCommandDirections: [NotchMusicTrackSwipe.Direction] = []
    /// The resolved direction of the most recent track change, preserved across
    /// the track notice delay so the cover flips the matching way.
    private(set) var lastTrackDirection: NotchMusicTrackSwipe.Direction = .next
    /// The way a song change turns: backward for previous track, forward for next.
    var turningBack: Bool {
        if let lastSwitch, Date().timeIntervalSince(lastSwitch.at) < 3 {
            return lastSwitch.direction == .previous
        }
        return lastTrackDirection == .previous
    }
    private var globalMediaKeyMonitor: Any?
    private var localMediaKeyMonitor: Any?
    private var expiry: DispatchWorkItem?
    private let scheduleExpiry: (TimeInterval, DispatchWorkItem) -> Void

    init(scheduleExpiry: @escaping (TimeInterval, DispatchWorkItem) -> Void = {
        DispatchQueue.main.asyncAfter(deadline: .now() + $0, execute: $1)
    }) {
        self.scheduleExpiry = scheduleExpiry
    }

    func recordSwitch(_ direction: NotchMusicTrackSwipe.Direction, at date: Date = Date()) {
        lastSwitch = (direction, date)
        lastTrackDirection = direction
    }

    func recordPendingCommandSwitch(_ direction: NotchMusicTrackSwipe.Direction, at date: Date = Date()) {
        pendingCommandDirections.append(direction)
        recordSwitch(direction, at: date)
    }

    func finishPendingCommandSwitch(sent: Bool) {
        guard !pendingCommandDirections.isEmpty else { return }
        let direction = pendingCommandDirections.removeFirst()
        // Only clear `lastSwitch` if no newer command is still in flight with
        // a different direction.
        if !sent, pendingCommandDirections.isEmpty {
            clearSwitch(direction)
        }
    }

    func clearSwitch(_ direction: NotchMusicTrackSwipe.Direction? = nil) {
        if let direction {
            if let index = pendingCommandDirections.firstIndex(of: direction) {
                pendingCommandDirections.remove(at: index)
            }
        } else {
            pendingCommandDirections.removeAll()
        }
        guard let current = lastSwitch else { return }
        if direction == nil || current.direction == direction {
            lastSwitch = nil
        }
    }

    func peekRecentExplicitDirection(at now: Date = Date()) -> NotchMusicTrackSwipe.Direction? {
        guard let lastSwitch else { return nil }
        guard now.timeIntervalSince(lastSwitch.at) < 3 else {
            self.lastSwitch = nil
            return nil
        }
        return lastSwitch.direction
    }

    func consumeRecentExplicitDirection(at now: Date = Date()) -> NotchMusicTrackSwipe.Direction? {
        guard let lastSwitch else { return nil }
        self.lastSwitch = nil
        guard now.timeIntervalSince(lastSwitch.at) < 3 else { return nil }
        return lastSwitch.direction
    }

    func setTrackDirection(_ direction: NotchMusicTrackSwipe.Direction) {
        lastTrackDirection = direction
    }

    /// Passively notes hardware/radial media-key next/previous presses so the
    /// cover's 3D flip follows keyboard skips as well as swipes and buttons.
    func startMonitoringMediaKeys() {
        guard globalMediaKeyMonitor == nil, localMediaKeyMonitor == nil else { return }
        globalMediaKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { [weak self] event in
            self?.handleSystemDefined(event)
        }
        localMediaKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .systemDefined) { [weak self] event in
            self?.handleSystemDefined(event)
            return event
        }
    }

    func stopMonitoringMediaKeys() {
        if let monitor = globalMediaKeyMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = localMediaKeyMonitor { NSEvent.removeMonitor(monitor) }
        globalMediaKeyMonitor = nil
        localMediaKeyMonitor = nil
    }

    private func handleSystemDefined(_ event: NSEvent) {
        guard Int(event.subtype.rawValue) == MusicLaunchSupport.auxiliaryControlButtonsSubtype else { return }
        let raw = UInt32(truncatingIfNeeded: event.data1)
        let state = Int((raw >> 8) & 0xFF)
        guard state == MusicLaunchSupport.keyDownState, (raw & 0x1) == 0 else { return }
        switch MusicLaunchSupport.keyCode(data1: event.data1) {
        case MusicLaunchSupport.nextTrackKeyCode, MusicLaunchSupport.fastForwardKeyCode:
            recordSwitch(.next)
        case MusicLaunchSupport.previousTrackKeyCode, MusicLaunchSupport.rewindKeyCode:
            recordSwitch(.previous)
        default:
            break
        }
    }

    func show(_ frame: Frame, completed: Bool = false, held: Bool = false) {
        expiry?.cancel()
        expiry = nil
        completionPending = completed && frame.progress > 0
        if completed, let direction = frame.direction { recordSwitch(direction) }
        if self.frame != frame { self.frame = frame }
        guard frame.progress > 0, !held else { return }
        let work = DispatchWorkItem { [weak self] in self?.clear() }
        expiry = work
        scheduleExpiry(completed ? 0.22 : 0.5, work)
    }

    func clear() {
        expiry?.cancel()
        expiry = nil
        completionPending = false
        if frame != Frame() { frame = Frame() }
    }
    deinit {
        expiry?.cancel()
        stopMonitoringMediaKeys()
    }
}

