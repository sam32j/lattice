// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import QuartzCore
import SwiftUI

/// What the floating player's view draws. The controller moves it; the view
/// only reads.
final class FloatingPlayerModel: ObservableObject {
    enum List { case queue, lyrics }

    @Published var progress = FloatingPlayerSize.player.position
    /// How far the list has taken the cover's place.
    @Published var panel = 0.0
    @Published var list: List?
    /// The surface's top left corner inside its window.
    @Published var origin = CGPoint.zero
    /// Zero while hidden, one once it stands; between them as it appears.
    @Published var presence = 0.0
    @Published var dragging = false
    @Published var onScreen = false

    var layout: FloatingPlayerLayout { FloatingPlayerLayout(progress: progress, panel: panel) }
}

/// The song in a window of its own, over every app or on the desktop. One
/// surface takes three forms and every form in between: scrolling over it
/// moves it from one to the next under the fingers, and the window around it
/// never changes, so nothing but the drawing has to keep up.
final class FloatingPlayerController {
    static let shared = FloatingPlayerController()
    static let viewer = "floating-player"

    let model = FloatingPlayerModel()
    private var panel: FloatingPlayerPanel?
    private var morph = FloatingPlayerMorph(size: .player)
    private var listSpring = FloatingPlayerSpring(0)
    private var presence = FloatingPlayerSpring(0)
    /// Where the surface is drawn against where its place would put it, eased
    /// away after a drop past the edge of the screen.
    private var slide = CGPoint.zero
    private var slideEase: (from: CGPoint, start: TimeInterval)?
    private var hiding = false

    /// The middle of the surface's top edge on the screen.
    private var home = CGPoint.zero
    private var visible = CGRect.zero
    private var ticker: CADisplayLink?
    private var lastTick: TimeInterval = 0

    private var subscriptions: Set<AnyCancellable> = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pointerMonitors: [Any] = []
    private var dragMonitors: [Any] = []
    private var dragStart: (pointer: CGPoint, home: CGPoint)?
    private var tornOut = false
    private var stroke = Stroke()
    /// The form to go back to once a list opened from a smaller one closes.
    private var sizeBeforeList: FloatingPlayerSize?
    private var idleWork: DispatchWorkItem?
    private var unsavedSize: FloatingPlayerSize?
    private var saveWork: DispatchWorkItem?
    private var showing = FloatingPlayerShowing()
    private var away = false
    private var signature = ""

    /// The player's own taps, which don't ask whether the island is on.
    private static let haptics = NotchMusicSwipeHaptics {
        guard FloatingPlayerSupport.usesHapticFeedback() else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private lazy var swipe = NotchMusicSwipeController(onStart: {
        FloatingPlayerController.haptics.tap()
    }, onArm: {
        FloatingPlayerController.haptics.tap()
    }, commit: { NotchMusicService.shared.skipFromGesture(forward: $0) })

    private struct Stroke {
        enum Owner { case undecided, morph, content }
        var owner: Owner?
        var x = 0.0
        var y = 0.0
        /// The coast after a stroke belongs to whoever had the stroke.
        var swallowsMomentum = false
    }

    private init() {}

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var isShown: Bool { panel != nil && !hiding }

    // MARK: Lifecycle

    func start() {
        guard observers.isEmpty else { return }
        syncWithPreferences()
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping () -> Void) {
            observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { _ in action() }))
        }
        observe(.default, UserDefaults.didChangeNotification) { [weak self] in self?.preferencesChanged() }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.screensChanged() }
        observe(.default, NSApplication.willTerminateNotification) { [weak self] in self?.saveSize(atOnce: true) }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] in self?.setAway(true) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] in self?.setAway(false) }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.setAway(true) }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.setAway(false) }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { [weak self] in self?.setAway(true) }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] in self?.setAway(false) }
    }

    /// Many settings change for reasons of their own; only these matter here.
    private func preferencesChanged() {
        let defaults = UserDefaults.standard
        let next = [FloatingPlayerSupport.isEnabled(), defaults.bool(forKey: DefaultsKey.floatingPlayerVisible),
                    defaults.bool(forKey: DefaultsKey.floatingPlayerHidesInFullscreen),
                    defaults.bool(forKey: DefaultsKey.musicMenuBarItem), defaults.bool(forKey: DefaultsKey.musicMenuBarTitle),
                    defaults.bool(forKey: DefaultsKey.musicMotionArtwork),
                    defaults.bool(forKey: DefaultsKey.notchIncludeOtherPlayers)].map { $0 ? "1" : "0" }.joined()
            + FloatingPlayerSupport.shows().rawValue + FloatingPlayerSupport.level().rawValue + String(FloatingPlayerSupport.size().rawValue)
        guard next != signature else { return }
        // A size picked in Settings wins over one still waiting to be saved.
        if next.last != signature.last { saveWork?.cancel(); saveWork = nil; unsavedSize = nil }
        signature = next
        syncWithPreferences()
    }

    func syncWithPreferences() {
        MotionArtworkService.shared.syncWithPreferences()
        let enabled = FloatingPlayerSupport.isEnabled()
        let defaults = UserDefaults.standard
        MusicMenuBarController.shared.sync(enabled: defaults.bool(forKey: DefaultsKey.musicMenuBarItem))
        // One that opens by itself listens for its moment even while closed.
        let listens = FloatingPlayerSupport.shows() != .manual || defaults.bool(forKey: DefaultsKey.floatingPlayerVisible)
        guard enabled, listens, !away else {
            subscriptions.removeAll()
            idleWork?.cancel()
            if !away { showing.rest() }
            close(animated: enabled && !away)
            NotchMusicService.shared.release(for: Self.viewer)
            return
        }
        NotchMusicService.shared.hold(for: Self.viewer)
        if subscriptions.isEmpty {
            NotchMusicService.shared.$playback.receive(on: DispatchQueue.main)
                .sink { [weak self] in self?.playbackChanged($0) }
                .store(in: &subscriptions)
        } else {
            playbackChanged(NotchMusicService.shared.playback)
        }
        panel.map(applyLevel)
        let size = chosenSize
        if panel != nil, !morph.tracking, morph.target != size, model.list == nil { settle(size, stores: false) }
    }

    private func setAway(_ value: Bool) {
        guard away != value else { return }
        away = value
        if value { endDrag(cancelled: true) }
        syncWithPreferences()
    }

    private func playbackChanged(_ playback: NotchPlayback?) {
        idleWork?.cancel()
        idleWork = nil
        if wantsPlayer(for: playback) {
            open()
        } else if showing.closed {
            close(animated: true)
        } else if panel != nil {
            // A player between two songs, or one restarting, has nothing to
            // say for a moment. The window waits before it leaves.
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.wantsPlayer(for: NotchMusicService.shared.playback) else { return }
                self.showing.rest()
                self.close(animated: true)
            }
            idleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
        }
        syncDetails()
    }

    private func wantsPlayer(for playback: NotchPlayback?) -> Bool {
        showing.wants(FloatingPlayerSupport.shows(),
                      opened: UserDefaults.standard.bool(forKey: DefaultsKey.floatingPlayerVisible),
                      hasSong: playback != nil, isPlaying: playback?.isPlaying == true,
                      at: Date().timeIntervalSinceReferenceDate)
    }

    // MARK: Showing

    func toggle() { isShown ? hide() : show() }

    func show(_ size: FloatingPlayerSize? = nil) {
        guard FloatingPlayerSupport.isEnabled() else { return }
        showing.open()
        let defaults = UserDefaults.standard
        if let size { store(size) }
        defaults.set(true, forKey: DefaultsKey.floatingPlayerVisible)
        syncWithPreferences()
    }

    /// A new choice starts afresh, with the player as it is now.
    func setShows(_ shows: FloatingPlayerShows) {
        let defaults = UserDefaults.standard
        defaults.set(isShown, forKey: DefaultsKey.floatingPlayerVisible)
        showing = FloatingPlayerShowing()
        defaults.set(shows.rawValue, forKey: DefaultsKey.floatingPlayerShows)
        syncWithPreferences()
    }

    func hide() {
        showing.close()
        UserDefaults.standard.set(false, forKey: DefaultsKey.floatingPlayerVisible)
        syncWithPreferences()
    }

    private func open() {
        if panel != nil {
            guard hiding else { return }
            hiding = false
            presence.target = 1
            animate()
            return
        }
        morph.settle(chosenSize, animated: false)
        listSpring = FloatingPlayerSpring(0)
        presence = FloatingPlayerSpring(reduceMotion ? 1 : 0)
        presence.target = 1
        presence.response = 0.42
        model.list = nil
        model.dragging = false
        slide = .zero
        slideEase = nil
        hiding = false
        if dragStart == nil { home = storedHome() }
        visible = Self.visibleFrame(near: home)
        // The displays may have changed since it was last let go.
        if dragStart == nil { home = FloatingPlayerLayout.place(home, at: morph.progress, visible: visible) }
        let panel = FloatingPlayerPanel(controller: self)
        panel.contentView = FloatingPlayerHostingView(rootView: FloatingPlayerView(model: model, controller: self))
        self.panel = panel
        applyLevel(panel)
        placeWindow()
        publish()
        MusicPlayerArtwork.shared.setVisible(true, for: Self.viewer)
        MotionArtworkService.shared.setVisible(true, for: Self.viewer)
        model.onScreen = true
        panel.orderFrontRegardless()
        startPointerMonitors()
        animate()
    }

    private func close(animated: Bool) {
        guard let panel else { return }
        endDrag(cancelled: true)
        guard animated, !reduceMotion else { return finishClosing(panel) }
        guard !hiding else { return }
        hiding = true
        panel.ignoresMouseEvents = true
        presence.target = 0
        presence.velocity = 0
        animate()
    }

    private func finishClosing(_ panel: FloatingPlayerPanel) {
        hiding = false
        stopTicker()
        stopPointerMonitors()
        swipe.cancel()
        stroke = Stroke()
        model.onScreen = false
        model.list = nil
        model.panel = 0
        sizeBeforeList = nil
        MusicPlayerDetails.shared.leave(Self.viewer)
        MusicPlayerArtwork.shared.setVisible(false, for: Self.viewer)
        MotionArtworkService.shared.setVisible(false, for: Self.viewer)
        panel.orderOut(nil)
        panel.contentView = nil
        self.panel = nil
    }

    private func applyLevel(_ panel: FloatingPlayerPanel) {
        let hides = UserDefaults.standard.bool(forKey: DefaultsKey.floatingPlayerHidesInFullscreen)
        switch FloatingPlayerSupport.level() {
        case .above:
            panel.level = ScreenshotPinWindow.pinLevel
            panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, hides ? .fullScreenNone : .fullScreenAuxiliary]
        case .desktop:
            // Just over the desktop's icons and under every window.
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary, .fullScreenNone]
        }
    }

    // MARK: Place

    private static let roomAbove = FloatingPlayerLayout.roomAbove
    private static let roomBelow = FloatingPlayerLayout.roomBelow
    private static let windowWidth = FloatingPlayerLayout.windowWidth
    private var windowOrigin = CGPoint.zero

    private static func visibleFrame(near point: CGPoint) -> CGRect {
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
            ?? NSScreen.screens.min { distance(point, $0.frame) < distance(point, $1.frame) }
        return screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private static func distance(_ point: CGPoint, _ frame: CGRect) -> CGFloat {
        let x = max(frame.minX - point.x, 0, point.x - frame.maxX), y = max(frame.minY - point.y, 0, point.y - frame.maxY)
        return x * x + y * y
    }

    /// Where it was last let go, while that display is there.
    private static func keptHome() -> CGPoint? {
        guard let text = UserDefaults.standard.string(forKey: DefaultsKey.floatingPlayerPlace) else { return nil }
        let point = NSPointFromString(text)
        guard point != .zero, NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -20, dy: -20).contains(point) }) else { return nil }
        return point
    }

    private func storedHome() -> CGPoint {
        if let kept = Self.keptHome() { return kept }
        let frame = (NSScreen.withMouse ?? NSScreen.main)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        return CGPoint(x: frame.maxX - FloatingPlayerLayout.expanded.width / 2 - 20, y: frame.maxY - 20)
    }

    private func placeWindow() {
        guard let panel else { return }
        let frame = FloatingPlayerLayout.window(around: home)
        windowOrigin = frame.origin
        panel.setFrame(frame, display: false)
    }

    /// The surface on the screen as it is drawn now.
    private var surface: CGRect {
        let size = FloatingPlayerLayout.size(at: morph.progress)
        if dragStart != nil {
            return CGRect(x: home.x - size.width / 2 + slide.x, y: home.y - size.height + slide.y, width: size.width, height: size.height)
        }
        return FloatingPlayerLayout.screenFrame(at: morph.progress, home: home, visible: visible)
            .offsetBy(dx: slide.x, dy: slide.y)
    }

    private func publish() {
        guard let panel else { return }
        let frame = surface
        let height = Self.roomAbove + Self.roomBelow
        let origin = CGPoint(x: frame.minX - windowOrigin.x, y: windowOrigin.y + height - frame.maxY)
        if model.progress != morph.progress { model.progress = morph.progress }
        if model.panel != listSpring.value { model.panel = listSpring.value }
        if model.presence != presence.value { model.presence = presence.value }
        if model.origin != origin { model.origin = origin }
        updatePointer(panel)
    }

    private func screensChanged() {
        guard panel != nil, dragStart == nil else { return }
        // Its display may have gone, or come back. The window goes along:
        // the surface is drawn inside it, and nowhere else.
        home = Self.keptHome() ?? home
        visible = Self.visibleFrame(near: home)
        home = FloatingPlayerLayout.place(home, at: morph.progress, visible: visible)
        placeWindow()
        publish()
    }

    // MARK: Motion

    private func animate() {
        if reduceMotion {
            morph.settle(morph.target, animated: false)
            listSpring.value = listSpring.target
            listSpring.velocity = 0
            presence.value = presence.target
            presence.velocity = 0
            slide = .zero
            slideEase = nil
            publish()
            settled()
            return
        }
        guard ticker == nil, let view = panel?.contentView else { return }
        let ticker = view.displayLink(target: self, selector: #selector(tick(_:)))
        lastTick = 0
        ticker.add(to: .main, forMode: .common)
        self.ticker = ticker
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        let elapsed = lastTick == 0 ? link.targetTimestamp - link.timestamp : now - lastTick
        lastTick = now
        morph.advance(elapsed)
        feelForm()
        listSpring.advance(elapsed)
        presence.advance(elapsed)
        if let ease = slideEase {
            let left = CGFloat(FloatingPlayerSpring.glide(after: CACurrentMediaTime() - ease.start))
            slide = CGPoint(x: ease.from.x * left, y: ease.from.y * left)
            if left == 0 { slideEase = nil }
        }
        publish()
        if hiding, presence.value < 0.02, let panel { return finishClosing(panel) }
        if !morph.isMoving, listSpring.settled, presence.settled, slideEase == nil {
            stopTicker()
            settled()
        }
    }

    private func settled() {
        if hiding, let panel { return finishClosing(panel) }
        // A list that has folded away stops being read.
        if model.list != nil, listSpring.target == 0 {
            model.list = nil
            syncDetails()
        }
    }

    private func settle(_ size: FloatingPlayerSize, stores: Bool = true) {
        morph.settle(size, animated: !reduceMotion)
        if size != .expanded { listSpring.target = 0 }
        if stores { store(size) }
        animate()
    }

    /// The form chosen last, saved or not yet.
    var chosenSize: FloatingPlayerSize { unsavedSize ?? FloatingPlayerSupport.size() }

    /// Much of the app looks again whenever a preference is written, which
    /// would drop frames in the middle of the motion. The choice is written
    /// once the player has been still for a moment.
    private func store(_ size: FloatingPlayerSize) {
        saveWork?.cancel()
        saveWork = nil
        guard FloatingPlayerSupport.size() != size else { unsavedSize = nil; return }
        unsavedSize = size
        let work = DispatchWorkItem { [weak self] in self?.saveSize() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    private func saveSize(atOnce: Bool = false) {
        saveWork?.cancel()
        saveWork = nil
        guard let size = unsavedSize else { return }
        if !atOnce, morph.tracking || ticker != nil { return store(size) }
        UserDefaults.standard.set(size.rawValue, forKey: DefaultsKey.floatingPlayerSize)
        unsavedSize = nil
    }

    func setSize(_ size: FloatingPlayerSize) {
        sizeBeforeList = nil
        settle(size)
    }

    /// A click on the player itself opens its next form.
    func surfaceClicked() {
        guard !morph.tracking, let larger = morph.target.larger else { return }
        setSize(larger)
    }

    func toggleList(_ list: FloatingPlayerModel.List) {
        guard model.list != list || listSpring.target == 0 else { return closeList() }
        if morph.target != .expanded { sizeBeforeList = morph.target }
        model.list = list
        listSpring.target = 1
        // The form a list opens for a moment is not the one to come back to
        // at the next launch.
        morph.settle(.expanded, animated: !reduceMotion)
        if sizeBeforeList == nil { store(.expanded) }
        syncDetails()
        animate()
    }

    func closeList() {
        guard model.list != nil else { return }
        listSpring.target = 0
        if let previous = sizeBeforeList { morph.settle(previous, animated: !reduceMotion) }
        sizeBeforeList = nil
        animate()
    }

    private func syncDetails() {
        guard panel != nil else { return }
        let details = MusicPlayerDetails.shared
        details.setQueue(model.list == .queue, for: Self.viewer)
        details.setLyrics(model.list == .lyrics, playback: NotchMusicService.shared.playback, for: Self.viewer)
    }

    // MARK: Scrolling

    /// True when the player takes the scroll, so the views under it don't.
    fileprivate func scroll(_ event: NSEvent) -> Bool {
        guard !hiding, dragStart == nil else { return true }
        let now = event.timestamp
        let dx = Double(event.scrollingDeltaX), dy = Double(event.scrollingDeltaY)
        if event.momentumPhase != [] { return stroke.swallowsMomentum }
        let layout = model.layout
        let inList = model.list != nil && listSpring.target == 1 && layout.panelOpacity > 0.5
            && layout.panelFrame.offsetBy(dx: model.origin.x, dy: model.origin.y).contains(flipped(event.locationInWindow))
        guard event.hasPreciseScrollingDeltas else {
            guard !inList else { return false }
            if morph.wheel(dy, at: now) {
                followTarget()
                animate()
            }
            return true
        }
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            finishStroke(at: now)
            stroke = Stroke(owner: inList ? .content : .undecided)
        }
        guard let owner = stroke.owner else { return false }
        if owner == .content {
            if !event.phase.isDisjoint(with: [.ended, .cancelled]) { stroke.owner = nil }
            return false
        }
        if owner == .undecided,
           swipe.scroll(dx: dx, dy: dy, phase: event.phase, momentum: false, precise: true, timestamp: now,
                        enabled: NotchMusicService.shared.playback != nil, expanded: true,
                        inverted: event.isDirectionInvertedFromDevice) {
            stroke.swallowsMomentum = true
            if !event.phase.isDisjoint(with: [.ended, .cancelled]) { stroke.owner = nil }
            return true
        }
        if !event.phase.isDisjoint(with: [.ended, .cancelled]) {
            finishStroke(at: now)
            return true
        }
        if owner == .undecided {
            stroke.x += abs(dx)
            stroke.y += abs(dy)
            guard stroke.y >= 4, stroke.y >= stroke.x * 1.5 else { return true }
            swipe.cancel()
            stroke.owner = .morph
            stroke.swallowsMomentum = true
            morph.begin(at: now)
        }
        morph.drag(dy, at: now)
        feelForm()
        // The list folds with the form that holds it.
        if model.list != nil {
            listSpring.value = min(listSpring.value, max(0, min(1, (morph.progress - 1.35) / 0.6)))
            listSpring.velocity = 0
        }
        if reduceMotion {
            // Without motion the form changes once, when the fingers lift.
            return true
        }
        publish()
        return true
    }

    private func finishStroke(at time: TimeInterval) {
        defer { stroke.owner = nil }
        guard stroke.owner == .morph else { return }
        morph.end(at: time)
        followTarget()
        animate()
    }

    /// Each form answers under the fingers as it is reached.
    private func feelForm() {
        guard morph.reachesForm(), !hiding else { return }
        Self.haptics.tap()
    }

    /// The form a scroll chose is the one kept, and a list needs the tall one.
    private func followTarget() {
        let target = morph.target
        sizeBeforeList = nil
        store(target)
        if model.list != nil { listSpring.target = target == .expanded ? 1 : 0 }
    }

    // MARK: Pointer

    private func flipped(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: Self.roomAbove + Self.roomBelow - point.y)
    }

    /// The window is much larger than the player. It takes the pointer only
    /// over the player, and leaves everything around it to what is beneath.
    private func startPointerMonitors() {
        guard pointerMonitors.isEmpty else { return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .scrollWheel]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
            guard let self, let panel = self.panel else { return }
            self.updatePointer(panel)
        }) { pointerMonitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            if let self, let panel = self.panel { self.updatePointer(panel) }
            return event
        }) { pointerMonitors.append(monitor) }
    }

    private func stopPointerMonitors() {
        pointerMonitors.forEach(NSEvent.removeMonitor)
        pointerMonitors = []
    }

    private func updatePointer(_ panel: FloatingPlayerPanel) {
        // A stroke or a drag keeps the window it started on.
        guard dragStart == nil, stroke.owner == nil, NSEvent.pressedMouseButtons == 0 else { return }
        let takes = !hiding && surface.contains(NSEvent.mouseLocation)
        if panel.ignoresMouseEvents == takes { panel.ignoresMouseEvents = !takes }
    }

    // MARK: Dragging

    func beginDrag() {
        guard panel != nil, dragStart == nil, !hiding else { return }
        // From here on the surface hangs from the pointer, not from its place.
        let frame = surface
        slide = CGPoint(x: frame.midX - home.x, y: frame.maxY - home.y)
        slideEase = nil
        dragStart = (NSEvent.mouseLocation, home)
        model.dragging = true
        startDragMonitors()
    }

    /// The player pulled out of the island by its cover. The press that
    /// started in the island goes on to drag the window.
    func tearOut() {
        guard FloatingPlayerSupport.isEnabled(), !tornOut else { return }
        let pointer = NSEvent.mouseLocation
        let defaults = UserDefaults.standard
        let size: FloatingPlayerSize = chosenSize == .mini ? .mini : .player
        if panel != nil, !hiding {
            // Already out: it comes to the hand rather than doubling.
            finishClosing(panel!)
        }
        let form = FloatingPlayerLayout.size(at: size.position)
        home = CGPoint(x: pointer.x - 40 + form.width / 2, y: pointer.y + min(40, form.height / 2))
        dragStart = (pointer, home)
        tornOut = true
        showing.open()
        store(size)
        defaults.set(true, forKey: DefaultsKey.floatingPlayerVisible)
        syncWithPreferences()
        guard panel != nil || NotchMusicService.shared.playback != nil else {
            dragStart = nil
            tornOut = false
            return
        }
        open()
        model.dragging = true
        startDragMonitors()
        // Clear of the menu bar from the first frame.
        drag()
        NotchService.shared.pinned = false
        NotchService.shared.collapse()
        FloatingPlayerController.haptics.tap()
    }

    private func startDragMonitors() {
        guard dragMonitors.isEmpty else { return }
        let handle: (NSEvent) -> Void = { [weak self] event in
            event.type == .leftMouseUp ? self?.endDrag(cancelled: false) : self?.drag()
        }
        let events: NSEvent.EventTypeMask = [.leftMouseDragged, .leftMouseUp]
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { handle($0); return $0 }) { dragMonitors.append(monitor) }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: handle) { dragMonitors.append(monitor) }
    }

    private func drag() {
        guard let panel, let start = dragStart else { return }
        guard NSEvent.pressedMouseButtons & 1 != 0 else { return endDrag(cancelled: false) }
        let pointer = NSEvent.mouseLocation
        var next = CGPoint(x: start.home.x + pointer.x - start.pointer.x, y: start.home.y + pointer.y - start.pointer.y)
        let wanted = surface.offsetBy(dx: next.x - home.x, dy: next.y - home.y)
        let held = FloatingPlayerLayout.held(wanted, pointer: pointer, displays: NSScreen.screens.map {
            FloatingPlayerLayout.Display(frame: $0.frame, visible: $0.visibleFrame)
        })
        next.x += held.minX - wanted.minX
        next.y += held.minY - wanted.minY
        // Only the window moves: its drawing stays as it is.
        windowOrigin.x += next.x - home.x
        windowOrigin.y += next.y - home.y
        home = next
        panel.setFrameOrigin(windowOrigin)
    }

    private func endDrag(cancelled: Bool) {
        dragMonitors.forEach(NSEvent.removeMonitor)
        dragMonitors = []
        guard dragStart != nil else { return }
        let dropped = surface
        dragStart = nil
        model.dragging = false
        let wasTornOut = tornOut
        tornOut = false
        guard panel != nil else { return }
        if !cancelled, Self.isOverIsland(NSEvent.mouseLocation) {
            // Put back where it came from.
            hide()
            return
        }
        // Its place is now where it was let go. The window stays where it is,
        // so nothing on screen moves. Only one let go between two displays has
        // some way left to go, onto the one that holds most of it.
        home = CGPoint(x: dropped.midX, y: dropped.maxY)
        visible = Self.visibleFrame(near: CGPoint(x: dropped.midX, y: dropped.midY))
        let resting = FloatingPlayerLayout.screenFrame(at: morph.progress, home: home, visible: visible)
        home = CGPoint(x: resting.midX, y: resting.maxY)
        slide = CGPoint(x: dropped.minX - resting.minX, y: dropped.minY - resting.minY)
        slideEase = slide == .zero ? nil : (slide, CACurrentMediaTime())
        keepRoom()
        UserDefaults.standard.set(NSStringFromPoint(home), forKey: DefaultsKey.floatingPlayerPlace)
        publish()
        if slideEase != nil || wasTornOut { animate() }
    }

    /// After many drops of a player that had slid up, its place could near
    /// the top of its window. The window then moves along under it, and its
    /// drawing goes out with it: a frame later, the player would jump.
    private func keepRoom() {
        let above = windowOrigin.y + Self.roomAbove + Self.roomBelow - home.y
        let below = home.y - windowOrigin.y
        let aside = min(home.x - windowOrigin.x, windowOrigin.x + Self.windowWidth - home.x)
        guard above < FloatingPlayerLayout.expanded.height + 80 || below < Self.roomBelow - 1
                || aside < FloatingPlayerLayout.expanded.width / 2 + 60 else { return }
        placeWindow()
        publish()
        panel?.contentView?.layoutSubtreeIfNeeded()
        CATransaction.flush()
    }

    private static func isOverIsland(_ point: CGPoint) -> Bool {
        let island = NotchService.shared
        guard NotchSupport.isEnabled(), island.presentationWindow?.isVisible == true else { return false }
        return island.geometry.frame(for: island.surfaceSize).insetBy(dx: -24, dy: -14).contains(point)
    }

    // MARK: Menu

    func popUpMenu() {
        guard panel != nil else { return }
        let place = NSEvent.mouseLocation
        MusicPlayerMenu.open(sizes: true) { [weak self] in
            guard self?.isShown == true else { return }
            $0.popUp(positioning: nil, at: place, in: nil)
        }
    }
}

/// Never key: a click on a player must not take the keyboard from the app
/// someone is writing in.
final class FloatingPlayerPanel: OverlayPanel {
    private weak var controller: FloatingPlayerController?

    init(controller: FloatingPlayerController) {
        self.controller = controller
        super.init(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        // The surface draws its own; the window's would follow its old outline.
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// Glass in a window that never holds key focus would look switched off.
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    /// The window reaches past the screen's edges on purpose.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .scrollWheel where controller?.scroll(event) == true: return
        case .rightMouseDown: controller?.popUpMenu(); return
        case .leftMouseDown where event.modifierFlags.contains(.control): controller?.popUpMenu(); return
        default: super.sendEvent(event)
        }
    }
}

private final class FloatingPlayerHostingView: NSHostingView<FloatingPlayerView> {
    required init(rootView: FloatingPlayerView) {
        super.init(rootView: rootView)
        sizingOptions = []
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
