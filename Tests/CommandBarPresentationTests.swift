// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

enum CommandBarPresentationTests {
    static func run(_ suite: TestSuite) {
        let domain = "io.github.sam32j.lattice.tests.command-bar-presentation"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }
        for (key, value) in Defaults.registeredDefaults where key.hasPrefix("notch") { defaults.set(value, forKey: key) }
        for (key, value) in AppFeature.availabilityDefaults { defaults.set(value, forKey: key) }
        defaults.set(true, forKey: AppFeature.notch.availabilityKey)
        defaults.set(true, forKey: AppFeature.commandBar.availabilityKey)

        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        suite.expect(CommandBarPresentation.style(in: defaults) == .droplet, "Command Bar drops from an enabled Island independently")
        defaults.set(NotchCommandBarStyle.island.rawValue, forKey: DefaultsKey.notchCommandBarStyle)
        suite.expect(CommandBarPresentation.style(in: defaults) == .island, "the bar can open inside the island instead")
        defaults.set("puddle", forKey: DefaultsKey.notchCommandBarStyle)
        suite.expect(CommandBarPresentation.style(in: defaults) == .droplet, "an unknown style falls back to the drop")
        defaults.set(false, forKey: DefaultsKey.notchCommandBar)
        suite.expect(CommandBarPresentation.style(in: defaults) == nil, "turned off, the bar keeps its own window")
        defaults.set(true, forKey: DefaultsKey.notchCommandBar)
        defaults.set(false, forKey: AppFeature.commandBar.availabilityKey)
        suite.expect(CommandBarPresentation.style(in: defaults) == nil,
                     "a Command Bar turned off never comes out of the island")
        defaults.set(true, forKey: AppFeature.commandBar.availabilityKey)
        defaults.set(false, forKey: DefaultsKey.notchEnabled)
        suite.expect(CommandBarPresentation.style(in: defaults) == nil, "a disabled Island leaves the bar in its own window")
        dropletContracts(suite)
        islandContracts(suite)
        tetherContracts(suite)
        suite.expect(CommandBarMetrics(.window) == CommandBarMetrics(.droplet),
                     "pulled off the island, a hanging bar keeps every size it had")
        let island = CommandBarMetrics(.island), window = CommandBarMetrics(.window)
        suite.expect(island.rowHeight == window.rowHeight && island.iconSize == window.iconSize
                     && island.fieldFontSize == window.fieldFontSize,
                     "and one pulled out of the island keeps its rows and its text")
    }

    /// The liquid between the island and a bar pulled out of it.
    private static func tetherContracts(_ suite: TestSuite) {
        let step = 1.0 / 120, edge: CGFloat = 40
        let island = CommandBarIsland(frame: CGRect(x: 20, y: 5, width: 160, height: 35), radius: 17.5)
        func width(_ tether: CommandBarTether, gap: CGFloat) -> CGFloat {
            guard let path = tether.path(from: island, bar: edge + gap, centerX: 100, span: 70) else { return 0 }
            return CGFloat((0..<200).filter { path.contains(CGPoint(x: CGFloat($0) + 0.5, y: edge + gap / 2)) }.count)
        }
        var pulled = CommandBarTether()
        pulled.advance(by: step, gap: -10, meets: true)
        suite.expect(pulled.age == 0 && pulled.path(from: island, bar: edge - 10, centerX: 100, span: 70) == nil,
                     "while the bar still overlaps the island nothing shows between them")
        var widths: [CGFloat] = [], gap: CGFloat = 0
        while pulled.torn == nil, gap < 200 {
            gap += 4
            pulled.advance(by: step, gap: gap, meets: true)
            if pulled.torn == nil { widths.append(width(pulled, gap: gap)) }
        }
        suite.expect(widths.count > 8 && widths[0] > 60 && widths.last! <= 6 && zip(widths, widths.dropFirst()).allSatisfy { $0 >= $1 },
                     "pulled apart, it thins from a wide neck to a thread")
        suite.expect(gap >= CommandBarTether.reach && gap <= CommandBarTether.reach + 4, "and tears once it is stretched too far")
        suite.expect(width(pulled, gap: gap) == 0 && pulled.path(from: island, bar: edge + gap, centerX: 100, span: 70) != nil,
                     "torn, it parts in the middle and its ends draw back")
        for _ in 0..<Int(CommandBarTether.recoil / step) + 2 { pulled.advance(by: step, gap: gap, meets: true) }
        suite.expect(pulled.isGone && pulled.path(from: island, bar: edge + gap, centerX: 100, span: 70) == nil, "until nothing is left")

        var held = CommandBarTether(), time: TimeInterval = 0
        while !held.isGone, time < 3 { held.advance(by: step, gap: 12, meets: true); time += step }
        suite.expect(time < CommandBarTether.life + CommandBarTether.recoil + 0.05, "a bar held still near the island lets go of it too")
        let ball = CommandBarIsland(frame: CGRect(x: 84, y: 8, width: 32, height: 32), radius: 16)
        var small = CommandBarTether()
        small.advance(by: step, gap: 20, meets: true)
        let grown = CGPath(ellipseIn: ball.frame.insetBy(dx: -0.6, dy: -0.6), transform: nil)
        let half = (ball.hold.upperBound - ball.hold.lowerBound) / 2
        let round = small.path(from: ball, bar: edge + 20, centerX: 100, span: half)
        suite.expect(half > 12 && half < 16 && round.map { path in
            (0..<200).allSatisfy { x in
                (20..<30).allSatisfy { y in
                    let point = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
                    return !path.contains(point) || grown.contains(point)
                }
            }
        } == true, "out of a round island it grows from round the corners, never past them")
        var passed = CommandBarTether()
        passed.advance(by: step, gap: 12, meets: false)
        suite.expect(passed.torn != nil, "a bar moved past the island's side lets go at once")
    }

    private static func dropletContracts(_ suite: TestSuite) {
        let edge = CommandBarDropletMotion.rootDepth
        let metrics = CommandBarMetrics(.droplet)
        let field = CGRect(x: 28, y: edge + CommandBarDropletMotion.landingGap, width: metrics.width, height: metrics.fieldHeight)
        let bar = CGRect(x: field.minX, y: field.minY, width: field.width, height: 380)
        let centerX = field.midX
        let drop = CommandBarDropletMotion.drop(edge: edge, centerX: centerX, bar: bar, field: field)
        let island = CommandBarIsland(frame: CGRect(x: centerX - 16, y: edge - 32, width: 32, height: 32), radius: 16)
        let structure = elements(CommandBarDropletMotion.neckPath(drop.frames[0], from: island))
        suite.expect(drop.frames.count == drop.keyTimes.count && drop.keyTimes.first == 0 && drop.keyTimes.last == 1
                     && zip(drop.keyTimes, drop.keyTimes.dropFirst()).allSatisfy { $0 < $1 }
                     && drop.frames.allSatisfy { elements(CommandBarDropletMotion.neckPath($0, from: island)) == structure },
                     "the drop is one run of frames whose neck keeps its curves, so each turns into the next")
        let first = drop.frames[0], last = drop.frames[drop.frames.count - 1]
        suite.expect(first.bead.midY < edge + 2 && first.bead.midX == centerX,
                     "the drop starts in the island's edge")
        suite.expect(last.bead == bar && last.reach == 0
                     && CommandBarDropletMotion.neckPath(last, from: island).boundingBoxOfPath.maxY <= edge,
                     "it ends as the whole bar, with no neck left")
        suite.expect(drop.duration > 0.4 && drop.duration < 0.9 && drop.landing > 0.15 && drop.landing < drop.reveal
                     && drop.reveal <= drop.duration && drop.reveal < 0.7,
                     "it falls and opens quickly, landing first, and the bar takes over before the swing ends")
        let revealed = drop.frames[min(drop.frames.count - 1,
                                       Int((drop.reveal / drop.duration * Double(drop.frames.count - 1)).rounded(.up)))]
        suite.expect(abs(revealed.bead.width - bar.width) <= 9 && abs(revealed.bead.height - bar.height) <= 9,
                     "when the bar takes over, the drop is as good as its size")
        suite.expect(drop.frames.allSatisfy { $0.bead.maxY <= bar.maxY + 12 && $0.bead.minX >= field.minX - 12
                                               && $0.bead.maxX <= field.maxX + 12 },
                     "its spring opens it into the bar, never far past it")
        /// How wide the liquid is halfway between the island and the drop.
        func waist(_ frame: CommandBarDropletFrame) -> CGFloat {
            let path = CommandBarDropletMotion.neckPath(frame, from: island), y = (edge + frame.bead.minY) / 2
            return CGFloat((0..<160).filter { path.contains(CGPoint(x: centerX - 40 + CGFloat($0) / 2 + 0.25, y: y)) }.count) / 2
        }
        let apart = drop.frames.indices.filter { drop.frames[$0].bead.minY > edge + 1 && drop.keyTimes[$0] * drop.duration < drop.landing }
        let snapped = apart.first { waist(drop.frames[$0]) == 0 } ?? 0
        suite.expect(snapped > 0 && waist(drop.frames[apart[0]]) > 8 && apart.allSatisfy { ($0 < snapped) == (waist(drop.frames[$0]) > 0) },
                     "the neck lets go once and never takes hold again")
        suite.expect(drop.frames.allSatisfy { frame in
            // Beside the drop, only the island's own round outline and what
            // little it swells as the drop leaves it.
            let box = CommandBarDropletMotion.neckPath(frame, from: island).boundingBoxOfPath
            return box.minX >= island.frame.minX - 2 && box.maxX <= island.frame.maxX + 2
        }, "beside a round island no edge of the neck stands out past it")
        suite.expect(drop.frames.allSatisfy { frame in
            // One surface all the way round the drop, with no step into it.
            guard frame.reach > 2, frame.bead.maxY < edge + frame.reach, frame.bead.minY > edge - 24 else { return true }
            let path = CommandBarDropletMotion.neckPath(frame, from: island)
            return path.contains(CGPoint(x: centerX, y: frame.bead.maxY - 0.5))
        }, "and it takes the whole drop in while the two are one")
        // Typed into as it falls, the rest of the fall plays under the bar
        // within a moment. Closed as it falls, it rises back the way it came,
        // ending inside the island.
        let midway = drop.frameIndex(at: drop.landing / 2)
        let rest = drop.remainder(from: midway, within: CommandBarDropletMotion.hurriedReveal)
        func steady(_ motion: CommandBarDropletMotion) -> Bool {
            motion.frames.count == motion.keyTimes.count && motion.keyTimes.first == 0 && motion.keyTimes.last == 1
                && zip(motion.keyTimes, motion.keyTimes.dropFirst()).allSatisfy { $0 < $1 }
        }
        suite.expect(midway > 0 && midway < drop.frames.count - 1 && steady(rest)
                     && rest.frames.first == drop.frames[midway] && rest.frames.last == drop.frames.last
                     && rest.duration > 0 && rest.duration <= CommandBarDropletMotion.hurriedReveal
                     && CommandBarDropletMotion.hurriedReveal >= 0.08 && CommandBarDropletMotion.hurriedReveal <= 0.15,
                     "typing as the drop falls finishes the fall into the bar within a quick motion")
        let rise = drop.rewound(from: midway, within: CommandBarDropletMotion.rewindLength)
        suite.expect(steady(rise) && rise.frames.first == drop.frames[midway] && rise.frames.last == drop.frames[0]
                     && rise.duration > 0 && rise.duration <= CommandBarDropletMotion.rewindLength
                     && rise.duration <= drop.landing / 2 + 0.001,
                     "a drop closed as it falls rises back the way it came, never slower than it fell")
        suite.expect(drop.rewound(from: 0, within: 0.2).duration == 0
                     && drop.remainder(from: drop.frames.count - 1, within: 0.12).duration == 0
                     && drop.frameIndex(at: -1) == 0 && drop.frameIndex(at: drop.duration + 1) == drop.frames.count - 1
                     && CommandBarDropletMotion().rewound(from: 3, within: 0.2).frames.isEmpty,
                     "a drop closed or typed into at either end has nothing left to play")

        let back = CommandBarDropletMotion.retract(edge: edge, centerX: centerX, bar: bar, field: field)
        let start = back.frames[0], end = back.frames[back.frames.count - 1]
        suite.expect(back.frames.count == back.keyTimes.count && start.bead == bar
                     && back.duration < 0.8,
                     "the way back starts as the whole bar")
        suite.expect(end.bead.midY < edge
                     && back.frames.allSatisfy { elements(CommandBarDropletMotion.neckPath($0, from: island)) == structure },
                     "and ends risen into the island")
        suite.expect(back.frames.allSatisfy { frame in
            let gap = frame.bead.minY - edge
            return gap <= CommandBarDropletMotion.reach / 2 + 1 || waist(frame) == 0
        }, "rising, no thin thread ever stretches from the island to a drop still far off")
    }

    /// The closed island as liquid meets it, and the open one around the bar.
    private static func islandContracts(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 993)
        let beside = NotchGeometry(screen: screen, safeAreaTop: 0, cameraWidth: 0, menuBarHeight: 45,
                                   besideSystemIsland: CGRect(x: 690, y: 954, width: 132, height: 32))
        let surface = CGRect(x: 600, y: 954, width: beside.cameraWidth, height: beside.stripHeight)
        let ball = CommandBarIsland(closed: surface, geometry: beside)
        suite.expect(abs(ball.frame.width - 32) <= 1.5 && ball.frame.midX == surface.midX && ball.radius == 16,
                     "a bare island beside the system's is met as the circle it is, without its shoulders")
        let notch = NotchGeometry(screen: screen, safeAreaTop: 32, cameraWidth: 185, menuBarHeight: 33)
        let hanging = CommandBarIsland(closed: CGRect(x: 663, y: 961, width: 185, height: 32), geometry: notch)
        suite.expect(hanging.frame.width == 185 && hanging.radius < 14 && hanging.rise(at: hanging.frame.midX).height == 0,
                     "and a notch with its own small corners")

        let round = NotchLayout.commandBarRadius
        let around = NotchGeometry(screen: screen, safeAreaTop: 32, cameraWidth: 59, physicalCameraX: 726.5, menuBarHeight: 45,
                                   hideMenuBarGap: true, cameraDrop: 8)
        let field = CommandBarMetrics(.island).fieldHeight
        let bare = around.commandBarHeight(around: field, field: field)
        suite.expect(around.commandBarTop + field / 2 == bare / 2 && around.commandBarTop + (field - 22) / 2 >= around.cameraHeight + 4,
                     "a bare field stands in the middle of the island, its text clear of the camera")
        suite.expect(around.commandBarHeight(around: 300, field: field) == around.commandBarTop + 300 + NotchLayout.bottomInset
                     && around.commandBarHeight(around: 5000, field: field) == screen.height - 48,
                     "its list opens below it and stops short of the screen's end")
        let pill = NotchLayout.roundIslandCorners(height: bare, openTop: round)
        let list = NotchLayout.roundIslandCorners(height: 420, openTop: round)
        suite.expect(pill.top == bare / 2 && pill.bottom == bare / 2 && pill.continuous == 0,
                     "a bare field in the island stands in a full pill")
        suite.expect(list.top == round && list.bottom == round && list.top - pill.top < 4,
                     "and its list opens out of it with the corners it had")
        suite.expect(around.aroundCommandBar.openTopRadius == round && beside.aroundCommandBar.openTopRadius == round,
                     "wherever the camera is an island of its own")
        let capsule = NotchGeometry(screen: screen, safeAreaTop: 0, cameraWidth: 0, menuBarHeight: 33, silhouette: .capsule)
        suite.expect([notch, capsule].allSatisfy { display in
            display.aroundCommandBar == display && display.commandBarTop == display.safeContentTop
                && display.commandBarHeight(around: field, field: field)
                    == display.safeContentTop + field + NotchLayout.bottomInset
        }, "a notch, or a display without a camera, keeps its usual corners and margins around the bar")
    }

    private static func elements(_ path: CGPath) -> [Int32] {
        var kinds: [Int32] = []
        path.applyWithBlock { kinds.append($0.pointee.type.rawValue) }
        return kinds
    }
}
