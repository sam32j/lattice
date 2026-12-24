// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit

/// Draws a note's Markdown as it is written: headings larger, bold in bold, a
/// done task struck through, and the marks themselves dimmed but still there
/// to edit. Only attributes change, never the text, so the note stays the
/// plain Markdown it is saved as and undo has nothing extra to take back.
struct ScratchpadTextStyler {
    let fontSize: CGFloat
    let textColor: NSColor

    /// A paste past this stays plain: a note that long is a file, and styling
    /// all of it would hold up the opening.
    static let longestStyledText = 200_000

    private static func pattern(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern)
    }
    private static let heading = pattern(#"^(#{1,6})[ \t]+(?=\S)"#)
    private static let line = pattern(#"^([ \t]*(?:>[ \t]*)*)((?:[-*+]|\d+[.)])[ \t]+(?:\[([ xX]?)\](?:[ \t]+|$))?)?"#)
    private static let rule = pattern(#"^[ \t]*(?:-{3,}|\*{3,}|_{3,})[ \t]*$"#)
    private static let fence = pattern(#"^[ \t]*```"#)
    // No one opens code with more marks than this, and each length met in a
    // line may have it searched to the end.
    private static let code = pattern(#"(?<!`)(`{1,8})(?!`)(.+?)(?<!`)\1(?!`)"#)
    private static let bold = pattern(#"(?<!\\)(?<!\*\*)(\*\*)(?=[^\s*])(.+?)(?<=\S)(\*\*)(?!\*(?!\*))"#)
    private static let italic = pattern(#"(?<![\\*\w])(\*)(?=[^\s*]|\*\*\S)(.+?)(?<=\S)(\*)(?![*\w])"#)
    private static let strikethrough = pattern(#"(?<![\\~])(~~)(?=[^\s~])(.+?)(?<=\S)(~~)(?!~)"#)
    private static let link = pattern(#"(?<!\\)(!?\[)([^\]\n]*)(\]\([^)\s]*\))"#)

    var base: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: fontSize), .foregroundColor: textColor, .paragraphStyle: paragraph()]
    }

    private var markColor: NSColor { faded(0.32) }
    private var quietColor: NSColor { faded(0.6) }

    /// The text's colour, clearer. A system colour made clear on its own keeps
    /// the light or dark it was asked in, so this one is asked as it is drawn.
    private func faded(_ opacity: CGFloat) -> NSColor {
        let color = textColor
        return NSColor(name: nil) { appearance in
            var resolved = color
            appearance.performAsCurrentDrawingAppearance {
                resolved = color.usingColorSpace(.sRGB) ?? color
            }
            return resolved.withAlphaComponent(opacity)
        }
    }

    private func paragraph(indent: CGFloat = 0, before: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        style.headIndent = indent
        style.paragraphSpacingBefore = before
        return style
    }

    /// Restyles the paragraphs `edited` touches, or the whole text without
    /// one. A code fence reaches past its own paragraph, so a note with one is
    /// always read from the top, and so is one that just lost its last. Says
    /// whether the text has one now.
    @discardableResult
    func style(_ storage: NSTextStorage, edited: NSRange? = nil, hadFence: Bool = false) -> Bool {
        let text = storage.string as NSString
        guard text.length > 0 else { return false }
        let whole = NSRange(location: 0, length: text.length)
        storage.beginEditing()
        defer { storage.endEditing() }
        guard text.length <= Self.longestStyledText else {
            storage.setAttributes(base, range: edited.map { NSIntersectionRange($0, whole) } ?? whole)
            return false
        }
        let hasFence = text.range(of: "```").location != NSNotFound
        var range = whole
        if let edited, !hasFence, !hadFence {
            let start = min(edited.location, text.length)
            range = text.paragraphRange(for: NSRange(location: start, length: min(edited.length, text.length - start)))
        }
        guard range.length > 0 else { return hasFence }
        storage.setAttributes(base, range: range)
        var inFence = false
        text.enumerateSubstrings(in: range, options: [.byParagraphs]) { line, lineRange, _, _ in
            guard let line else { return }
            let local = NSRange(location: 0, length: lineRange.length)
            if Self.fence?.firstMatch(in: line, range: local) != nil {
                inFence.toggle()
                storage.addAttributes([.font: mono, .foregroundColor: markColor], range: lineRange)
            } else if inFence {
                storage.addAttributes([.font: mono, .foregroundColor: quietColor], range: lineRange)
            } else {
                styleLine(line, at: lineRange, in: storage)
            }
        }
        return hasFence
    }

    private var mono: NSFont { .monospacedSystemFont(ofSize: max(9, fontSize - 1), weight: .regular) }

    private func styleLine(_ line: String, at range: NSRange, in storage: NSTextStorage) {
        let local = NSRange(location: 0, length: range.length)
        func moved(_ inner: NSRange) -> NSRange { NSRange(location: range.location + inner.location, length: inner.length) }
        func dim(_ inner: NSRange) {
            guard inner.location != NSNotFound, inner.length > 0 else { return }
            storage.addAttribute(.foregroundColor, value: markColor, range: moved(inner))
        }

        if Self.rule?.firstMatch(in: line, range: local) != nil { return dim(local) }
        var content = local
        if let match = Self.heading?.firstMatch(in: line, range: local) {
            // The same steps above the body the formatted reading takes.
            let level = match.range(at: 1).length
            let size = fontSize + (level == 1 ? 5 : level == 2 ? 3 : 1)
            storage.addAttributes([
                .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                .paragraphStyle: paragraph(before: range.location == 0 ? 0 : 4),
            ], range: moved(local))
            dim(match.range)
            content = NSRange(location: match.range.length, length: local.length - match.range.length)
        } else if let match = Self.line?.firstMatch(in: line, range: local), match.range.length > 0 {
            content = NSRange(location: match.range.length, length: local.length - match.range.length)
            let marker = (line as NSString).substring(with: match.range)
            let marks = match.range(at: 2)
            if marks.location != NSNotFound || marker.contains(">") {
                let width = (marker as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: fontSize)]).width
                storage.addAttribute(.paragraphStyle, value: paragraph(indent: width), range: moved(local))
                dim(match.range)
            }
            let box = match.range(at: 3)
            if marker.contains(">") {
                storage.addAttribute(.foregroundColor, value: quietColor, range: moved(content))
            }
            if box.location != NSNotFound, ["x", "X"].contains((line as NSString).substring(with: box)) {
                storage.addAttributes([
                    .foregroundColor: faded(0.45),
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .strikethroughColor: markColor,
                ], range: moved(content))
            }
        }
        styleInline(line, in: content, dim: dim, moved: moved, storage: storage)
    }

    private func styleInline(_ line: String, in content: NSRange, dim: (NSRange) -> Void,
                             moved: (NSRange) -> NSRange, storage: NSTextStorage) {
        guard content.length > 0 else { return }
        // What is inside a code span is code, whatever it looks like.
        let codes = Self.code?.matches(in: line, range: content) ?? []
        for match in codes {
            storage.addAttributes([.font: mono, .backgroundColor: faded(0.08)], range: moved(match.range))
            let marks = match.range(at: 1).length
            dim(NSRange(location: match.range.location, length: marks))
            dim(NSRange(location: NSMaxRange(match.range) - marks, length: marks))
        }
        func each(_ pattern: NSRegularExpression?, _ body: (NSTextCheckingResult) -> Void) {
            for match in pattern?.matches(in: line, range: content) ?? []
            where !codes.contains(where: { NSIntersectionRange($0.range, match.range).length > 0
                && !(match.range.location < $0.range.location && NSMaxRange(match.range) > NSMaxRange($0.range)) }) {
                body(match)
            }
        }
        each(Self.bold) { match in
            addTrait(.boldFontMask, in: moved(match.range(at: 2)), storage: storage)
            dim(match.range(at: 1)); dim(match.range(at: 3))
        }
        each(Self.italic) { match in
            addTrait(.italicFontMask, in: moved(match.range(at: 2)), storage: storage)
            dim(match.range(at: 1)); dim(match.range(at: 3))
        }
        each(Self.strikethrough) { match in
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: moved(match.range(at: 2)))
            dim(match.range(at: 1)); dim(match.range(at: 3))
        }
        each(Self.link) { match in
            storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: moved(match.range(at: 2)))
            dim(match.range(at: 1)); dim(match.range(at: 3))
        }
    }

    private func addTrait(_ trait: NSFontTraitMask, in range: NSRange, storage: NSTextStorage) {
        storage.enumerateAttribute(.font, in: range) { value, range, _ in
            guard let font = value as? NSFont else { return }
            storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: trait), range: range)
        }
    }
}
