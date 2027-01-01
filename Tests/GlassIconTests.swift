// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import Foundation

/// One plain symbol among the glass icons breaks the set it stands in, so
/// every name those places show has to have a drawing.
enum GlassIconTests {
    static func run(_ suite: TestSuite) {
        let sets: [(String, [String])] = [
            ("features", AppFeature.allCases.map(\.symbolName)),
            ("permissions", AppPermission.allCases.map(\.symbolName)),
            ("island pages", NotchModule.allCases.map(\.symbol)),
            ("island controls", NotchControlItem.allCases.map(\.symbol)),
            ("agent cards", NotchAgentCard.allCases.map(\.symbol)),
            ("Command Bar categories", CommandBarSource.allCases.map(\.symbolName)),
            ("window layouts", WindowLayoutAction.allCases.map(\.symbolName)),
            ("radial tools", RadialMenuTool.allCases.map(\.symbolName)),
            ("radial toggles", RadialMenuQuickToggle.allCases.map(\.symbolName)),
            ("radial media", RadialMenuMediaKey.allCases.map {
                RadialMenuItem(kind: .media, payload: $0.rawValue).defaultSymbolName
            }),
            ("hub tiles", written(in: "Sources/Lattice/UI/LatticeHub/LatticeHubMetadata.swift", #"return "([a-z0-9.]+)""#)),
            ("quick controls", written(in: "Sources/Lattice/UI/LatticeHub/LatticeHubControls.swift", #"(?:return|\?|:) "([a-z0-9.]+)""#)
                .filter { !$0.hasPrefix("exclamationmark") }),
            ("settings", settingsNames()),
        ]
        for (place, names) in sets {
            let plain = Set(names).filter { GlassIconDrawing.named($0) == nil }.sorted()
            suite.expect(!names.isEmpty && plain.isEmpty, "every icon of \(place) is drawn in glass, not \(plain)")
        }
        suite.expect(GlassIconDrawing.all.values.allSatisfy { !$0.pane.isEmpty || !$0.back.isEmpty },
                     "no drawing is empty")
        // A bolt before a battery says the Mac is charging.
        suite.expect(GlassIconDrawing.named(AppFeature.keepAwake.symbolName)?.back.isEmpty == true
                     && GlassIconDrawing.named(AppFeature.monitorPower.symbolName)?.back.isEmpty == false,
                     "keeping the Mac awake is the bolt alone, and its power has the battery")
        // A sixth is drawn narrower than the quarter in the same corner.
        let corners: [WindowLayoutAction] = [.topLeft, .topRight, .bottomLeft, .bottomRight, .topLeftSixth, .topCenterSixth,
                                             .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth]
        let places = corners.compactMap { GlassIconDrawing.named($0.symbolName)?.mark.boundingRect }
        suite.expect(places.count == corners.count && places.indices.allSatisfy { places.firstIndex(of: places[$0]) == $0 },
                     "no two corners of the screen share a drawing")
        for pair in GlassIconDrawing.pairs {
            let name = pair.off[0], start = GlassIconForm(name), end = GlassIconForm(pair.on[0])
            suite.expect(start?.name == end?.name && start?.progress == 0 && end?.progress == 1,
                         "\(name) moves between its two states instead of being replaced")
            suite.expect((pair.off + pair.on).allSatisfy { GlassIconDrawing.all[$0] == nil },
                         "\(name) is drawn in one place only")
        }
        for name in ["mic.slash.fill", "eye.slash.fill", "rectangle.slash"] {
            let widths = [0, 0.25, 0.5, 0.75, 1].map { GlassIconForm(name)?.drawing(at: $0).front.boundingRect.width ?? 0 }
            suite.expect(widths[0] == 0 && zip(widths, widths.dropFirst()).allSatisfy { $0 < $1 },
                         "the slash of \(name) is drawn on from nothing")
        }
        let frames = (0...62).map { GlassIconMotion(turns: 3 + CGFloat($0) / 62).parting }
        let steps = zip(frames, frames.dropFirst()).map { abs($1 - $0) }
        suite.expect(frames.first! < 0.001 && frames.last! < 0.001 && frames.max()! > 0.99,
                     "a picked icon parts its layers fully and ends where it began")
        suite.expect(steps.first! < 0.02 && steps.last! < 0.02 && steps.max()! < 0.1,
                     "and moves without a jerk, still at both ends")
    }

    private static func settingsNames() -> [String] {
        let folder = "Sources/Lattice/UI/Settings"
        let views = "SettingsRow|SettingsCard|SettingsSubpageRow|SettingsRowSymbol|SettingsChoiceTile|SettingsFeatureEmptyState|SettingsDirectoryItem|IndicatorListRow|DataPermissionsRow|GlassIcon"
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".swift") }.flatMap {
            written(in: folder + "/" + $0, #"(?:"# + views + #")\([^\n]*?(?:symbol|icon): "([a-z0-9.]+)""#)
                + written(in: folder + "/" + $0, #"SettingsRowSymbol\("([a-z0-9.]+)""#)
        }
    }

    private static func written(in path: String, _ pattern: String) -> [String] {
        guard let source = try? String(contentsOfFile: path, encoding: .utf8),
              let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        }
    }
}
