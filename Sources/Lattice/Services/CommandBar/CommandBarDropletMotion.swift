// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// The closed island as the drop and the pulled bar meet it: what is drawn of
/// it, without the room its shoulders take, and how round its lower corners are.
struct CommandBarIsland: Equatable {
    var frame: CGRect
    var radius: CGFloat

    init(frame: CGRect, radius: CGFloat) {
        self.frame = frame
        self.radius = radius
    }

    /// The closed island whose surface is at `surface` on screen.
    init(closed surface: CGRect, geometry: NotchGeometry) {
        let height = surface.height
        if geometry.silhouetteGap != nil {
            frame = NotchLayout.capsuleBody(in: surface, gap: geometry.floatingGap ?? 0)
        } else {
            let wing = max(0, (surface.width - geometry.cameraWidth) / 2)
            frame = surface.insetBy(dx: min(NotchLayout.shoulder(height: height), wing * 0.3), dy: 0)
        }
        // A continuous corner turns in less room than the side it takes.
        let tight: CGFloat = 1 / 1.5287
        if geometry.roundsEnds {
            let corners = NotchLayout.roundIslandCorners(height: frame.height, openTop: geometry.openTopRadius)
            radius = corners.bottom * (1 - (1 - tight) * corners.continuous)
        } else if geometry.floats {
            radius = NotchLayout.capsuleRadius(height: frame.height) * tight
        } else {
            radius = min(NotchLayout.surfaceRadius(height: height), height / 2) * tight
        }
        radius = min(radius, frame.width / 2)
    }

    /// The stretch of its lower edge liquid can hold on to, round the corners
    /// as far as they still face down.
    var hold: ClosedRange<CGFloat> {
        let half = max(0, frame.width / 2 - radius * 0.13)
        return frame.midX - half...frame.midX + half
    }

    /// How far above its lowest edge the outline is at `x`, and how steeply
    /// it goes down toward the middle there.
    func rise(at x: CGFloat) -> (height: CGFloat, slope: CGFloat) {
        let past = abs(x - frame.midX) - (frame.width / 2 - radius)
        guard past > 0, radius > 0 else { return (0, 0) }
        let sine = min(0.97, past / radius), cosine = (1 - sine * sine).squareRoot()
        return (radius * (1 - cosine), sine / cosine)
    }
}

/// One moment of the drop that carries the Command Bar out of the Dynamic
/// Island, in points from the top left of the area it falls through.
struct CommandBarDropletFrame: Equatable {
    /// The drop itself, which ends as the bar.
    var bead: CGRect
    var radius: CGFloat
    /// How far apart the island and the drop still draw toward each other.
    /// The neck between them snaps at half of it.
    var reach: CGFloat = 0
}

/// The drop's whole motion, sampled densely enough for Core Animation to
/// play the frames as given: liquid stretching from the island's lower edge,
/// a bead pinching off and falling, a little squash as it lands, and the
/// spring that opens it into the bar. And the same in reverse.
struct CommandBarDropletMotion: Equatable {
    var frames: [CommandBarDropletFrame] = []
    var keyTimes: [Double] = []
    var duration: TimeInterval = 0
    /// Time from release to landing, before the drop expands.
    var landing: TimeInterval = 0
    /// When the shape is close enough to the bar for the bar itself to take
    /// over, while the drop fades through the last of its swing.
    var reveal: TimeInterval = 0

    /// The bar hangs this far below the island, where the drop lands.
    static let landingGap: CGFloat = 16
    static let beadSide: CGFloat = 26
    /// How far up the island the drop still pulls its outline along.
    static let rootDepth: CGFloat = 24
    /// How strongly the two draw together, as one liquid.
    static let reach: CGFloat = 22
    /// The bar's corners.
    static let radius = CommandBarMetrics(.droplet).radius
    /// Typed into as it falls, the bar fades in at once over this long, and
    /// what is left of the fall plays under it within the same time.
    static let hurriedReveal: TimeInterval = 0.12
    /// Closed as it falls, the drop rises back the way it came within this long.
    static let rewindLength: TimeInterval = 0.2
    private static let rate: Double = 120

    /// The frame on screen `elapsed` seconds into the motion.
    func frameIndex(at elapsed: TimeInterval) -> Int {
        guard duration > 0 else { return 0 }
        return keyTimes.lastIndex { $0 <= elapsed / duration } ?? 0
    }

    /// What is left from frame `index` on, within `limit` seconds and never
    /// slower than as written.
    func remainder(from index: Int, within limit: TimeInterval) -> CommandBarDropletMotion {
        guard !frames.isEmpty, frames.count == keyTimes.count else { return CommandBarDropletMotion() }
        let start = min(max(0, index), frames.count - 1)
        let from = keyTimes[start], span = 1 - from
        var rest = CommandBarDropletMotion()
        rest.frames = Array(frames[start...])
        rest.keyTimes = keyTimes[start...].map { span > 0 ? ($0 - from) / span : 0 }
        rest.duration = rest.frames.count > 1 ? min(limit, duration * span) : 0
        return rest
    }

    /// The way back from frame `index` to the first, within `limit` seconds
    /// and never slower than it came.
    func rewound(from index: Int, within limit: TimeInterval) -> CommandBarDropletMotion {
        guard !frames.isEmpty, frames.count == keyTimes.count else { return CommandBarDropletMotion() }
        let end = min(max(0, index), frames.count - 1)
        let span = keyTimes[end]
        var back = CommandBarDropletMotion()
        back.frames = Array(frames[...end].reversed())
        back.keyTimes = keyTimes[...end].reversed().map { span > 0 ? (span - $0) / span : 0 }
        back.duration = back.frames.count > 1 ? min(limit, duration * span) : 0
        return back
    }

    /// From the island's lower edge at `edge`, centred on `centerX`, to where
    /// the bar's `field` will be, opening from there into the whole `bar`.
    static func drop(edge: CGFloat, centerX: CGFloat, bar: CGRect, field: CGRect) -> CommandBarDropletMotion {
        let side = beadSide
        let land = CGPoint(x: centerX, y: field.midY)
        let stretchEnd: TimeInterval = 0.12
        let pinchEnd: TimeInterval = 0.20
        let pinched = edge + side * 0.95
        let fall = TimeInterval(min(0.14, max(0.06, Double(max(0, land.y - pinched)) / 380)))
        let fallEnd = pinchEnd + fall
        let neckBack: TimeInterval = 0.12
        let openStart = fallEnd + 0.04
        let squashed = CGSize(width: side * 1.3, height: side * 0.72)
        let widthSpring = NotchMotion.Spring(duration: 0.3, bounce: 0.18)
            .limited(travel: max(1, bar.width - squashed.width), limit: 6)
        let heightSpring = NotchMotion.Spring(duration: 0.32, bounce: 0.12)
            .limited(travel: abs(bar.height - squashed.height), limit: 3)
        let openLength = settling(widthSpring, from: squashed.width, to: bar.width)
        let duration = openStart + max(openLength, settling(heightSpring, from: squashed.height, to: bar.height))
        var motion = CommandBarDropletMotion()
        motion.duration = duration
        motion.landing = fallEnd
        motion.reveal = min(duration, openStart + max(settling(widthSpring, from: squashed.width, to: bar.width, within: 8),
                                                      settling(heightSpring, from: squashed.height, to: bar.height,
                                                               within: 8)))
        let count = max(2, Int((duration * rate).rounded(.up)))
        for step in 0...count {
            let time = duration * Double(step) / Double(count)
            var size = CGSize(width: side, height: side)
            var center = land
            // The liquid gathers as the drop comes out, and once the neck has
            // snapped what is left on both sides draws back.
            let reach = Self.reach * ease(time / stretchEnd) * (1 - ease((time - pinchEnd) / neckBack))
            if time < stretchEnd {
                // Liquid bulging out of the edge and stretching down.
                let share = ease(time / stretchEnd)
                size = CGSize(width: side * (0.8 + 0.12 * share), height: side * (0.7 + 0.42 * share))
                center = CGPoint(x: centerX, y: edge + side * (0.85 * share - 0.4))
            } else if time < pinchEnd {
                // The neck thins until it snaps while the bead pulls away.
                let share = (time - stretchEnd) / (pinchEnd - stretchEnd)
                size = CGSize(width: side * (0.92 + 0.08 * share), height: side * (1.12 - 0.06 * share))
                center = CGPoint(x: centerX, y: edge + side * 0.45 + side * 0.5 * CGFloat(share * share))
            } else if time < fallEnd {
                // Falling, faster and faster, a little long.
                let share = (time - pinchEnd) / max(0.001, fall)
                center = CGPoint(x: centerX, y: pinched + (land.y - pinched) * CGFloat(share * share))
                size = CGSize(width: side * 0.96, height: side * 1.06)
            } else if time < openStart {
                // Landing flattens it, as it starts to spread.
                let share = (time - fallEnd) / (openStart - fallEnd)
                size = CGSize(width: side + (squashed.width - side) * ease(share),
                              height: side + (squashed.height - side) * ease(share))
            } else {
                // Landed: it springs open into the whole bar at once,
                // up to the field's top and down to the list's end.
                let open = time - openStart
                let width = squashed.width + (bar.width - squashed.width) * CGFloat(widthSpring.progress(at: open))
                let share = CGFloat(heightSpring.progress(at: open))
                let top = land.y - squashed.height / 2, bottom = land.y + squashed.height / 2
                let newTop = top + (bar.minY - top) * min(1, share)
                let newBottom = bottom + (bar.maxY - bottom) * share
                size = CGSize(width: max(side * 0.5, width), height: max(side * 0.5, newBottom - newTop))
                let spread = min(1, max(0, (size.width - squashed.width) / max(1, bar.width - squashed.width)))
                center = CGPoint(x: centerX + (bar.midX - centerX) * spread, y: (newTop + newBottom) / 2)
            }
            let bead = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                              width: size.width, height: size.height)
            let openShare = time < openStart ? 0 : min(1, CGFloat(heightSpring.progress(at: time - openStart)))
            let radius = min(size.width, size.height) / 2 * (1 - openShare)
                + min(Self.radius, min(size.width, size.height) / 2) * openShare
            motion.frames.append(CommandBarDropletFrame(bead: bead, radius: radius, reach: reach))
            motion.keyTimes.append(Double(step) / Double(count))
        }
        if let last = motion.frames.indices.last {
            motion.frames[last].bead = bar
            motion.frames[last].radius = min(Self.radius, bar.height / 2)
        }
        return motion
    }

    /// The way back: the bar folds to its field and into a drop, which rises
    /// back into the island.
    static func retract(edge: CGFloat, centerX: CGFloat, bar: CGRect, field: CGRect) -> CommandBarDropletMotion {
        let side = beadSide
        let fold: TimeInterval = bar.height > field.height + 1 ? 0.1 : 0
        let shrinkSpring = NotchMotion.Spring(duration: 0.26, bounce: 0)
        let shrink = settling(shrinkSpring, from: field.width, to: side)
        let rise: TimeInterval = 0.16
        let absorb: TimeInterval = 0.06
        let riseStart = fold + shrink * 0.55
        let duration = riseStart + rise + absorb
        let rest = CGPoint(x: centerX, y: field.midY)
        var motion = CommandBarDropletMotion()
        motion.duration = duration
        let count = max(2, Int((duration * rate).rounded(.up)))
        for step in 0...count {
            let time = duration * Double(step) / Double(count)
            var rect = bar
            var radius = min(Self.radius, bar.height / 2)
            var reach: CGFloat = 0
            if time < fold {
                let share = ease(time / fold)
                rect.size.height = bar.height + (field.height - bar.height) * share
            } else {
                let open = time - fold
                let progress = CGFloat(shrinkSpring.progress(at: open))
                let width = field.width + (side - field.width) * progress
                let height = field.height + (side - field.height) * progress
                var center = CGPoint(x: field.midX + (rest.x - field.midX) * progress, y: rest.y)
                var size = CGSize(width: width, height: height)
                if time >= riseStart {
                    // Pulled up, faster and faster, stretching as it goes,
                    // while it finishes narrowing.
                    let share = min(1, (time - riseStart) / rise)
                    let target = edge + side * 0.2
                    center.y = rest.y + (target - rest.y) * CGFloat(share * share)
                    size = CGSize(width: width * (1 - 0.15 * share), height: height * (1 + 0.2 * share))
                    // The island bulges toward the drop as it nears and joins
                    // it once the two all but touch.
                    let gap = center.y - size.height / 2 - edge
                    reach = Self.reach * ease(Double(1 - gap / (side * 1.6)))
                    if time >= riseStart + rise {
                        let gone = min(1, (time - riseStart - rise) / absorb)
                        center.y = target - (side * 0.8) * gone
                        size = CGSize(width: size.width * (1 - 0.4 * gone), height: size.height * (1 - 0.4 * gone))
                        reach *= 1 - gone
                    }
                }
                rect = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
                radius = min(size.width, size.height) / 2 * progress + min(Self.radius, field.height / 2) * (1 - progress)
            }
            motion.frames.append(CommandBarDropletFrame(bead: rect, radius: radius, reach: reach))
            motion.keyTimes.append(Double(step) / Double(count))
        }
        return motion
    }

    /// The lower part of `island` and the drop as one liquid surface: a neck
    /// between the two, and past its snap the bulge left on each, as between
    /// the island and the system's own beside it. Every frame has the same
    /// elements, so one turns into the next.
    static func neckPath(_ frame: CommandBarDropletFrame, from island: CommandBarIsland) -> CGPath {
        let edge = island.frame.maxY, centerX = island.frame.midX
        let bead = frame.bead, reach = frame.reach
        let top = edge - min(rootDepth, island.frame.height - 1)
        let near = reach > 0.5 && bead.maxY > top
        // A hair inside the island, whose own edge is the one to see.
        let body = island.frame.insetBy(dx: 0.5, dy: 0.5), corner = max(0, island.radius - 0.5)
        // Beyond this the island's edge is as it always was.
        let widest = bead.width / 2 + reach
        // As far down as the island still draws on the drop's own outline.
        let bottom = near ? max(edge, min(bead.maxY + reach / 4, edge + reach)) : edge
        func distance(_ x: CGFloat, _ y: CGFloat, _ rect: CGRect, _ radius: CGFloat) -> CGFloat {
            let across = abs(x - rect.midX) - rect.width / 2 + radius, along = abs(y - rect.midY) - rect.height / 2 + radius
            return hypot(max(0, across), max(0, along)) + min(0, max(across, along)) - radius
        }
        func inside(_ x: CGFloat, _ y: CGFloat) -> Bool {
            let first = distance(x, y, body, corner), second = distance(x, y, bead, frame.radius)
            let blend = max(0, reach - abs(first - second))
            return min(first, second) - blend * blend / (4 * reach) < 0
        }
        func half(_ y: CGFloat) -> CGFloat {
            guard near, inside(centerX, y) else { return 0 }
            var low: CGFloat = 0, high = widest
            for _ in 0..<9 {
                let middle = (low + high) / 2
                if inside(centerX + middle, y) { low = middle } else { high = middle }
            }
            return low
        }
        /// Where the surface ends on the way from `solid`, within it, to `open`.
        func tip(from solid: CGFloat, toward open: CGFloat) -> CGFloat {
            guard near, inside(centerX, solid), !inside(centerX, open) else { return open }
            var held = solid, open = open
            for _ in 0..<12 {
                let place = (held + open) / 2
                if inside(centerX, place) { held = place } else { open = place }
            }
            return held
        }
        // Snapped, each side ends in a tip of its own.
        let middle = max(edge, min(bottom, (edge + bead.minY) / 2)), whole = near && inside(centerX, middle)
        let upper = tip(from: edge - 1, toward: middle), lower = tip(from: min(bead.midY, bottom), toward: middle)
        // Closest together where the surface turns most: at the edge and the tips.
        func places(from start: CGFloat, to end: CGFloat, count: Int) -> [CGFloat] {
            (0...count).map { start + (end - start) * (1 - cos(.pi * CGFloat($0) / CGFloat(count))) / 2 }
        }
        func sides(_ places: [CGFloat]) -> [(y: CGFloat, half: CGFloat)] { places.map { ($0, half($0)) } }
        let sides = sides(places(from: top, to: edge, count: 24) + places(from: edge, to: upper, count: 32))
            + [(upper, whole ? half(upper) : 0), (lower, whole ? half(lower) : 0)]
            + sides(places(from: lower, to: tip(from: max(lower, min(bead.midY, bottom)), toward: bottom), count: 32))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: centerX - sides[0].half, y: sides[0].y))
        for side in sides.dropFirst() { path.addLine(to: CGPoint(x: centerX - side.half, y: side.y)) }
        for side in sides.reversed() { path.addLine(to: CGPoint(x: centerX + side.half, y: side.y)) }
        path.closeSubpath()
        return path
    }

    private static func ease(_ share: Double) -> CGFloat {
        let clamped = min(1, max(0, share))
        return CGFloat(clamped * clamped * (3 - 2 * clamped))
    }

    /// When a spring from `from` to `to` stays within `within` points of it.
    private static func settling(_ spring: NotchMotion.Spring, from: CGFloat, to: CGFloat,
                                 within: Double = 0.5) -> TimeInterval {
        let travel = abs(to - from)
        guard Double(travel) > within else { return 0 }
        let step = 1.0 / 240
        var settled = step
        var time = step
        while time < 2 {
            if abs(1 - spring.progress(at: time)) * Double(travel) > within { settled = time + step }
            time += step
        }
        return settled
    }
}
