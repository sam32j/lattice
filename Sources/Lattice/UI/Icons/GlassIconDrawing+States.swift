// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// An icon that has two states, drawn in either and at every moment between.
struct GlassIconPair {
    let off, on: GlassIconDrawing
    private let between: (CGFloat) -> GlassIconDrawing

    init(_ between: @escaping (CGFloat) -> GlassIconDrawing) {
        (off, on) = (between(0), between(1))
        self.between = between
    }

    func drawing(_ progress: CGFloat) -> GlassIconDrawing {
        progress <= 0 ? off : progress >= 1 ? on : between(progress)
    }
}

/// What a symbol name is drawn as. Two names of one pair share its `name`, and
/// an icon that goes from one to the other moves instead of being replaced.
struct GlassIconForm {
    let name: String
    let progress: CGFloat
    let drawing: GlassIconDrawing
    let pair: GlassIconPair?

    init?(_ symbol: String) {
        if let (index, on) = GlassIconDrawing.pairPlaces[symbol] {
            let pair = GlassIconDrawing.pairs[index]
            (name, progress, drawing) = (pair.off[0], on ? 1 : 0, on ? pair.icon.on : pair.icon.off)
            self.pair = pair.icon
        } else if let drawing = GlassIconDrawing.all[symbol] {
            (name, progress, self.drawing, pair) = (symbol, 0, drawing, nil)
        } else {
            return nil
        }
    }

    func drawing(at progress: CGFloat) -> GlassIconDrawing { pair?.drawing(progress) ?? drawing }
}

extension GlassIconDrawing {
    static let pairs: [(off: [String], on: [String], icon: GlassIconPair)] = [
        (["mic", "mic.fill"], ["mic.slash", "mic.slash.fill"], GlassIconPair { off in
            GlassIconDrawing(back: micStand, pane: box(7.2, 1.8, 9.6, 13.6, 4.8), front: slash(off), ring: ring(off), lean: .down)
        }),
        (["eye", "eye.fill"], ["eye.slash", "eye.slash.fill"], GlassIconPair { off in
            GlassIconDrawing(back: box(5.2, 1.6, 13.6, 14, 3.6), pane: eye, mark: disc(12, 14.4, 2.5), front: slash(off), ring: ring(off))
        }),
        // The things on the desktop go as it is crossed out.
        (["desktopcomputer"], ["rectangle.slash"], GlassIconPair { off in
            let side = 3 * (1 - off)
            let things = off < 1 ? [7.3, 11.9].reduce(into: Path()) {
                $0.addPath(box(17.1 - side / 2, $1 - side / 2, side, side, 0.9 * (1 - off)))
            } : Path()
            return GlassIconDrawing(back: stand, pane: screen, mark: things, front: slash(off), ring: ring(off), lean: .down)
        }),
        (["speaker.wave.2", "speaker.wave.2.fill"], ["speaker.slash", "speaker.slash.fill"], GlassIconPair { off in
            GlassIconDrawing(back: sound.back, pane: sound.pane, lines: sound.lines, front: slash(off), ring: ring(off), lean: .left)
        }),
        (["wifi"], ["wifi.slash"], GlassIconPair { off in
            GlassIconDrawing(back: wifi.back, pane: wifi.pane, front: slash(off), ring: ring(off))
        }),
        // Day and night on one disc, which turns over.
        (["circle.lefthalf.filled"], ["circle.righthalf.filled"], GlassIconPair { dark in
            func half(from x: CGFloat) -> Path {
                disc(12, 12, 10.4).intersection(Path(CGRect(x: x, y: 0, width: 12, height: 24))).turned(by: dark * 180)
            }
            return GlassIconDrawing(back: half(from: 1), pane: half(from: 12), lean: nil)
        }),
        // The rays reach out as the keys light up.
        (["light.min"], ["light.max"], GlassIconPair { lit in
            func ray(_ from: (CGFloat, CGFloat), _ to: (CGFloat, CGFloat), _ reach: CGFloat) -> Path {
                line(from, (from.0 + (to.0 - from.0) * reach, from.1 + (to.1 - from.1) * reach))
                    .strokedPath(StrokeStyle(lineWidth: 2.4 * min(1, reach * 2.5), lineCap: .round))
            }
            let sides = lit > 0 ? ray((6, 7.6), (4.6, 4.6), lit) + ray((18, 7.6), (19.4, 4.6), lit) : Path()
            return GlassIconDrawing(
                back: sides + ray((12, 6.8), (12, 2.8), 0.45 + 0.55 * lit), pane: box(1.6, 9.8, 20.8, 11.8, 3.6),
                mark: [5.4, 9.8, 14.2, 18.6].reduce(into: Path()) { $0.addPath(disc($1, 13.6, 1.15)) },
                lines: line((8, 17.8), (16, 17.8)))
        }),
        // Lying loose, or stuck in upright.
        (["pin"], ["pin.fill"], GlassIconPair { stuck in
            let lean = 42 * (1 - stuck), angle = lean * .pi / 180
            return GlassIconDrawing(
                back: bar(2.6, (12, 14), (12, 21.4)).turned(by: lean),
                pane: outline(1.8, (7.4, 1.8), (16.6, 1.8), (15.6, 8.4), (19.2, 14.6), (4.8, 14.6), (8.4, 8.4)).turned(by: lean),
                lean: CGSize(width: -sin(angle), height: cos(angle)))
        }),
        // Two wheels in mesh, one tooth on while a menu is open.
        (["gearshape", "gearshape.2"], ["gearshape.fill"], GlassIconPair { open in
            GlassIconDrawing(
                back: gear(center: CGPoint(x: 8.9, y: 8.9), radius: 6.9, turned: -45 * open).subtracting(disc(8.9, 8.9, 2)),
                pane: gear(center: CGPoint(x: 15.7, y: 15.7), radius: 6.6, turned: 45 * open), mark: disc(15.7, 15.7, 1.9), lean: .upLeft)
        }),
        (["bell"], ["bell.badge", "bell.badge.fill"], GlassIconPair { news in
            GlassIconDrawing(back: disc(12, 18.8, 3) + disc(12, 3.4, 1.9), pane: bellBody,
                             front: news > 0 ? disc(18.4, 5.2, 3.2 * news) : Path(), ring: ring(news), lean: .down)
        }),
    ]

    static let pairPlaces: [String: (index: Int, on: Bool)] = pairs.enumerated().reduce(into: [:]) { places, pair in
        for name in pair.element.off { places[name] = (pair.offset, false) }
        for name in pair.element.on { places[name] = (pair.offset, true) }
    }

    /// Grows from nothing with the first of what it goes around.
    private static func ring(_ drawn: CGFloat) -> CGFloat { min(1, drawn * 5) }

    /// The stroke through what is off, as far as it is drawn.
    private static func slash(_ drawn: CGFloat) -> Path {
        guard drawn > 0 else { return Path() }
        return line((3.4, 3), (20.6, 21)).trimmedPath(from: 0, to: drawn)
            .strokedPath(StrokeStyle(lineWidth: 2 * ring(drawn), lineCap: .round))
    }
}

private extension Path {
    /// Around the middle of the grid, clockwise.
    func turned(by degrees: CGFloat) -> Path {
        applying(CGAffineTransform(translationX: 12, y: 12).rotated(by: degrees * .pi / 180).translatedBy(x: -12, y: -12))
    }
}
