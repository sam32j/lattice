// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices

/// The system's own island on a display whose camera sits in a capsule. The
/// menu bar shows live activities there, such as Now Playing, and lists each
/// to accessibility as an element of subrole `AXLiveActivity`, compact or
/// expanded. Geometry only: no titles are read, and reads run off the main
/// thread with a short deadline.
final class NotchSystemIslandMonitor {
    static let liveActivitySubrole = "AXLiveActivity"
    static let menuBarAgent = "com.apple.MenuBarAgent"

    /// Where the system's island shows a live activity, in screen
    /// coordinates; nil while it shows none.
    private(set) var frame: CGRect?
    var onChange: ((CGRect?) -> Void)?

    private var timer: Timer?
    private var reading = false
    /// Reads in a row that found nothing. The island can drop its element
    /// for a moment as it changes shape, so it counts as idle only after
    /// two, rather than sending the island beside it back and forth.
    private var misses = 0
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.systemIsland", qos: .userInitiated)

    var isRunning: Bool { timer != nil }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.read() }
        timer.tolerance = 0.1
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        read()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        misses = 0
        guard frame != nil else { return }
        frame = nil
        onChange?(nil)
    }

    private func read() {
        guard timer != nil, !reading else { return }
        reading = true
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        queue.async { [weak self] in
            let found = Self.liveActivityFrame(primaryTop: primaryTop)
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                guard self.timer != nil else { return }
                self.apply(found)
            }
        }
    }

    /// Takes one reading, as `read` does once it arrives.
    func apply(_ found: CGRect?) {
        if let found {
            misses = 0
            guard frame != found else { return }
            frame = found
            onChange?(found)
        } else {
            misses += 1
            guard frame != nil, misses >= 2 else { return }
            frame = nil
            onChange?(nil)
        }
    }

    /// Every live activity the menu bar lists, as one frame in screen
    /// coordinates, or nil when it lists none or cannot be read.
    static func liveActivityFrame(primaryTop: CGFloat) -> CGRect? {
        guard AXIsProcessTrusted(),
              let agent = NSRunningApplication.runningApplications(withBundleIdentifier: menuBarAgent).first
        else { return nil }
        let app = AXUIElementCreateApplication(agent.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var frames: [CGRect] = []
        for window in elements(app, kAXWindowsAttribute) {
            for child in elements(window, kAXChildrenAttribute)
            where string(child, kAXSubroleAttribute) == liveActivitySubrole {
                if let frame = frame(child) { frames.append(frame) }
            }
        }
        return union(frames, primaryTop: primaryTop)
    }

    /// Accessibility frames run down from the top of the primary display.
    static func union(_ frames: [CGRect], primaryTop: CGFloat) -> CGRect? {
        let valid = frames.filter { $0.width > 0 && $0.height > 0 && $0.minX.isFinite && $0.minY.isFinite }
        guard let first = valid.first else { return nil }
        let box = valid.dropFirst().reduce(first) { $0.union($1) }
        return CGRect(x: box.minX, y: primaryTop - box.maxY, width: box.width, height: box.height)
    }

    private static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: point, size: extent)
    }
}
