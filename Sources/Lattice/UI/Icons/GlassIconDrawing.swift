// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// One icon on a 24-point grid.
struct GlassIconDrawing {
    static let grid: CGFloat = 24

    /// The back layer, a part of the thing itself or nothing, the pane before it,
    /// and what the pane carries.
    let back: Path
    let pane: Path
    let mark: Path
    let lines: Path
    /// Lies over all of it with a clear ring around it: the slash of what is
    /// off, a badge.
    let front: Path
    /// How much of its full width that ring has, from 0 to 1, as it comes in.
    let ring: CGFloat
    /// Which way the back layer slips out from behind the pane; nil where it
    /// shows on every side, and grows instead.
    let lean: CGSize?

    init(back: Path, pane: Path, mark: Path = Path(), lines: Path = Path(), front: Path = Path(), ring: CGFloat = 1, lean: CGSize? = .up) {
        // One outline each: pieces that overlap would show their edges through the glass.
        self.back = Path(back.cgPath.normalized(using: .winding))
        self.pane = Path(pane.cgPath.normalized(using: .winding))
        self.mark = mark
        self.lines = lines
        self.front = front
        self.ring = ring
        self.lean = lean
    }

    static func named(_ symbol: String) -> GlassIconDrawing? { GlassIconForm(symbol)?.drawing }

    static let all: [String: GlassIconDrawing] = [
        // Pages
        "macbook": island, "music.note": music, "chevron.right.square": commandBar,
        "circle.grid.cross": radialMenu, "command": shortcuts, "dock.rectangle": dock,
        "rectangle.3.group": windowLayout, "appwindow.swipe.rectangle": windowLayout, "squareshape.split.2x2": windowLayout,
        "camera.viewfinder": capture, "camera": capture,
        "keyboard": keyboard, "computermouse": mouse, "display.2": displays, "sun.max": displays,
        "bolt.fill": stayAwake, "bolt": stayAwake, "bolt.badge.clock": stayAwake, "bolt.batteryblock.fill": power,
        "sparkles": agents, "apple.intelligence": agents, "link": links, "doc.on.clipboard": clipboard,
        "text.append": snippets, "text.badge.plus": snippets, "lattice.video.downloader": videoDownloader,
        "note.text": scratchpad, "lattice.media": media, "photo": media, "tray.full": fileCache, "tray": fileCache,
        "cpu": monitor, "lattice.app.manager": appManager, "lattice.cleaner": cleaner,
        "waveform.path.ecg": processes, "info.circle": about, "lock.shield": permissions, "lock.fill": permissions, "lock": permissions,
        // Windows
        "rectangle.on.rectangle": windows, "macwindow": window, "dock.arrow.down.rectangle": dockClick, "app.shadow": dockClick,
        "arrow.up.left.and.arrow.down.right": maximize, "arrow.down.backward.and.arrow.up.forward.rectangle": maximize,
        "xmark.rectangle": autoQuit, "shield.lefthalf.filled": quitProtection, "rectangle.split.3x1": spaces,
        "filemenu.and.selection": menus, "menubar.rectangle": menuBar, "circle.dashed.inset.filled": status, "rectangle.stack": stack,
        "square.grid.2x2": tiles, "square.grid.3x3": smallTiles, "square.grid.3x3.fill": smallTiles,
        // Pointer
        "cursorarrow.click": pointing, "pointer.arrow.click.2": pointing, "cursorarrow": pointing,
        "cursorarrow.motionlines": gliding, "pointer.arrow.motionlines": gliding, "cursorarrow.rays": pointerSpeed,
        "cursorarrow.and.square.on.square.dashed": focusFollows, "button.programmable": mouseButtons,
        "button.vertical.left.press": mouseNavigation, "arrow.left.arrow.right": mouseNavigation,
        "hand.tap": trackpadTap, "hand.draw": islandGesture, "arrow.up.arrow.down": scrollVertical,
        "arrow.triangle.swap": scrollHorizontal, "arrow.up.and.down.text.horizontal": linearScroll,
        "gauge.with.dots.needle.67percent": gauge, "powermeter": gauge, "gauge.with.needle": gauge,
        // Keyboard and text
        "capslock": capsKey, "shift": shiftKey, "control": controlKey, "option": optionKey, "command.circle": shortcuts,
        "power": powerKey, "arrow.clockwise.circle": restartKey, "arrow.clockwise": restartKey, "arrow.counterclockwise": restartKey,
        "doc.plaintext": plainPaste, "doc.on.doc": copies,
        "doc.text.magnifyingglass": findInText, "text.viewfinder": textCapture, "doc.text.viewfinder": textCapture, "text.cursor": selection,
        "face.smiling": face, "equal.square": calculator, "number": number, "bookmark": bookmark,
        // Files
        "folder": folder, "folder.badge.person.crop": folderAccess, "internaldrive": drive, "externaldrive": drive,
        "externaldrive.fill": drive, "externaldrive.badge.person.crop": driveAccess, "externaldrive.badge.checkmark": driveSkipped,
        "eject.fill": eject, "trash": trash, "square.and.arrow.down": importing, "square.and.arrow.up": exporting,
        "arrow.down.circle": download, "doc.badge.gearshape": settingsFile, "archivebox": archive,
        // Sound
        "hifispeaker": speakers, "list.number": priority, "line.horizontal.2.decrease.circle": priority,
        "waveform": waveform, "quote.bubble": lyrics, "list.bullet": queue, "play.fill": play,
        "headphones": headphones, "wave.3.right": sound,
        "forward.fill": nextTrack, "backward.fill": previousTrack, "playpause.fill": playPause,
        // Screen
        "pip.exit": floatingPlayer, "photo.tv": wallpaper,
        "sparkles.tv": screenSaver, "power.circle": displayOff, "display": plainDisplay, "laptopcomputer": laptop,
        "lock.display": screenLock, "record.circle": recorder, "video": recorder, "stop.circle": recorderStop,
        "rectangle.dashed.badge.record": recorder, "person.crop.square.badge.camera": webcam, "video.fill": webcam,
        "photo.stack": recentCaptures, "photo.badge.magnifyingglass": watcher, "plus.magnifyingglass": magnify,
        "magnifyingglass": search, "sun.max.fill": extraBrightness, "moon.fill": darkMode,
        "moon.zzz": sleep, "eyedropper": eyedropper, "bubbles.and.sparkles": bubbles,
        // Time and notices
        "timer": timer, "clock": clock, "clock.arrow.2.circlepath": clock, "clock.arrow.circlepath": clock, "hourglass": hourglass, "infinity": forever, "calendar": calendar,
        "lightbulb": lightbulb, "ladybug": ladybug, "questionmark.bubble": question,
        // Apps
        "externaldrive.badge.minus": appRemove, "externaldrive.badge.plus": appInstall, "app.badge.checkmark": appUpdate,
        "app.badge": appInstall, "xmark.circle": appQuit, "app": app, "app.fill": app, "app.dashed": app, "square.dashed": app,
        "shippingbox": package, "terminal": terminal, "wrench.and.screwdriver": tools, "wand.and.rays": actions,
        "slider.horizontal.3": deviceControls, "house": home,
        "rectangle.portrait.and.arrow.right": logOut, "ellipsis.circle": more, "plus.circle": add,
        "line.3.horizontal.decrease.circle": filter, "line.3.horizontal.decrease.circle.fill": filter,
        "arrow.up.forward.app": openWindow, "square.and.pencil": compose,
        "doc.text": document, "doc.badge.plus": addDocument, "folder.badge.plus": folder, "photo.on.rectangle.angled": media,
        "hammer": hammer, "puzzlepiece": puzzle, "iphone": phone, "person.2": people, "dollarsign.circle": coins, "chart.bar.xaxis": chart,
        "gauge.with.dots.needle.33percent": gauge, "arrow.counterclockwise.circle": restartKey, "film": film,
        "pencil.and.outline": annotate, "wand.and.stars": actions, "arrow.triangle.2.circlepath": cycle,
        // This Mac
        "rectangle.connected.to.line.below": graphics, "memorychip": memory, "network": network, "globe": globe,
        "cable.connector": plug, "powerplug.fill": plug, "fanblades": fan, "fanblades.fill": fan,
        "battery.100": battery, "battery.100.bolt": battery, "battery.75percent": battery, "battery.75": battery,
        "battery.25percent": batteryLow, "thermometer.medium": thermometer, "thermometer.high": thermometer,
        "dot.radiowaves.left.and.right": bluetooth, "location": location, "accessibility": accessibility,
        // Window places
        "rectangle.lefthalf.inset.filled": placed(0, 0, 0.5, 1), "rectangle.righthalf.inset.filled": placed(0.5, 0, 0.5, 1),
        "rectangle.leftthird.inset.filled": placed(0, 0, 0.36, 1), "rectangle.rightthird.inset.filled": placed(0.64, 0, 0.36, 1),
        "rectangle.tophalf.filled": placed(0, 0, 1, 0.5), "rectangle.bottomhalf.filled": placed(0, 0.5, 1, 0.5),
        "rectangle.center.inset.filled": placed(0.25, 0, 0.5, 1), "rectangle.portrait.center.inset.filled": placed(0, 0.25, 1, 0.5),
        "rectangle.leadinghalf.filled": placed(0, 0, 0.66, 1), "rectangle.trailinghalf.filled": placed(0.34, 0, 0.66, 1),
        "rectangle.portrait.leftthird.inset.filled": placed(0, 0, 0.3, 1), "rectangle.portrait.lefthalf.inset.filled": placed(0.2, 0, 0.3, 1),
        "rectangle.portrait.righthalf.inset.filled": placed(0.5, 0, 0.3, 1), "rectangle.portrait.rightthird.inset.filled": placed(0.7, 0, 0.3, 1),
        "rectangle.portrait.topthird.inset.filled": placed(0, 0, 1, 0.36), "rectangle.portrait.bottomthird.inset.filled": placed(0, 0.64, 1, 0.36),
        "rectangle.portrait.tophalf.inset.filled": placed(0, 0, 1, 0.66), "rectangle.portrait.bottomhalf.inset.filled": placed(0, 0.34, 1, 0.66),
        "rectangle.topthird.inset.filled": placed(0, 0, 1, 0.3), "rectangle.tophalf.inset.filled": placed(0, 0.2, 1, 0.3),
        "rectangle.bottomhalf.inset.filled": placed(0, 0.5, 1, 0.3), "rectangle.bottomthird.inset.filled": placed(0, 0.7, 1, 0.3),
        "rectangle.inset.topleft.filled": placed(0, 0, 0.5, 0.5), "rectangle.inset.topright.filled": placed(0.5, 0, 0.5, 0.5),
        "rectangle.inset.bottomleft.filled": placed(0, 0.5, 0.5, 0.5), "rectangle.inset.bottomright.filled": placed(0.5, 0.5, 0.5, 0.5),
        "arrow.up.left": placed(0, 0, 0.36, 0.5), "arrow.up": placed(0.32, 0, 0.36, 0.5), "arrow.up.right": placed(0.64, 0, 0.36, 0.5),
        "arrow.down.left": placed(0, 0.5, 0.36, 0.5), "arrow.down": placed(0.32, 0.5, 0.36, 0.5), "arrow.down.right": placed(0.64, 0.5, 0.36, 0.5),
        "rectangle.fill": placed(0, 0, 1, 1), "scope": placed(0.22, 0.22, 0.56, 0.56),
        "arrow.left.to.line": otherDisplayLeft, "arrow.right.to.line": otherDisplayRight, "arrow.uturn.backward": restoreWindow,
    ]
}

extension CGSize {
    static let up = CGSize(width: 0, height: -1), down = CGSize(width: 0, height: 1)
    static let left = CGSize(width: -1, height: 0), right = CGSize(width: 1, height: 0)
    static let upLeft = CGSize(width: -0.7, height: -0.7), upRight = CGSize(width: 0.7, height: -0.7)
    static let downLeft = CGSize(width: -0.7, height: 0.7), downRight = CGSize(width: 0.7, height: 0.7)
}
