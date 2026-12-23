// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The tools of a note, on one capsule that floats over its text: the marks that format it, then the
/// formatted reading and Copy. Written once for the pad and the island, so a
/// mark added here shows up in both, labelled and ordered the same way.
struct ScratchpadToolbar: View {
    let host: ScratchpadHost
    /// The island edits through its own text view; the floating pad lets the
    /// service find the one belonging to its panel.
    var editor: () -> NSTextView? = { nil }

    @ObservedObject private var service = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DefaultsKey.scratchpadShowsFormatting) private var showsFormatting = true
    @State private var copied = false

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }
    static func height(_ host: ScratchpadHost) -> CGFloat { host == .pad ? 36 : 32 }
    static func margin(_ host: ScratchpadHost) -> CGFloat { host == .pad ? 10 : 6 }
    /// What the text keeps free under its last line, so that line can always
    /// be scrolled clear of the tools.
    static func room(_ host: ScratchpadHost) -> CGFloat { height(host) + margin(host) + 12 }

    var body: some View {
        HStack(spacing: 0) {
            if showsFormatting {
                ScratchpadMarkRow(host: host, language: l10n.language, editor: editor)
                    .equatable()
                    .disabled(service.isPreviewing)
                ScratchpadToolDivider()
            }
            button(symbol: service.isPreviewing ? "pencil" : "eye",
                   title: service.isPreviewing ? text.editText : text.previewFormatting,
                   selected: service.isPreviewing) { service.togglePreview() }
                .disabled(service.text.isEmpty)
            button(symbol: copied ? "checkmark" : "doc.on.doc", title: copied ? text.copied : text.copyAll) {
                service.copyAll()
                copied = true
            }
            .disabled(service.text.isEmpty)
        }
        .padding(.horizontal, 6)
        .frame(height: Self.height(host))
        .modifier(ScratchpadSurface(host: host, cornerRadius: Self.height(host) / 2))
        .frame(maxWidth: .infinity, alignment: showsFormatting ? .center : .trailing)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: service.isPreviewing)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: service.text.isEmpty)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { copied = false }
        }
    }

    private func button(symbol: String, title: String, selected: Bool = false,
                        action: @escaping () -> Void) -> some View {
        ScratchpadToolButton(host: host, symbol: symbol, title: title, selected: selected, action: action)
    }
}

/// The marks, apart from the rest of the tools: nothing about them changes
/// while a note is typed, so no keystroke lays them out again.
private struct ScratchpadMarkRow: View, Equatable {
    let host: ScratchpadHost
    let language: AppLanguage
    let editor: () -> NSTextView?

    /// Words, lists, then blocks.
    private static let groups: [[ScratchpadMark]] = [
        [.heading, .bold, .italic, .strikethrough], [.bullet, .numbered, .task], [.quote, .code, .link],
    ]

    static func == (a: Self, b: Self) -> Bool { a.host == b.host && a.language == b.language }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            marks
            ScrollView(.horizontal) { marks }
                .scrollIndicators(.hidden)
                .notchScrollEdgeFade(.horizontal)
        }
    }

    private var marks: some View {
        let text = FeatureStrings.scratchpad(language)
        return HStack(spacing: 0) {
            ForEach(Array(Self.groups.enumerated()), id: \.offset) { index, group in
                if index > 0 { ScratchpadToolDivider() }
                ForEach(group, id: \.self) { mark in
                    ScratchpadToolButton(host: host, symbol: mark.symbol, glyph: mark.glyph, title: text.label(for: mark)) {
                        ScratchpadService.shared.apply(mark, through: editor())
                    }
                }
            }
        }
    }
}

private struct ScratchpadToolDivider: View {
    var body: some View {
        Capsule().fill(.primary.opacity(0.12)).frame(width: 1, height: 14).padding(.horizontal, 4)
            .accessibilityHidden(true)
    }
}

private struct ScratchpadToolButton: View {
    let host: ScratchpadHost
    let symbol: String
    var glyph: String?
    let title: String
    var selected = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let side: CGFloat = host == .pad ? 26 : 24
        Button(action: action) {
            Group {
                // A letter where one says the thing better than any glyph:
                // every symbol for a heading reads as font size instead.
                if let glyph {
                    Text(verbatim: glyph).font(.system(size: 13, weight: .semibold))
                } else {
                    Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                        .contentTransition(.symbolEffect(.replace))
                        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: symbol)
                }
            }
            .foregroundStyle(.primary.opacity(selected ? 1 : 0.7))
            .frame(width: side, height: side)
            .background(.primary.opacity(selected ? 0.12 : 0), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: side / 2))
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A note's text with its tools over it. What scrolls down to them grows faint
/// on the way and is gone by their middle, so no line is cut and none is read
/// through a button. The top edge is soft over the text's own inset, where
/// nothing stands until the note is scrolled.
struct ScratchpadToolbarOverlay: ViewModifier {
    let host: ScratchpadHost
    /// None while the find bar stands at the top.
    var topFade: CGFloat = 0
    var editor: () -> NSTextView? = { nil }

    func body(content: Content) -> some View {
        let height = ScratchpadToolbar.height(host), margin = ScratchpadToolbar.margin(host)
        content
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: topFade)
                    Rectangle()
                    LinearGradient(stops: [.init(color: .black, location: 0),
                                           .init(color: .black.opacity(0.85), location: 0.3),
                                           .init(color: .black.opacity(0.3), location: 0.7),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: height / 2 + 18)
                    Color.clear.frame(height: height / 2 + margin)
                }
            }
            .overlay(alignment: .bottom) {
                ScratchpadToolbar(host: host, editor: editor)
                    .padding(.horizontal, margin)
                    .padding(.bottom, margin)
            }
    }
}
