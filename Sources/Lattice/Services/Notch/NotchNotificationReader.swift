// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices

typealias NotchNotificationReader = NotchNotificationReaderCore<NotchNativeNotificationAccess>

extension NotchNotificationReaderCore where Access == NotchNativeNotificationAccess {
    convenience init(pid: pid_t, cancellation: DispatchWorkItem) {
        let bundle = Bundle(path: "/System/Library/CoreServices/NotificationCenter.app")
        let closeTitle = bundle?.localizedString(forKey: "Close", value: "Close", table: "Localizable") ?? "Close"
        self.init(access: NotchNativeNotificationAccess(pid: pid),
                  allowed: { !cancellation.isCancelled && NotchNotificationSupport.isEnabled() && AXIsProcessTrusted() },
                  sourceApplicationName: { labels in
                      guard !labels.isEmpty else { return nil }
                      return NotchNotificationSources.source(for: labels)?.name
                  }, allowsNativeClose: { NotchNotificationSupport.dismissesNative() }, nativeCloseTitle: closeTitle,
                  displays: {
                      var count: UInt32 = 0
                      guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
                      var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
                      guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
                      return displays.prefix(Int(count)).map(CGDisplayBounds)
                  })
    }
}

/// The apps of a nearby iPhone, for banners relayed from it. The catalogue
/// is read once, in the background, the first time such a banner names an
/// app it does not hold, and again for a new name at most every half hour.
/// Reading it costs a few seconds of one core; every lookup after is a list
/// search on the main thread.
enum NotchRemoteApps {
    private static let lock = NSLock()
    private static var apps: [NotchRemoteAppCatalog.App] = []
    private static var readAt: TimeInterval?
    private static var reading = false
    private static var onRead: (() -> Void)?
    private static let rereadInterval: TimeInterval = 30 * 60
    private static let tool = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/"
                                  + "LaunchServices.framework/Support/lsregister")

    /// The app a relayed banner names, or nil while it is unknown. An unknown
    /// name starts a read when one is due; `read` then runs on the main
    /// thread once the catalogue is in.
    static func app(named name: String, read: @escaping () -> Void) -> NotchRemoteAppCatalog.App? {
        let now = ProcessInfo.processInfo.systemUptime
        let (found, starts): (NotchRemoteAppCatalog.App?, Bool) = lock.withLock {
            if let app = NotchRemoteAppCatalog.app(named: name, in: apps) { return (app, false) }
            onRead = read
            guard !reading, readAt.map({ now - $0 >= rereadInterval }) ?? true else { return (nil, false) }
            reading = true
            return (nil, true)
        }
        if starts { DispatchQueue.global(qos: .utility).async { readCatalog() } }
        return found
    }

    private static func readCatalog() {
        let found = list()
        let done: (() -> Void)? = lock.withLock {
            if let found { apps = found }
            readAt = ProcessInfo.processInfo.systemUptime
            reading = false
            defer { onRead = nil }
            return onRead
        }
        if let done { DispatchQueue.main.async(execute: done) }
    }

    /// Streams the listing through the parser, so only the placeholders are
    /// ever held, never the listing itself.
    private static func list() -> [NotchRemoteAppCatalog.App]? {
        let process = Process()
        process.executableURL = tool
        process.arguments = ["-dump", "Bundle"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        var catalog = NotchRemoteAppCatalog()
        var pending = Data()
        let output = pipe.fileHandleForReading
        var finished = false
        while !finished {
            // Each read is let go before the next, or every chunk of the
            // listing would stay alive until the read ends.
            autoreleasepool {
                let chunk = output.readData(ofLength: 1 << 16)
                guard !chunk.isEmpty else { finished = true; return }
                pending.append(chunk)
                var start = pending.startIndex
                while let end = pending[start...].firstIndex(of: 0x0A) {
                    catalog.feed(Substring(String(decoding: pending[start..<end], as: UTF8.self)))
                    start = pending.index(after: end)
                }
                pending = Data(pending[start...])
            }
        }
        if !pending.isEmpty { catalog.feed(Substring(String(decoding: pending, as: UTF8.self))) }
        process.waitUntilExit()
        return process.terminationStatus == 0 ? catalog.finish() : nil
    }
}

/// Resolves a notification's source among running and installed apps, so a
/// message from a closed app keeps its icon and can still open the app after
/// its native banner is gone (issue #2027). The installed list is walked on
/// the notification queue at most every few minutes; the main thread only
/// reads the last walk.
enum NotchNotificationSources {
    typealias Identity = (name: String, bundleIdentifier: String)
    private static let lock = NSLock()
    private static var installed: [Identity] = []
    private static var walkedAt: TimeInterval?
    private static let maximumAge: TimeInterval = 10 * 60

    static func refreshIfStale() {
        let now = ProcessInfo.processInfo.systemUptime
        guard lock.withLock({ walkedAt.map { now - $0 >= maximumAge } ?? true }) else { return }
        let apps = InstalledApps.installedApplications(includeSystemApplications: true)
            .compactMap { app -> Identity? in app.bundleID.map { (app.name, $0) } }
        lock.withLock { installed = apps; walkedAt = now }
    }

    static func source(for labels: [String]) -> (name: String, bundleIdentifier: String)? {
        let running = NSWorkspace.shared.runningApplications.compactMap { app -> Identity? in
            guard let name = app.localizedName, let identifier = app.bundleIdentifier else { return nil }
            return (name, identifier)
        }
        let installed = lock.withLock { self.installed }
        guard let identifier = NotchNotificationSupport.sourceBundleIdentifier(
            for: labels, running: running, installed: installed) else { return nil }
        guard let name = (running.first { $0.bundleIdentifier == identifier }
                          ?? installed.first { $0.bundleIdentifier == identifier })?.name else { return nil }
        return (name, identifier)
    }
}

/// Thin native adapter. The core owns traversal, identity checks, budgets and
/// action order; this type only translates its operations to accessibility calls.
struct NotchNativeNotificationAccess: NotchNotificationAccess {
    typealias Element = AXUIElement
    private enum Failure: Error { case unavailable }
    private let application: AXUIElement

    init(pid: pid_t) {
        application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.1)
    }

    func windows() throws -> [AXUIElement] {
        guard let value = try value(application, kAXWindowsAttribute) else { return [] }
        guard let elements = value as? [AXUIElement] else { throw Failure.unavailable }
        return elements
    }

    func hasFocusedWindow() throws -> Bool {
        // AXNoValue means no focused window; an unsupported attribute cannot
        // establish that the center is closed, so it fails the read instead.
        guard let value = try value(application, kAXFocusedWindowAttribute, allowsUnsupported: false) else { return false }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { throw Failure.unavailable }
        return true
    }

    func string(_ element: AXUIElement, _ attribute: String) throws -> String? {
        guard let value = try value(element, attribute) else { return nil }
        if attribute == "AXAttributedDescription", let text = value as? NSAttributedString { return text.string }
        guard let string = value as? String else { throw Failure.unavailable }
        return string
    }

    func children(_ element: AXUIElement) throws -> [AXUIElement] {
        guard let value = try value(element, kAXChildrenAttribute) else { return [] }
        guard let elements = value as? [AXUIElement] else { throw Failure.unavailable }
        return elements
    }

    func actions(_ element: AXUIElement) throws -> [String] {
        AXUIElementSetMessagingTimeout(element, 0.1)
        var result: CFArray?
        let error = AXUIElementCopyActionNames(element, &result)
        if error == .notImplemented || error == .actionUnsupported { return [] }
        guard error == .success, let actions = result as? [String] else { throw Failure.unavailable }
        return actions
    }

    /// Global screen coordinates with the origin at the top left, the same
    /// space as the display bounds the core compares against. Nil once the
    /// window is gone or when it has no position to move.
    func frame(_ element: AXUIElement) throws -> CGRect? {
        AXUIElementSetMessagingTimeout(element, 0.1)
        var result: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &result)
        if [.invalidUIElement, .noValue, .attributeUnsupported].contains(error) { return nil }
        guard error == .success, let position = result, let size = try value(element, kAXSizeAttribute) else {
            throw Failure.unavailable
        }
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else {
            throw Failure.unavailable
        }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(unsafeBitCast(position, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &extent) else { throw Failure.unavailable }
        return CGRect(origin: origin, size: extent)
    }

    func press(_ element: AXUIElement) -> Bool {
        perform(kAXPressAction, on: element)
    }

    func perform(_ action: String, on element: AXUIElement) -> Bool {
        AXUIElementSetMessagingTimeout(element, 0.1)
        return AXUIElementPerformAction(element, action as CFString) == .success
    }

    func move(_ element: AXUIElement, to origin: CGPoint) -> Bool {
        AXUIElementSetMessagingTimeout(element, 0.1)
        var origin = origin
        guard let value = AXValueCreate(.cgPoint, &origin) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success
    }

    func same(_ lhs: AXUIElement, _ rhs: AXUIElement) -> Bool { CFEqual(lhs, rhs) }

    private func value(_ element: AXUIElement, _ attribute: String, allowsUnsupported: Bool = true) throws -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.1)
        var result: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &result)
        if error == .noValue || (allowsUnsupported && error == .attributeUnsupported) { return nil }
        guard error == .success else { throw Failure.unavailable }
        return result
    }
}
