// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

enum MusicPlayerTests {
    static func run(_ suite: TestSuite) {
        layout(suite)
        place(suite)
        dragging(suite)
        lockScreen(suite)
        morph(suite)
        spring(suite)
        preferences(suite)
        showing(suite)
        strings(suite)
        search(suite)
        lyrics(suite)
        favorite(suite)
        folders(suite)
        page(suite)
        playlists(suite)
    }

    private static let positions = stride(from: -0.25, through: 2.25, by: 0.01).map { $0 }

    private static func layout(_ suite: TestSuite) {
        suite.expect(FloatingPlayerLayout.size(at: 0) == FloatingPlayerLayout.mini
                     && FloatingPlayerLayout.size(at: 1) == FloatingPlayerLayout.player
                     && FloatingPlayerLayout.size(at: 2) == FloatingPlayerLayout.expanded, "each form rests at its own size")
        var smooth = true, inside = true, ordered = true
        for (a, b) in zip(positions, positions.dropFirst()) {
            let x = FloatingPlayerLayout(progress: a), y = FloatingPlayerLayout(progress: b)
            for tall in [true, false] {
                let p = x.coverFrame(tall: tall), q = y.coverFrame(tall: tall)
                smooth = smooth && [p.minX - q.minX, p.minY - q.minY, p.width - q.width, p.height - q.height].allSatisfy { abs($0) < 14 }
                inside = inside && p.minX >= -0.01 && p.minY >= -0.01 && p.maxX <= x.size.width + 0.01 && p.maxY <= x.size.height + 0.01
            }
            smooth = smooth && abs(x.cornerRadius - y.cornerRadius) < 1 && abs(x.compactOpacity - y.compactOpacity) < 0.07
                && abs(x.bottomFade - y.bottomFade) < 8 && abs(x.haloOpacity - y.haloOpacity) < 0.12 && abs(x.coverEdges(tall: true).trailing - y.coverEdges(tall: true).trailing) < 12 && abs(x.coverRadius - y.coverRadius) < 1.6
                && abs(x.expandedOpacity - y.expandedOpacity) < 0.05 && abs(x.ambientOpacity - y.ambientOpacity) < 0.05
            ordered = ordered && y.size.height >= x.size.height
        }
        suite.expect(FloatingPlayerLayout(progress: 1.4).coverFrame(tall: false).width > FloatingPlayerLayout(progress: 1.4).size.width * 0.6, "the cover leads the way up")
        for progress in stride(from: 1.2, through: 1.99, by: 0.01) {
            let layout = FloatingPlayerLayout(progress: progress), frame = layout.coverFrame(tall: false), edges = layout.coverEdges(tall: false)
            let room = layout.size.width - frame.maxX
            suite.expect(edges.strength == 1 && edges.trailing >= min(frame.width * 0.36, room * 3) && edges.leading >= min(frame.width * 0.36, frame.minX * 3),
                         "an edge short of the surface's is never a line at \(progress)")
        }
        suite.expect([0.0, 1, 2, 2.1].allSatisfy { FloatingPlayerLayout(progress: $0).bottomFade == 0 }
                     && [0.5, 1.5, 1.85].allSatisfy { FloatingPlayerLayout(progress: $0).bottomFade > 40 }, "contents without room fade, and a form at rest shows its own whole")
        suite.expect(FloatingPlayerLayout(progress: 2).coverEdges(tall: false) == .init(leading: 0, trailing: 0, top: 0, strength: 1), "a cover that has arrived keeps its edges")
        suite.expect(smooth, "no part jumps between two neighbouring points of the way")
        suite.expect(inside, "the cover never leaves the player")
        suite.expect(ordered, "the player only grows on the way up")
        for progress in [0.0, 1.0] {
            let layout = FloatingPlayerLayout(progress: progress)
            suite.expect(layout.expandedOpacity == 0 && layout.ambientOpacity == 0 && layout.compactOpacity == 1,
                         "a compact form shows none of the tall one at \(progress)")
            suite.expect(layout.compactTitleFrame.maxX < layout.compactBarsCenter.x - 13
                         && layout.compactTitleFrame.minX >= layout.coverFrame(tall: false).maxX + 8, "the title stands clear of cover and bars at \(progress)")
        }
        suite.expect(FloatingPlayerLayout(progress: 0).playerControlsOpacity == 0
                     && FloatingPlayerLayout(progress: 1).playerControlsOpacity == 1, "the buttons belong to the middle form")
        let tall = FloatingPlayerLayout(progress: 2)
        suite.expect(tall.compactOpacity == 0 && tall.expandedOpacity == 1 && tall.expandedOffset == 0, "the tall form stands alone")
        let rows = [tall.expandedTitleFrame, tall.expandedTimelineFrame, tall.expandedTransportFrame, tall.expandedVolumeFrame, tall.expandedFooterFrame]
        suite.expect(zip(rows, rows.dropFirst()).allSatisfy { $0.maxY <= $1.minY } && rows.last!.maxY <= tall.size.height - 8,
                     "the tall form's rows never touch")
        let list = FloatingPlayerLayout(progress: 2, panel: 1)
        suite.expect(list.coverFrame(tall: true) == FloatingPlayerLayout.panelCover
                     && list.panelFrame.minY >= list.expandedTitleFrame.maxY && list.panelFrame.maxY <= list.expandedTimelineFrame.minY,
                     "a list opens between its header and the controls")
        suite.expect(FloatingPlayerLayout(progress: .nan, panel: .infinity).size == FloatingPlayerLayout.player, "a broken reading rests")
    }

    private static func lockScreen(_ suite: TestSuite) {
        for size in [CGSize(width: 1280, height: 800), CGSize(width: 1512, height: 982), CGSize(width: 1728, height: 1117),
                     CGSize(width: 2560, height: 1440), CGSize(width: 3440, height: 1440)] {
            let screen = CGRect(origin: .zero, size: size)
            for open in [false, true] {
                let layout = LockScreenPlayerLayout(size: size, open: open)
                suite.expect(screen.contains(layout.column) && screen.contains(layout.clock) && screen.contains(layout.list)
                             && layout.footer + 22 < size.height, "every part stands on a \(size) display")
                // The title, times, buttons and volume together.
                suite.expect(layout.column.minY + 248 * layout.unit < layout.footer - 22, "the controls end above the bottom row on \(size)")
                suite.expect(layout.clock.minY > 38 && layout.clock.maxY < layout.activities + 16 || open, "the clock clears the camera and the activities on \(size)")
            }
            let open = LockScreenPlayerLayout(size: size, open: true)
            suite.expect(open.column.maxX < open.list.minX && open.list.maxY < open.footer - 22 && open.clock.maxY <= open.list.minY,
                         "the list has its side to itself on \(size)")
            suite.expect(LockScreenPlayerLayout.fadeEnd * size.width <= open.list.minX, "and no cover under it")
            suite.expect(LockScreenPlayerLayout.overscan(width: size.width) + open.shift > size.width * 0.01, "moved aside, the picture still reaches past the display")
            suite.expect(LockScreenPlayerLayout(size: size, open: false).shift == 0, "alone, the cover is in the middle")
            for aspect in [1, 0.75, 1.78] {
                let cover = LockScreenPlayerLayout.cover(in: size, aspect: aspect)
                suite.expect(cover.height == size.height && abs(cover.midX - size.width / 2) < 0.001
                             && abs(cover.width / cover.height - aspect) < 0.001, "a cover is as tall as the display and in its middle")
            }
        }
    }

    private static func place(_ suite: TestSuite) {
        let visible = CGRect(x: 0, y: 60, width: 1440, height: 800)
        let home = CGPoint(x: 700, y: 200)
        let mini = FloatingPlayerLayout.screenFrame(at: 0, home: home, visible: visible)
        suite.expect(mini.midX == 700 && mini.maxY == 200, "the player hangs from its place")
        let expanded = FloatingPlayerLayout.screenFrame(at: 2, home: home, visible: visible)
        suite.expect(expanded.minY == visible.minY + 8 && expanded.height == FloatingPlayerLayout.expanded.height, "one too low slides up as it grows")
        suite.expect(FloatingPlayerLayout.screenFrame(at: 0, home: home, visible: visible) == mini, "and comes back as it shrinks")
        var contained = true
        for x in stride(from: -200.0, through: 1700, by: 95) {
            for y in stride(from: -200.0, through: 1200, by: 70) {
                for progress in [0.0, 0.5, 1, 1.5, 2] {
                    contained = contained && visible.contains(FloatingPlayerLayout.screenFrame(at: progress, home: CGPoint(x: x, y: y), visible: visible))
                }
            }
        }
        suite.expect(contained, "wherever it is dropped, it rests on the screen at every size")
        let short = CGRect(x: 0, y: 0, width: 1000, height: 400)
        suite.expect(FloatingPlayerLayout.screenFrame(at: 2, home: home, visible: short).maxY == 392, "a short screen keeps its top")
        suite.expect(FloatingPlayerLayout.place(home, at: 2, visible: visible) == home, "displays that change elsewhere move nothing")
        let moved = FloatingPlayerLayout.place(CGPoint(x: 2600, y: 1100), at: 1, visible: visible)
        let there = FloatingPlayerLayout.screenFrame(at: 1, home: moved, visible: visible)
        suite.expect(visible.contains(there) && moved == CGPoint(x: there.midX, y: there.maxY),
                     "one whose display is gone takes its place on the display left")
        var drawn = true, steady = true
        for x in stride(from: -200.0, through: 1700, by: 37) {
            for y in stride(from: -200.0, through: 1200, by: 41) {
                for size in FloatingPlayerSize.allCases {
                    let place = FloatingPlayerLayout.place(CGPoint(x: x, y: y), at: size.position, visible: visible)
                    steady = steady && FloatingPlayerLayout.place(place, at: size.position, visible: visible) == place
                    drawn = drawn && FloatingPlayerSize.allCases.allSatisfy {
                        FloatingPlayerLayout.window(around: place).contains(FloatingPlayerLayout.screenFrame(at: $0.position, home: place, visible: visible))
                    }
                }
            }
        }
        suite.expect(drawn && steady, "wherever the displays leave it, every form is drawn whole, and a place once found is kept")
    }

    private static func dragging(_ suite: TestSuite) {
        typealias Display = FloatingPlayerLayout.Display
        let main = Display(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visible: CGRect(x: 0, y: 60, width: 1440, height: 808))
        let side = Display(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080), visible: CGRect(x: 1440, y: 0, width: 1920, height: 1048))
        for size in FloatingPlayerSize.allCases {
            let form = FloatingPlayerLayout.size(at: size.position)
            var rests = true, last: CGRect?, smooth = true
            // The pointer holds the player by its middle, all over and past the screen.
            for x in stride(from: -300.0, through: 1800, by: 12) {
                for y in [-200.0, 30, 400, 880, 1100] {
                    let wanted = CGRect(x: x - form.width / 2, y: y - form.height / 2, width: form.width, height: form.height)
                    let held = FloatingPlayerLayout.held(wanted, pointer: CGPoint(x: min(1440, max(0, x)), y: min(900, max(0, y))), displays: [main])
                    let home = CGPoint(x: held.midX, y: held.maxY)
                    let resting = FloatingPlayerLayout.screenFrame(at: size.position, home: home, visible: main.visible)
                    rests = rests && abs(resting.minX - held.minX) < 0.001 && abs(resting.minY - held.minY) < 0.001
                    if y == 400 {
                        smooth = smooth && last.map { held.minX - $0.minX >= 0 && held.minX - $0.minX <= 12.001 } ?? true
                        last = held
                    }
                }
            }
            suite.expect(rests && smooth, "wherever it is let go, the player already rests there")
            var steps = true, before: CGRect?
            for x in stride(from: 900.0, through: 2200, by: 12) {
                let wanted = CGRect(x: x - form.width / 2, y: 500 - form.height / 2, width: form.width, height: form.height)
                let held = FloatingPlayerLayout.held(wanted, pointer: CGPoint(x: x, y: 500), displays: [main, side])
                steps = steps && before.map { abs(held.minX - $0.minX - 12) < 0.001 } ?? true
                before = held
            }
            suite.expect(steps, "it passes onto the next display without a stop")
        }
        let free = CGRect(x: 300, y: 300, width: 304, height: 158)
        suite.expect(FloatingPlayerLayout.held(free, pointer: CGPoint(x: 400, y: 400), displays: [main]) == free, "and away from the edges it follows the pointer")
    }

    private static func stroke(_ morph: inout FloatingPlayerMorph, dy: Double, events: Int, pause: Double = 0) {
        var time = 10.0
        morph.begin(at: time)
        for _ in 0..<events {
            time += 1.0 / 120
            morph.drag(dy, at: time)
        }
        morph.end(at: time + pause)
    }

    private static func rest(_ morph: inout FloatingPlayerMorph) {
        for _ in 0..<600 where morph.isMoving { morph.advance(1.0 / 120) }
    }

    private static func morph(_ suite: TestSuite) {
        var morph = FloatingPlayerMorph(size: .player)
        morph.begin(at: 0)
        morph.drag(-75, at: 0.1)
        suite.expect(abs(morph.progress - 1.5) < 0.0001 && !morph.isMoving, "the player stays under the fingers")
        morph.drag(75, at: 0.2)
        suite.expect(abs(morph.progress - 1) < 0.0001, "and follows them back")
        morph.end(at: 0.5)
        suite.expect(morph.target == .player, "a stroke taken back changes nothing")

        for (start, dy, events, pause, expected) in [
            (FloatingPlayerSize.mini, -4.0, 20, 0.2, FloatingPlayerSize.player), (.player, -4, 25, 0.2, .expanded),
            (.expanded, 4, 20, 0.2, .player), (.player, 4, 20, 0.2, .mini), (.mini, -3, 5, 0.2, .mini),
            (.player, -9, 3, 0, .expanded), (.mini, -6, 50, 0.2, .expanded), (.expanded, -5, 30, 0, .expanded), (.mini, 5, 30, 0, .mini),
        ] {
            var morph = FloatingPlayerMorph(size: start)
            stroke(&morph, dy: dy, events: events, pause: pause)
            suite.expect(morph.target == expected, "\(start) by \(dy) × \(events) ends \(expected)")
            rest(&morph)
            suite.expect(morph.progress == expected.position, "and comes to rest there")
        }
        // However hard the flick, the border lands once.
        for (start, dy, events) in [(FloatingPlayerSize.mini, -40.0, 2), (.player, -30, 3), (.player, 30, 3), (.expanded, 40, 3),
                                    (.mini, -25, 12), (.expanded, 25, 12)] {
            var flicked = FloatingPlayerMorph(size: start)
            stroke(&flicked, dy: dy, events: events)
            let rest = flicked.target.position, from = flicked.progress
            var past = 0.0
            for _ in 0..<600 where flicked.isMoving {
                flicked.advance(1.0 / 120)
                past = max(past, rest > from ? flicked.progress - rest : rest - flicked.progress)
            }
            suite.expect(past < 0.002 && flicked.progress == rest, "\(start) flicked by \(dy) lands without swinging past: \(past)")
        }
        var stretched = FloatingPlayerMorph(size: .expanded)
        stretched.begin(at: 0)
        for index in 0..<200 { stretched.drag(-20, at: Double(index) / 120) }
        suite.expect(stretched.progress > 2.1 && stretched.progress <= 2.22, "past its largest it gives a little and no more")
        var furthest = stretched.progress
        let released = furthest
        stretched.end(at: 200.0 / 120)
        for _ in 0..<600 where stretched.isMoving { stretched.advance(1.0 / 120); furthest = max(furthest, stretched.progress) }
        suite.expect(furthest == released && stretched.progress == 2, "let go there, it only comes back")
        suite.expect(abs(FloatingPlayerMorph.stretched(FloatingPlayerMorph.unstretched(2.1)) - 2.1) < 0.0001
                     && abs(FloatingPlayerMorph.stretched(FloatingPlayerMorph.unstretched(-0.1)) + 0.1) < 0.0001, "a stretched player is picked up where it is")

        var caught = FloatingPlayerMorph(size: .mini)
        caught.settle(.expanded, animated: true)
        for _ in 0..<12 { caught.advance(1.0 / 120) }
        let flying = caught.progress
        caught.begin(at: 1)
        suite.expect(flying > 0.05 && flying < 2 && caught.progress == flying, "fingers catch it mid-flight without a jump")

        var touched = FloatingPlayerMorph(size: .mini)
        touched.begin(at: 0)
        var taps: [Double] = []
        for index in 1...150 {
            touched.drag(-2, at: Double(index) / 120)
            if touched.reachesForm() { taps.append(touched.progress) }
        }
        suite.expect(taps.count == 2 && taps[0] < 0.35 && taps[1] > 1.45 && taps[1] < 1.65, "one stroke through every form is felt once at each")
        for index in 0..<40 {
            touched.drag(index % 2 == 0 ? 3 : -3, at: 2 + Double(index) / 120)
            if touched.reachesForm() { taps.append(touched.progress) }
        }
        touched.end(at: 3)
        rest(&touched)
        suite.expect(!touched.reachesForm() && taps.count == 2, "resting on a form it isn't felt again")
        touched.settle(.player, animated: true)
        var arrivals = 0
        for _ in 0..<200 { touched.advance(1.0 / 120); if touched.reachesForm() { arrivals += 1 } }
        suite.expect(arrivals == 1, "a click is felt once, on arrival")
        var trembling = FloatingPlayerMorph(size: .mini)
        trembling.begin(at: 0)
        trembling.drag(-41, at: 0.1)
        var trembles = trembling.reachesForm() ? 1 : 0
        for index in 0..<40 {
            trembling.drag(index % 2 == 0 ? 6 : -6, at: 0.2 + Double(index) / 120)
            if trembling.reachesForm() { trembles += 1 }
        }
        suite.expect(trembles == 1, "fingers trembling on the turning point are answered once")

        var wheel = FloatingPlayerMorph(size: .mini)
        suite.expect(wheel.wheel(-1, at: 1) && wheel.target == .player, "a notch is a form")
        suite.expect(!wheel.wheel(-1, at: 1.1) && wheel.target == .player, "a fast wheel waits")
        suite.expect(wheel.wheel(-1, at: 1.5) && !wheel.wheel(-1, at: 2) && wheel.target == .expanded, "and stops at the last")
        wheel.settle(.mini, animated: false)
        suite.expect(wheel.progress == 0 && !wheel.isMoving, "without motion it is simply there")
    }

    private static func spring(_ suite: TestSuite) {
        var fine = FloatingPlayerSpring(0), coarse = FloatingPlayerSpring(0)
        fine.target = 1
        coarse.target = 1
        for _ in 0..<24 { fine.advance(1.0 / 120) }
        for _ in 0..<3 { coarse.advance(8.0 / 120) }
        suite.expect(abs(fine.value - coarse.value) < 0.03, "dropped frames do not change where it goes")
        var peak = 0.0
        for _ in 0..<400 { fine.advance(1.0 / 120); peak = max(peak, fine.value) }
        suite.expect(fine.settled && fine.value == 1 && peak <= 1, "it settles without an overshoot")
        let glide = (0...120).map { FloatingPlayerSpring.glide(after: Double($0) / 120) }
        suite.expect(glide[0] == 1 && 1 - glide[1] < 0.02 && zip(glide, glide.dropFirst()).allSatisfy { $0 >= $1 }
                     && glide[60] < 0.01 && glide[120] == 0, "a player let go past the screen's edge glides back, gently from its start")
        fine.advance(.nan)
        suite.expect(fine.value == 1, "a broken clock moves nothing")
    }

    private static func preferences(_ suite: TestSuite) {
        let name = "io.github.sam32j.lattice.tests.music-player.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else { return suite.expect(false, "defaults open") }
        defer { defaults.removePersistentDomain(forName: name) }
        suite.expect(FloatingPlayerSupport.level(in: defaults) == .above, "it starts above other apps")
        suite.expect(FloatingPlayerSupport.shows(in: defaults) == .manual, "it never opens by itself until asked to")
        defaults.set("elsewhere", forKey: DefaultsKey.floatingPlayerLevel)
        defaults.set(9, forKey: DefaultsKey.floatingPlayerSize)
        suite.expect(FloatingPlayerSupport.level(in: defaults) == .above && FloatingPlayerSupport.size(in: defaults) == .player, "unknown values rest")
        defaults.set(false, forKey: AppFeature.notch.availabilityKey)
        defaults.set(true, forKey: DefaultsKey.floatingPlayerEnabled)
        defaults.set(false, forKey: AppFeature.notchFloatingPlayer.availabilityKey)
        suite.expect(!FloatingPlayerSupport.isEnabled(in: defaults), "a player not installed never opens")
        defaults.set(true, forKey: AppFeature.notchFloatingPlayer.availabilityKey)
        suite.expect(FloatingPlayerSupport.isEnabled(in: defaults), "installed and on, it does, with no island")
        defaults.set(true, forKey: DefaultsKey.floatingPlayerHaptics)
        suite.expect(FloatingPlayerSupport.usesHapticFeedback(in: defaults) && !NotchSupport.usesHapticFeedback(in: defaults),
                     "its taps don't ask for the island")
        suite.expect(!MotionArtworkSupport.isEnabled(in: defaults), "nothing is looked up before it is allowed")
        suite.expect(FloatingPlayerSupport.menuBarTitle(title: "Song", artist: "Artist") == "Artist · Song"
                     && FloatingPlayerSupport.menuBarTitle(title: "Song", artist: " ") == "Song"
                     && FloatingPlayerSupport.menuBarTitle(title: String(repeating: "a", count: 90), artist: nil).count == 36,
                     "the menu bar gets a short name")
        suite.expect(SettingsBackupSupport.exportKeys().contains(DefaultsKey.floatingPlayerSize)
                     && !SettingsBackupSupport.exportKeys().contains(DefaultsKey.floatingPlayerPlace), "backups carry choices, not a place on one Mac")
    }

    private static func showing(_ suite: TestSuite) {
        func wants(_ showing: inout FloatingPlayerShowing, _ shows: FloatingPlayerShows, opened: Bool = false,
                   song: Bool = true, playing: Bool = true, at time: TimeInterval = 0) -> Bool {
            showing.wants(shows, opened: opened, hasSong: song, isPlaying: playing, at: time)
        }
        var manual = FloatingPlayerShowing()
        suite.expect(!wants(&manual, .manual), "opened by hand only, a song alone never brings it out")
        suite.expect(!wants(&manual, .manual, opened: true, song: false, playing: false)
                     && wants(&manual, .manual, opened: true), "left open, it comes and goes with the music")
        manual.open()
        suite.expect(wants(&manual, .manual, opened: true, song: false, playing: false), "asked for, it shows before anything plays")

        var playback = FloatingPlayerShowing()
        suite.expect(!wants(&playback, .playback, playing: false), "a song merely paused doesn't bring it out")
        suite.expect(wants(&playback, .playback) && wants(&playback, .playback, playing: false), "music does, and pausing keeps it")
        suite.expect(!wants(&playback, .playback, song: false, playing: false), "it leaves with the player it followed")

        let gap = FloatingPlayerShowing.listeningGap
        for shows in [FloatingPlayerShows.playback, .always] {
            var closed = FloatingPlayerShowing()
            _ = wants(&closed, shows)
            closed.close()
            suite.expect(!wants(&closed, shows, at: 10) && !wants(&closed, shows, at: gap * 3), "closed, it stays away while music goes on")
            suite.expect(!wants(&closed, shows, playing: false, at: gap * 3 + 1) && !wants(&closed, shows, at: gap * 3 + 60),
                         "a short pause doesn't bring it back")
            suite.expect(!wants(&closed, shows, playing: false, at: gap * 4) && wants(&closed, shows, at: gap * 5),
                         "the next listening does")
            closed.close()
            closed.open()
            suite.expect(wants(&closed, shows, song: false, playing: false), "and so does opening it")
        }
        var always = FloatingPlayerShowing()
        suite.expect(wants(&always, .always, song: false, playing: false), "always means with nothing playing too")
    }

    private static func strings(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let values = Mirror(reflecting: FeatureStrings.musicPlayer(language)).children.compactMap { $0.value as? String }
            suite.expect(values.count == 34 && values.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(language) has every string")
        }
    }

    private static func lyrics(_ suite: TestSuite) {
        let lyrics = NotchLyrics(lines: [1.0, 3, 3, 5].map { NotchLyricLine(time: $0, text: "la") }, plain: "", instrumental: false)
        func steady(_ position: Double, after previous: Int?) -> Int? { lyrics.steadyIndex(lyrics.activeIndex(at: position), after: previous, at: position) }
        suite.expect(steady(4.9, after: 3) == 3 && steady(0.8, after: 0) == 0, "a clock read a little short keeps the verse")
        suite.expect(steady(4.2, after: 3) == 2 && steady(1.5, after: 3) == 0 && steady(0.2, after: 0) == nil, "going back in the song goes back")
        suite.expect(steady(5.1, after: 2) == 3 && steady(3, after: 0) == 2 && steady(2, after: 9) == 0, "and forward is never held")
        let verses = NotchLyrics(lines: [0.0, 10].map { NotchLyricLine(time: $0, text: "la") }, plain: "", instrumental: false)
        let held = verses.steadyIndex(verses.activeIndex(at: 9.8), after: 1, at: 9.8)
        suite.expect(held == 1 && verses.steadyIndex(verses.activeIndex(at: 5), after: held, at: 5) == 0,
                     "a verse held through a small step back is let go by the next reading")
    }

    private static func favorite(_ suite: TestSuite) {
        /// What the player does: `playing` changes after so many looks at it.
        func press(_ songs: [String], addressable: Bool = true) -> (sent: Bool, marked: [String]) {
            var looks = 0, marked: [String] = []
            func playing() -> String { defer { looks += 1 }; return songs[min(looks, songs.count - 1)] }
            let sent = MusicFavoriteSupport.mark("A", current: { playing() }, identity: { $0 ?? playing() }, set: { (song: String?) in
                if song != nil, !addressable { return false }
                marked.append(song ?? playing())
                return true
            })
            return (sent, marked)
        }
        suite.expect(press(["A"]) == (true, ["A"]), "the star marks the song it was pressed for")
        suite.expect(press(["A", "B"]) == (true, ["A"]), "and still that one when the next begins on the way")
        suite.expect(press(["B"]) == (false, []), "a press for a song that has ended marks nothing")
        suite.expect(press(["A"], addressable: false) == (true, ["A"]), "a song known only as the current one is marked as that")
        suite.expect(press(["A", "B"], addressable: false) == (false, []), "but not once another has taken its place")
    }

    private static func folders(_ suite: TestSuite) {
        let names = ["12", "34", "x", ""].map { MotionArtworkSupport.folderPrefix + $0 } + ["com.example.motion-artwork-12", "12"]
        suite.expect(MotionArtworkSupport.abandonedFolders(among: names) { $0 == 34 } == [MotionArtworkSupport.folderPrefix + "12"],
                     "only covers of copies no longer running are cleared away")
    }

    // MARK: Moving covers

    private static func search(_ suite: TestSuite) {
        let url = MotionArtworkSupport.searchURL(artist: "SZA", album: "SOS", country: "us")
        suite.expect(url?.host == "itunes.apple.com" && url?.query?.contains("country=US") == true && url?.query?.contains("term=SZA%20SOS") == true, "the search names artist and album")
        suite.expect(MotionArtworkSupport.searchURL(artist: "Someone", album: " ", country: "US") == nil, "a video without an album is never looked up")
        let song = MotionArtworkSupport.searchURL(artist: "SZA", album: "SOS", title: "Kill Bill", country: "US")?.query
        suite.expect(song?.contains("entity=song") == true && song?.contains("term=SZA%20Kill%20Bill%20SOS") == true
                     && MotionArtworkSupport.searchURL(artist: "SZA", album: "SOS", title: " ", country: "US") == nil, "an album the search misses is looked for through its song")
        suite.expect(MotionArtworkSupport.normalized("Beyoncé (Deluxe) [Remastered]") == "beyonce" && MotionArtworkSupport.normalized("Hello - Single") == "hello", "notes do not tell albums apart")
        func result(_ album: String, _ artist: String, _ link: String) -> String {
            "{\"collectionName\":\"\(album)\",\"artistName\":\"\(artist)\",\"collectionViewUrl\":\"\(link)\"}"
        }
        let page = "https://music.apple.com/us/album/x"
        let json = "{\"results\":[" + [
            result("SOS Deluxe: LANA", "SZA", page + "/1?i=2&uo=4"), result("SOS", "ABBA", page + "/2"),
            result("SOS", "SZA", page + "/3?uo=4"), result("SOS", "SZA", "https://example.com/4"), result("Ctrl", "SZA", page + "/5"),
        ].joined(separator: ",") + "]}"
        let albums = MotionArtworkSupport.albums(in: Data(json.utf8), artist: "SZA", album: "SOS")
        suite.expect(albums.first?.page.absoluteString == page + "/3", "the album itself comes first, without its tracking")
        suite.expect(!albums.contains { $0.artist == "ABBA" || $0.name == "Ctrl" || $0.page.host != "music.apple.com" }, "a namesake, another album or another site never counts")
        suite.expect(MotionArtworkSupport.albums(in: Data("nope".utf8), artist: "SZA", album: "SOS").isEmpty, "a broken answer is no answer")
        suite.expect(!MotionArtworkSupport.isPage(URL(string: "https://music.apple.com.evil.test/a")) && !MotionArtworkSupport.isPage(URL(string: "http://music.apple.com/a"))
                     && !MotionArtworkSupport.isVideo(URL(string: "https://evil.test/a.mp4")), "only Apple's own hosts are asked")
    }

    private static func page(_ suite: TestSuite) {
        func html(_ item: String, prefix: String = "[") -> String {
            "<html><script>1</script><script type=\"application/json\" id=\"serialized-server-data\">\(prefix){\"data\":{\"sections\":[{\"items\":[\(item)]},{\"items\":[{\"videoArtwork\":{\"dictionary\":{\"motionDetailSquare\":{\"video\":\"https://mvod.itunes.apple.com/other.m3u8\"}}}}]}]}}]\(prefix == "[" ? "" : "}")</script></html>"
        }
        let tall = "\"tallVideoArtwork\":{\"dictionary\":{\"motionDetailTall\":{\"video\":\"https://mvod.itunes.apple.com/t.m3u8\"}}}"
        let square = "\"videoArtwork\":{\"dictionary\":{\"motionDetailSquare\":{\"video\":\"https://mvod.itunes.apple.com/s.m3u8\"}}}"
        let both = MotionArtworkSupport.playlists(inPage: html("{\(tall),\(square)}"))
        suite.expect(both[.tall]?.lastPathComponent == "t.m3u8" && both[.square]?.lastPathComponent == "s.m3u8", "both shapes are found")
        suite.expect(MotionArtworkSupport.playlists(inPage: html("{\(tall),\(square)}", prefix: "{\"data\":[")).count == 2, "under either outline of the page")
        suite.expect(MotionArtworkSupport.playlists(inPage: html("{\"title\":\"still\"}")).isEmpty, "another album's cover is never taken for this one's")
        suite.expect(MotionArtworkSupport.playlists(inPage: html("{\(tall.replacingOccurrences(of: "mvod.itunes.apple.com", with: "evil.test"))}")).isEmpty
                     && MotionArtworkSupport.playlists(inPage: "<html></html>").isEmpty, "a page without one, or pointing elsewhere, has none")
    }

    private static func playlists(_ suite: TestSuite) {
        let base = URL(string: "https://mvod.itunes.apple.com/a/master.m3u8")!
        let master = """
        #EXTM3U
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=900000,BANDWIDTH=1000000,CODECS="hvc1.2.4.L93",RESOLUTION=486x648,VIDEO-RANGE=SDR
        small.m3u8
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=4000000,CODECS="avc1.640028",RESOLUTION=830x1106,VIDEO-RANGE=SDR
        old.m3u8
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=2000000,CODECS="hvc1.2.4.L120",RESOLUTION=830x1106,VIDEO-RANGE=SDR
        new.m3u8
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=1000000,CODECS="hvc1.2.4.L120",RESOLUTION=830x1106,VIDEO-RANGE=PQ
        hdr.m3u8
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=9000000,CODECS="hvc1.2.4.L150",RESOLUTION=2160x2880,VIDEO-RANGE=SDR
        huge.m3u8
        #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=100,RESOLUTION=830x1106
        https://evil.test/x.m3u8
        """
        let variants = MotionArtworkSupport.variants(inMaster: master, base: base)
        suite.expect(variants.count == 4, "streams with bright highlights or from elsewhere are left out")
        suite.expect(MotionArtworkSupport.variant(from: variants, width: 800)?.url.lastPathComponent == "new.m3u8", "the smallest that is sharp enough, in the lighter codec")
        suite.expect(MotionArtworkSupport.variant(from: Array(variants.prefix(1)), width: 800)?.url.lastPathComponent == "small.m3u8" && MotionArtworkSupport.variant(from: [], width: 800) == nil, "or the best there is")
        let media = "#EXTM3U\n#EXT-X-MAP:URI=\"v-.mp4\",BYTERANGE=\"900@0\"\n#EXTINF:6,\n#EXT-X-BYTERANGE:10@900\nv-.mp4\n#EXTINF:6,\nv-.mp4\n#EXT-X-ENDLIST"
        suite.expect(MotionArtworkSupport.file(inMedia: media, base: base)?.absoluteString == "https://mvod.itunes.apple.com/a/v-.mp4", "one file behind every range")
        suite.expect(MotionArtworkSupport.file(inMedia: media + "\nw.mp4", base: base) == nil
                     && MotionArtworkSupport.file(inMedia: "#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"k\"\n" + media, base: base) == nil, "pieces and protected streams are left alone")
    }
}
