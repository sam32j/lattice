// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// The three forms of the floating player. Their raw values are places on one
/// continuous line, so the window can rest at any of them and be anywhere in
/// between while the fingers move it.
enum FloatingPlayerSize: Int, CaseIterable {
    case mini, player, expanded

    var position: Double { Double(rawValue) }
    var larger: FloatingPlayerSize? { FloatingPlayerSize(rawValue: rawValue + 1) }

    static func nearest(to position: Double) -> FloatingPlayerSize {
        guard position.isFinite else { return .player }
        return FloatingPlayerSize(rawValue: Int(min(2, max(0, position.rounded())))) ?? .player
    }
}

enum FloatingPlayerLevel: String, CaseIterable {
    /// Above every app's windows.
    case above
    /// On the desktop, under every app's windows.
    case desktop
}

/// When the player is on screen.
enum FloatingPlayerShows: String, CaseIterable {
    /// From when it is opened by hand until it is closed, while there is a song.
    case manual
    /// Whenever something plays.
    case playback
    case always
}

/// Whether the player belongs on screen. One that opens by itself and was
/// closed stays away for the rest of that listening, and comes back with the
/// next: closing it would otherwise last a song, or for good.
struct FloatingPlayerShowing {
    /// How long nothing plays before listening counts as over.
    static let listeningGap: TimeInterval = 5 * 60

    /// Asked for by hand, it shows even with nothing playing yet.
    private(set) var requested = false
    private(set) var closed = false
    /// Once out, it stays for a song that is only paused.
    private var standing = false
    private var quietSince: TimeInterval?

    mutating func open() {
        requested = true
        closed = false
    }

    mutating func close() {
        self = FloatingPlayerShowing()
        closed = true
    }

    /// Nothing is left to stay for.
    mutating func rest() {
        requested = false
        standing = false
    }

    /// - Parameter opened: whether it was last opened by hand, or closed.
    mutating func wants(_ shows: FloatingPlayerShows, opened: Bool, hasSong: Bool, isPlaying: Bool,
                        at time: TimeInterval) -> Bool {
        if isPlaying {
            if closed, let quietSince, time - quietSince >= Self.listeningGap { closed = false }
            quietSince = nil
        } else if quietSince == nil {
            quietSince = time
        }
        let wanted: Bool
        switch shows {
        case .manual: wanted = opened && (hasSong || requested)
        case .playback: wanted = !closed && (isPlaying || requested || (standing && hasSong))
        case .always: wanted = !closed
        }
        if wanted { standing = true }
        if hasSong { requested = false }
        return wanted
    }
}

enum FloatingPlayerSupport {
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        AppFeature.notchFloatingPlayer.isAvailable(in: defaults) && defaults.bool(forKey: DefaultsKey.floatingPlayerEnabled)
    }

    /// Whether lyrics and the queue have somewhere to show: this player, or
    /// the island while it has its Music section.
    static func hasMusicPlayer(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults)
            || NotchSupport.isEnabled(in: defaults) && NotchSupport.modules(in: defaults).contains(.music)
    }

    static func usesHapticFeedback(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.floatingPlayerHaptics)
    }

    static func size(in defaults: UserDefaults = .standard) -> FloatingPlayerSize {
        FloatingPlayerSize(rawValue: defaults.integer(forKey: DefaultsKey.floatingPlayerSize)) ?? .player
    }

    static func shows(in defaults: UserDefaults = .standard) -> FloatingPlayerShows {
        FloatingPlayerShows(rawValue: defaults.string(forKey: DefaultsKey.floatingPlayerShows) ?? "") ?? .manual
    }

    static func level(in defaults: UserDefaults = .standard) -> FloatingPlayerLevel {
        FloatingPlayerLevel(rawValue: defaults.string(forKey: DefaultsKey.floatingPlayerLevel) ?? "") ?? .above
    }

    /// The song shown in the menu bar, short enough to leave room for the
    /// other items there.
    static func menuBarTitle(title: String?, artist: String?, limit: Int = 36) -> String {
        let parts = [artist, title].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let joined = parts.joined(separator: " · ")
        return joined.count <= limit ? joined
            : joined.prefix(max(1, limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// Where every part of the player stands, for any point between the forms.
/// The view only places what this returns, so the player never jumps from one
/// layout to another: a scroll, a click and a release all move one number.
struct FloatingPlayerLayout: Equatable {
    static let mini = CGSize(width: 296, height: 60)
    static let player = CGSize(width: 304, height: 158)
    static let expanded = CGSize(width: 320, height: 592)
    static let screenMargin: CGFloat = 8

    /// 0 mini, 1 player, 2 expanded; a little beyond either end while the
    /// surface stretches against its limit.
    let progress: Double
    /// 0 with the cover filling the top, 1 with a list open in its place.
    let panel: Double

    init(progress: Double, panel: Double = 0) {
        self.progress = progress.isFinite ? min(2.25, max(-0.25, progress)) : 1
        self.panel = panel.isFinite ? min(1, max(0, panel)) : 0
    }

    /// How far the mini form has become the player, and the player the tall one.
    private var first: Double { min(1, max(0, progress)) }
    private var second: Double { min(1, max(0, progress - 1)) }

    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
    static func lerp(_ a: CGRect, _ b: CGRect, _ t: Double) -> CGRect {
        CGRect(x: lerp(a.minX, b.minX, t), y: lerp(a.minY, b.minY, t),
               width: lerp(a.width, b.width, t), height: lerp(a.height, b.height, t))
    }
    /// Zero up to `from`, one after `to`, easing in between.
    static func ramp(_ value: Double, _ from: Double, _ to: Double) -> Double {
        guard to > from else { return value >= to ? 1 : 0 }
        let t = min(1, max(0, (value - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    static func size(at progress: Double) -> CGSize {
        let p = progress.isFinite ? min(2.25, max(-0.25, progress)) : 1
        let (a, b, t): (CGSize, CGSize, Double) = p <= 1 ? (mini, player, p) : (player, expanded, p - 1)
        // Past either end the surface gives a little, and only in height; the
        // tall form's own unit of travel is much longer than the mini's.
        let over = p > 2 ? CGFloat(p - 2) * 120 : p < 0 ? CGFloat(p) * 24 : 0
        let bounded = min(1, max(0, t))
        return CGSize(width: lerp(a.width, b.width, bounded), height: lerp(a.height, b.height, bounded) + over)
    }

    var size: CGSize { Self.size(at: progress) }

    var cornerRadius: CGFloat {
        let height = size.height
        let resting = progress <= 1 ? Self.lerp(30, 28, first) : Self.lerp(28, 34, second)
        return min(height / 2, resting)
    }

    // MARK: Cover

    /// The cover filling the tall form. A cover made for a tall screen takes
    /// more of it than a square one, which would lose its sides.
    static func heroHeight(tall: Bool) -> CGFloat { tall ? 426 : 372 }
    static let panelCover = CGRect(x: 18, y: 18, width: 54, height: 54)

    /// The cover runs ahead of the surface, so it spans the player's width
    /// early on and never sits alone in a corner of a taller one.
    private var reach: Double { 1 - pow(1 - second, 2.8) }
    /// It widens first, so the room left beside it closes almost at once. The
    /// last point of it is skipped: closing slowly it would be a hairline.
    private var spread: Double { min(1, (1 - pow(1 - second, 4.5)) * 1.012) }

    func coverFrame(tall: Bool) -> CGRect {
        let mini = CGRect(x: 9, y: (size.height - 42) / 2, width: 42, height: 42)
        let player = CGRect(x: 16, y: 16, width: 50, height: 50)
        guard progress > 1 else { return Self.lerp(mini, player, first) }
        let hero = CGRect(x: 0, y: 0, width: size.width, height: Self.heroHeight(tall: tall))
        let goal = Self.lerp(hero, Self.panelCover, panel)
        var frame = CGRect(x: Self.lerp(player.minX, goal.minX, spread), y: Self.lerp(player.minY, goal.minY, spread),
                           width: Self.lerp(player.width, goal.width, spread), height: Self.lerp(player.height, goal.height, reach))
        frame.size.height = min(frame.height, size.height - frame.minY)
        return frame
    }

    var coverRadius: CGFloat {
        guard progress > 1 else { return Self.lerp(21, 12, first) }
        // The cover's corners stay round and run along the surface's own, as
        // far inside them as the cover itself is.
        let inset = max(0, Self.lerp(16, 0, spread))
        let along = max(12, cornerRadius - inset)
        return Self.lerp(12, Self.lerp(along, 11, panel), Self.ramp(second, 0, 0.25))
    }
    /// The app's mark belongs to the small cover and leaves before it grows.
    var badgeOpacity: Double { playerControlsOpacity * (1 - Self.ramp(second, 0, 0.12)) }
    /// How far each edge of the cover melts into the surface, in points. It
    /// follows the room between the two: an edge on its way never shows as a
    /// line, whatever the moment, and one that has arrived is not touched.
    struct Melt: Equatable {
        var leading: CGFloat
        var trailing: CGFloat
        var top: CGFloat
        /// How clear the outermost point becomes.
        var strength: Double
    }
    func coverEdges(tall: Bool) -> Melt {
        let frame = coverFrame(tall: tall)
        func length(_ room: CGFloat, _ side: CGFloat) -> CGFloat { min(side * 0.36, max(0, room) * 3.2) }
        return Melt(leading: length(frame.minX, frame.width), trailing: length(size.width - frame.maxX, frame.width),
                    top: length(frame.minY, frame.height),
                    strength: Self.ramp(second, 0.02, 0.16) * (1 - Self.ramp(panel, 0, 0.3)))
    }

    /// The cover's colours carried on around it. They leave once the cover
    /// has closed all but the last few points of the room they fill.
    var haloOpacity: Double {
        Self.ramp(second, 0.02, 0.16) * (1 - Self.ramp(second, 0.5, 0.85)) * (1 - Self.ramp(panel, 0, 0.3))
    }

    /// How much of the cover's lower part melts into the colours behind it.
    var coverMelt: Double { Self.ramp(second, 0.02, 0.2) * (1 - Self.ramp(panel, 0, 0.7)) }
    /// The moving cover takes over while the cover is still small: the two are
    /// framed differently, and a slow fade at full size would show both.
    var motionOpacity: Double { Self.ramp(second, 0.02, 0.22) }
    var ambientOpacity: Double { Self.ramp(second, 0.02, 0.5) }

    /// How far up from the surface's lower edge its contents fade while it is
    /// too short for them. At rest every form holds its own whole.
    var bottomFade: CGFloat {
        let rest = progress <= 1 ? Self.player.height : Self.expanded.height
        guard progress > 0, progress < 2, progress != 1 else { return 0 }
        let left = Self.ramp(progress <= 1 ? first : second, 0, 0.12)
        return min(56, max(0, rest - size.height) * 1.2) * CGFloat(left)
    }

    // MARK: Compact forms

    /// The title beside the small cover, shared by the two compact forms.
    var compactTitleFrame: CGRect {
        let mini = CGRect(x: 62, y: (size.height - 36) / 2, width: size.width - 62 - 56, height: 36)
        let player = CGRect(x: 78, y: 22, width: size.width - 78 - 58, height: 38)
        return Self.lerp(mini, player, first)
    }
    var compactBarsCenter: CGPoint {
        CGPoint(x: size.width - Self.lerp(32, 34, first), y: Self.lerp(size.height / 2, 41, first))
    }
    var compactOpacity: Double { 1 - Self.ramp(second, 0, 0.24) }
    var playerControlsOpacity: Double { Self.ramp(first, 0.3, 0.95) * compactOpacity }
    /// The compact controls arrive from below and leave the same way, with
    /// the surface growing under them.
    var playerControlsOffset: CGFloat {
        progress <= 1 ? Self.lerp(-26, 0, Self.ramp(first, 0.1, 1)) : CGFloat(second) * 90
    }
    var compactTimelineFrame: CGRect { CGRect(x: 18, y: 76, width: size.width - 36, height: 20) }
    var compactTransportFrame: CGRect { CGRect(x: 10, y: 100, width: size.width - 20, height: 46) }

    // MARK: Tall form

    var expandedOpacity: Double { Self.ramp(second, 0.24, 0.78) }
    /// The controls rise with the lower edge, half as far: they are in view
    /// before the surface has its whole height, and never race it.
    var expandedOffset: CGFloat { min(0, size.height - Self.expanded.height) * 0.55 }
    var expandedTitleFrame: CGRect {
        let hero = CGRect(x: 22, y: 376, width: size.width - 44 - 76, height: 44)
        let list = CGRect(x: 84, y: 23, width: size.width - 84 - 22 - 76, height: 44)
        return Self.lerp(hero, list, panel)
    }
    var expandedButtonsCenter: CGPoint {
        CGPoint(x: size.width - 22 - 33, y: Self.lerp(398, 45, panel))
    }
    var panelFrame: CGRect { CGRect(x: 20, y: 84, width: size.width - 40, height: 340) }
    var panelOpacity: Double { Self.ramp(panel, 0.6, 1) * expandedOpacity }
    var expandedTimelineFrame: CGRect { CGRect(x: 22, y: 432, width: size.width - 44, height: 30) }
    var expandedTransportFrame: CGRect { CGRect(x: 22, y: 466, width: size.width - 44, height: 54) }
    var expandedVolumeFrame: CGRect { CGRect(x: 22, y: 522, width: size.width - 44, height: 22) }
    var expandedFooterFrame: CGRect { CGRect(x: 18, y: 550, width: size.width - 36, height: 30) }

    // MARK: Screen

    /// The surface on the screen. `home` is the middle of its top edge, which
    /// stays put as the player grows downward. Where that would run off the
    /// screen the surface slides up instead, and comes back as it shrinks.
    static func screenFrame(at progress: Double, home: CGPoint, visible: CGRect) -> CGRect {
        let size = size(at: progress)
        let x = clamp(home.x - size.width / 2, visible.minX + screenMargin, visible.maxX - screenMargin - size.width)
        let top = clamp(home.y, visible.minY + screenMargin + size.height, visible.maxY - screenMargin)
        return CGRect(x: x, y: top - size.height, width: size.width, height: size.height)
    }

    /// Room above the surface's place for it to slide up into, and below it
    /// to grow into. The window keeps one size and one relation to its place,
    /// and nothing outside it is drawn.
    static let roomAbove: CGFloat = expanded.height * 2
    static let roomBelow: CGFloat = expanded.height + 90
    static let windowWidth: CGFloat = expanded.width + 220
    private static let shadowRoom: CGFloat = 20

    static func window(around home: CGPoint) -> CGRect {
        CGRect(x: (home.x - windowWidth / 2).rounded(), y: (home.y - roomBelow).rounded(), width: windowWidth, height: roomAbove + roomBelow)
    }

    /// The place to hang from once the displays have changed: the same one,
    /// unless the screen's edges now push the surface out of its window in one
    /// of its forms, and then the nearest it can have.
    static func place(_ home: CGPoint, at progress: Double, visible: CGRect) -> CGPoint {
        let window = window(around: home)
        let fits = FloatingPlayerSize.allCases.allSatisfy {
            window.contains(screenFrame(at: $0.position, home: home, visible: visible).insetBy(dx: -shadowRoom, dy: -shadowRoom))
        }
        guard !fits else { return home }
        let frame = screenFrame(at: progress, home: home, visible: visible)
        return CGPoint(x: frame.midX, y: frame.maxY)
    }

    struct Display: Equatable {
        let frame: CGRect
        let visible: CGRect
    }

    /// The surface as a drag may place it. It stops at the edges of the
    /// display under the pointer, so nothing has to come back once it is let
    /// go, and passes only where another display goes on.
    static func held(_ surface: CGRect, pointer: CGPoint, displays: [Display]) -> CGRect {
        func distance(_ frame: CGRect) -> CGFloat {
            hypot(max(frame.minX - pointer.x, 0, pointer.x - frame.maxX), max(frame.minY - pointer.y, 0, pointer.y - frame.maxY))
        }
        guard let here = displays.min(by: { distance($0.frame) < distance($1.frame) }) else { return surface }
        func goesOn(_ edge: (CGRect) -> CGFloat, _ next: (CGRect) -> CGFloat, sideways: Bool) -> Bool {
            displays.contains { other in
                abs(next(other.frame) - edge(here.frame)) < 2 && (sideways
                    ? other.frame.minY < surface.maxY && other.frame.maxY > surface.minY
                    : other.frame.minX < surface.maxX && other.frame.maxX > surface.minX)
            }
        }
        let far = CGFloat.greatestFiniteMagnitude / 4
        let visible = here.visible.insetBy(dx: screenMargin, dy: screenMargin)
        let left = goesOn(\.minX, \.maxX, sideways: true) ? -far : visible.minX
        let right = goesOn(\.maxX, \.minX, sideways: true) ? far : visible.maxX
        let low = goesOn(\.minY, \.maxY, sideways: false) ? -far : visible.minY
        let high = goesOn(\.maxY, \.minY, sideways: false) ? far : visible.maxY
        return CGRect(x: clamp(surface.minX, left, right - surface.width),
                      y: clamp(surface.maxY, low + surface.height, high) - surface.height,
                      width: surface.width, height: surface.height)
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        // A screen shorter than the player keeps its top on screen.
        upper < lower ? upper : min(upper, max(lower, value))
    }
}

/// A spring advanced by hand, so a new gesture can take it over at any moment
/// with the speed it already has. It never bounces: the player sits over other
/// work, and a border that swings back draws the eye to it.
struct FloatingPlayerSpring: Equatable {
    var value: Double
    var velocity = 0.0
    var target: Double
    var response = 0.32
    var damping = 1.0
    private var omega: Double { 2 * Double.pi / max(0.05, response) }

    init(_ value: Double) {
        self.value = value
        target = value
    }

    var settled: Bool { abs(value - target) < 0.0008 && abs(velocity) < 0.01 }

    /// Heads for `next` with the speed it has, up to the most that still comes
    /// to rest there. Any more would carry it past and back.
    mutating func aim(at next: Double) {
        target = next
        let left = next - value
        guard velocity * left > 0 else { return }
        let most = omega * abs(left)
        velocity = min(most, max(-most, velocity))
    }

    /// How much of a way is left after `elapsed`, for a move that starts and
    /// ends gently: from an edge of the screen back to its place.
    static func glide(after elapsed: TimeInterval) -> Double {
        let t = 2 * Double.pi / 0.36 * max(0, elapsed)
        let left = (1 + t) * exp(-t)
        return left < 0.002 ? 0 : left
    }

    /// Small fixed steps: a dropped frame must not make the spring overshoot.
    mutating func advance(_ elapsed: TimeInterval) {
        guard elapsed.isFinite, elapsed > 0 else { return }
        let omega = omega
        var remaining = min(elapsed, 0.1)
        while remaining > 0 {
            let step = min(remaining, 1.0 / 240)
            velocity += (omega * omega * (target - value) - 2 * damping * omega * velocity) * step
            value += velocity * step
            remaining -= step
        }
        if settled {
            value = target
            velocity = 0
        }
    }
}

/// Turns scrolling and clicks into the player's progress. During a trackpad
/// stroke the surface follows the fingers; on release it settles in the form
/// they were heading for, carrying their speed.
struct FloatingPlayerMorph {
    /// Scroll travel between two neighbouring forms.
    static let travel = 150.0
    /// A wheel's notches come alone and need a moment between forms.
    static let wheelPause: TimeInterval = 0.3
    /// How much of a form the fingers must cover to leave the one they began on.
    static let commitShare = 0.22
    static let feltSlack = 0.05

    private(set) var spring: FloatingPlayerSpring
    private(set) var tracking = false
    private var raw = 0.0
    private var start = 0.0
    private var lastSample: TimeInterval = 0
    private var lastWheel: TimeInterval = -.infinity
    /// The form the hand was last told about.
    private var felt: FloatingPlayerSize

    init(size: FloatingPlayerSize) {
        spring = FloatingPlayerSpring(size.position)
        felt = size
    }

    var progress: Double { spring.value }
    var target: FloatingPlayerSize { .nearest(to: spring.target) }
    var isMoving: Bool { !tracking && !spring.settled }

    mutating func settle(_ size: FloatingPlayerSize, animated: Bool) {
        tracking = false
        spring.aim(at: size.position)
        if !animated {
            spring.value = size.position
            spring.velocity = 0
            felt = size
        }
    }

    /// True once for every form reached. A trackpad can only be felt while
    /// fingers rest on it, so during a stroke a form counts as reached as soon
    /// as letting go would lead to it; without one, as the surface arrives.
    mutating func reachesForm() -> Bool {
        let form: FloatingPlayerSize
        if tracking {
            // A little further than the turning point, or fingers trembling
            // on it would be answered over and over.
            let back = spring.value > felt.position ? -Self.feltSlack : Self.feltSlack
            form = Self.destination(from: start, at: spring.value, velocity: 0)
            guard form != felt, Self.destination(from: start, at: spring.value + back, velocity: 0) == form else { return false }
        } else {
            guard abs(spring.value - spring.target) < 0.05 else { return false }
            form = target
        }
        guard form != felt else { return false }
        felt = form
        return true
    }

    mutating func begin(at time: TimeInterval) {
        guard !tracking else { return }
        tracking = true
        // Taken over mid-flight, the surface stays exactly where it is.
        raw = Self.unstretched(spring.value)
        start = spring.target
        spring.velocity = 0
        lastSample = time
    }

    /// Fingers pushing the page up make the player larger.
    mutating func drag(_ dy: Double, at time: TimeInterval) {
        guard tracking, dy.isFinite else { return }
        let before = spring.value
        raw = min(3, max(-1, raw - dy / Self.travel))
        spring.value = Self.stretched(raw)
        let elapsed = max(1.0 / 240, time - lastSample)
        lastSample = time
        // Smoothed, since a single event's delta is mostly noise.
        spring.velocity = spring.velocity * 0.6 + (spring.value - before) / elapsed * 0.4
    }

    /// The fingers left. `held` is how long they had been still, which spends
    /// the speed they last had.
    mutating func end(at time: TimeInterval) {
        guard tracking else { return }
        tracking = false
        if time - lastSample > 0.08 { spring.velocity = 0 }
        spring.velocity = min(14, max(-14, spring.velocity))
        let next = Self.destination(from: start, at: spring.value, velocity: spring.velocity).position
        // Stretched past its limit, it only comes back.
        if spring.value < 0 || spring.value > 2 { spring.velocity = 0 }
        spring.aim(at: next)
        // Let go exactly on a form, it is already there.
        if spring.settled { spring.value = spring.target; spring.velocity = 0 }
    }

    /// One notch of a wheel, one form. True while the wheel is the player's.
    mutating func wheel(_ dy: Double, at time: TimeInterval) -> Bool {
        guard dy.isFinite, dy != 0, time - lastWheel >= Self.wheelPause else { return false }
        let next = FloatingPlayerSize(rawValue: target.rawValue + (dy < 0 ? 1 : -1))
        guard let next else { return false }
        lastWheel = time
        spring.aim(at: next.position)
        return true
    }

    mutating func advance(_ elapsed: TimeInterval) {
        guard !tracking else { return }
        spring.advance(elapsed)
    }

    static func destination(from start: Double, at value: Double, velocity: Double) -> FloatingPlayerSize {
        let projected = value + velocity * 0.12
        let moved = projected - start
        guard abs(moved) >= commitShare else { return .nearest(to: start) }
        return .nearest(to: start + (moved > 0 ? 1 : -1) * max(1, abs(moved).rounded()))
    }

    /// Past the smallest and largest forms the surface resists.
    static func stretched(_ raw: Double) -> Double {
        if raw > 2 { return 2 + 0.22 * (1 - exp(-(raw - 2) / 0.35)) }
        if raw < 0 { return -0.22 * (1 - exp(raw / 0.35)) }
        return raw
    }

    static func unstretched(_ value: Double) -> Double {
        let over = value > 2 ? value - 2 : value < 0 ? -value : 0
        guard over > 0 else { return value }
        let raw = -0.35 * log(max(0.02, 1 - over / 0.22))
        return value > 2 ? 2 + raw : -raw
    }
}
