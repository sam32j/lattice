// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

extension GlassIconDrawing {
    // MARK: Interface


    static let island = GlassIconDrawing(
        back: box(0.8, 15.4, 22.4, 4.6, 2.3), pane: box(2.8, 4, 18.4, 13, 3.6), mark: box(7.8, 6.3, 8.4, 3.6, 1.8),
        lean: .down)

    /// A record coming out of its sleeve.
    static let music = GlassIconDrawing(
        back: disc(15.2, 12, 7).subtracting(disc(18.4, 12, 0.9)), pane: box(1.8, 4.2, 14.6, 15.6, 4),
        mark: disc(7.4, 15.2, 1.95), lines: line((8.7, 15), (8.7, 8.8), (11.6, 10.2)),
        lean: .right)

    static let commandBar = GlassIconDrawing(
        back: box(9, 2.5, 12.5, 12, 4), pane: box(2.5, 7.5, 15.5, 14, 4.5),
        lines: line((6.6, 11.4), (9.6, 14.4), (6.6, 17.4)) + line((11.8, 17.5), (14.4, 17.5)),
        lean: .upRight)

    static let radialMenu = GlassIconDrawing(
        back: disc(12, 5.4, 3.4) + disc(18.6, 12, 3.4) + disc(12, 18.6, 3.4) + disc(5.4, 12, 3.4),
        pane: disc(12, 12, 5.6), mark: disc(12, 12, 1.9), lean: nil)

    static let shortcuts = GlassIconDrawing(
        back: box(2.5, 3, 12, 12, 3.8), pane: box(6.8, 7, 14.8, 14.6, 4.4), lines: commandSign(center: CGPoint(x: 14.2, y: 14.3), reach: 3.7),
        lean: .upLeft)

    // MARK: Windows and Dock

    static let dock = GlassIconDrawing(
        back: box(1.8, 2.8, 20.4, 15.6, 3.8), pane: box(3.6, 11.8, 16.8, 9, 3.4),
        mark: box(6.2, 14.9, 2.8, 2.8, 0.9) + box(10.6, 14.9, 2.8, 2.8, 0.9) + box(15, 14.9, 2.8, 2.8, 0.9))

    static let windowLayout = GlassIconDrawing(
        back: box(11, 3, 10.6, 8.4, 2.8) + box(11, 12.8, 10.6, 8.2, 2.8), pane: box(2.4, 3, 12, 18, 3.8),
        lines: line((5.6, 6.8), (8.2, 6.8)), lean: .right)

    static let capture = GlassIconDrawing(
        back: box(6.5, 2.5, 11, 10, 3.6), pane: box(2.5, 6.8, 19, 14.5, 4.6), mark: disc(12, 14, 3.7))

    // MARK: Devices

    /// The magnet solid, the cone glass, and the sound beside them in ink.
    static let sound = GlassIconDrawing(
        back: box(1.8, 8, 8.4, 8, 2.5), pane: cone, lines: wave(16.2, 2.6) + wave(18.9, 5),
        lean: .left)

    /// A keyboard and the cable it hangs on.
    static let keyboard = GlassIconDrawing(
        back: cable, pane: box(1.6, 8.2, 20.8, 12.8, 3.8),
        mark: [5.4, 9.8, 14.2, 18.6].reduce(into: Path()) { $0.addPath(disc($1, 12.4, 1.15)) },
        lines: line((8, 17), (16, 17)))

    static let mouse = GlassIconDrawing(
        back: pointer, pane: box(9.4, 5.6, 12, 16, 6), lines: line((15.4, 9.4), (15.4, 12)),
        lean: .upLeft)

    /// A screen on its stand, and its brightness.
    static let displays = GlassIconDrawing(
        back: box(9.8, 14, 4.4, 6, 0.8) + box(6.6, 18.8, 10.8, 2.6, 1.3), pane: box(1.6, 3, 20.8, 13.6, 3.6),
        mark: disc(12, 9.8, 1.9), lines: rays(center: CGPoint(x: 12, y: 9.8), from: 3.5, to: 4.1),
        lean: .down)

    /// The bolt by itself: with a battery behind it, it says the Mac is charging.
    static let stayAwake = GlassIconDrawing(
        back: Path(), pane: bolt.applying(CGAffineTransform(translationX: 12, y: 12).scaledBy(x: 1.14, y: 1.14)
            .translatedBy(x: -bolt.boundingRect.midX, y: -bolt.boundingRect.midY)), lean: nil)

    static let power = GlassIconDrawing(
        back: box(1.6, 6, 18.4, 12, 3.6) + box(20.8, 9.8, 1.8, 4.4, 0.9), pane: bolt, lean: nil)

    // MARK: Utilities

    static let agents = GlassIconDrawing(
        back: star(17.2, 6.8, 5.2), pane: star(10, 13.2, 9), lean: .upRight)

    static let links = GlassIconDrawing(
        back: chainLink(center: CGPoint(x: 15.8, y: 8.2)), pane: chainLink(center: CGPoint(x: 8.2, y: 15.8)), lean: .upRight)

    static let clipboard = GlassIconDrawing(
        back: box(2.6, 3.8, 13, 15.4, 3.6).subtracting(box(5.2, 1, 7.8, 5.7, 2)) + box(6.2, 2, 5.8, 3.7, 1.5), pane: box(8.2, 7.6, 13.4, 14, 3.8),
        lines: line((11.8, 12.6), (18, 12.6)) + line((11.8, 16.6), (15.4, 16.6)), lean: .upLeft)

    /// A few letters, and the sentence they stand for.
    static let snippets = GlassIconDrawing(
        back: box(2.4, 3, 11.6, 9, 3.2), pane: box(4.6, 7.8, 17.2, 13.6, 4),
        lines: line((8.4, 12.6), (18, 12.6)) + line((8.4, 16.8), (13, 16.8)), lean: .upLeft)

    static let videoDownloader = GlassIconDrawing(
        back: box(2, 3, 18.4, 14.4, 4).subtracting(playTriangle), pane: disc(16.2, 15.8, 6),
        lines: line((16.2, 12.8), (16.2, 18.4)) + line((13.8, 16.2), (16.2, 18.6), (18.6, 16.2)),
        lean: .upLeft)

    static let scratchpad = GlassIconDrawing(
        back: line((20.2, 3.8), (11, 13)).strokedPath(StrokeStyle(lineWidth: 4.4, lineCap: .round)),
        pane: box(2.6, 6, 15.4, 15.6, 4), lines: line((6.4, 12), (14, 12)) + line((6.4, 16.4), (10.6, 16.4)),
        lean: .upRight)

    static let media = GlassIconDrawing(
        back: box(7.6, 2.6, 14, 12.4, 3.6), pane: box(2.4, 6.8, 16, 14.6, 4.2),
        mark: disc(7.4, 11.6, 1.6) + hills, lean: .upRight)

    static let fileCache = GlassIconDrawing(back: box(5.2, 2.5, 13.6, 13, 3.2), pane: tray)

    static let monitor = GlassIconDrawing(
        back: [7.1, 11, 14.9].reduce(into: Path()) { path, at in
            path.addPath(box(at, 2, 2, 4.4, 1)); path.addPath(box(at, 17.6, 2, 4.4, 1))
            path.addPath(box(2, at, 4.4, 2, 1)); path.addPath(box(17.6, at, 4.4, 2, 1))
        }, pane: box(4.8, 4.8, 14.4, 14.4, 4), mark: box(9, 9, 6, 6, 1.8), lean: nil)

    static let appManager = GlassIconDrawing(
        back: box(2.4, 2.4, 8.6, 8.6, 2.7) + box(12.8, 2.4, 8.8, 8.6, 2.7) + box(2.4, 12.8, 8.6, 8.8, 2.7),
        pane: box(8.4, 8.4, 13.4, 13.4, 4),
        lines: line((12, 18.2), (15.1, 11.8), (18.2, 18.2)) + line((13.2, 16.1), (17, 16.1)),
        lean: .upLeft)

    static let cleaner = GlassIconDrawing(
        back: line((20.4, 3.6), (11.6, 12.4)).strokedPath(StrokeStyle(lineWidth: 3, lineCap: .round)),
        pane: broom, mark: star(5.6, 5.8, 3.4), lines: line((6.4, 16), (9.2, 13.4)) + line((9.4, 18.6), (11.8, 16.2)),
        lean: .upRight)

    /// What is running, under a lens.
    static let processes = GlassIconDrawing(
        back: line((15.6, 15.6), (20.3, 20.3)).strokedPath(StrokeStyle(lineWidth: 3.6, lineCap: .round)),
        pane: disc(10.4, 10.4, 8.5),
        lines: line((4.9, 10.8), (7.3, 10.8), (9, 7.2), (11.6, 14), (13.2, 10.8), (15.9, 10.8)),
        lean: .downRight)

    // MARK: Lattice

    /// The app, and a note about it.
    static let about = GlassIconDrawing(
        back: box(2, 2, 16, 16, 4.8), pane: disc(15.2, 15.2, 6.8), mark: disc(15.2, 12, 1.2),
        lines: line((15.2, 15.3), (15.2, 18.4)), lean: .upLeft)

    static let permissions = GlassIconDrawing(
        back: shackle, pane: box(3.6, 9.4, 16.8, 12.4, 4), mark: disc(12, 14.6, 1.7), lines: line((12, 15), (12, 17.4)))

    // MARK: Windows

    /// One window behind another.
    static let windows = GlassIconDrawing(
        back: box(7.6, 2.8, 14.4, 12.4, 3.6), pane: box(2, 7, 15.4, 14, 3.8),
        mark: disc(5.6, 10.6, 0.95) + disc(8.6, 10.6, 0.95), lines: line((5.4, 14.8), (13.8, 14.8)), lean: .upRight)

    static let window = GlassIconDrawing(
        back: box(1.8, 3, 20.4, 12, 4), pane: box(1.8, 7.4, 20.4, 13.8, 4),
        mark: disc(5.4, 5.3, 0.9) + disc(8.4, 5.3, 0.9))

    static let dockClick = GlassIconDrawing(
        back: box(1.8, 2.8, 20.4, 15.6, 3.8), pane: box(3.6, 11.8, 16.8, 9, 3.4),
        mark: box(10.6, 14.9, 2.8, 2.8, 0.9), lines: line((9.6, 5.8), (12, 8.2), (14.4, 5.8)))

    static let maximize = GlassIconDrawing(
        back: box(1.8, 2.4, 20.4, 19.2, 4.6), pane: box(4.4, 9.6, 10, 9.4, 3),
        lines: line((13, 11), (18.4, 5.6)) + line((14.4, 5.6), (18.4, 5.6), (18.4, 9.6)), lean: .upRight)

    /// The window going, and its app with it.
    static let autoQuit = GlassIconDrawing(
        back: box(1.8, 2.8, 18.4, 14.6, 4), pane: badge, lines: cross(16.2, 15.8, 2.2), lean: .upLeft)

    static let quitProtection = GlassIconDrawing(
        back: box(1.8, 2.8, 18.4, 14.6, 4), pane: shield, lines: line((13.4, 15.2), (15.2, 17), (18.6, 13)), lean: .upLeft)

    static let spaces = GlassIconDrawing(
        back: box(1.2, 5.6, 8, 12.8, 2.8) + box(14.8, 5.6, 8, 12.8, 2.8), pane: box(6, 3, 12, 18, 3.6),
        lines: line((9.6, 7), (14.4, 7)), lean: nil)

    static let menus = GlassIconDrawing(
        back: box(1.8, 2.8, 20.4, 6.4, 2.6), pane: box(5, 6.6, 14, 14.8, 3.6),
        lines: line((8.6, 11.2), (15.4, 11.2)) + line((8.6, 14.4), (15.4, 14.4)) + line((8.6, 17.6), (12.6, 17.6)))

    static let menuBar = GlassIconDrawing(
        back: box(1.8, 6, 20.4, 14.6, 4), pane: box(1.8, 3.4, 20.4, 7.2, 3),
        mark: disc(18.4, 7, 1.1) + disc(14.9, 7, 1.1), lines: line((5.4, 7), (8.4, 7)), lean: .down)

    static let stack = GlassIconDrawing(
        back: box(6.8, 2.2, 10.4, 6, 2.2) + box(4.4, 4.8, 15.2, 7, 2.6), pane: box(2, 8, 20, 13.2, 4),
        lines: line((6, 12.6), (12, 12.6)))

    static let tiles = GlassIconDrawing(
        back: box(12.8, 2.4, 8.8, 8.8, 2.7) + box(2.4, 12.8, 8.8, 8.8, 2.7) + box(12.8, 12.8, 8.8, 8.8, 2.7),
        pane: box(2.4, 2.4, 9.6, 9.6, 2.9), lean: .downRight)

    static let smallTiles = GlassIconDrawing(
        back: grid([2.2, 9.1, 16], skipping: 4, side: 5.8), pane: box(8.3, 8.3, 7.4, 7.4, 2.3), lean: nil)

    // MARK: Pointer and mouse

    static let pointing = GlassIconDrawing(
        back: box(1.8, 3, 18.4, 10.4, 3.6), pane: arrowhead(9, 8.2, 1.02), lean: .upLeft)

    static let gliding = GlassIconDrawing(
        back: box(1.4, 5.4, 9, 2.6, 1.3) + box(1.4, 10.4, 11, 2.6, 1.3) + box(3.4, 15.4, 10, 2.6, 1.3),
        pane: arrowhead(8.4, 3, 1.16), lean: .left)

    /// Where the pointer was, and where it jumps to.
    static let pointerSpeed = GlassIconDrawing(
        back: arrowhead(1.8, 1.8, 0.82), pane: arrowhead(8.4, 8, 1.08), lean: .upLeft)

    static let focusFollows = GlassIconDrawing(
        back: box(1.8, 2.8, 17.4, 14, 4) , pane: arrowhead(9.6, 9, 1), lines: line((5.4, 6.6), (9, 6.6)), lean: .upLeft)

    static let mouseButtons = GlassIconDrawing(
        back: box(2.2, 2.4, 12.4, 18.4, 6.2), pane: box(9, 9.4, 13, 12.4, 3.8),
        lines: line((12.8, 13.6), (18.2, 13.6)) + line((12.8, 17.4), (16, 17.4)), lean: .upLeft)

    static let mouseNavigation = GlassIconDrawing(
        back: box(2.2, 7.4, 5, 3.6, 1.6) + box(2.2, 12.4, 5, 3.6, 1.6), pane: box(5.4, 2.4, 14.4, 19.2, 6.8),
        lines: line((12.6, 6), (12.6, 9)), lean: .left)

    static let trackpadTap = GlassIconDrawing(
        back: box(1.6, 2, 20.8, 14.4, 3.8), pane: pointing(10.4, 7.6), lean: .up)

    /// A finger reaching up to the island.
    static let islandGesture = GlassIconDrawing(
        back: box(2.2, 2, 19.6, 7.6, 3.8), pane: pointing(10.4, 7.6), lean: .up)

    static let scrollVertical = GlassIconDrawing(
        back: arrow(from: (16.8, 3.6), to: (16.8, 20)), pane: arrow(from: (7.2, 20.4), to: (7.2, 4)), lean: .down)

    static let scrollHorizontal = GlassIconDrawing(
        back: arrow(from: (3.6, 16.8), to: (20, 16.8)), pane: arrow(from: (20.4, 7.2), to: (4, 7.2)), lean: .right)

    static let linearScroll = GlassIconDrawing(
        back: box(19, 3, 3, 18, 1.5), pane: box(2, 2.8, 15.4, 18.4, 4),
        mark: box(19, 5.2, 3, 6.4, 1.5), lines: line((5.8, 8), (13.6, 8)) + line((5.8, 12), (13.6, 12)) + line((5.8, 16), (10.4, 16)), lean: .right)

    static let gauge = GlassIconDrawing(
        back: box(5.4, 16.4, 13.2, 5.2, 2.6), pane: disc(12, 11.2, 9),
        mark: disc(12, 12.4, 1.8), lines: line((12, 12.4), (15.8, 7.4)) + line((6.2, 12.4), (6.8, 12.4)) + line((17.2, 12.4), (17.8, 12.4)), lean: .down)

    // MARK: Keyboard and text

    static let capsKey = key(line((12, 5.2), (7.4, 9.8), (9.8, 9.8), (9.8, 12.4), (14.2, 12.4), (14.2, 9.8), (16.6, 9.8), (12, 5.2)) + line((9.8, 15.4), (14.2, 15.4)))
    static let shiftKey = key(line((12, 5.8), (7.2, 10.8), (9.8, 10.8), (9.8, 14.6), (14.2, 14.6), (14.2, 10.8), (16.8, 10.8), (12, 5.8)))
    static let controlKey = key(line((7.8, 12), (12, 7.8), (16.2, 12)))
    static let optionKey = key(line((7, 7.4), (9.8, 7.4), (14.2, 13.4), (17, 13.4)) + line((13.6, 7.4), (17, 7.4)))
    static let powerKey = key(line((12, 5.6), (12, 9.6)) + ring(12, 10.6, 4.2, from: -50, to: 230))
    static let restartKey = key(ring(12, 10.4, 4.2, from: -30, to: 250) + line((16.6, 5.4), (16, 8.6), (12.9, 8)))

    /// Its keys, and the light coming off them.

    static let plainPaste = GlassIconDrawing(
        back: box(8, 2.4, 13.4, 15.4, 3.6), pane: box(2.6, 6, 14, 15.6, 3.8),
        lines: line((6.6, 10.8), (12.6, 10.8)) + line((9.6, 10.8), (9.6, 17)), lean: .upRight)

    static let copies = GlassIconDrawing(
        back: box(8, 2.4, 13.4, 15.4, 3.6), pane: box(2.6, 6, 14, 15.6, 3.8), lean: .upRight)

    static let findInText = lens(over: box(2.6, 2.4, 14.6, 18.4, 3.8), line((6.2, 6.6), (11.6, 6.6)))

    static let textCapture = GlassIconDrawing(
        back: corners, pane: box(5.4, 5.6, 13.2, 12.8, 3.4), lines: line((8.6, 10), (15.4, 10)) + line((8.6, 14), (12.8, 14)), lean: nil)

    static let selection = GlassIconDrawing(
        back: box(1.8, 6.4, 13, 11.2, 3), pane: beam, lines: line((4.6, 14.4), (7, 9.6), (9.4, 14.4)), lean: .left)

    static let face = GlassIconDrawing(
        back: box(1.8, 3, 20.4, 18, 5), pane: disc(12, 12, 7.6),
        mark: disc(9.4, 10.6, 1.15) + disc(14.6, 10.6, 1.15), lines: ring(12, 11.8, 3.8, from: 35, to: 145), lean: nil)

    static let calculator = GlassIconDrawing(
        back: box(3.6, 1.8, 16.8, 20.4, 4.2), pane: box(6, 4.2, 12, 6, 2),
        mark: disc(8, 14, 1.2) + disc(12, 14, 1.2) + disc(16, 14, 1.2) + disc(8, 18.2, 1.2) + disc(12, 18.2, 1.2) + disc(16, 18.2, 1.2), lean: nil)

    static let number = key(line((9.8, 5.8), (8.8, 14.4)) + line((15.2, 5.8), (14.2, 14.4)) + line((7.4, 8.4), (16.8, 8.4)) + line((7.2, 11.8), (16.6, 11.8)))

    static let bookmark = GlassIconDrawing(
        back: box(2.4, 2.8, 19.2, 18.4, 4.4), pane: outline(1.6, (7, 1.6), (17, 1.6), (17, 17.4), (12, 13.6), (7, 17.4)), lean: .down)

    // MARK: Files and disks

    static let folder = GlassIconDrawing(
        back: outline(2.6, (2, 3.6), (9.6, 3.6), (12, 6.2), (22, 6.2), (22, 17), (2, 17)), pane: box(2, 8.4, 20, 12.6, 3.6))

    static let folderAccess = GlassIconDrawing(
        back: outline(2.6, (1.8, 3.6), (8.8, 3.6), (11, 6), (20.4, 6), (20.4, 18), (1.8, 18)), pane: badge,
        mark: person(16.2, 15.8, 0.92), lean: .upLeft)

    static let drive = GlassIconDrawing(
        back: outline(3, (5.6, 3.6), (18.4, 3.6), (22, 16), (2, 16)), pane: box(1.8, 11.2, 20.4, 9.6, 3.6), mark: disc(18, 16, 1.2),
        lines: line((5.6, 16), (10.4, 16)))

    static let driveAccess = GlassIconDrawing(
        back: box(1.8, 3.4, 18.6, 14, 3.8), pane: badge, mark: person(16.2, 15.8, 0.92), lines: line((5.4, 13.8), (8, 13.8)), lean: .upLeft)

    static let driveSkipped = GlassIconDrawing(
        back: box(1.8, 3.4, 18.6, 14, 3.8), pane: badge, lines: line((13.6, 15.8), (15.4, 17.6), (18.8, 13.8)) + line((5.4, 13.8), (8, 13.8)), lean: .upLeft)

    static let eject = GlassIconDrawing(
        back: box(2.8, 16.8, 18.4, 4.8, 2.2), pane: outline(1.8, (12, 2.4), (21.4, 14.6), (2.6, 14.6)), lean: .down)

    static let trash = GlassIconDrawing(
        back: box(2.8, 4, 18.4, 4.4, 2) + box(8.6, 1.8, 6.8, 4, 1.6), pane: outline(3, (4.6, 7.4), (19.4, 7.4), (18, 22), (6, 22)),
        lines: line((9.8, 11.6), (10.1, 17.8)) + line((14.2, 11.6), (13.9, 17.8)))

    static let importing = GlassIconDrawing(
        back: box(2.6, 10, 18.8, 11.8, 4), pane: arrow(from: (12, 2.8), to: (12, 16.4)), lean: .down)
    static let exporting = GlassIconDrawing(
        back: box(2.6, 10, 18.8, 11.8, 4), pane: arrow(from: (12, 16.4), to: (12, 2.8)), lean: .down)
    static let download = GlassIconDrawing(
        back: box(2, 14, 20, 7.8, 3.6), pane: disc(12, 10.2, 8),
        lines: line((12, 6.4), (12, 13.8)) + line((8.8, 10.8), (12, 14), (15.2, 10.8)), lean: .down)

    static let settingsFile = GlassIconDrawing(
        back: box(2.6, 2.2, 14, 17.6, 3.8), pane: gear(center: CGPoint(x: 15.4, y: 15.4), radius: 6.8), mark: disc(15.4, 15.4, 2),
        lines: line((6.2, 6.4), (12.4, 6.4)), lean: .upLeft)

    static let archive = GlassIconDrawing(
        back: box(1.8, 3, 20.4, 7, 2.6), pane: box(3.4, 7.8, 17.2, 13.4, 3.6), lines: line((9.6, 12), (14.4, 12)))

    // MARK: Sound

    static let speakers = GlassIconDrawing(
        back: box(10.4, 2, 11.4, 17, 3.2), pane: box(2.2, 4.4, 12.4, 17.6, 3.4),
        mark: disc(8.4, 15.6, 3.1) + disc(8.4, 8.6, 1.5), lean: .upRight)

    static let priority = GlassIconDrawing(
        back: box(3.8, 9, 16.4, 6.4, 2.4) + box(6.4, 16.6, 11.2, 4.8, 2.2), pane: box(1.8, 2.8, 20.4, 7.8, 3.2),
        mark: disc(6, 6.7, 1.4), lines: line((9.8, 6.7), (17.8, 6.7)), lean: .down)


    static let waveform = GlassIconDrawing(
        back: box(1.4, 8.6, 3.6, 6.8, 1.8) + box(19, 8.6, 3.6, 6.8, 1.8),
        pane: box(5.8, 5.4, 3.6, 13.2, 1.8) + box(10.2, 2.2, 3.6, 19.6, 1.8) + box(14.6, 5.4, 3.6, 13.2, 1.8), lean: nil)

    static let lyrics = GlassIconDrawing(
        back: box(8.4, 2.4, 13.6, 11, 3.6), pane: bubble,
        lines: line((5.8, 11), (14.4, 11)) + line((5.8, 14.8), (11, 14.8)), lean: .upRight)

    static let queue = GlassIconDrawing(
        back: box(5, 2.4, 14, 8, 2.8), pane: box(2, 6, 20, 15.4, 4.2), mark: disc(6.4, 11.2, 1.2) + disc(6.4, 16.2, 1.2),
        lines: line((10, 11.2), (17.6, 11.2)) + line((10, 16.2), (15, 16.2)))

    static let play = GlassIconDrawing(
        back: box(1.8, 3.4, 20.4, 17.2, 4.6), pane: outline(1.8, (8.4, 6.6), (18, 12), (8.4, 17.4)), lean: nil)

    // MARK: Screen and camera

    static let floatingPlayer = GlassIconDrawing(
        back: box(1.8, 2.8, 19, 14.6, 4), pane: box(8.8, 10.2, 13.4, 11, 3.4), mark: outline(0.7, (13.6, 13.2), (18.2, 15.7), (13.6, 18.2)), lean: .upLeft)

    static let wallpaper = GlassIconDrawing(
        back: stand, pane: screen,
        mark: disc(6.8, 7.2, 1.4) + outline(0.8, (4.6, 13.8), (9.4, 8.8), (11.8, 11.2), (14.6, 7.6), (19.4, 13.8)), lean: .down)

    static let screenSaver = GlassIconDrawing(back: stand, pane: screen, mark: star(12, 9.8, 4.4), lean: .down)
    static let displayOff = GlassIconDrawing(
        back: stand, pane: screen, lines: line((12, 5.6), (12, 9)) + ring(12, 9.9, 3.2, from: -45, to: 225), lean: .down)
    static let plainDisplay = GlassIconDrawing(back: stand, pane: screen, lines: line((5.4, 6.8), (8.4, 6.8)), lean: .down)

    static let laptop = GlassIconDrawing(
        back: box(0.8, 16, 22.4, 4.4, 2.2), pane: box(3.2, 3.6, 17.6, 13.6, 3.4), lines: line((6.8, 7.2), (9.8, 7.2)), lean: .down)

    static let screenLock = GlassIconDrawing(
        back: box(1.8, 2.8, 19, 14.6, 4) , pane: box(9.4, 13, 12.8, 9, 3), mark: disc(15.8, 17.5, 1.3),
        lines: Path { $0.addArc(center: CGPoint(x: 15.8, y: 11), radius: 2.7, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false) } + line((13.1, 11), (13.1, 12.6)) + line((18.5, 11), (18.5, 12.6)), lean: .upLeft)

    static let recorder = GlassIconDrawing(
        back: outline(1.8, (14, 11.2), (22.4, 6.2), (22.4, 17.8), (14, 12.8)), pane: box(1.6, 5, 15.6, 14, 4.2), mark: disc(9.4, 12, 3), lean: .right)
    static let recorderStop = GlassIconDrawing(
        back: outline(1.8, (14, 11.2), (22.4, 6.2), (22.4, 17.8), (14, 12.8)), pane: box(1.6, 5, 15.6, 14, 4.2), mark: box(6.7, 9.3, 5.4, 5.4, 1.4), lean: .right)

    static let webcam = GlassIconDrawing(
        back: box(5, 15.8, 14, 5.8, 2.8), pane: disc(12, 10.4, 8.4), mark: disc(12, 10.4, 3.4), lean: .down)

    static let recentCaptures = GlassIconDrawing(
        back: box(6.8, 2.2, 10.4, 6, 2.2) + box(4.4, 4.8, 15.2, 7, 2.6), pane: box(2, 8, 20, 13.2, 4), mark: disc(12, 14.6, 1.9),
        lines: line((5.6, 12.8), (5.6, 11.4), (7.2, 11.4)) + line((18.4, 12.8), (18.4, 11.4), (16.8, 11.4))
            + line((5.6, 16.4), (5.6, 17.8), (7.2, 17.8)) + line((18.4, 16.4), (18.4, 17.8), (16.8, 17.8)))

    static let watcher = lens(over: box(1.8, 2.8, 18.4, 14.2, 4), line((5.4, 6.6), (8.4, 6.6)))
    static let magnify = lens(over: Path(), line((10.4, 7), (10.4, 13.8)) + line((7, 10.4), (13.8, 10.4)))
    static let search = lens(over: Path(), Path())


    static let extraBrightness = GlassIconDrawing(
        back: rays(center: CGPoint(x: 12, y: 12), from: 8.8, to: 10.2).strokedPath(StrokeStyle(lineWidth: 2.6, lineCap: .round)),
        pane: disc(12, 12, 5.6), lean: nil)

    /// Night in front of day.
    static let darkMode = GlassIconDrawing(
        back: disc(15.6, 8.2, 5.2) , pane: disc(10.6, 13.2, 8.8).subtracting(disc(15, 8.8, 6.9)), lean: .upRight)

    static let sleep = GlassIconDrawing(
        back: box(1.8, 3, 20.4, 18, 5), pane: disc(10.6, 13, 6.4).subtracting(disc(13.6, 10, 5)),
        lines: line((14.4, 6.6), (18, 6.6), (14.4, 10.6), (18, 10.6)), lean: nil)

    static let eyedropper = GlassIconDrawing(
        back: bar(6.4, (15.6, 8.4), (18.6, 5.4)), pane: bar(4.6, (5.6, 18.4), (13.4, 10.6)), lines: line((11, 7), (17, 13)), lean: .upRight)

    static let bubbles = GlassIconDrawing(
        back: disc(16.8, 7.2, 4.8), pane: disc(9.4, 14, 7.4), mark: star(19.4, 18.2, 3.2),
        lines: ring(9.4, 14, 4.4, from: 185, to: 255), lean: .upRight)

    // MARK: Time and notices

    static let timer = GlassIconDrawing(
        back: box(9, 1.2, 6, 5.4, 1.8) + bar(2.6, (18.2, 6.2), (19.8, 4.6)), pane: disc(12, 13.4, 8.6), mark: disc(12, 13.4, 1.3),
        lines: line((12, 13.4), (15.2, 9.6)))

    static let clock = GlassIconDrawing(
        back: bar(3.4, (6.8, 17), (4.6, 20.4)) + bar(3.4, (17.2, 17), (19.4, 20.4)), pane: disc(12, 11, 9),
        lines: line((12, 6), (12, 11.4), (15.6, 13.4)), lean: .down)

    static let forever = GlassIconDrawing(
        back: ringed(16.4, 12, 4.4), pane: ringed(7.6, 12, 4.4), lean: .right)

    static let calendar = GlassIconDrawing(
        back: box(2.2, 3.6, 19.6, 11, 4) + box(6, 1.4, 2.8, 5, 1.4) + box(15.2, 1.4, 2.8, 5, 1.4), pane: box(2.2, 8, 19.6, 13.6, 4),
        mark: disc(7, 12.6, 1.25) + disc(12, 12.6, 1.25) + disc(17, 12.6, 1.25) + disc(7, 17, 1.25) + disc(12, 17, 1.25))


    static let lightbulb = GlassIconDrawing(
        back: box(8.4, 15, 7.2, 7, 2.6), pane: disc(12, 9.4, 7.6), lines: line((9.6, 9), (12, 11.4), (14.4, 9)) + line((12, 11.4), (12, 14.4)), lean: .down)

    static let ladybug = GlassIconDrawing(
        back: disc(12, 5.8, 3.8) + bar(2, (3.4, 9), (6, 11)) + bar(2, (20.6, 9), (18, 11)) + bar(2, (3, 17.6), (6, 16)) + bar(2, (21, 17.6), (18, 16)),
        pane: disc(12, 14, 7.6), mark: disc(8.8, 13, 1.2) + disc(15.2, 13, 1.2) + disc(9.6, 17.2, 1.1) + disc(14.4, 17.2, 1.1), lines: line((12, 8.6), (12, 19.4)))

    static let question = GlassIconDrawing(
        back: box(8.4, 2.4, 13.6, 11, 3.6), pane: bubble,
        mark: disc(10, 17, 1.1), lines: Path { $0.addArc(center: CGPoint(x: 10, y: 10.8), radius: 2.1, startAngle: .degrees(190), endAngle: .degrees(60), clockwise: false) } + line((10.6, 12.9), (10, 14.2)), lean: .upRight)

    // MARK: Apps

    static let appRemove = appBadge(line((13.4, 15.8), (19, 15.8)))
    static let appInstall = appBadge(line((13.4, 15.8), (19, 15.8)) + line((16.2, 13), (16.2, 18.6)))
    static let appUpdate = appBadge(line((13.4, 15.9), (15.4, 17.9), (19, 13.9)))
    static let appQuit = appBadge(cross(16.2, 15.8, 2.2))
    static let app = GlassIconDrawing(back: box(6.4, 2.2, 15.4, 15.4, 4.8), pane: box(2.2, 6.4, 15.4, 15.4, 4.8), lean: .upRight)

    static let package = GlassIconDrawing(
        back: outline(2, (5.6, 2.6), (18.4, 2.6), (22, 12), (2, 12)), pane: box(2, 8, 20, 13.6, 3.6), lines: line((9.4, 12.4), (14.6, 12.4)))

    static let terminal = GlassIconDrawing(
        back: box(1.8, 3, 20.4, 12, 4), pane: box(1.8, 7, 20.4, 14.2, 4),
        lines: line((5.8, 11), (8.8, 14), (5.8, 17)) + line((11.4, 17), (15, 17)))

    static let tools = GlassIconDrawing(
        back: line((7.8, 9), (7.8, 4.2), (16.2, 4.2), (16.2, 9)).strokedPath(StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)),
        pane: box(1.8, 7.4, 20.4, 13.8, 4), mark: box(10, 11.6, 4, 4, 1.2), lines: line((5, 13.6), (7.6, 13.6)) + line((16.4, 13.6), (19, 13.6)))

    static let actions = GlassIconDrawing(
        back: bar(3.8, (12.2, 11.8), (4.4, 19.6)), pane: star(14.8, 9.2, 7.6), mark: star(20, 18.6, 2.8) , lean: .downLeft)

    static let deviceControls = GlassIconDrawing(
        back: box(1.8, 4.2, 20.4, 3, 1.5) + box(1.8, 10.5, 20.4, 3, 1.5) + box(1.8, 16.8, 20.4, 3, 1.5),
        pane: disc(8, 5.7, 3.1) + disc(16.2, 12, 3.1) + disc(9.4, 18.3, 3.1), lean: nil)


    static let home = GlassIconDrawing(
        back: outline(1.8, (12, 1.6), (23, 12.4), (1, 12.4)), pane: box(4.4, 9.4, 15.2, 12.2, 3.4), mark: box(10, 14.4, 4, 7.2, 1.4))

    static let refresh = restartKey
    static let logOut = GlassIconDrawing(
        back: box(9.4, 2.4, 12.4, 19.2, 3.8), pane: arrow(from: (16.2, 12), to: (2.8, 12)), lean: .right)

    static let add = GlassIconDrawing(
        back: box(2, 13.4, 20, 8.4, 3.6), pane: disc(12, 10.4, 8.2), lines: line((12, 6.6), (12, 14.2)) + line((8.2, 10.4), (15.8, 10.4)), lean: .down)
    static let filter = GlassIconDrawing(
        back: disc(12, 12, 10.6), pane: bar(3, (5.8, 7.6), (18.2, 7.6)) + bar(3, (8, 12.4), (16, 12.4)) + bar(3, (10.6, 17.2), (13.4, 17.2)), lean: nil)
    static let openWindow = GlassIconDrawing(
        back: box(1.8, 6.4, 15.8, 15.8, 4.4), pane: arrow(from: (10.4, 13.6), to: (20.4, 3.6)), lean: .downLeft)
    static let compose = GlassIconDrawing(
        back: box(1.8, 5.4, 16.6, 16.6, 4.4), pane: bar(4.6, (19.6, 4.4), (10.4, 13.6)), lean: .downLeft)
    static let more = GlassIconDrawing(
        back: box(5, 2.8, 14, 9, 3.2), pane: box(2, 6.6, 20, 13.8, 4.2), mark: disc(7.4, 13.5, 1.4) + disc(12, 13.5, 1.4) + disc(16.6, 13.5, 1.4))

    // MARK: This Mac

    static let graphics = GlassIconDrawing(
        back: box(5.4, 14.4, 11, 6.4, 1.8), pane: box(1.8, 4, 20.4, 13, 3.6), mark: disc(8.6, 10.5, 1.2),
        lines: disc(8.6, 10.5, 3.6) + line((15.6, 7.8), (15.6, 13.2)) + line((18.8, 7.8), (18.8, 13.2)), lean: .down)

    static let memory = GlassIconDrawing(
        back: [3.4, 7.15, 10.9, 14.65, 18.4].reduce(into: Path()) { $0.addPath(box($1, 13, 2.2, 7, 1)) }, pane: box(1.6, 4.8, 20.8, 11.4, 3.2),
        mark: box(5, 8.2, 3.4, 4.6, 1) + box(10.3, 8.2, 3.4, 4.6, 1) + box(15.6, 8.2, 3.4, 4.6, 1), lean: .down)

    static let network = GlassIconDrawing(
        back: bar(2.6, (12, 6), (5.6, 17.6)) + bar(2.6, (12, 6), (18.4, 17.6)) + bar(2.6, (5.6, 17.6), (18.4, 17.6)),
        pane: disc(12, 5.6, 4) + disc(5.6, 17.8, 4) + disc(18.4, 17.8, 4), lean: nil)

    /// A globe on its foot.
    static let globe = GlassIconDrawing(
        back: box(6.4, 19, 11.2, 3.4, 1.7) + box(10.6, 16.6, 2.8, 4, 0.8), pane: disc(12, 9.8, 8.4),
        lines: Path(ellipseIn: CGRect(x: 8.8, y: 2.3, width: 6.4, height: 15)) + line((4.6, 9.8), (19.4, 9.8)), lean: .down)

    static let plug = GlassIconDrawing(
        back: box(7.6, 1.6, 2.8, 8, 1.3) + box(13.6, 1.6, 2.8, 8, 1.3), pane: box(4.8, 7, 14.4, 10, 3.6), lines: line((12, 17.6), (12, 22)))

    static let fan = GlassIconDrawing(
        back: [0.0, 120, 240].reduce(into: Path()) { $0.addPath(blade(turned: $1)) }, pane: disc(12, 12, 3.8), mark: disc(12, 12, 1.2), lean: nil)

    static let battery = batteryAt(12.6)
    static let batteryLow = batteryAt(4.6)

    static let thermometer = GlassIconDrawing(
        back: box(8.4, 1.6, 7.2, 16, 3.6), pane: disc(12, 17, 5.4), mark: disc(12, 17, 2.2), lines: line((12, 8), (12, 17)))

    static let bluetooth = GlassIconDrawing(
        back: bar(2.4, (3.4, 8.4), (3.4, 15.6)) + bar(2.4, (20.6, 8.4), (20.6, 15.6)), pane: box(6, 1.6, 12, 20.8, 6),
        lines: line((8.9, 8.8), (15, 15.2), (12, 18.2), (12, 5.8), (15, 8.8), (8.9, 15.2)), lean: nil)

    static let location = GlassIconDrawing(
        back: box(2.4, 14.6, 19.2, 7, 3.4), pane: disc(12, 8.6, 6.9) + outline(1, (5.8, 11.4), (18.2, 11.4), (12, 20.4)), mark: disc(12, 8.6, 2.4), lean: .down)

    static let accessibility = GlassIconDrawing(
        back: disc(12, 12, 10.2), pane: disc(12, 12, 7.9) , mark: disc(12, 7.7, 1.4),
        lines: line((7.8, 10.6), (12, 11.2), (16.2, 10.6)) + line((9.8, 17), (12, 12.6), (14.2, 17)), lean: nil)

    // MARK: Things to clean, cards to show

    static let document = GlassIconDrawing(
        back: box(8, 2.4, 13.4, 15.4, 3.6), pane: box(2.6, 6, 14, 15.6, 3.8),
        lines: line((6.4, 11), (12.8, 11)) + line((6.4, 14.4), (12.8, 14.4)) + line((6.4, 17.8), (9.8, 17.8)), lean: .upRight)

    static let addDocument = GlassIconDrawing(
        back: box(2.6, 2, 13.4, 17, 3.6), pane: badge, lines: line((13.4, 15.8), (19, 15.8)) + line((16.2, 13), (16.2, 18.6)), lean: .upLeft)

    static let hammer = GlassIconDrawing(
        back: bar(3.8, (12.4, 11.6), (4.6, 19.4)), pane: outline(1.6, (8.2, 6.2), (12.6, 1.8), (22.2, 11.4), (17.8, 15.8)), lean: .downLeft)

    static let puzzle = GlassIconDrawing(
        back: box(10, 2, 12, 12, 2.6),
        pane: (box(2, 9.2, 12.8, 12.8, 2.4) + disc(8.4, 8, 2.9) + disc(16, 15.6, 2.9)).subtracting(disc(2.6, 15.6, 2.4)), lean: .upRight)

    /// A phone in front of a tablet.
    static let phone = GlassIconDrawing(
        back: box(7.6, 1.8, 14.6, 18.4, 3), pane: box(1.8, 6, 10.8, 16.4, 3), lines: line((6, 9.2), (8.4, 9.2)), lean: .right)

    static let coins = GlassIconDrawing(
        back: disc(15.8, 8.4, 6.4), pane: disc(9.6, 14, 7.8),
        lines: line((12.2, 11.6), (10.9, 10.7), (8.4, 10.7), (7.3, 12.2), (8.4, 13.7), (10.8, 14.3), (11.9, 15.8), (10.8, 17.3), (8.3, 17.3), (7, 16.4))
            + line((9.6, 9), (9.6, 19)), lean: .upRight)

    static let chart = GlassIconDrawing(
        back: box(2, 12.4, 5.6, 9.2, 1.9) + box(16.4, 7.6, 5.6, 14, 1.9), pane: box(9.2, 2.4, 5.6, 19.2, 1.9), lean: nil)

    static let film = GlassIconDrawing(
        back: box(1.8, 3.4, 20.4, 17.2, 3.8), pane: box(6.6, 5.4, 10.8, 13.2, 2.4), mark: outline(0.7, (10.2, 9), (15, 12), (10.2, 15)),
        lines: line((4.2, 8.4), (4.2, 8.41)) + line((4.2, 12), (4.2, 12.01)) + line((4.2, 15.6), (4.2, 15.61))
            + line((19.8, 8.4), (19.8, 8.41)) + line((19.8, 12), (19.8, 12.01)) + line((19.8, 15.6), (19.8, 15.61)), lean: nil)

    static let annotate = GlassIconDrawing(
        back: box(1.8, 5.4, 16, 16, 4.2), pane: bar(4.8, (19.4, 4.6), (9.6, 14.4)), lines: line((5.4, 17.8), (9, 17.8)), lean: .downLeft)

    static let hidden = GlassIconDrawing(
        back: box(1.8, 2.8, 20.4, 18, 4.2), pane: box(4.6, 9, 14.8, 9.4, 3), lines: line((8.4, 13.8), (15.6, 13.8)) + line((5.2, 5.9), (7.4, 5.9)), lean: nil)

    static let cycle = GlassIconDrawing(
        back: box(1.6, 3, 9, 12, 2.6) + box(13.4, 9, 9, 12, 2.6), pane: box(5.4, 5.2, 13.2, 13.6, 3.4),
        lines: ring(12, 12, 3, from: -60, to: 210) + line((15.4, 7.6), (14.4, 9.6), (12.2, 9)), lean: nil)

    /// The menu bar's readings: charge, network and sound.
    static let status = GlassIconDrawing(
        back: box(1.8, 9, 20.4, 12, 4), pane: box(1.8, 3, 20.4, 9.4, 3.8),
        mark: box(5, 6, 5, 3.4, 1.1) + disc(14.2, 7.7, 1.3) + disc(18.2, 7.7, 1.3), lean: .down)

    static let people = GlassIconDrawing(
        back: disc(16.6, 7, 3.6) + box(10.8, 12.2, 11.6, 7.8, 3.8), pane: disc(8.8, 8.6, 4.2) + box(1.8, 14.4, 14, 7.8, 3.9), lean: .right)

    static let nextTrack = GlassIconDrawing(
        back: outline(1.6, (11.4, 5), (22.6, 12), (11.4, 19)), pane: outline(1.6, (2, 5), (13.4, 12), (2, 19)), lean: .right)
    static let previousTrack = GlassIconDrawing(
        back: outline(1.6, (12.6, 5), (12.6, 19), (1.4, 12)), pane: outline(1.6, (22, 5), (22, 19), (10.6, 12)), lean: .left)
    static let playPause = GlassIconDrawing(
        back: box(13.8, 4.6, 3.4, 14.8, 1.6) + box(18.8, 4.6, 3.4, 14.8, 1.6), pane: outline(1.8, (1.8, 4.2), (14.4, 12), (1.8, 19.8)), lean: .right)

    static let headphones = GlassIconDrawing(
        back: Path { path in
            path.move(to: CGPoint(x: 4.4, y: 14))
            path.addArc(center: CGPoint(x: 12, y: 11), radius: 7.8, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: 19.6, y: 14))
        }.strokedPath(StrokeStyle(lineWidth: 2.8, lineCap: .round)),
        pane: box(2, 11.6, 6, 9.8, 2.8) + box(16, 11.6, 6, 9.8, 2.8))


    static let wifi = GlassIconDrawing(
        back: ring(12, 19, 14.6, from: 226, to: 314).strokedPath(StrokeStyle(lineWidth: 3, lineCap: .round)),
        pane: Path { path in
            path.move(to: CGPoint(x: 12, y: 21))
            path.addArc(center: CGPoint(x: 12, y: 19), radius: 9.6, startAngle: .degrees(226), endAngle: .degrees(314), clockwise: false)
            path.closeSubpath()
        }.roundedOut(1))

    static let hourglass = GlassIconDrawing(
        back: box(4.4, 1.8, 15.2, 4, 1.8) + box(4.4, 18.2, 15.2, 4, 1.8),
        pane: outline(1.4, (6.4, 4.6), (17.6, 4.6), (13.4, 12), (17.6, 19.4), (6.4, 19.4), (10.6, 12)), lines: line((10, 16.8), (14, 16.8)), lean: nil)

    // MARK: Window places

    /// The screen, and the part of it a window goes to.
    static func placed(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> GlassIconDrawing {
        let area = CGRect(x: 4, y: 5.4, width: 16, height: 8.8)
        return GlassIconDrawing(
            back: stand, pane: screen,
            mark: box(area.minX + x * area.width, area.minY + y * area.height, width * area.width, height * area.height, 1.3), lean: .down)
    }

    static let otherDisplayLeft = GlassIconDrawing(
        back: box(13, 5, 9.4, 14, 3), pane: box(1.6, 3.4, 13, 17.2, 3.6), lines: line((11, 12), (5.4, 12)) + line((7.8, 9.4), (5.2, 12), (7.8, 14.6)), lean: .right)
    static let otherDisplayRight = GlassIconDrawing(
        back: box(1.6, 5, 9.4, 14, 3), pane: box(9.4, 3.4, 13, 17.2, 3.6), lines: line((13, 12), (18.6, 12)) + line((16.2, 9.4), (18.8, 12), (16.2, 14.6)), lean: .left)
    static let restoreWindow = GlassIconDrawing(
        back: stand, pane: screen,
        lines: line((8, 8.4), (14, 8.4)) + ring(14, 10.4, 2, from: -90, to: 90) + line((14, 12.4), (11.4, 12.4)) + line((9.8, 6.5), (7.9, 8.4), (9.8, 10.3)), lean: .down)
}
