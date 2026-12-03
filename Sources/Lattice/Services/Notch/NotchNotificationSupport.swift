// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

struct NotchNotificationContent: Equatable, Sendable {
    let app: String
    let title: String
    let subtitle: String
    let body: String
    /// Relayed from a nearby iPhone: `app` names an app on that device, which
    /// this Mac has only as a placeholder in its app catalogue.
    var relayed = false

    var compactTitle: String { title.isEmpty ? sourceName : title }

    /// The site a website's notification came from, which names it better
    /// than the browser delivering it.
    var site: String? {
        guard app == NotchNotificationSupport.webNotificationSource else { return nil }
        return [subtitle, title].first(where: NotchNotificationSupport.isWebsiteLabel)
    }

    /// Who the notification is from, as its header shows it.
    var sourceName: String { site ?? app }

    /// The subtitle, unless it only repeats the site already in the header.
    var detailSubtitle: String { site == subtitle ? "" : subtitle }

    var compactDetail: String {
        [detailSubtitle, body].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var accessibilityText: String {
        [app, title, subtitle, body].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct NotchSystemNotification: Equatable, Identifiable, Sendable {
    let id: UUID
    let content: NotchNotificationContent
    let received: Date
    var canOpen: Bool
}

struct NotchNotificationInbox {
    struct ArrivalCheck: Equatable, Sendable {
        let id: UUID
        let openedAt: TimeInterval
        var notBefore: TimeInterval { openedAt + NotchNotificationSupport.centerOpeningGrace }

        func delay(at now: TimeInterval) -> TimeInterval { max(0, notBefore - now) }
    }

    private(set) var items: [NotchSystemNotification] = []
    /// Unconfirmed arrivals have their own limit, so opening the center
    /// cannot evict saved messages or publish its list in the island.
    private(set) var pendingItems: [NotchSystemNotification] = []
    private var seen = Set<UUID>()
    private var primed = false
    private var opening: ArrivalCheck?

    var arrivalCheck: ArrivalCheck? { opening }

    mutating func windowCreated(at now: TimeInterval) {
        opening = ArrivalCheck(id: UUID(), openedAt: now)
    }

    mutating func update(_ live: [NotchSystemNotification]) -> [NotchSystemNotification] {
        let byID = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        func refreshed(_ item: NotchSystemNotification) -> NotchSystemNotification {
            if let current = byID[item.id] { return current }
            var expired = item; expired.canOpen = false
            return expired
        }
        items = items.map(refreshed)
        pendingItems = pendingItems.map(refreshed)
        var arrivals: [NotchSystemNotification] = []
        for item in live where seen.insert(item.id).inserted {
            guard primed else { continue }
            if opening != nil {
                pendingItems.append(item)
                if pendingItems.count > NotchNotificationSupport.maximumItems { pendingItems.removeFirst() }
            } else {
                items.insert(item, at: 0)
                if items.count > NotchNotificationSupport.maximumItems { items.removeLast() }
                arrivals.append(item)
            }
        }
        primed = true
        if seen.count > 200 { seen = Set(items.map(\.id) + pendingItems.map(\.id) + live.map(\.id)) }
        return arrivals
    }

    /// The opening stays unresolved across slow reads and failed focus
    /// queries. Only a fresh check for this window may publish its arrivals.
    mutating func settleArrivals(_ check: ArrivalCheck, centerFocused: Bool?, checkedAt: TimeInterval)
        -> [NotchSystemNotification]? {
        guard opening == check, checkedAt >= check.notBefore, let centerFocused else { return nil }
        opening = nil
        let arrivals = pendingItems
        pendingItems.removeAll()
        guard !centerFocused else { return [] }
        for item in arrivals {
            items.insert(item, at: 0)
            if items.count > NotchNotificationSupport.maximumItems { items.removeLast() }
        }
        return arrivals
    }

    mutating func dismiss(_ id: UUID) {
        items.removeAll { $0.id == id }
        pendingItems.removeAll { $0.id == id }
    }

    /// Banners still on screen stay seen, so the next layout pass cannot
    /// bring back what was just cleared; later arrivals are mirrored as usual.
    mutating func clear() { items.removeAll(); pendingItems.removeAll() }
}

/// Only labelled notification text belongs in the mirror. Controls, widgets
/// and editable native fields never become message content.
enum NotchNotificationSupport {
    struct Text: Equatable {
        let identifier: String
        let value: String
    }

    static let bannerRoles: Set<String> = ["AXNotificationCenterAlert", "AXNotificationCenterBanner"]
    static let stackRoles: Set<String> = ["AXNotificationCenterAlertStack", "AXNotificationCenterBannerStack"]
    static let maximumItems = 50
    /// A brief grace avoids cutting off short alert tones when closing the
    /// original banner. This does not observe playback; longer sounds may stop.
    static let nativeCloseGrace: TimeInterval = 1.2
    /// Opening the center makes a window, and the center takes the keyboard
    /// a moment later. A read in between finds its list without the focus that
    /// marks it as the open center.
    static let centerOpeningGrace: TimeInterval = 0.3

    /// Moving the window that holds a banner was measured on macOS 27, where
    /// the center keeps its banners in one window it places again each time
    /// it shows one. A moved banner stays where it was put on macOS 26 as
    /// well, so the same close works there. Versions before 26 close the
    /// original after the grace.
    static var movesNativeWindow: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    /// Resolve only an unambiguous installed source. Formatting marks used by
    /// localized app labels are not part of the application's name.
    static func sourceBundleIdentifier(for names: [String],
                                       applications: [(name: String, bundleIdentifier: String)]) -> String? {
        func label(_ value: String) -> String {
            let scalars = value.unicodeScalars.filter {
                ![0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069].contains($0.value)
            }
            return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let names = names.filter { $0.utf8.count <= 256 }.map(label).filter { !$0.isEmpty }
        let matches = Set(applications.filter { app in
            names.contains { label(app.name).compare($0, options: .caseInsensitive) == .orderedSame }
        }.map(\.bundleIdentifier))
        return matches.count == 1 ? matches.first : nil
    }

    /// Many messages arrive while their app is closed, so installed apps can
    /// name a source too. A running match wins; otherwise the name must stay
    /// unambiguous across both lists.
    static func sourceBundleIdentifier(for names: [String],
                                       running: [(name: String, bundleIdentifier: String)],
                                       installed: [(name: String, bundleIdentifier: String)]) -> String? {
        sourceBundleIdentifier(for: names, applications: running)
            ?? sourceBundleIdentifier(for: names, applications: running + installed)
    }

    /// Native formatted descriptions include the app before the same labelled
    /// message fields. Remove that exact suffix rather than splitting names or
    /// message text at commas, which may be part of their content.
    static func applicationLabel(from description: String, content: NotchNotificationContent) -> String? {
        let suffix = ", " + [content.title, content.subtitle, content.body].filter { !$0.isEmpty }.joined(separator: ", ")
        guard description.utf8.count <= 50_000, description.hasSuffix(suffix) else { return nil }
        let source = String(description.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        return source.isEmpty || source.utf8.count > 256 ? nil : source
    }

    /// A banner relayed from a nearby device describes itself as its app,
    /// the message, then a short note on the device ("from iPhone", in the
    /// system's language). The app is whatever comes before the message.
    static func relayedApplicationLabel(from description: String, content: NotchNotificationContent) -> String? {
        let message = [content.title, content.subtitle, content.body].filter { !$0.isEmpty }.joined(separator: ", ")
        guard !message.isEmpty, description.utf8.count <= 50_000,
              let range = description.range(of: ", " + message + ", ", options: .backwards) else { return nil }
        let note = description[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty, note.count <= 48, !note.contains(",") else { return nil }
        let source = description[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return source.isEmpty || source.utf8.count > 256 ? nil : source
    }

    static func dismissesNative(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchDismissNativeNotifications)
    }

    static func closeAction(in actions: [String], title: String) -> String? {
        guard !title.isEmpty else { return nil }
        let matches = actions.filter { $0.components(separatedBy: "\n").first == "Name:" + title }
        return matches.count == 1 ? matches.first : nil
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        NotchSupport.isEnabled(in: defaults)
            && AppFeature.notchNotifications.isAvailable(in: defaults)
            && defaults.bool(forKey: DefaultsKey.notchNotificationsEnabled)
            && NotchSupport.modules(in: defaults).contains(.notifications)
    }

    /// The browser macOS delivers websites' notifications through.
    static let webNotificationSource = "Safari"

    /// A bare site name such as "cleverpush.com" or "news.example.co.uk".
    static func isWebsiteLabel(_ label: String) -> Bool {
        let label = label.trimmingCharacters(in: .whitespaces).lowercased()
        guard label.count <= 253, !label.contains(" "), !label.hasPrefix("."), !label.hasSuffix(".") else { return false }
        let parts = label.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let tld = parts.last, tld.count >= 2,
              tld.allSatisfy({ $0.isLetter }) else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.count <= 63 && !part.hasPrefix("-") && !part.hasSuffix("-")
                && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
    }

    static func content(from texts: [Text]) -> NotchNotificationContent? {
        func values(_ identifier: String) -> [String] {
            texts.filter { $0.identifier == identifier }.map { $0.value.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        let headers = values("header"), titles = values("title"), bodies = values("body")
        let subtitles = values("subtitle")
        if texts.allSatisfy({ $0.identifier.isEmpty }), (2...3).contains(texts.count),
           texts.allSatisfy({ !$0.value.isEmpty && $0.value.utf8.count <= 16_384 }) {
            return NotchNotificationContent(app: "", title: texts[0].value,
                                            subtitle: texts.count == 3 ? texts[1].value : "",
                                            body: texts[texts.count - 1].value)
        }
        // Multiple messages in a stack must never be flattened into one sender.
        guard headers.count <= 1, titles.count == 1, bodies.count <= 1, subtitles.count <= 1,
              texts.allSatisfy({ $0.value.utf8.count <= 16_384 }) else { return nil }
        return NotchNotificationContent(app: headers.first ?? "", title: titles[0],
                                        subtitle: subtitles.first ?? "", body: bodies.first ?? "")
    }

    /// Structural view markers are not durable message identities. Opening
    /// still requires the unchanged native target and notification content.
    static func nativeIdentity(_ identifier: String?) -> String? {
        guard let identifier, identifier.utf8.count <= 2_048,
              identifier.range(of: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}",
                               options: .regularExpression) != nil else { return nil }
        return identifier
    }
}

/// The banner beside the camera: the app's icon and title on one side, the
/// message on the other, each on a single line. Both sides take the width
/// the longer one needs, so a short message leaves no band of empty black at
/// the ends, while a long one keeps the widest banner and truncates within it.
enum NotchNotificationBannerLayout {
    static let iconSize: CGFloat = 22
    static let spacing: CGFloat = 8
    static let wingRange: ClosedRange<CGFloat> = NotchNotice.minimumWing...190
    /// The inset from the island's curved end, and a little air so the
    /// fitted text never truncates where SwiftUI rounds its width.
    static let inset: CGFloat = 16
    static let air: CGFloat = 6
    /// The fonts the banner draws with, so it is measured in the same ones.
    static let titleFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    static let messageFont = NSFont.systemFont(ofSize: 11)

    /// The closed island reads as one line at every strip height: a second
    /// line crowded the camera's row and split the message mid-sentence.
    static let messageLines = 1

    /// The sender and the message each take a side as wide as they need.
    static func wings(for content: NotchNotificationContent) -> NotchNoticeWings {
        func width(_ text: String, _ font: NSFont) -> CGFloat {
            // A line or two is all the banner shows, and the widest wing is
            // reached long before this much text.
            (String(text.prefix(240)) as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
        }
        let title = iconSize + spacing + width(content.compactTitle, titleFont)
        let detail = width(content.compactDetail, messageFont)
        func fitted(_ side: CGFloat) -> CGFloat { min(wingRange.upperBound, max(wingRange.lowerBound, side + inset + air)) }
        return NotchNoticeWings(leading: fitted(title), trailing: fitted(detail))
    }
}

/// The held preview is sized from the same fonts and line limits it draws
/// with, so the island fits the message rather than scrolling or padding it.
enum NotchNotificationPreviewLayout {
    static let iconSize: CGFloat = 26
    static let headerHeight: CGFloat = 28
    static let spacing: CGFloat = 8
    static let actionHeight: CGFloat = 28
    static let titleFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
    static let subtitleFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    static let bodyFont = NSFont.systemFont(ofSize: 13)
    static let titleLines = 2
    static let subtitleLines = 1
    static let bodyLines = 6

    static func contentHeight(for content: NotchNotificationContent, width: CGFloat) -> CGFloat {
        let blocks = [textHeight(content.title, font: titleFont, lines: titleLines, width: width),
                      textHeight(content.subtitle, font: subtitleFont, lines: subtitleLines, width: width),
                      textHeight(content.body, font: bodyFont, lines: bodyLines, width: width)].filter { $0 > 0 }
        return headerHeight + (blocks + [actionHeight]).reduce(0) { $0 + spacing + $1 }
    }

    static func textHeight(_ text: String, font: NSFont, lines: Int, width: CGFloat) -> CGFloat {
        guard !text.isEmpty, width > 0 else { return 0 }
        let line = ceil(font.ascender - font.descender + font.leading)
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]).height
        // Layout may round a wrapped line differently; a point of slack keeps
        // the last line inside the island instead of under its edge.
        return min(ceil(measured) + 1, line * CGFloat(max(1, lines)) + 1)
    }
}

/// The Notifications page reads one message at a time. The feed holds what
/// was unread when the page opened, so a message read now stays in place
/// until the page next opens, and the rail of dots beside it shows where in
/// the feed the reader is.
struct NotchNotificationFeed: Equatable {
    /// Read before this visit to the page: these wait in the archive.
    private(set) var archived: Set<UUID>
    private(set) var activeID: UUID?

    init(read: Set<UUID>) {
        archived = read
    }

    func items(_ all: [NotchSystemNotification]) -> [NotchSystemNotification] {
        archived.isEmpty ? all : all.filter { !archived.contains($0.id) }
    }

    /// Where the reader is. Keeps to its message as others arrive above it;
    /// when that message leaves, its neighbour takes its place.
    func activeIndex(in feed: [NotchSystemNotification], previous: Int = 0) -> Int? {
        guard !feed.isEmpty else { return nil }
        if let activeID, let index = feed.firstIndex(where: { $0.id == activeID }) { return index }
        return min(max(0, previous), feed.count - 1)
    }

    mutating func select(_ id: UUID?) { activeID = id }

    /// A message restored from the archive returns to the feed.
    mutating func restore(_ id: UUID) { archived.remove(id) }

    /// A message closed in the reader leaves the feed for the archive.
    mutating func dismiss(_ id: UUID) { archived.insert(id) }

    /// Dots are this far apart, and the ones beside the current dot stand
    /// a little further off so it reads as a gap.
    static let dotSpacing: CGFloat = 13
    static let dotGap: CGFloat = 5
    /// A long feed shows the current dot with three on either side, or five
    /// in all while it sits at an end.
    static let railLimit = 7
    static let railEndLimit = 5

    /// The dots in view for a feed of `count` with `active` current.
    static func railWindow(count: Int, active: Int) -> ClosedRange<Int>? {
        guard count > 0 else { return nil }
        let active = min(max(0, active), count - 1)
        guard count > railLimit else { return 0...(count - 1) }
        if active == 0 { return 0...(railEndLimit - 1) }
        if active == count - 1 { return (count - railEndLimit)...(count - 1) }
        let half = railLimit / 2
        return max(0, active - half)...min(count - 1, active + half)
    }

    /// How a dot is drawn: the current one stretched into a bar, its
    /// neighbours a little larger while it is between two others, the rest
    /// small. Read messages are dimmer.
    enum DotStyle: Equatable { case current, near, far }

    static func dotStyle(index: Int, count: Int, active: Int) -> DotStyle {
        if index == active { return .current }
        let interior = active > 0 && active < count - 1 && count > 3
        return abs(index - active) == 1 && interior ? .near : .far
    }

    /// Each dot's offset from the rail's middle. The window of dots centres
    /// on the rail, so the current dot keeps to the middle of a long feed
    /// and moves toward an end only there. Dots outside the window wait just
    /// past its ends.
    static func railOffsets(count: Int, active: Int) -> [CGFloat] {
        guard let window = railWindow(count: count, active: active) else { return [] }
        let active = min(max(0, active), count - 1)
        func position(_ index: Int) -> CGFloat {
            var y = CGFloat(index - window.lowerBound) * dotSpacing
            if index > active { y += dotGap } else if index < active { y -= dotGap }
            return y
        }
        let middle = (position(window.lowerBound) + position(window.upperBound)) / 2
        return (0..<count).map { index in
            if index < window.lowerBound {
                return position(window.lowerBound) - middle - CGFloat(window.lowerBound - index) * dotSpacing
            }
            if index > window.upperBound {
                return position(window.upperBound) - middle + CGFloat(index - window.upperBound) * dotSpacing
            }
            return position(index) - middle
        }
    }

    /// The paging slide's length: a step is brisk, a long jump a little
    /// longer, never slow.
    static func slideDuration(pages: Int) -> Double {
        min(0.44, 0.28 + Double(abs(pages)) * 0.06)
    }

    /// The message a drag along the rail lands on: one message for every
    /// so many points travelled from where it began.
    static let scrubStep: CGFloat = 9

    static func scrubTarget(from start: Int, travel: CGFloat, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(0, start + Int((travel / scrubStep).rounded())), count - 1)
    }

    /// The keys the feed answers: up and down, k and j, Home and End.
    enum Move: Equatable { case step(Int), first, last, archive }

    static func move(keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags) -> Move? {
        guard modifiers.intersection([.command, .control, .option]).isEmpty else { return nil }
        switch keyCode {
        case 125: return .step(1)
        case 126: return .step(-1)
        case 115: return .first
        case 119: return .last
        default: break
        }
        switch characters.lowercased() {
        case "j": return .step(1)
        case "k": return .step(-1)
        case "e": return .archive
        default: return nil
        }
    }
}

/// The apps of a nearby iPhone as macOS registers them: placeholders in its
/// app catalogue, each with its name and the path its icon is drawn from.
/// The catalogue is read from Launch Services' own listing (`lsregister
/// -dump Bundle`), a line at a time, keeping only those placeholders.
struct NotchRemoteAppCatalog {
    struct App: Equatable, Sendable {
        /// The name the iPhone shows under its icon.
        let name: String
        let bundleIdentifier: String
        let path: String
        /// Every name a banner may give it: the home-screen name, the
        /// bundle's own, its file name and each localised name, so a banner
        /// naming "WeChat" finds the app the home screen calls 微信.
        var aliases: [String] = []
    }

    private(set) var apps: [App] = []
    private var path: String?
    private var name: String?
    private var displayName: String?
    private var identifier: String?
    private var localized: [String] = []
    private var remote = false

    /// One line of the listing. Records are parted by a row of dashes; a
    /// record's own fields start the line, its nested values are indented.
    mutating func feed(_ line: Substring) {
        if line.hasPrefix("-----") { flush(); return }
        guard let first = line.first, first.isLetter else { return }
        if line.hasPrefix("class:") {
            remote = line.contains("kLSBundleClassRemotePlaceholder")
        } else if line.hasPrefix("path:") {
            var value = Self.value(line)
            // "…/Slack.app (0x1c52c)": the catalogue's own reference follows.
            if let mark = value.range(of: " (0x", options: .backwards), value.hasSuffix(")") {
                value = String(value[..<mark.lowerBound])
            }
            path = value
        } else if line.hasPrefix("displayName:") {
            displayName = Self.value(line)
        } else if line.hasPrefix("name:") {
            name = Self.value(line)
        } else if line.hasPrefix("identifier:") {
            identifier = Self.value(line)
        } else if line.hasPrefix("localizedNames:") || line.hasPrefix("localizedShortNames:") {
            localized += Self.quoted(Self.value(line))
        }
    }

    /// The quoted values of a localised list: `"en" = "WeChat", "ja" = ?`.
    private static func quoted(_ list: String) -> [String] {
        var values: [String] = []
        var rest = Substring(list)
        while let equals = rest.range(of: "= \"") {
            rest = rest[equals.upperBound...]
            guard let close = rest.firstIndex(of: "\"") else { break }
            values.append(String(rest[..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return values
    }

    mutating func finish() -> [App] {
        flush()
        return apps
    }

    private mutating func flush() {
        defer { path = nil; name = nil; displayName = nil; identifier = nil; localized = []; remote = false }
        guard remote, let path, path.hasSuffix(".app"), let identifier, !identifier.isEmpty,
              let shown = [displayName, name].compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return }
        let file = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        var aliases: [String] = []
        for alias in [shown, name ?? "", file] + localized {
            let key = Self.key(alias)
            if !key.isEmpty, !aliases.contains(key) { aliases.append(key) }
        }
        apps.append(App(name: shown, bundleIdentifier: identifier, path: path, aliases: aliases))
    }

    /// A name as compared: case, width, accents, curly apostrophes and the
    /// trademark signs some apps carry set aside.
    static func key(_ name: String) -> String {
        name.replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .filter { !"®™©".contains($0) }
            .folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func value(_ line: Substring) -> String {
        guard let colon = line.firstIndex(of: ":") else { return "" }
        return line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }

    /// The app a banner names, by its name as the banner spells it.
    static func app(named name: String, in apps: [App]) -> App? {
        let wanted = key(name)
        guard !wanted.isEmpty else { return nil }
        return apps.first { $0.aliases.contains(wanted) } ?? apps.first { key($0.name) == wanted }
    }
}
