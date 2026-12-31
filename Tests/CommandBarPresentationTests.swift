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
    }

    private static func dropletContracts(_ suite: TestSuite) {
        let edge = CommandBarDropletMotion.rootDepth
        let metrics = CommandBarMetrics(.droplet)
        let field = CGRect(x: 28, y: edge + CommandBarDropletMotion.landingGap, width: metrics.width, height: metrics.fieldHeight)
        let bar = CGRect(x: field.minX, y: field.minY, width: field.width, height: 380)
        let centerX = field.midX
        let drop = CommandBarDropletMotion.drop(edge: edge, centerX: centerX, bar: bar, field: field)
        let structure = elements(CommandBarDropletMotion.neckPath(drop.frames[0], edge: edge, centerX: centerX))
        suite.expect(drop.frames.count == drop.keyTimes.count && drop.keyTimes.first == 0 && drop.keyTimes.last == 1
                     && zip(drop.keyTimes, drop.keyTimes.dropFirst()).allSatisfy { $0 < $1 }
                     && drop.frames.allSatisfy { elements(CommandBarDropletMotion.neckPath($0, edge: edge, centerX: centerX)) == structure },
                     "the drop is one run of frames whose neck keeps its curves, so each turns into the next")
        let first = drop.frames[0], last = drop.frames[drop.frames.count - 1]
        suite.expect(first.bead.midY < edge + 2 && first.bead.midX == centerX,
                     "the drop starts in the island's edge")
        suite.expect(last.bead == bar && last.neckRoot == 0
                     && last.neckEnd <= edge,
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
        let pinched = drop.frames.firstIndex { $0.neckEnd < $0.bead.minY - 0.5 } ?? drop.frames.count
        suite.expect(pinched < drop.frames.count
                     && drop.frames[pinched...].allSatisfy { $0.neckEnd < $0.bead.minY - 0.5 }
                     && zip(drop.frames[pinched...], drop.frames[pinched...].dropFirst()).allSatisfy { $0.neckEnd >= $1.neckEnd },
                     "the neck lets go once and draws back into the island")
        suite.expect(drop.frames[pinched...].allSatisfy { $0.neckEnd - edge < 1 || $0.neckTip > 0.2 },
                     "what is left of the neck ends round, never in a point")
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
                     && back.frames.allSatisfy { elements(CommandBarDropletMotion.neckPath($0, edge: edge, centerX: centerX)) == structure },
                     "and ends risen into the island")
        let side = CommandBarDropletMotion.beadSide
        suite.expect(back.frames.allSatisfy { frame in
            let gap = frame.bead.minY - edge
            let length = frame.neckEnd - edge
            // Apart, the island only bulges toward the drop. Joined, the
            // neck is wide where it meets it.
            return length <= side * 0.3 + 0.5 || gap <= side * 0.3 + 2 || frame.neckTip >= 3
        }, "rising, no thin thread ever stretches from the island to a drop still far off")
    }

    private static func elements(_ path: CGPath) -> [Int32] {
        var kinds: [Int32] = []
        path.applyWithBlock { kinds.append($0.pointee.type.rawValue) }
        return kinds
    }
}
