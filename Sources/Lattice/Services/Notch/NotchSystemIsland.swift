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
    private var timerInterval: TimeInterval = 0
    private var reading = false
    private var pendingRead = false
    private var axObserver: AXObserver?
    private var observedPID: pid_t = 0
    /// The menu bar's windows and their children each observed for moves and
    /// resizes, compared by identity: a child replaced by another of the
    /// same count is still observed anew.
    private var observedElements: [AXUIElement] = []
    /// Moves on with each stop, so a read begun before it is not applied.
    private var stopGeneration = 0
    private var burstWork: [DispatchWorkItem] = []
    /// Reads in a row that found nothing. The island can drop its element
    /// for a moment as it changes shape, so it counts as idle only after
    /// two, rather than sending the island beside it back and forth.
    private var misses = 0
    /// When a reading last found the island, and the first word since then
    /// from the menu bar that something changed.
    private var lastSeen: TimeInterval = 0
    private var notified: TimeInterval?
    /// When the island that is gone began to draw in, as near as that is
    /// known: told of later, whatever follows it picks it up on its way.
    private(set) var endedAt: TimeInterval?
    /// The menu bar's own word if it sent one, or halfway between the last
    /// reading that found the island and the first that did not.
    static func ending(lastSeen: TimeInterval, missed: TimeInterval, notified: TimeInterval?) -> TimeInterval {
        if let notified, notified > lastSeen, notified <= missed { return notified }
        return max((lastSeen + missed) / 2, missed - 0.25)
    }
    /// A first empty reading is checked again this soon, not with the next
    /// regular one half a second on.
    private static let confirmTime: TimeInterval = 0.04
    private static let settleTime: TimeInterval = 0.015
    /// The island is gone from what the menu bar tells, while its pill is
    /// still drawn: the island beside it merges into that one as it stands.
    private(set) var standsEmpty = false
    private func read(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay)) { [weak self] in self?.read(immediate: true) }
    }
    private let queue = DispatchQueue(label: "io.github.sam32j.lattice.systemIsland", qos: .utility)

    var isRunning: Bool { timer != nil }

    /// Mission Control is up over an island beside the system's, which goes
    /// by that one alone: it is read often, as it changes there without
    /// always sending a notification.
    var followsClosely = false {
        didSet {
            guard followsClosely != oldValue, timer != nil else { return }
            scheduleTimer()
            read()
        }
    }
    private static let closeInterval: TimeInterval = 0.06

    /// The island is open over the camera, where the system's could open too.
    var watchesOpening = false {
        didSet {
            guard watchesOpening != oldValue, timer != nil else { return }
            scheduleTimer()
            read()
        }
    }

    /// Taller than this, the system's island is open rather than a pill.
    private static let openHeight: CGFloat = 50
    static func isOpen(_ frame: CGRect) -> Bool { frame.height > openHeight }
    /// A pill that only swells in place with the pointer over it. One that
    /// slides aside under a swipe, widens to one side, opens or closes takes
    /// the island beside it along at once, wherever the pointer is.
    static func growsUnderPointer(from: CGRect, to: CGRect, pointer: CGPoint) -> Bool {
        let leading = from.minX - to.minX, trailing = to.maxX - from.maxX
        return !isOpen(from) && !isOpen(to) && from.intersects(to)
            && min(leading, trailing) >= -0.5 && max(leading, trailing) <= 16 && abs(leading - trailing) <= 1
            && [from, to].contains { $0.insetBy(dx: -2, dy: -2).contains(pointer) }
    }
    var showsOpen: Bool { frame.map(Self.isOpen) ?? false }

    /// Closes the system's island if it is open. It offers nothing for that
    /// but a click outside it, so one is told to the menu bar's own process,
    /// below its island and clear of the menus: no other app hears it, and
    /// the pointer stays where it is. Its pill ignores the click.
    func closeOpenIsland() {
        guard let frame, let screen = NSScreen.screens.first(where: { $0.frame.intersects(frame) }),
              let top = NSScreen.screens.first?.frame.maxY, AXIsProcessTrusted() else { return }
        let pid = observedPID > 0 ? observedPID
            : NSRunningApplication.runningApplications(withBundleIdentifier: Self.menuBarAgent).first?.processIdentifier ?? 0
        guard pid > 0 else { return }
        let point = CGPoint(x: frame.midX, y: top - screen.frame.midY)
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            event?.setIntegerValueField(.mouseEventClickState, value: 1)
            event?.flags = []
            event?.postToPid(pid)
        }
        poke()
    }
    private static let neededMisses = 2

    private var desiredPollInterval: TimeInterval {
        if followsClosely { return Self.closeInterval }
        if watchesOpening, frame != nil { return 0.12 }
        if axObserver == nil || frame != nil { return 0.5 }
        return 1.5
    }

    deinit {
        timer?.invalidate()
        cancelBurst()
        teardownObserver()
    }

    func start() {
        guard timer == nil else { return }
        ensureObserver()
        scheduleTimer()
        read()
    }

    private func scheduleTimer() {
        let interval = desiredPollInterval
        guard timer == nil || timerInterval != interval else { return }
        timer?.invalidate()
        timerInterval = interval
        // Low-frequency fallback safety net alongside live AXObserver
        // notifications and `poke()` bursts from MenuBarAgent / playback.
        let created = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.ensureObserver()
            self?.read()
        }
        created.tolerance = interval * 0.2
        timer = created
        RunLoop.main.add(created, forMode: .common)
    }

    func stop() {
        stopGeneration += 1
        timer?.invalidate()
        timer = nil
        timerInterval = 0
        cancelBurst()
        teardownObserver()
        pendingRead = false
        misses = 0
        notified = nil
        endedAt = nil
        guard frame != nil else { return }
        frame = nil
        onChange?(nil)
    }

    /// Triggers an immediate check plus a short follow-up burst when a live
    /// activity event (such as Now Playing or an AX notification from
    /// `MenuBarAgent`) indicates the system's island is appearing or resizing.
    func poke() { readBurst(after: [0.04, 0.12, 0.25, 0.45]) }

    /// Mission Control closing, the system's island widens back, not always
    /// with a notification: an island beside it stood too close until the
    /// next regular reading, half a second later.
    func followReturn() {
        followsReturnUntil = ProcessInfo.processInfo.systemUptime + Self.returnTime
        readBurst(after: [])
    }

    private static let returnTime: TimeInterval = 1
    private var followsReturnUntil: TimeInterval = 0

    private func readBurst(after delays: [TimeInterval]) {
        guard timer != nil else { return }
        read(immediate: true)
        cancelBurst()
        // A notification meanwhile starts a burst of its own in place of this one.
        let left = followsReturnUntil - ProcessInfo.processInfo.systemUptime
        let following = left > 0 ? Array(stride(from: 0.05, through: left, by: 0.05)) : []
        for delay in following.isEmpty ? delays : following {
            let work = DispatchWorkItem { [weak self] in self?.read(immediate: true) }
            burstWork.append(work)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    private func cancelBurst() {
        burstWork.forEach { $0.cancel() }
        burstWork.removeAll()
    }

    private static let observedNotifications: [String] = [
        kAXWindowCreatedNotification,
        kAXUIElementDestroyedNotification,
        kAXCreatedNotification,
        kAXMovedNotification,
        kAXResizedNotification,
        kAXLayoutChangedNotification,
        kAXApplicationShownNotification,
        "AXChildrenChanged"
    ]

    private func ensureObserver() {
        // Fast liveness check when already observing MenuBarAgent: avoids
        // LaunchServices IPC (`runningApplications(withBundleIdentifier:)`) on
        // every fallback tick.
        if axObserver != nil, observedPID > 0, kill(observedPID, 0) == 0 {
            return
        }
        guard AXIsProcessTrusted(),
              let agent = NSRunningApplication.runningApplications(withBundleIdentifier: Self.menuBarAgent).first else {
            teardownObserver()
            if timer != nil { scheduleTimer() }
            return
        }
        let pid = agent.processIdentifier
        guard pid != observedPID || axObserver == nil else { return }
        teardownObserver()
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let monitor = Unmanaged<NotchSystemIslandMonitor>.fromOpaque(refcon).takeUnretainedValue()
            DispatchQueue.main.async {
                if monitor.notified == nil { monitor.notified = ProcessInfo.processInfo.systemUptime }
                monitor.poke()
            }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let observer = created else { return }
        let app = AXUIElementCreateApplication(pid)
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Callbacks arrive only through the run loop source, removed on
        // teardown, so the unretained context is never used past it.
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        axObserver = observer
        observedPID = pid
        observedElements = []
        // Each registration is a message to MenuBarAgent: sent from the
        // worker with a short deadline, never from the main thread. Its
        // windows and their children follow from the first reading.
        queue.async { Self.register([app], removing: [], observer: observer, context: context) }
        if timer != nil { scheduleTimer() }
    }

    /// Observes the elements a reading found that are not yet observed, and
    /// lets go of those it no longer found.
    private func refreshObservers(found: [AXUIElement]) {
        guard let observer = axObserver, observedPID > 0 else { return }
        let added = found.filter { element in !observedElements.contains { CFEqual($0, element) } }
        let gone = observedElements.filter { element in !found.contains { CFEqual($0, element) } }
        guard !added.isEmpty || !gone.isEmpty else { return }
        observedElements = found
        let context = Unmanaged.passUnretained(self).toOpaque()
        queue.async { Self.register(added, removing: gone, observer: observer, context: context) }
    }

    private static func register(_ elements: [AXUIElement], removing gone: [AXUIElement],
                                 observer: AXObserver, context: UnsafeMutableRawPointer) {
        for element in gone {
            AXUIElementSetMessagingTimeout(element, 0.1)
            for name in observedNotifications { AXObserverRemoveNotification(observer, element, name as CFString) }
        }
        for element in elements {
            AXUIElementSetMessagingTimeout(element, 0.1)
            for name in observedNotifications { AXObserverAddNotification(observer, element, name as CFString, context) }
        }
    }

    private func teardownObserver() {
        if let observer = axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        axObserver = nil
        observedPID = 0
        observedElements = []
    }

    private func read(immediate: Bool = false) {
        guard timer != nil else { return }
        if reading {
            if immediate { pendingRead = true }
            return
        }
        reading = true
        pendingRead = false
        let primaryFrame = NSScreen.screens.first?.frame ?? .zero
        let cachedPID = observedPID
        let generation = stopGeneration
        let began = ProcessInfo.processInfo.systemUptime
        queue.async { [weak self] in
            let snapshot = Self.liveActivitySnapshot(primaryFrame: primaryFrame, pid: cachedPID)
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                guard self.timer != nil else {
                    self.pendingRead = false
                    return
                }
                // Begun before the monitor stopped, it read the displays as
                // they were then. A restart since asked for a read of its
                // own, which this one held off: it runs now instead.
                guard generation == self.stopGeneration else {
                    self.read()
                    return
                }
                self.refreshObservers(found: snapshot.elements)
                self.apply(snapshot.frame, at: began)
                self.scheduleTimer()
                if self.pendingRead {
                    self.pendingRead = false
                    self.read()
                }
            }
        }
    }

    /// The camera's own width. An activity ending leaves its element behind
    /// for a while, drawn in to the bare camera: nothing to stand beside.
    var cameraWidth: CGFloat = 0

    private func isBareCamera(_ frame: CGRect) -> Bool {
        cameraWidth > 0 && frame.width <= cameraWidth + 4
    }

    /// Takes one reading, begun at `time`, as `read` does once it arrives.
    func apply(_ found: CGRect?, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if let found, !isBareCamera(found) {
            misses = 0
            lastSeen = time
            endedAt = nil
            if let told = notified, told < time { notified = nil }
            guard frame != found else { return }
            frame = found
            onChange?(found)
        } else {
            // Told drawn in to the camera, it sets off there now, and the
            // island beside it along with it. Not told of at all any more, as
            // when the camera's own activity runs out, its empty pill still
            // stands for a quarter of a second or longer.
            let drawsIn = found != nil
            // Told at its new size in its old place, it has yet to move.
            if let found, let frame, abs(found.minX - frame.minX) < 0.5 {
                lastSeen = time
                notified = nil
                read(after: Self.settleTime)
                return
            }
            if frame != nil, misses == 0 || drawsIn {
                endedAt = Self.ending(lastSeen: lastSeen, missed: time, notified: notified)
                standsEmpty = !drawsIn
                notified = nil
                if !drawsIn { read(after: Self.confirmTime) }
            }
            misses += drawsIn ? Self.neededMisses : 1
            guard frame != nil, misses >= Self.neededMisses else { return }
            frame = nil
            onChange?(nil)
        }
    }

    private struct LiveActivitySnapshot {
        let frame: CGRect?
        /// The menu bar's windows and their children, to observe.
        let elements: [AXUIElement]
    }

    /// Every live activity and transient system island banner the menu bar
    /// lists, as one frame in screen coordinates, or nil when none is active.
    static func liveActivityFrame(primaryTop: CGFloat, pid cachedPID: pid_t = 0) -> CGRect? {
        let primaryFrame = CGRect(x: 0, y: 0, width: 0, height: primaryTop)
        return liveActivitySnapshot(primaryFrame: primaryFrame, pid: cachedPID).frame
    }

    private static func liveActivitySnapshot(primaryFrame: CGRect, pid cachedPID: pid_t = 0) -> LiveActivitySnapshot {
        guard AXIsProcessTrusted() else { return LiveActivitySnapshot(frame: nil, elements: []) }
        let pid: pid_t
        if cachedPID > 0, kill(cachedPID, 0) == 0 {
            pid = cachedPID
        } else if let agent = NSRunningApplication.runningApplications(withBundleIdentifier: menuBarAgent).first {
            pid = agent.processIdentifier
        } else {
            return LiveActivitySnapshot(frame: nil, elements: [])
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var frames: [CGRect] = []
        let windows = elements(app, kAXWindowsAttribute)
        var observed = windows
        for window in windows {
            let windowSubrole = string(window, kAXSubroleAttribute)
            let children = elements(window, kAXChildrenAttribute)
            observed += children
            for child in children {
                let subrole = string(child, kAXSubroleAttribute)
                if subrole == liveActivitySubrole {
                    if let frame = frame(child) { frames.append(frame) }
                } else if let frame = frame(child),
                          isIslandOverlayElement(frame: frame, windowSubrole: windowSubrole, primaryFrame: primaryFrame) {
                    frames.append(frame)
                }
            }
        }
        return LiveActivitySnapshot(frame: union(frames, primaryTop: primaryFrame.maxY), elements: observed)
    }

    /// Transient system island banners (such as Focus / Do Not Disturb toggles
    /// while Camera is already active) sit in `MenuBarAgent`'s non-dialog
    /// overlay window near the top centre, even when macOS does not tag them
    /// with `AXLiveActivity`. Right-side status items live in `AXDialog`
    /// windows and are excluded here.
    static func isIslandOverlayElement(frame: CGRect, windowSubrole: String?, primaryFrame: CGRect) -> Bool {
        guard windowSubrole != kAXDialogSubrole,
              primaryFrame.width > 0,
              frame.width > 0, frame.width < primaryFrame.width * 0.7,
              frame.height > 0, frame.height <= 360,
              frame.minY >= 0, frame.minY < 45 else { return false }
        return abs(frame.midX - primaryFrame.midX) < primaryFrame.width * 0.35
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

/// Clicks read ahead of the windows they go to. Open, the system's island
/// takes every click outside it to close, and the app under the pointer may
/// never hear of it. Only watched while that island is open, and only
/// observed: each click still goes where it was going.
final class NotchSystemIslandClicks {
    var onClick: ((NSEvent.EventType, CGPoint) -> Void)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isWatching: Bool { tap != nil }

    func watch(_ watching: Bool) {
        guard watching != isWatching else { return }
        guard watching else { return stop() }
        let mask = [CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged]
            .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = InputEventTap.create(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                             eventsOfInterest: mask, callback: { _, type, event, info in
            if let info {
                Unmanaged<NotchSystemIslandClicks>.fromOpaque(info).takeUnretainedValue().receive(type, at: event.location)
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
#if LATTICE_DEVELOPMENT
            NotchTrace.log("system island clicks: no tap")
#endif
            return
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        InputEventTap.enable(tap: tap, enable: true)
    }

    private func receive(_ type: CGEventType, at point: CGPoint) {
        switch type {
        case .leftMouseDown: onClick?(.leftMouseDown, point)
        case .leftMouseUp: onClick?(.leftMouseUp, point)
        case .leftMouseDragged: onClick?(.leftMouseDragged, point)
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { InputEventTap.enable(tap: tap, enable: true) }
        default: break
        }
    }

    private func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    deinit { stop() }
}
