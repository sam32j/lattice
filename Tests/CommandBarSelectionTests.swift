// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Builds production selection rows and records their actions instead of
/// posting keys, reading accessibility or changing the clipboard.
enum CommandBarSelectionTests {
    struct CommandBarEntry {
        enum Icon { case symbol(String) }
        enum Trouble { case needsPermission }
        let id: String
        let title: String
        let subtitle: String
        var keywords = ""
        let icon: Icon
        var trouble: Trouble? = nil
        var answerValue: String? = nil
        var countsUsage = true
        var keepsBarOpen = false
        let run: (Int?) -> Void
    }
    enum AppFeature {
        case urlCleaner, shelf
        var isAvailable: Bool { false }
    }
    struct DetrackURLService {
        struct Cleaned { let url: String; let removed: [String] }
        static let shared = Self()
        func clean(_ text: String) -> Cleaned? { nil }
        func copy(_ text: String) {}
    }
    typealias Strings = L10n.Strings
    struct L10n {
        static let shared = Self()
        let s = Strings()
        struct Strings {
            static let enUS = Self()
            let detrackURLName = "cleaner"
            let urlCleanerCleaned = "cleaned"
            let urlCleanerRemovedFormat = "%@"
            let fileCacheName = "shelf"
        }
    }
    struct Permissions {
        static let shared = Self()
        let accessibility = true
    }
    struct UserDefaults {
        static let standard = Self()
        func bool(forKey key: String) -> Bool { false }
    }
    enum DefaultsKey { static let shelfEnabled = "fixture" }
    enum QuickToolHUD { static func show(icon: String, message: String) {} }
    class Fixture {
        static var typed: [String] = []
        static var copied: [String] = []
        static func typeAtCursor(_ text: String) { typed.append(text) }
        static func copyAnswer(_ text: String) { copied.append(text) }
        static func keepOnShelf(_ text: String) {}
    }

    enum NSEvent { static var mouseLocation = CGPoint.zero }
    class HoverFixture {
        enum Mode { case search, actions(entryID: String) }
        struct Row { let id: String }
        let rows = ["a", "b", "c"].map(Row.init)
        let actionRows = ["open", "pin", "hide"].map(Row.init)
        var selectedIndex = 0
        var selectedID: String?
        var actionIndex = 0
        var lastPointerLocation = CGPoint.zero
    }

    private static func runHover(_ suite: TestSuite) {
        let bar = HoverBar()
        NSEvent.mouseLocation = CGPoint(x: 40, y: 40)
        bar.selectFromHover(1)
        suite.expect(bar.selectedIndex == 1 && bar.selectedID == "b", "a pointer that moved onto a row selects it")

        NSEvent.mouseLocation = CGPoint(x: 40, y: 20)
        bar.mode = .actions(entryID: "b")
        bar.selectFromHover(2)
        suite.expect(bar.actionIndex == 0 && bar.selectedIndex == 1,
                     "actions that open under a resting pointer keep the first one selected")
        NSEvent.mouseLocation = CGPoint(x: 40, y: 10)
        bar.selectFromHover(2)
        suite.expect(bar.actionIndex == 2 && bar.selectedIndex == 1, "a pointer that moves onto an action selects it")

        NSEvent.mouseLocation = CGPoint(x: 40, y: 60)
        bar.mode = .search
        bar.selectFromHover(0)
        suite.expect(bar.selectedIndex == 1, "results that come back under a resting pointer keep their selection")
    }

    static func run(_ suite: TestSuite) {
        runHover(suite)
        let strings = FeatureStrings.commandBar(.enUS)
        defer { Catalog.typed = []; Catalog.copied = [] }
        var searched: [String] = []
        let selected = " \tHello world\n"
        let rows = Catalog.selectionEntries("Hello world", exactly: selected, bar: strings,
                                             useInSearch: { searched.append($0) })
        rows.first { $0.id == "selection.upper" }?.run(nil)
        suite.expect(Catalog.typed == [selected.localizedUppercase],
                     "case changes preserve surrounding spaces and the selected line break")
        rows.first { $0.id == "selection.copy" }?.run(nil)
        rows.first { $0.id == "selection.search" }?.run(nil)
        suite.expect(Catalog.copied == ["Hello world"] && searched == ["Hello world"],
                     "copy and search continue to use the trimmed selection")

        let english = FeatureStrings.commandBar(.enUS)
        for language in [AppLanguage.zhHans, .ja, .ko] {
            let localized = FeatureStrings.commandBar(language)
            let rows = Catalog.selectionEntries("Hello wORLD", bar: localized, useInSearch: { _ in })
            for (id, title, englishTitle) in [
                ("selection.copy", localized.selectionCopy, english.selectionCopy),
                ("selection.search", localized.selectionSearch, english.selectionSearch),
                ("selection.upper", localized.selectionUpper, english.selectionUpper),
                ("selection.lower", localized.selectionLower, english.selectionLower),
                ("selection.titleCase", localized.selectionTitleCase, english.selectionTitleCase),
                ("selection.count", localized.selectionCount, english.selectionCount),
            ] {
                let row = rows.first { $0.id == id }
                suite.expect(row?.title == title && row.map {
                    CommandBarSearch.matches(title: $0.title, keywords: $0.keywords, query: englishTitle)
                } == true, "selection action \(id) keeps its localized title and English search in \(language)")
            }
        }

        let caseIDs: Set<String> = ["selection.upper", "selection.lower", "selection.titleCase"]
        for count in [4_999, 5_000, 100_000] {
            let exact = String(repeating: " ", count: count) + "a"
            let bounded = Catalog.selectionEntries("a", exactly: exact, bar: strings, useInSearch: { _ in })
            suite.expect(bounded.contains { caseIDs.contains($0.id) } == (exact.count <= 5_000),
                         "the replacement limit includes all \(count) surrounding spaces")
            if exact.count <= 5_000 {
                bounded.first { $0.id == "selection.upper" }?.run(nil)
                suite.expect(Catalog.typed.last == exact.localizedUppercase,
                             "a selection at the insertion limit retains every character")
            }
            suite.expect(bounded.contains { $0.id == "selection.copy" }
                         && bounded.contains { $0.id == "selection.search" },
                         "long exact selections retain actions that do not type over them")
        }
        let markers = Catalog.selectionEntries("hello", exactly: "hello", typesOver: false,
                                                bar: strings, useInSearch: { _ in })
        suite.expect(!markers.contains { caseIDs.contains($0.id) }
                     && markers.contains { $0.id == "selection.copy" },
                     "text marker selections offer read actions without unsafe case replacement")
        let fallback = Catalog.selectionEntries("hello", bar: strings, useInSearch: { _ in })
        fallback.first { $0.id == "selection.upper" }?.run(nil)
        suite.expect(Catalog.typed.last == "HELLO",
                     "callers without an exact selection keep the original case behavior")
        suite.expect(Catalog.selectionEntries("", bar: strings, useInSearch: { _ in }).isEmpty,
                     "empty selections do not produce rows")
    }
}
