import Foundation

extension SettingsSearchSupport {
    static func fold(_ value: String) -> String {
        // No locale: Turkish folds a dotted I to a dotless one, which would
        // make this page search answer differently there.
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func matchRank(foldedQuery: String,
                          title: String,
                          keywords: [String],
                          aliases: [String] = [],
                          keywordAliases: [[String]] = []) -> MatchRank? {
        let foldedTitle = fold(title)
        if foldedTitle == foldedQuery { return .exactTitle }
        if foldedTitle.contains(foldedQuery) { return .title }
        if aliases.contains(where: { fold($0).contains(foldedQuery) }) { return .title }
        if keywords.contains(where: { fold($0).contains(foldedQuery) }) { return .keyword }
        if keywordAliases.contains(where: { $0.contains(where: { fold($0).contains(foldedQuery) }) }) { return .keyword }
        return nil
    }

    /// Returns the next selection index with deterministic wrapping.
    static func moveSelection(index: Int?, delta: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let current = clampedSelection(index: index, count: count)
            ?? (delta >= 0 ? count - 1 : 0)
        let remainder = (current + delta % count) % count
        return remainder >= 0 ? remainder : remainder + count
    }

    static func clampedSelection(index: Int?, count: Int) -> Int? {
        guard count > 0, let index else { return nil }
        return min(max(index, 0), count - 1)
    }

    /// Keeps the same result selected if it moved, otherwise clamps its old
    /// position to the new result count.
    static func reconciledSelection<ID: Equatable>(index: Int?,
                                                    previousIDs: [ID],
                                                    resultIDs: [ID]) -> Int? {
        guard !resultIDs.isEmpty else { return nil }
        guard let index else { return 0 }
        if previousIDs.indices.contains(index),
           let movedIndex = resultIDs.firstIndex(of: previousIDs[index]) {
            return movedIndex
        }
        return clampedSelection(index: index, count: resultIDs.count)
    }
}

/// Fixed-width Settings geometry with independently restorable height.
enum SettingsWindowSupport {
    /// Width is locked; only height can grow from its minimum.
    static let minContentWidth: Double = 772
    static let minContentHeight: Double = 528
    /// Tall default so every sidebar entry is visible on regular screens.
    static let preferredContentHeight: Double = 838

    static func isValidContentSize(width: Double, height: Double) -> Bool {
        width == minContentWidth && height >= minContentHeight
    }

    /// A saved size wins when it is at least the minimum (0 means unset);
    /// otherwise the tall default, capped to the screen's available height.
    static func initialContentSize(savedHeight: Double,
                                   availableHeight: Double) -> (width: Double, height: Double) {
        if savedHeight.isFinite && savedHeight >= minContentHeight {
            return (minContentWidth, savedHeight)
        }
        let height = min(preferredContentHeight, max(availableHeight, minContentHeight))
        return (minContentWidth, height)
    }

}
