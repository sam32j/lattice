// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

/// What the lock screen reads out under the clock, in the order the line
/// gives them up when it runs short.
enum NotchLockScreenActivity: String, CaseIterable, Identifiable {
    case timer, calendar, agents, downloads

    var id: String { rawValue }
}

enum NotchLockScreenSupport {
    /// The Space level macOS gives the notifications it shows over the lock
    /// screen, one step above the lock screen's own 300. A window in a Space
    /// at this level is drawn over the lock screen; the same window without
    /// it, even at the shielding window level, stays behind it.
    static let spaceLevel: Int32 = 400

    /// Returning to idle content is a handoff too. Only an empty destination
    /// retracts behind the camera; hide-until-hover retains its own policy.
    static func retractsOnUnlock(hasActivity: Bool, idle: NotchIdleContent, companion: Bool,
                                 hiddenUntilHover: Bool, showsHiddenActivity: Bool) -> Bool {
        if hiddenUntilHover { return !hasActivity || !showsHiddenActivity }
        return !hasActivity && idle == .none && !companion
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        NotchSupport.isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchLockScreen)
    }

    /// Music follows the island's Music section, not its resting choice: an
    /// island that rests empty still has music to show when locked.
    static func showsMusic(in defaults: UserDefaults = .standard) -> Bool {
        NotchSupport.modules(in: defaults).contains(.music)
    }

    /// A paused song stays while the Mac is locked once it has played there,
    /// so it can be resumed; one paused long before never takes the screen.
    static func showsMusic(isPlaying: Bool, playedWhileLocked: Bool) -> Bool {
        isPlaying || playedWhileLocked
    }

    /// The timer is suspended while locked, so a countdown that reaches its
    /// end there is read as finished rather than stuck at zero.
    static func timerFinished(_ session: NotchTimerSession, at now: TimeInterval) -> Bool {
        session.completed || session.deadline.map { now >= $0 } == true
    }

    static func activities(timer: Bool, calendar: Bool, agents: Bool, downloads: Bool) -> [NotchLockScreenActivity] {
        NotchLockScreenActivity.allCases.filter {
            switch $0 {
            case .timer: return timer
            case .calendar: return calendar
            case .agents: return agents
            case .downloads: return downloads
            }
        }
    }

    /// A song's position, as the island's player shows it.
    static func timestamp(_ interval: TimeInterval) -> String {
        let seconds = interval.isFinite ? Int(min(604_800, max(0, interval))) : 0
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

}

/// Where the full-screen player's parts stand, from the display's top left
/// corner. Opening the queue or the lyrics moves the cover and its controls
/// to the left half and leaves the right one to the list.
struct LockScreenPlayerLayout: Equatable {
    let size: CGSize
    /// How far the cover moves aside.
    let shift: CGFloat
    /// The title, the timeline, the buttons and the volume.
    let column: CGRect
    let list: CGRect
    let clock: CGRect
    let handle: CGPoint
    /// The middle of the line of activities, under the clock.
    let activities: CGFloat
    /// The middle of the bottom row.
    let footer: CGFloat
    let margin: CGFloat
    /// One on a 14-inch display; type and buttons follow the display.
    let unit: CGFloat
    /// Where the cover starts to give way to a list and where it is gone, as
    /// shares of the display's width.
    static let fadeStart: CGFloat = 0.37
    static let fadeEnd: CGFloat = 0.56
    /// The picture is this much wider than the display, on the side a list
    /// comes from: moved all the way aside, and a spring's swing beyond, its
    /// edge is still off the display.
    static func overscan(width: CGFloat) -> CGFloat { (max(1, width) * 0.25).rounded(.up) }

    init(size: CGSize, open: Bool) {
        let width = max(1, size.width), height = max(1, size.height)
        self.size = CGSize(width: width, height: height)
        unit = min(1.35, max(0.72, min(height / 982, width / 1400)))
        margin = max(28, width * 0.075)
        let middle = open ? width * 0.27 : width / 2
        shift = middle - width / 2
        let columnWidth = min(553 * unit, width * 0.54 - margin)
        let top = height * 0.625
        column = CGRect(x: middle - columnWidth / 2, y: top, width: columnWidth, height: height * 0.3)
        footer = height - max(46, height * 0.052)
        let listX = width * 0.57
        let listTop = max(96, height * 0.115)
        list = CGRect(x: listX, y: listTop, width: width - margin - listX, height: max(1, footer - 40 - listTop))
        handle = CGPoint(x: width / 2, y: max(52, height * 0.063))
        clock = open ? CGRect(x: listX, y: max(40, height * 0.05), width: width - margin - listX, height: 30)
            : CGRect(x: width * 0.2, y: height * 0.085, width: width * 0.6, height: 48 * unit)
        activities = open ? height * 0.085 : height * 0.085 + 48 * unit + 26
    }

    /// The cover's place on a display: in the middle and as tall as it. An
    /// upright display cuts its sides.
    static func cover(in size: CGSize, aspect: CGFloat) -> CGRect {
        guard aspect.isFinite, aspect > 0, size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: size) }
        let width = size.height * aspect
        return CGRect(x: (size.width - width) / 2, y: 0, width: width, height: size.height)
    }
}

/// macOS draws the lock screen's date, clock and login controls in one window
/// over the whole display, so their room is kept by measure. On macOS 26 and
/// 27 the date and clock end 236 points from the top of a 956-point display,
/// and the name, picture, password field and hint take the lowest 218.
/// Activities read as a line under the clock, where a phone keeps its lock
/// screen widgets; music plays on its pane between that line and the login
/// controls.
enum NotchLockScreenLayout {
    /// A taller display draws a larger clock.
    static func clockBottom(screenHeight: CGFloat) -> CGFloat { max(236, screenHeight * 0.247) }
    static let rowGap: CGFloat = 18
    static let rowHeight: CGFloat = 30
    /// From the bottom of the display to the player.
    static let loginClearance: CGFloat = 250
    /// The player's room, with space around its pane for the cover's glow.
    static let playerWidth: CGFloat = 460
    static let paneWidth: CGFloat = 404
    /// A title, the timeline and the buttons, the least the player shows.
    static let minimumPlayerHeight: CGFloat = 190

    private static func readable(_ screen: CGRect) -> Bool {
        [screen.minX, screen.minY, screen.width, screen.height].allSatisfy(\.isFinite)
            && screen.width >= playerWidth + 32 && screen.height > 0
    }

    /// The line of activities under the clock.
    static func rowFrame(in screen: CGRect) -> CGRect? {
        guard readable(screen) else { return nil }
        let width = min(screen.width - 64, 1000)
        let top = screen.maxY - clockBottom(screenHeight: screen.height) - rowGap
        guard top - rowHeight >= screen.minY + loginClearance else { return nil }
        return CGRect(x: (screen.midX - width / 2).rounded(), y: top - rowHeight, width: width, height: rowHeight)
    }

    /// The player's room: under the line of activities, over the login controls.
    static func playerFrame(in screen: CGRect) -> CGRect? {
        guard let row = rowFrame(in: screen) else { return nil }
        let bottom = screen.minY + loginClearance
        let height = row.minY - 10 - bottom
        guard height >= minimumPlayerHeight else { return nil }
        return CGRect(x: (screen.midX - playerWidth / 2).rounded(), y: bottom, width: playerWidth, height: height)
    }

    /// The locked island hung from the top of `screen`, around its camera,
    /// with a `wing` on each side: the padlock in the first, as wide as the
    /// music strip's wings so the island keeps its size as the Mac locks. It
    /// is the camera's exact fitted height, as the closed strips keep it: a
    /// half point more would show as a dark line under the housing.
    static func islandSurface(in screen: CGRect, cameraWidth: CGFloat, cameraHeight: CGFloat, wing: CGFloat,
                              drop: CGFloat = 0) -> CGRect? {
        guard [screen.width, screen.height, cameraWidth, cameraHeight, wing].allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        let width = min(screen.width - 24, cameraWidth + wing * 2)
        guard width > cameraWidth else { return nil }
        // Centred on the camera to the half point: a notch only comes on Retina displays.
        // A camera in its own capsule keeps the island at its drop.
        let drop = drop.isFinite ? max(0, drop) : 0
        return CGRect(x: screen.midX - width / 2, y: screen.maxY - drop - cameraHeight, width: width, height: cameraHeight)
    }

    /// The island's window. The lock screen's windows land on whole points,
    /// so it grows out to them around the island, which keeps its own size
    /// at the top of the window and leaves the extra room clear.
    static func islandFrame(around surface: CGRect) -> CGRect { surface.integral }
}
