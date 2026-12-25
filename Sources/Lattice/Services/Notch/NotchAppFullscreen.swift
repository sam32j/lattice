// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import CoreGraphics

/// Full screen an app draws on its own, without a macOS full-screen Space.
/// Games built on GLFW or SDL raise one borderless window over the menu bar
/// on the current desktop, so Space queries never report them.
enum NotchAppFullscreen {
    struct WindowInfo: Equatable {
        var number: CGWindowID = 0
        let ownerPID: pid_t
        let layer: Int
        let alpha: Double
        let bounds: CGRect

        /// The picture of what is being dragged, which belongs to the app it
        /// comes from and has a window of the whole display to move in.
        var showsDrag: Bool { layer == Int(CGWindowLevelForKey(.draggingWindow)) }
    }

    /// Displays the frontmost app covers with a window raised above normal
    /// windows. A level 0 window never counts, so a zoomed window under an
    /// auto-hidden menu bar keeps the island.
    static func coveredDisplays(windows: [WindowInfo], frontmostPID: pid_t?, ownPID: pid_t,
                                displays: [CGDirectDisplayID: CGRect]) -> Set<CGDirectDisplayID> {
        guard let frontmostPID, frontmostPID != ownPID else { return [] }
        let raised = windows.filter { $0.ownerPID == frontmostPID && $0.layer > 0 && $0.alpha > 0 && !$0.showsDrag }
        guard !raised.isEmpty else { return [] }
        return Set(displays.compactMap { id, frame in
            raised.contains { covers($0.bounds, frame) } ? id : nil
        })
    }

    /// Allows a point of rounding on each edge.
    static func covers(_ window: CGRect, _ display: CGRect) -> Bool {
        guard !display.isEmpty else { return false }
        return window.insetBy(dx: -1, dy: -1).contains(display)
    }

    /// Reads the windows on screen only when another app is frontmost.
    static func coveredDisplays() -> Set<CGDirectDisplayID> {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        guard let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              frontmostPID != ownPID,
              let windows = onScreenWindows(ownerPID: frontmostPID),
              !windows.isEmpty
        else { return [] }
        let covered = coveredDisplays(windows: windows, frontmostPID: frontmostPID, ownPID: ownPID,
                                      displays: activeDisplays())
        guard !covered.isEmpty else { return [] }
        let displays = activeDisplays()
        return covered.filter { id in
            guard let frame = displays[id] else { return false }
            return takesOverScreen(presentation: NSApp.currentSystemPresentationOptions,
                                   mainWindow: mainWindowFrame(of: frontmostPID), display: frame)
        }
    }

    private static let readQueue = DispatchQueue(label: "io.github.sam32j.lattice.notch.fullscreen", qos: .utility)

    /// Whether the frontmost app has a raised window over a display, read away
    /// from the main thread and answered on it. Only a yes needs the closer
    /// look of `coveredDisplays()`.
    static func mayCoverDisplay(_ answer: @escaping (Bool) -> Void) {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        guard let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              frontmostPID != ownPID else { return answer(false) }
        readQueue.async {
            let windows = onScreenWindows(ownerPID: frontmostPID) ?? []
            let covers = !coveredDisplays(windows: windows, frontmostPID: frontmostPID, ownPID: ownPID,
                                          displays: activeDisplays()).isEmpty
            DispatchQueue.main.async { answer(covers) }
        }
    }

    /// Whether a raised window that covers a display is the app's own full
    /// screen and not an overlay floating over the desktop, such as a
    /// capture tool's preview or a screen-wide annotation layer. An app that
    /// takes the screen hides the menu bar or the Dock, or makes the covering
    /// window its main window; an overlay does neither. Without Accessibility
    /// the main window is unknown (nil) and any covering window still counts.
    static func takesOverScreen(presentation: NSApplication.PresentationOptions,
                                mainWindow: CGRect??, display: CGRect) -> Bool {
        if !presentation.intersection([.hideMenuBar, .autoHideMenuBar, .hideDock, .fullScreen]).isEmpty {
            return true
        }
        guard let mainWindow else { return true }
        guard let frame = mainWindow else { return false }
        return covers(frame, display)
    }

    /// The frame of the app's main window in global top-left coordinates;
    /// nil without Accessibility, .some(nil) when the app has none.
    static func mainWindowFrame(of pid: pid_t) -> CGRect?? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.05)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &value)
        if status == .noValue || status == .attributeUnsupported { return .some(nil) }
        guard status == .success,
              let window = value, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        let element = window as! AXUIElement
        var positionValue: CFTypeRef?, sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &origin)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return .some(CGRect(origin: origin, size: size))
    }

    /// The windows on screen, front to back, or nil when the window server
    /// did not answer. Shared with the window switcher's exclusive full
    /// screen check.
    static func onScreenWindows(ownerPID: pid_t? = nil) -> [WindowInfo]? {
        guard let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        return entries.compactMap { entry in
            guard let pid = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  ownerPID == nil || ownerPID == pid,
                  let number = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            return WindowInfo(number: number, ownerPID: pid, layer: layer, alpha: alpha, bounds: rect)
        }
    }

    static func activeDisplays() -> [CGDirectDisplayID: CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [:] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [:] }
        var frames: [CGDirectDisplayID: CGRect] = [:]
        for id in ids.prefix(Int(count)) { frames[id] = CGDisplayBounds(id) }
        return frames
    }
}
