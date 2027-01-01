// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

extension GlassIconDrawing {
    static func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous)
    }

    static func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    static func line(_ points: (CGFloat, CGFloat)...) -> Path {
        Path { path in path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
    }

    /// Round corners of `radius` between the points of a closed outline.
    static func outline(_ radius: CGFloat, _ points: (CGFloat, CGFloat)...) -> Path {
        let corners = points.map { CGPoint(x: $0.0, y: $0.1) }
        return Path { path in
            let last = corners[corners.count - 1]
            path.move(to: CGPoint(x: (last.x + corners[0].x) / 2, y: (last.y + corners[0].y) / 2))
            for (index, corner) in corners.enumerated() {
                path.addArc(tangent1End: corner, tangent2End: corners[(index + 1) % corners.count], radius: radius)
            }
            path.closeSubpath()
        }
    }

    static func chainLink(center: CGPoint) -> Path {
        box(-5.1, -3.2, 10.2, 6.4, 3.2).strokedPath(StrokeStyle(lineWidth: 3.2))
            .applying(CGAffineTransform(translationX: center.x, y: center.y).rotated(by: -.pi / 4))
    }

    static func star(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path { path in
            let waist = radius * 0.2
            path.move(to: CGPoint(x: x, y: y - radius))
            for (tip, bend) in [((radius, 0), (waist, -waist)), ((0, radius), (waist, waist)),
                                ((-radius, 0), (-waist, waist)), ((0, -radius), (-waist, -waist))] as [((CGFloat, CGFloat), (CGFloat, CGFloat))] {
                path.addQuadCurve(to: CGPoint(x: x + tip.0, y: y + tip.1), control: CGPoint(x: x + bend.0, y: y + bend.1))
            }
            path.closeSubpath()
        }
        .roundedOut(radius * 0.13)
    }

    static func rays(center: CGPoint, from inner: CGFloat, to outer: CGFloat) -> Path {
        Path { path in
            for ray in 0..<8 {
                let angle = CGFloat(ray) * .pi / 4
                path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            }
        }
    }

    static func gear(center: CGPoint, radius: CGFloat, turned: CGFloat = 0) -> Path {
        Path { path in
            let teeth = 8, step = CGFloat.pi * 2 / CGFloat(teeth)
            for tooth in 0..<teeth {
                let middle = CGFloat(tooth) * step + turned * .pi / 180
                for (offset, reach) in [(-0.33, 0.8), (-0.2, 1), (0.2, 1), (0.33, 0.8)] as [(CGFloat, CGFloat)] {
                    let angle = middle + offset * step
                    let point = CGPoint(x: center.x + cos(angle) * radius * reach, y: center.y + sin(angle) * radius * reach)
                    if path.isEmpty { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            path.closeSubpath()
        }
        .roundedOut(0.5)
    }

    static func commandSign(center: CGPoint, reach: CGFloat) -> Path {
        let half = reach * 0.42, loop = (reach - half) / 2
        return Path { path in
            for (x, y) in [(-1, -1), (1, -1), (1, 1), (-1, 1)] as [(CGFloat, CGFloat)] {
                let corner = CGPoint(x: center.x + x * half, y: center.y + y * half)
                let middle = CGPoint(x: corner.x + x * loop, y: corner.y + y * loop)
                path.addEllipse(in: CGRect(x: middle.x - loop, y: middle.y - loop, width: loop * 2, height: loop * 2))
            }
            for side in [-1, 1] as [CGFloat] {
                path.move(to: CGPoint(x: center.x + side * half, y: center.y - half - loop))
                path.addLine(to: CGPoint(x: center.x + side * half, y: center.y + half + loop))
                path.move(to: CGPoint(x: center.x - half - loop, y: center.y + side * half))
                path.addLine(to: CGPoint(x: center.x + half + loop, y: center.y + side * half))
            }
        }
    }

    static func wave(_ x: CGFloat, _ height: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: x, y: 12 - height))
            path.addQuadCurve(to: CGPoint(x: x, y: 12 + height), control: CGPoint(x: x + height * 0.85, y: 12))
        }
    }

    static let cable = Path { path in
        path.move(to: CGPoint(x: 12, y: 9))
        path.addLine(to: CGPoint(x: 12, y: 6.6))
        path.addQuadCurve(to: CGPoint(x: 14, y: 4.8), control: CGPoint(x: 12, y: 4.8))
        path.addLine(to: CGPoint(x: 16.4, y: 4.8))
        path.addQuadCurve(to: CGPoint(x: 18.4, y: 2.6), control: CGPoint(x: 18.4, y: 4.8))
    }.strokedPath(StrokeStyle(lineWidth: 2.2, lineCap: .round))

    static let cone = outline(1.9, (13.6, 2.6), (13.6, 21.4), (5.8, 15.4), (5.8, 8.6))
    static let pointer = outline(1.1, (2.4, 2), (15.4, 7.6), (9.6, 9.8), (7.4, 15.6))
    static let bolt = line((12.4, 3), (4.6, 13.2), (9.6, 13.2), (8.6, 21), (16.8, 10.6), (11.6, 10.6)).closed.roundedOut(1)
    static let playTriangle = outline(0.9, (8, 6.4), (14.2, 10.2), (8, 14))
    static let hills = outline(0.9, (5, 18.6), (9.2, 13.8), (11, 15.8), (13, 13.2), (16.2, 18.6))
    static let broom = outline(1.8, (10, 8.4), (15.6, 14), (11.2, 22), (2, 12.8))
    static let shackle = Path { path in
        path.move(to: CGPoint(x: 7.8, y: 12))
        path.addLine(to: CGPoint(x: 7.8, y: 7.6))
        path.addArc(center: CGPoint(x: 12, y: 7.6), radius: 4.2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: 16.2, y: 12))
    }
    .strokedPath(StrokeStyle(lineWidth: 2.8, lineCap: .round))
    static let tray = Path { path in
        path.move(to: CGPoint(x: 4.4, y: 11.2))
        path.addLine(to: CGPoint(x: 7.8, y: 11.2))
        path.addCurve(to: CGPoint(x: 9.6, y: 12.6), control1: CGPoint(x: 8.7, y: 11.2), control2: CGPoint(x: 9.2, y: 11.8))
        path.addCurve(to: CGPoint(x: 11.5, y: 13.8), control1: CGPoint(x: 10, y: 13.4), control2: CGPoint(x: 10.6, y: 13.8))
        path.addLine(to: CGPoint(x: 12.5, y: 13.8))
        path.addCurve(to: CGPoint(x: 14.4, y: 12.6), control1: CGPoint(x: 13.4, y: 13.8), control2: CGPoint(x: 14, y: 13.4))
        path.addCurve(to: CGPoint(x: 16.2, y: 11.2), control1: CGPoint(x: 14.8, y: 11.8), control2: CGPoint(x: 15.3, y: 11.2))
        path.addLine(to: CGPoint(x: 19.6, y: 11.2))
        path.addArc(tangent1End: CGPoint(x: 21.6, y: 11.2), tangent2End: CGPoint(x: 21.6, y: 21.5), radius: 2)
        path.addArc(tangent1End: CGPoint(x: 21.6, y: 21.5), tangent2End: CGPoint(x: 2.4, y: 21.5), radius: 4.4)
        path.addArc(tangent1End: CGPoint(x: 2.4, y: 21.5), tangent2End: CGPoint(x: 2.4, y: 11.2), radius: 4.4)
        path.addArc(tangent1End: CGPoint(x: 2.4, y: 11.2), tangent2End: CGPoint(x: 21.6, y: 11.2), radius: 2)
        path.closeSubpath()
    }

    // MARK: Shapes several drawings share

    static let stand = box(9.8, 14, 4.4, 6, 0.8) + box(6.6, 18.8, 10.8, 2.6, 1.3)
    static let screen = box(1.6, 3, 20.8, 13.6, 3.6)
    static let badge = disc(16.2, 15.8, 6.4)
    static let shield = outline(1.8, (16, 7), (22.4, 9.4), (22, 17.4), (16, 22.6), (10, 17.4), (9.6, 9.4))
    static let bubble = box(1.8, 6.4, 16.4, 13, 4).union(outline(0.8, (4.6, 16), (10.6, 16), (4.8, 23)))
    static let eye = Path { path in
        path.move(to: CGPoint(x: 1.8, y: 14.4))
        path.addQuadCurve(to: CGPoint(x: 22.2, y: 14.4), control: CGPoint(x: 12, y: 1.8))
        path.addQuadCurve(to: CGPoint(x: 1.8, y: 14.4), control: CGPoint(x: 12, y: 27))
        path.closeSubpath()
    }.roundedOut(0.6)
    static let bellBody = Path { path in
        path.move(to: CGPoint(x: 3.6, y: 17))
        path.addCurve(to: CGPoint(x: 5.8, y: 10), control1: CGPoint(x: 5.6, y: 14.6), control2: CGPoint(x: 5.8, y: 13))
        path.addCurve(to: CGPoint(x: 18.2, y: 10), control1: CGPoint(x: 5.8, y: 1.6), control2: CGPoint(x: 18.2, y: 1.6))
        path.addCurve(to: CGPoint(x: 20.4, y: 17), control1: CGPoint(x: 18.2, y: 13), control2: CGPoint(x: 18.4, y: 14.6))
        path.closeSubpath()
    }.roundedOut(0.9)
    static let micStand = Path { path in
        path.move(to: CGPoint(x: 4.4, y: 10.6))
        path.addArc(center: CGPoint(x: 12, y: 10.6), radius: 7.6, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
        path.move(to: CGPoint(x: 12, y: 18.2))
        path.addLine(to: CGPoint(x: 12, y: 21.6))
        path.move(to: CGPoint(x: 8.2, y: 21.6))
        path.addLine(to: CGPoint(x: 15.8, y: 21.6))
    }.strokedPath(StrokeStyle(lineWidth: 2.3, lineCap: .round))
    static let beam = bar(3, (18.4, 4), (18.4, 20)) + bar(2.4, (16, 3.2), (20.8, 3.2)) + bar(2.4, (16, 20.8), (20.8, 20.8))
    static let corners = [(false, false), (true, false), (false, true), (true, true)].reduce(into: Path()) { path, corner in
        let x: CGFloat = corner.0 ? 21 : 3, y: CGFloat = corner.1 ? 21 : 3
        let inX: CGFloat = corner.0 ? -5 : 5, inY: CGFloat = corner.1 ? -5 : 5
        path.addPath(bar(2.6, (x + inX, y), (x, y), (x, y + inY)))
    }

    /// A key seen from the front: its side, its top, and the sign on it.
    static func key(_ sign: Path) -> GlassIconDrawing {
        GlassIconDrawing(back: box(1.8, 5.6, 20.4, 16.4, 4.8), pane: box(3.4, 1.8, 17.2, 16.4, 4.4), lines: sign, lean: .down)
    }

    static func appBadge(_ sign: Path) -> GlassIconDrawing {
        GlassIconDrawing(back: box(2, 2, 16, 16, 4.8), pane: badge, lines: sign, lean: .upLeft)
    }

    /// Something under a magnifying glass.
    static func lens(over thing: Path, _ detail: Path) -> GlassIconDrawing {
        let small = !thing.isEmpty
        let handle = small ? bar(3, (17.8, 17.8), (21, 21)) : bar(3.6, (15.6, 15.6), (20.3, 20.3))
        return GlassIconDrawing(back: small ? thing.subtracting(disc(14.2, 13.8, 7)) + handle : handle, pane: small ? disc(14.2, 13.8, 5.7) : disc(10.4, 10.4, 8.5),
                                lines: detail, lean: small ? .upLeft : .downRight)
    }

    static func batteryAt(_ level: CGFloat) -> GlassIconDrawing {
        GlassIconDrawing(back: box(20.6, 9.4, 2.4, 5.2, 1.1), pane: box(1.2, 5.6, 19.4, 12.8, 4), mark: box(4, 8.4, level, 7.2, 1.9), lean: .right)
    }

    static func bar(_ width: CGFloat, _ points: (CGFloat, CGFloat)...) -> Path {
        Path { path in path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
            .strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    static func cross(_ x: CGFloat, _ y: CGFloat, _ reach: CGFloat) -> Path {
        line((x - reach, y - reach), (x + reach, y + reach)) + line((x + reach, y - reach), (x - reach, y + reach))
    }

    /// Part of a circle, from one angle clockwise to another; 0 is to the right.
    static func ring(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, from start: Double, to end: Double) -> Path {
        Path { path in
            path.move(to: CGPoint(x: x + radius * cos(start * .pi / 180), y: y + radius * sin(start * .pi / 180)))
            path.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        }
    }

    static func ringed(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        disc(x, y, radius).strokedPath(StrokeStyle(lineWidth: 3))
    }

    static func grid(_ places: [CGFloat], skipping: Int, side: CGFloat) -> Path {
        var path = Path()
        for index in 0..<(places.count * places.count) where index != skipping {
            path.addPath(box(places[index % places.count], places[index / places.count], side, side, 1.9))
        }
        return path
    }

    /// The system's pointer, its tip at a point.
    static func arrowhead(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat) -> Path {
        pointer.applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale).translatedBy(x: -2.4, y: -2))
    }

    static func arrow(from start: (CGFloat, CGFloat), to end: (CGFloat, CGFloat)) -> Path {
        let along = hypot(end.0 - start.0, end.1 - start.1), x = (end.0 - start.0) / along, y = (end.1 - start.1) / along
        func at(_ back: CGFloat, _ side: CGFloat) -> CGPoint { CGPoint(x: end.0 - x * back - y * side, y: end.1 - y * back + x * side) }
        return Path { path in
            path.move(to: CGPoint(x: start.0, y: start.1)); path.addLine(to: CGPoint(x: end.0, y: end.1))
            path.move(to: at(4.6, 4.6)); path.addLine(to: CGPoint(x: end.0, y: end.1)); path.addLine(to: at(4.6, -4.6))
        }.strokedPath(StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
    }

    /// A hand pointing up, its fingertip at the given point.
    static func pointing(_ x: CGFloat, _ y: CGFloat) -> Path {
        box(x - 2.1, y, 4.2, 12, 2.1) + box(x - 2.1, y + 6, 11, 9, 3.4) + box(x - 5.6, y + 7.4, 7, 4, 2)
    }

    static func person(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat) -> Path {
        disc(x, y - 1.9 * scale, 1.8 * scale) + box(x - 3.1 * scale, y + 0.7 * scale, 6.2 * scale, 3 * scale, 1.5 * scale)
    }

    static func blade(turned angle: Double) -> Path {
        outline(2.4, (0.6, -2.2), (2.2, -10.6), (9.2, -7.4), (4.6, -0.6))
            .applying(CGAffineTransform(translationX: 12, y: 12).rotated(by: angle * .pi / 180))
    }
}

extension Path {
    /// The same shape with its points and notches softened.
    func roundedOut(_ width: CGFloat) -> Path {
        union(strokedPath(StrokeStyle(lineWidth: width * 2, lineJoin: .round)))
    }

    var closed: Path {
        var path = self
        path.closeSubpath()
        return path
    }

    static func + (first: Path, second: Path) -> Path {
        var path = first
        path.addPath(second)
        return path
    }
}
