// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// Keeps the trackpad's raw touches out of the app while a file is dragged out
/// of it, from the island or a window. macOS moves the picture from this app, one waiting event at a
/// time, and a finger resting on the trackpad sends twice as many touches as
/// moves: with both in the queue the picture falls further behind the pointer
/// the longer the drag goes on. Moves, clicks and swipes between spaces are
/// other events and pass untouched.
final class DragTouchFilter {
    private static let gesture = CGEventType(rawValue: 29)!
    private let lock = NSLock()
    private var tap: CFMachPort?
    private var loop: CFRunLoop?

    func start() {
        lock.lock(); defer { lock.unlock() }
        guard tap == nil else { return }
        let callback: CGEventTapCallBack = { _, type, event, info in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let info { Unmanaged<DragTouchFilter>.fromOpaque(info).takeUnretainedValue().rearm() }
                return Unmanaged.passUnretained(event)
            }
            // The button is up: the drag is over, whether or not it was heard.
            guard type == DragTouchFilter.gesture,
                  CGEventSource.buttonState(.combinedSessionState, button: .left) else {
                return Unmanaged.passUnretained(event)
            }
            return nil
        }
        guard let port = InputEventTap.create(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                              eventsOfInterest: 1 << CGEventMask(Self.gesture.rawValue), callback: callback,
                                              userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }
        tap = port
        // Answered away from the main thread, which the drag needs to itself.
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            self?.loop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
    }

    func stop() {
        lock.lock(); defer { lock.unlock() }
        guard let port = tap else { return }
        InputEventTap.enable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        if let loop { CFRunLoopStop(loop) }
        tap = nil
        loop = nil
    }

    private func rearm() {
        lock.lock(); defer { lock.unlock() }
        if let tap { InputEventTap.enable(tap: tap, enable: true) }
    }

    deinit { stop() }
}
