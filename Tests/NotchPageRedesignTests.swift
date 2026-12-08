// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The island's Calendar, Downloads and Notifications pages: paging by
/// swipe, the call a card joins, a download's row and speed, and where the
/// reader is in its feed.
enum NotchPageRedesignTests {
    static func run(_ suite: TestSuite) {
        pagingContracts(suite)
        meetingContracts(suite)
        eventIndexContracts(suite)
        countContracts(suite)
        downloadRowContracts(suite)
        rateContracts(suite)
        feedContracts(suite)
        websiteContracts(suite)
    }

    private static func websiteContracts(_ suite: TestSuite) {
        let sites = ["cleverpush.com", "news.example.co.uk", "My-Site.io", "web3.app"]
        let others = ["Alex", "Hey, you!", "John Smith", "v1.2", "example.", ".com", "a..b.com", "-bad.com", "Re: notes.txt here"]
        suite.expect(sites.allSatisfy(NotchNotificationSupport.isWebsiteLabel),
                     "a website's notification is told by the bare site name it carries")
        suite.expect(!others.contains(where: NotchNotificationSupport.isWebsiteLabel),
                     "senders, titles and version numbers are not taken for a site")
        let web = NotchNotificationContent(app: "Safari", title: "Hey, you!", subtitle: "cleverpush.com", body: "Welcome")
        suite.expect(web.sourceName == "cleverpush.com" && web.detailSubtitle.isEmpty && web.compactDetail == "Welcome",
                     "a website's notification is headed by its site, not repeated below")
        let mail = NotchNotificationContent(app: "Mail", title: "Alex", subtitle: "example.com", body: "Hi")
        suite.expect(mail.sourceName == "Mail" && mail.detailSubtitle == "example.com",
                     "only notifications Safari delivers for a site are renamed")
        relayedContracts(suite)
    }

    private static func relayedContracts(_ suite: TestSuite) {
        let message = NotchNotificationContent(app: "", title: "test", subtitle: "",
                                               body: "Hey Samuel, what would you like to use this channel for?")
        suite.expect(NotchNotificationSupport.relayedApplicationLabel(
                        from: "Claude Duet, test, Hey Samuel, what would you like to use this channel for?, from iPhone",
                        content: message) == "Claude Duet",
                     "a banner relayed from an iPhone names its app ahead of the message and the device after it")
        suite.expect(NotchNotificationSupport.relayedApplicationLabel(
                        from: "Claude Duet, test, Hey Samuel, what would you like to use this channel for?",
                        content: message) == nil
                     && NotchNotificationSupport.relayedApplicationLabel(
                        from: "test, Hey Samuel, what would you like to use this channel for?, from iPhone",
                        content: message) == nil
                     && NotchNotificationSupport.relayedApplicationLabel(
                        from: "Chat, test, Hey Samuel, what would you like to use this channel for?, a note, with commas",
                        content: message) == nil,
                     "a Mac banner, a banner with no app before its message and a long trailing clause are not taken for relayed ones")
        let listing = """
        --------------------------------------------------------------------------------
        bundle id:                  Slack (0x18a54)
        path:                       /Users/me/Library/Daemon Containers/X/Data/Library/Caches/Placeholders-v6.noindex/com.tinyspeck.chatlyio-26.11.30/Slack.app (0x1c52c)
        name:                       Slack
        displayName:                Slack
        identifier:                 com.tinyspeck.chatlyio
        infoDictionary:             43 values
                                    {
                                        identifier = nested;
                                    }
        class:                      kLSBundleClassRemotePlaceholder (0x10)
        --------------------------------------------------------------------------------
        path:                       /Applications/Safari.app (0x1234)
        name:                       Safari
        identifier:                 com.apple.Safari
        class:                      kLSBundleClassApplication (0x2)
        --------------------------------------------------------------------------------
        path:                       /Users/me/Library/Daemon Containers/X/Data/Library/Caches/Placeholders-v6.noindex/com.anthropic.aibo-1.2/Claude Duet.app (0x1f964)
        name:                       Claude Duet
        identifier:                 com.anthropic.aibo
        class:                      kLSBundleClassRemotePlaceholder (0x10)
        --------------------------------------------------------------------------------
        path:                       /Users/me/Library/Daemon Containers/X/Data/Library/Caches/Placeholders-v6.noindex/com.tencent.xin-8.0/微信.app (0x18ee4)
        name:                       WeChat
        displayName:                微信
        identifier:                 com.tencent.xin
        localizedShortNames:        "ar" = ?, "LSDefaultLocalizedValue" = "WeChat", "zh_CN" = "微信"
        class:                      kLSBundleClassRemotePlaceholder (0x10)
        --------------------------------------------------------------------------------
        path:                       /Users/me/Library/Daemon Containers/X/Data/Library/Caches/Placeholders-v6.noindex/com.dominos.iphone-13/Domino's.app (0x1b6f8)
        name:                       Dominos
        displayName:                Domino's
        identifier:                 com.dominos.iphone
        class:                      kLSBundleClassRemotePlaceholder (0x10)
        """
        var catalog = NotchRemoteAppCatalog()
        for line in listing.split(separator: "\n", omittingEmptySubsequences: false) { catalog.feed(line) }
        let apps = catalog.finish()
        suite.expect(NotchRemoteAppCatalog.app(named: "WeChat", in: apps)?.bundleIdentifier == "com.tencent.xin"
                     && NotchRemoteAppCatalog.app(named: "微信", in: apps)?.bundleIdentifier == "com.tencent.xin"
                     && NotchRemoteAppCatalog.app(named: "Domino\u{2019}s", in: apps)?.bundleIdentifier == "com.dominos.iphone",
                     "a relayed banner finds its app by any of its names, its home-screen one, its bundle's or a localised one")
        suite.expect(apps.map(\.bundleIdentifier).prefix(2) == ["com.tinyspeck.chatlyio", "com.anthropic.aibo"]
                     && apps.first?.path.hasSuffix("/Slack.app") == true && apps.dropFirst().first?.name == "Claude Duet",
                     "the catalogue keeps a nearby iPhone's placeholders, each with its name and icon path, and no Mac apps")
        suite.expect(NotchRemoteAppCatalog.app(named: " claude duet ", in: apps)?.bundleIdentifier == "com.anthropic.aibo"
                     && NotchRemoteAppCatalog.app(named: "Claude", in: apps) == nil,
                     "a relayed banner finds its app by its whole name, whatever its case")
    }

    private static func pagingContracts(_ suite: TestSuite) {
        var swipe = NotchPagingSwipe(axis: .horizontal)
        var outcomes: [NotchPagingSwipe.Outcome] = [swipe.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 0)]
        for step in 1...12 {
            outcomes.append(swipe.handle(.changed, dx: -10, dy: 1, precise: true, timestamp: Double(step) / 60))
        }
        outcomes.append(swipe.handle(.ended, dx: 0, dy: 0, precise: true, timestamp: 0.3))
        for step in 0..<10 {
            outcomes.append(swipe.handle(.momentum, dx: -20, dy: 0, precise: true, timestamp: 0.3 + Double(step) / 60))
        }
        suite.expect(outcomes.filter { $0 == .step(1) }.count == 1 && outcomes.first == .pass
               && !outcomes.contains(.step(-1)) && outcomes.last == .hold,
               "a leftward swipe pages forward once however far it travels, and its momentum pages no further")

        var turning = NotchPagingSwipe(axis: .vertical)
        _ = turning.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 0)
        let down = (1...10).map { turning.handle(.changed, dx: 0, dy: -10, precise: true, timestamp: Double($0) / 60) }
        // A turn counts only after the page just taken has had a moment.
        let up = (1...14).map { turning.handle(.changed, dx: 0, dy: 10, precise: true, timestamp: 0.45 + Double($0) / 60) }
        let downAgain = (1...10).map { turning.handle(.changed, dx: 0, dy: -10, precise: true, timestamp: 1.0 + Double($0) / 60) }
        suite.expect(down.filter { $0 == .step(1) }.count == 1 && !down.contains(.step(-1))
               && up.filter { $0 == .step(-1) }.count == 1 && !up.contains(.step(1))
               && downAgain.filter { $0 == .step(1) }.count == 1,
               "one swipe pages once each way: turned back, it pages back, and again once turned again")
        var notches = NotchPagingSwipe(axis: .vertical)
        let wobble = [(0.0, 1.0), (0.05, 1), (0.1, -1), (0.15, -1), (0.2, 1)].map {
            notches.handle(.none, dx: 0, dy: $0.1, precise: false, timestamp: $0.0)
        }
        suite.expect(wobble == [.step(-1), .step(-1), .step(1), .step(1), .step(-1)],
               "a notched wheel pages once a notch, whichever way it turns")

        var flicks = NotchPagingSwipe(axis: .horizontal)
        var flicked: [NotchPagingSwipe.Outcome] = []
        for flick in 0..<4 {
            let start = Double(flick) * 0.25
            flicked.append(flicks.handle(.began, dx: 0, dy: 0, precise: true, timestamp: start))
            for step in 1...6 {
                flicked.append(flicks.handle(.changed, dx: -30, dy: 0, precise: true, timestamp: start + Double(step) / 60))
            }
            flicked.append(flicks.handle(.ended, dx: 0, dy: 0, precise: true, timestamp: start + 0.12))
            flicked.append(flicks.handle(.momentum, dx: -20, dy: 0, precise: true, timestamp: start + 0.2))
        }
        suite.expect(flicked.filter { $0 == .step(1) }.count == 4,
               "quick swipes one after another each page once, even before the last one's momentum is spent")
        _ = flicks.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 3)
        let later = (1...6).map { flicks.handle(.changed, dx: -30, dy: 0, precise: true, timestamp: 3 + Double($0) / 60) }
        suite.expect(later.filter { $0 == .step(1) }.count == 1, "a swipe after a pause pages again")

        var vertical = NotchPagingSwipe(axis: .vertical)
        _ = vertical.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 0)
        let across = (1...10).map { vertical.handle(.changed, dx: -12, dy: 2, precise: true, timestamp: Double($0) / 60) }
        suite.expect(across.allSatisfy { $0 == .pass },
               "a swipe across the pager's axis is left to the view beneath it")

        var wheel = NotchPagingSwipe(axis: .vertical)
        let burst = [0, 0.05, 0.1, 0.15].map { wheel.handle(.none, dx: 0, dy: 1, precise: false, timestamp: $0) }
        let next = wheel.handle(.none, dx: 0, dy: -1, precise: false, timestamp: 0.6)
        suite.expect(burst == [.step(-1), .step(-1), .step(-1), .step(-1)] && next == .step(1),
               "each notch of a mouse wheel pages once")

        var tail = NotchPagingSwipe(axis: .vertical)
        _ = tail.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 0)
        let swiped = (1...10).map { tail.handle(.changed, dx: 0, dy: -10, precise: true, timestamp: Double($0) / 60) }
        _ = tail.handle(.ended, dx: 0, dy: 0, precise: true, timestamp: 0.2)
        let trailing = tail.handle(.none, dx: 0, dy: -5, precise: true, timestamp: 0.3)
        suite.expect(swiped.filter { $0 == .step(1) }.count == 1 && trailing == .hold,
               "the unphased tail some drivers send after a swipe pages no further")

        var pager = NotchPagerTracking(axis: .horizontal)
        _ = pager.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 0, extent: 300)
        let followed = (1...3).map { pager.handle(.changed, dx: -20, dy: 1, precise: true,
                                                  timestamp: Double($0) / 10, extent: 300) }
        suite.expect(followed == [.track(-20), .track(-40), .track(-60)],
               "a trackpad swipe drags the pages with it point for point")
        suite.expect(pager.handle(.ended, dx: 0, dy: 0, precise: true, timestamp: 0.6, extent: 300) == .settle(0)
               && pager.handle(.momentum, dx: -30, dy: 0, precise: true, timestamp: 0.65, extent: 300) == .hold,
               "a slow swipe let go short of the page's middle settles back, and its momentum moves nothing")
        _ = pager.handle(.began, dx: 0, dy: 0, precise: true, timestamp: 1, extent: 300)
        let far = (1...30).map { pager.handle(.changed, dx: 40, dy: 0, precise: true,
                                              timestamp: 1 + Double($0) / 10, extent: 300) }.last
        suite.expect(far == .track(300), "the pages never travel past the neighbouring page")
        suite.expect(NotchPagerTracking.settle(travel: -150, velocity: 0, extent: 300) == 1
               && NotchPagerTracking.settle(travel: 120, velocity: 0, extent: 300) == -1
               && NotchPagerTracking.settle(travel: -30, velocity: -900, extent: 300) == 1
               && NotchPagerTracking.settle(travel: -30, velocity: 900, extent: 300) == 0
               && NotchPagerTracking.settle(travel: -4, velocity: -900, extent: 300) == 0
               && NotchPagerTracking.settle(travel: -100, velocity: 0, extent: 0) == 0,
               "a release lands on the page it was left nearer to or flung toward, never against its own drag")
        var wheelPager = NotchPagerTracking(axis: .horizontal)
        suite.expect(wheelPager.handle(.none, dx: 1, dy: 0, precise: false, timestamp: 0, extent: 300) == .step(-1),
               "a mouse wheel still slides a whole page")
    }

    private static func meetingContracts(_ suite: TestSuite) {
        let zoom = URL(string: "https://us02web.zoom.us/j/8812345678?pwd=abc")
        suite.expect(NotchCalendarSupport.meetingURL(url: nil, location: "", notes: "Join: " + zoom!.absoluteString) == zoom,
               "a call link written in the notes becomes the card's Join")
        suite.expect(NotchCalendarSupport.meetingURL(url: URL(string: "https://meet.google.com/abc-defg-hij"),
                                                     location: "Room 4B", notes: nil)?.host == "meet.google.com",
               "the event's own link wins when it is a call")
        suite.expect(NotchCalendarSupport.meetingURL(url: nil, location: "https://zoom.us", notes: nil) == nil
               && NotchCalendarSupport.meetingURL(url: nil, location: "", notes: "http://zoom.us/j/1") == nil
               && NotchCalendarSupport.meetingURL(url: nil, location: "", notes: "https://evilzoom.us.example.com/j/1") == nil
               && NotchCalendarSupport.meetingURL(url: nil, location: "", notes: "https://example.com/j/1") == nil,
               "only an https link to a known call service, with a meeting path, is offered as Join")
        suite.expect(NotchCalendarSupport.keyStep(keyCode: 123) == -1 && NotchCalendarSupport.keyStep(keyCode: 124) == 1
               && NotchCalendarSupport.keyStep(keyCode: 125) == 7 && NotchCalendarSupport.keyStep(keyCode: 126) == -7
               && NotchCalendarSupport.keyStep(keyCode: 0) == nil,
               "left and right step a day on the calendar page, up and down a week")
    }

    private static func eventIndexContracts(_ suite: TestSuite) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let day1 = utc.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let day2 = utc.date(byAdding: .day, value: 1, to: day1)!
        let day3 = utc.date(byAdding: .day, value: 2, to: day1)!
        let day4 = utc.date(byAdding: .day, value: 3, to: day1)!
        let red = NotchCalendarColor(red: 1, green: 0, blue: 0)
        let green = NotchCalendarColor(red: 0, green: 1, blue: 0)
        let blue = NotchCalendarColor(red: 0, green: 0, blue: 1)
        let yellow = NotchCalendarColor(red: 1, green: 1, blue: 0)

        let raw: [NotchCalendarEvent] = [
            NotchCalendarEvent(id: "allday", title: "All Day", calendar: "Work",
                               start: day1, end: day2, allDay: true, location: "", color: red),
            NotchCalendarEvent(id: "late", title: "Late", calendar: "Work",
                               start: day1.addingTimeInterval(3600 * 14), end: day1.addingTimeInterval(3600 * 15),
                               allDay: false, location: "", color: blue),
            NotchCalendarEvent(id: "early", title: "Early", calendar: "Home",
                               start: day1.addingTimeInterval(3600 * 9), end: day1.addingTimeInterval(3600 * 10),
                               allDay: false, location: "", color: green),
            NotchCalendarEvent(id: "dupColor", title: "Dup", calendar: "Home",
                               start: day1.addingTimeInterval(3600 * 11), end: day1.addingTimeInterval(3600 * 12),
                               allDay: false, location: "", color: green),
            NotchCalendarEvent(id: "fourthColor", title: "Fourth", calendar: "Other",
                               start: day1.addingTimeInterval(3600 * 16), end: day1.addingTimeInterval(3600 * 17),
                               allDay: false, location: "", color: yellow),
            NotchCalendarEvent(id: "overnight", title: "Overnight", calendar: "Work",
                               start: day1.addingTimeInterval(3600 * 23), end: day2.addingTimeInterval(3600 * 2),
                               allDay: false, location: "", color: red),
            NotchCalendarEvent(id: "outside", title: "Outside", calendar: "Work",
                               start: day4.addingTimeInterval(3600 * 10), end: day4.addingTimeInterval(3600 * 11),
                               allDay: false, location: "", color: blue),
        ]
        let ordered = NotchCalendarSupport.ordered(raw)
        let interval = DateInterval(start: day1, end: day3)
        let index = NotchCalendarEventIndex(revision: 1, orderedEvents: ordered, intervals: [interval], calendar: utc)

        suite.expect(index.events(on: day1) == NotchCalendarSupport.events(ordered, on: day1, calendar: utc)
                     && index.events(on: day2) == NotchCalendarSupport.events(ordered, on: day2, calendar: utc)
                     && index.events(on: day3).isEmpty,
                     "the event index matches per-day filtering and sorting, including midnight boundaries and overnight events")
        suite.expect(index.dots(on: day1) == [red, green, blue] && index.dots(on: day2) == [red]
                     && index.dots(on: day3).isEmpty,
                     "per-day dots keep at most three distinct calendar colors in agenda order")
        suite.expect(index.events(on: day4).map(\.id) == ["outside"] && index.dots(on: day4) == [blue],
                     "days outside the indexed interval still fall back to exact event lookup")
        suite.expect(index.nextEvent(after: day1.addingTimeInterval(3600 * 9.5))?.id == "early"
                     && index.nextEvent(after: day1.addingTimeInterval(3600 * 10))?.id == "dupColor",
                     "nextEvent skips all-day and ended events without re-sorting")
        let sameRevision = NotchCalendarEventIndex(revision: 1, orderedEvents: [], intervals: [], calendar: utc)
        let nextRevision = NotchCalendarEventIndex(revision: 2, orderedEvents: ordered, intervals: [interval], calendar: utc)
        suite.expect(index == sameRevision && index != nextRevision,
                     "non-zero revisions compare in O(1) for SwiftUI pager diffing")
        suite.expect(NotchCalendarSupport.countdownText(until: day1.addingTimeInterval(45), now: day1, hideSeconds: true) == "1m"
                     && NotchCalendarSupport.countdownText(until: day1.addingTimeInterval(3600), now: day1, hideSeconds: true) == "1h"
                     && NotchCalendarSupport.countdownText(until: day1.addingTimeInterval(3900), now: day1, hideSeconds: true) == "1h 5m"
                     && NotchCalendarSupport.countdownText(until: day1, now: day1, hideSeconds: true) == "0m",
                     "hideSeconds formats calendar countdowns and remaining time in minutes and hours without seconds")
    }

    private static func countContracts(_ suite: TestSuite) {
        suite.expect(AppLanguage.ru.counted(1, one: "%d o", few: "%d f", many: "%d m") == "1 o"
               && AppLanguage.ru.counted(3, one: "%d o", few: "%d f", many: "%d m") == "3 f"
               && AppLanguage.ru.counted(11, one: "%d o", few: "%d f", many: "%d m") == "11 m"
               && AppLanguage.ru.counted(21, one: "%d o", few: "%d f", many: "%d m") == "21 o"
               && AppLanguage.sk.counted(3, one: "%d o", few: "%d f", many: "%d m") == "3 f"
               && AppLanguage.sk.counted(5, one: "%d o", few: "%d f", many: "%d m") == "5 m"
               && AppLanguage.enUS.counted(2, one: "%d o", few: "%d f", many: "%d m") == "2 m",
               "a counted phrase takes the form its language's grammar asks for")
        for language in AppLanguage.allCases {
            let downloads = FeatureStrings.notchDownloadsPage(language)
            suite.expect(downloads.downloading(4, language).contains("4") && downloads.pausedCount(2, language).contains("2"),
                   "every language's counts carry their number in \(language.rawValue)")
        }
    }

    private static func item(_ id: String, completed: Bool = false, active: Bool = true, paused: Bool = false,
                             received: Int64? = 50, total: Int64? = 100, date: Date) -> NotchDownloadItem {
        NotchDownloadItem(id: "/d/" + id, url: URL(fileURLWithPath: "/d/" + id), name: id, receivedBytes: received,
                          fraction: total.map { _ in 0.5 }, completed: completed, active: active, date: date,
                          totalBytes: total, paused: paused)
    }

    private static func downloadRowContracts(_ suite: TestSuite) {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let moving = item("a.zip.crdownload", date: now)
        let paused = item("b.zip.crdownload", active: false, paused: true, date: now.addingTimeInterval(-30))
        let stalled = item("c.zip.crdownload", active: false, date: now.addingTimeInterval(-300))
        let stale = item("d.zip.crdownload", active: false, date: now.addingTimeInterval(-7200))
        let saved = item("e.pdf", completed: true, active: false, date: now.addingTimeInterval(-120))
        suite.expect([moving, paused, stalled, stale, saved].map { NotchDownloadSupport.rowState($0, now: now) }
                     == [.downloading, .paused, .stalled, .stale, .saved],
               "a row says whether its file is arriving, paused, not growing, abandoned or saved")
        let all = [moving, paused, stalled, stale, saved]
        let cleared = NotchDownloadSupport.visibleItems(all, clearedThrough: now, hidden: [], now: now)
        suite.expect(cleared.map(\.id) == [moving, paused, stalled].map(\.id),
               "Clear leaves transfers under way and takes saved and abandoned files off the list")
        let hidden = NotchDownloadSupport.visibleItems(all, clearedThrough: nil,
                                                       hidden: [NotchDownloadSupport.hiddenKey(saved)], now: now)
        suite.expect(hidden.count == 4 && !hidden.contains { $0.id == saved.id }
               && !NotchDownloadSupport.hiddenKey(saved).contains("e.pdf")
               && NotchDownloadSupport.hiddenKey(saved).count == 24,
               "a file removed from the list stays off it, remembered by a digest rather than its name")
        suite.expect(NotchDownloadSupport.timeLeft(moving, rate: 10) == 5
               && NotchDownloadSupport.timeLeft(moving, rate: nil) == nil
               && NotchDownloadSupport.timeLeft(item("x", total: nil, date: now), rate: 10) == nil,
               "time left needs both a speed and a known size")
        let english = Locale(identifier: "en_US")
        let text = FeatureStrings.notchDownloadsPage(.enUS)
        let line = NotchDownloadSupport.statLine(moving, state: .downloading, rate: 10, now: now, text: text,
                                                 locale: english)
        suite.expect(line.components(separatedBy: " · ").count == 3 && line.hasSuffix("left"),
               "a transfer's line reads its sizes, its speed and the time left")
        suite.expect(NotchDownloadSupport.statLine(stale, state: .stale, rate: nil, now: now, text: text, locale: english)
                        .hasPrefix(text.incomplete)
               && NotchDownloadSupport.statLine(saved, state: .saved, rate: nil, now: now, text: text, locale: english)
                        .contains("Saved")
               && NotchDownloadSupport.savedText(now, now: now, text: text, locale: english) == text.savedJustNow,
               "an abandoned file reads as incomplete and a saved one says when it arrived")
        suite.expect(NotchDownloadSupport.summary(all, now: now, text: text, language: .enUS)
                        == "1 downloading · 2 paused"
               && NotchDownloadSupport.summary([saved], now: now, text: text, language: .enUS).isEmpty,
               "beside In progress, the page counts what arrives and what waits, leaving speed to each row")
        suite.expect(NotchDownloadSupport.expectedURL(for: URL(fileURLWithPath: "/d/idea.dmg.yabdownload"))?
                        .lastPathComponent == "idea.dmg"
               && NotchDownloadSupport.expectedURL(for: URL(fileURLWithPath: "/d/a.zip.opdownload")) != nil
               && NotchDownloadSupport.expectedURL(for: URL(fileURLWithPath: "/d/a.zip.part")) != nil
               && NotchDownloadSupport.expectedURL(for: URL(fileURLWithPath: "/d/notes.txt")) == nil,
               "a browser's in-progress file is named for the file it becomes, without its temporary extension")
        suite.expect(NotchDownloadSupport.nameParts("Quarterly-Report-Q3.pdf") == ("Quarterly-Report", "-Q3.pdf")
               && NotchDownloadSupport.nameParts("README").tail.isEmpty
               && NotchDownloadSupport.tileLabel("setup.dmg") == "DMG" && NotchDownloadSupport.tileLabel("a.backup") == ""
               && NotchDownloadSupport.fileKind("photo.HEIC") == .image
               && NotchDownloadSupport.fileKind("archive.tar.gz") == .archive,
               "a long name keeps its extension in view and its tile names the file's kind")
        for seconds in [5.0, 300, 7200] {
            suite.expect(!NotchDownloadSupport.durationText(seconds, locale: english).isEmpty,
                         "a duration reads in one unit")
        }
    }

    private static func rateContracts(_ suite: TestSuite) {
        let now = Date()
        var meter = NotchDownloadRateMeter()
        meter.record([item("a", received: 0, date: now)], at: 0)
        meter.record([item("a", received: 1_000, date: now)], at: 0.2)
        suite.expect(meter.rates.isEmpty, "readings closer than half a second wait for the next")
        meter.record([item("a", received: 2_000, date: now)], at: 1)
        suite.expect(meter.rates["a".prefixed] == 2_000, "the first reading is the bytes over the time between samples")
        meter.record([item("a", received: 3_000, date: now)], at: 2)
        let smoothed = meter.rates["a".prefixed] ?? 0
        suite.expect(smoothed > 1_000 && smoothed < 2_000, "later readings are smoothed toward the new speed")
        meter.record([item("a", received: 3_000, date: now)], at: 5.5)
        suite.expect(meter.rates.isEmpty, "a transfer silent for a few seconds has no speed to show")
        meter.record([item("a", received: 4_000, date: now)], at: 6.5)
        meter.record([], at: 7)
        suite.expect(meter.rates.isEmpty, "a transfer that leaves the list takes its speed with it")
    }

    private static func notification(_ title: String) -> NotchSystemNotification {
        NotchSystemNotification(id: UUID(), content: NotchNotificationContent(app: "Mail", title: title, subtitle: "",
                                                                              body: "Body"),
                                received: Date(), canOpen: false)
    }

    private static func feedContracts(_ suite: TestSuite) {
        let messages = (0..<5).map { notification("m\($0)") }
        var feed = NotchNotificationFeed(read: [messages[1].id])
        let items = feed.items(messages)
        suite.expect(items.map(\.content.title) == ["m0", "m2", "m3", "m4"],
               "the feed opens on what was unread when the page opened")
        feed.select(items[2].id)
        let arrived = [notification("new")] + messages
        suite.expect(feed.items(arrived)[feed.activeIndex(in: feed.items(arrived))!].id == items[2].id,
               "a message arriving above keeps the reader on the message it was on")
        let without = messages.filter { $0.id != items[2].id }
        suite.expect(feed.activeIndex(in: feed.items(without), previous: 2) == 2,
               "when the message being read leaves, the next one takes its place")
        feed.restore(messages[1].id)
        suite.expect(feed.items(messages).count == 5, "a message restored from the archive returns to the feed")

        suite.expect(NotchNotificationFeed.railWindow(count: 3, active: 1) == 0...2
               && NotchNotificationFeed.railWindow(count: 20, active: 0) == 0...4
               && NotchNotificationFeed.railWindow(count: 20, active: 1) == 0...4
               && NotchNotificationFeed.railWindow(count: 20, active: 10) == 7...13
               && NotchNotificationFeed.railWindow(count: 20, active: 19) == 15...19
               && NotchNotificationFeed.railWindow(count: 0, active: 0) == nil,
               "the rail shows three dots either side of the current one, or five while it sits at an end")
        suite.expect(NotchNotificationFeed.dotStyle(index: 4, count: 9, active: 4) == .current
               && NotchNotificationFeed.dotStyle(index: 5, count: 9, active: 4) == .near
               && NotchNotificationFeed.dotStyle(index: 1, count: 9, active: 0) == .far
               && NotchNotificationFeed.dotStyle(index: 6, count: 9, active: 4) == .far,
               "the current dot stretches and its neighbours grow only while it sits between two others")
        let short = NotchNotificationFeed.railOffsets(count: 3, active: 0)
        suite.expect(short[0] < 0 && short[2] > 0 && abs(short[0] + short[2]) < 0.001,
               "a short feed's dots centre on the rail, so the current one moves along it")
        let offsets = NotchNotificationFeed.railOffsets(count: 20, active: 10)
        suite.expect(offsets.count == 20 && abs(offsets[10]) < 0.001
               && NotchNotificationFeed.slideDuration(pages: 1) < NotchNotificationFeed.slideDuration(pages: 3)
               && NotchNotificationFeed.slideDuration(pages: 40) == 0.44
               && offsets[11] - offsets[10] == NotchNotificationFeed.dotSpacing + NotchNotificationFeed.dotGap
               && offsets[12] - offsets[11] == NotchNotificationFeed.dotSpacing
               && zip(offsets, offsets.dropFirst()).allSatisfy { $0 < $1 },
               "the current dot sits in the rail's middle with a little room on either side")
        suite.expect(NotchNotificationFeed.scrubTarget(from: 3, travel: 27, count: 10) == 6
               && NotchNotificationFeed.scrubTarget(from: 3, travel: -100, count: 10) == 0
               && NotchNotificationFeed.scrubTarget(from: 3, travel: 500, count: 10) == 9,
               "dragging the rail moves a message for every few points, within the feed")
        suite.expect(NotchNotificationFeed.move(keyCode: 125, characters: "", modifiers: []) == .step(1)
               && NotchNotificationFeed.move(keyCode: 38, characters: "j", modifiers: []) == .step(1)
               && NotchNotificationFeed.move(keyCode: 40, characters: "k", modifiers: []) == .step(-1)
               && NotchNotificationFeed.move(keyCode: 115, characters: "", modifiers: []) == .first
               && NotchNotificationFeed.move(keyCode: 14, characters: "e", modifiers: []) == .archive
               && NotchNotificationFeed.move(keyCode: 14, characters: "e", modifiers: .command) == nil,
               "the feed answers up and down, j and k, Home and End, and e, but leaves shortcuts alone")
    }
}

private extension String {
    var prefixed: String { "/d/" + self }
}
