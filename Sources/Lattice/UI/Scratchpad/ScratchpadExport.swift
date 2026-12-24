// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit

/// What a note becomes as a file. Markdown and plain text are the note as it
/// was written; rich text and PDF are its formatted reading, always on light
/// paper whatever the Mac looks like.
enum ScratchpadExport {
    static func data(for text: String, as format: ScratchpadExportFormat) throws -> Data {
        switch format {
        case .markdown, .plainText:
            return Data(text.utf8)
        case .richText:
            let content = formatted(text)
            guard let data = content.rtf(from: NSRange(location: 0, length: content.length),
                                         documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
            else { throw CocoaError(.fileWriteUnknown) }
            return data
        case .pdf:
            return try pdf(of: formatted(text), paper: NSPrintInfo.shared.paperSize)
        }
    }

    /// The reading with nothing left that only works on screen: checkboxes as
    /// characters, and colours fixed to what they are on white.
    static func formatted(_ text: String) -> NSAttributedString {
        let content = NSMutableAttributedString(attributedString: MarkdownPreview.rendered(
            ScratchpadSupport.markdownPreview(text), base: 12, taskStates: (done: "", notDone: "")))
        let whole = NSRange(location: 0, length: content.length)
        content.enumerateAttribute(.attachment, in: whole, options: .reverse) { value, range, _ in
            guard let box = value as? TaskBoxAttachment else { return }
            var attributes = content.attributes(at: range.location, effectiveRange: nil)
            attributes[.attachment] = nil
            attributes[.link] = nil
            content.replaceCharacters(in: range, with: NSAttributedString(string: box.checked ? "☑" : "☐",
                                                                          attributes: attributes))
        }
        content.enumerateAttribute(.link, in: NSRange(location: 0, length: content.length)) { value, range, _ in
            if (value as? URL)?.scheme == ScratchpadSupport.taskScheme { content.removeAttribute(.link, range: range) }
        }
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            for key in [NSAttributedString.Key.foregroundColor, .backgroundColor] {
                content.enumerateAttribute(key, in: NSRange(location: 0, length: content.length)) { value, range, _ in
                    guard let color = (value as? NSColor)?.usingColorSpace(.sRGB) else { return }
                    // Black text rather than the screen's slightly clear one.
                    let paper = NSColor.white.usingColorSpace(.sRGB)?.blended(withFraction: color.alphaComponent,
                                                                              of: color.withAlphaComponent(1))
                    content.addAttribute(key, value: paper ?? color, range: range)
                }
            }
        }
        return content
    }

    /// Lays the text out in one container per page, so no line is ever cut
    /// between two.
    private static func pdf(of content: NSAttributedString, paper: NSSize) throws -> Data {
        let margin: CGFloat = 56
        let page = NSSize(width: paper.width - margin * 2, height: paper.height - margin * 2)
        let storage = NSTextStorage(attributedString: content)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: paper)
        guard page.width > 0, page.height > 0, let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil)
        else { throw CocoaError(.fileWriteUnknown) }

        repeat {
            let container = NSTextContainer(size: page)
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            let glyphs = layout.glyphRange(for: container)
            context.beginPDFPage(nil)
            context.translateBy(x: 0, y: paper.height)
            context.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            let origin = NSPoint(x: margin, y: margin)
            layout.drawBackground(forGlyphRange: glyphs, at: origin)
            layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
            NSGraphicsContext.restoreGraphicsState()
            context.endPDFPage()
            // A page nothing fits on would add more forever, or leave the
            // rest of the note out unsaid.
            if glyphs.length == 0 {
                guard layout.numberOfGlyphs == 0 else { throw CocoaError(.fileWriteUnknown) }
                break
            }
        } while NSMaxRange(layout.glyphRange(for: layout.textContainers[layout.textContainers.count - 1])) < layout.numberOfGlyphs
        context.closePDF()
        return data as Data
    }
}
