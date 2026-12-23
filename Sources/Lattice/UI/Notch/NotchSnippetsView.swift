// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The Dynamic Island presentation for Text Snippets: grouped by folder,
/// filterable via search, navigable with arrow keys, and insertable via Return,
/// click, or ⌘1–9 position shortcuts.
struct NotchSnippetsView: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    @ObservedObject private var library = SnippetLibraryService.shared
    @ObservedObject private var l10n = L10n.shared
    @FocusState private var searching: Bool
    @State private var searchOpen = false
    @State private var highlightedID: UUID?
    @State private var hoveredID: UUID?
    @State private var copiedID: UUID?
    @Environment(\.notchSettingsPreview) private var preview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let rowHeight: CGFloat = 38

    private var text: SnippetFeatureStrings { FeatureStrings.snippets(l10n.language) }
    private var searchAnimation: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.26, extraBounce: 0)
    }

    var body: some View {
        VStack(spacing: searchOpen ? NotchLayout.rowSpacing : 0) {
            searchField
            content
        }
        .animation(searchAnimation, value: searchOpen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .notchBand(trailing: {
            HStack(spacing: 6) {
                NotchIconButton(symbol: "plus.circle", title: text.addButton) { openSnippetSettings(adding: true) }
                NotchIconButton(symbol: "magnifyingglass", title: text.librarySearchPlaceholder, selected: searchOpen) {
                    if searchOpen { closeSearch() } else { openSearch() }
                }
                .focusable(false)
            }
        })
        .background {
            if !preview {
                SnippetKeyMonitor(handleKey: handleKey, composed: {
                    withAnimation(searchAnimation) { searchOpen = true }
                })
                    .frame(width: 0, height: 0)
            }
        }
        .onAppear(perform: appeared)
        .onChange(of: searchOpen) { _, open in
            guard !preview else { return }
            service.setPageLayer(.snippets, close: open ? { closeSearch() } : nil)
        }
        .onChange(of: library.query) { _, query in
            // Text that reaches the hidden field, pasted into it too, shows it.
            if !preview, !query.isEmpty, !searchOpen { openSearch() }
        }
        .onChange(of: searching) { _, focused in
            if !focused, library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                withAnimation(searchAnimation) { searchOpen = false }
            }
        }
        .onChange(of: library.rows.map(\.id)) { _, rows in
            if let highlighted = highlightedID, !rows.contains(highlighted) {
                highlightedID = rows.first
            } else if highlightedID == nil {
                highlightedID = rows.first
            }
        }
        .onDisappear {
            if !preview { service.setPageLayer(.snippets, close: nil) }
        }
    }

    @ViewBuilder
    private var content: some View {
        let trimmed = library.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !library.rows.isEmpty {
            listView
        } else if !trimmed.isEmpty {
            NotchEmptyView(symbol: "magnifyingglass", message: text.libraryNoResults) {
                NotchPillButton(title: text.addButton, prominent: false) {
                    openSnippetSettings(adding: true)
                }
            }
            .frame(maxHeight: .infinity)
        } else {
            let none = library.snippets.isEmpty
            NotchEmptyView(symbol: "text.badge.plus", message: none ? text.emptyList : text.libraryEmpty) {
                NotchPillButton(title: none ? text.addButton : text.manageButton, prominent: none) {
                    openSnippetSettings(adding: none)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var listView: some View {
        let places = Dictionary(uniqueKeysWithValues: library.rows.enumerated().map { ($0.element.id, $0.offset) })
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: NotchLayout.toolSpacing) {
                    ForEach(Array(library.sections.enumerated()), id: \.element.folder) { index, section in
                        if !section.folder.isEmpty {
                            folderHeader(section.folder, topPadding: index == 0 ? 0 : 6)
                        } else if index > 0 {
                            // Snippets in no folder close the list, apart
                            // from the last folder's.
                            Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
                                .padding(.horizontal, 14).padding(.vertical, 4)
                        }
                        ForEach(section.snippets) { snippet in
                            snippetRow(snippet, place: places[snippet.id] ?? .max)
                                .id(snippet.id)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.never)
            .notchScrollEdgeFade()
            .onChange(of: highlightedID) { _, id in
                // The pointer picks a row that already shows; only the
                // keyboard needs the list to follow.
                guard let id, id != hoveredID else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) {
                    proxy.scrollTo(id)
                }
            }
        }
    }

    private func folderHeader(_ name: String, topPadding: CGFloat) -> some View {
        Text(name)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)
            .padding(.leading, 14).padding(.top, topPadding)
            .accessibilityAddTraits(.isHeader)
    }

    /// One line: what it is called, what it types and its trigger. The place at
    /// the end shows ⌘ and its number, and Copy while the pointer is on the row,
    /// at one width so nothing shifts.
    private func snippetRow(_ snippet: TextSnippet, place: Int) -> some View {
        let highlighted = highlightedID == snippet.id
        let hovered = hoveredID == snippet.id
        let copied = copiedID == snippet.id
        let labels = SnippetFeatureStrings.copyLabels(for: l10n.language)
        return HStack(spacing: 2) {
            Button { library.insert(snippet) } label: {
                HStack(spacing: 8) {
                    Text(snippet.title)
                        .font(.system(size: 12.5, weight: .medium, design: snippet.name.isEmpty ? .monospaced : .default))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Text(snippet.preview)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(highlighted ? 0.65 : 0.45))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !snippet.name.isEmpty { SnippetTriggerChip(trigger: snippet.trigger) }
                }
                .padding(.leading, 14)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(NotchButtonStyle(lifts: false, highlights: false))
            ZStack {
                if hovered || copied {
                    NotchIconButton(symbol: copied ? "checkmark" : "doc.on.doc",
                                    title: copied ? labels.copied : labels.copyExpansion,
                                    tint: copied ? .green : nil) { copyExpansion(of: snippet) }
                } else if highlighted, place >= 9 {
                    Image(systemName: "return")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                } else if place < 9 {
                    Text("⌘\(place + 1)")
                        .font(.system(size: 9.5, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.tertiary).accessibilityHidden(true)
                }
            }
            .frame(width: 34)
            .padding(.trailing, 4)
        }
        .frame(height: Self.rowHeight)
        .modifier(NotchControlSurface(cornerRadius: Self.rowHeight / 2, selected: highlighted))
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(.white.opacity(highlighted ? 0.3 : 0), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .onHover { inside in
            if inside {
                hoveredID = snippet.id
                highlightedID = snippet.id
            } else if hoveredID == snippet.id {
                hoveredID = nil
            }
        }
        .contextMenu {
            Button(labels.copyExpansion) { copyExpansion(of: snippet) }
            Divider()
            Button(text.manageButton) { openSnippetSettings() }
        }
        .accessibilityAction(named: Text(labels.copyExpansion)) { copyExpansion(of: snippet) }
    }

    /// The search field stays mounted and focused while it is hidden, as on
    /// the clipboard page, so its editor and any input method get every key
    /// from the first one. The magnifier or typing shows it.
    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(text.librarySearchPlaceholder, text: $library.query)
                .textFieldStyle(.plain).font(.system(size: 12)).focused($searching)
            if !library.query.isEmpty {
                Button { library.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).frame(height: NotchLayout.clipboardSearchHeight)
        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(searching ? 0.34 : 0.12), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.15), value: searching)
        .scaleEffect(searchOpen ? 1 : 0.96, anchor: .top)
        .frame(height: searchOpen ? NotchLayout.clipboardSearchHeight : 0, alignment: .top)
        // Never clipped: it fades over the rows as they make room.
        .opacity(searchOpen ? 1 : 0)
        .allowsHitTesting(searchOpen)
        .accessibilityHidden(!searchOpen)
    }

    private func openSearch() {
        withAnimation(searchAnimation) { searchOpen = true }
        searching = true
    }

    /// The hidden field keeps the focus, so the next key starts a new search.
    private func closeSearch() {
        library.query = ""
        withAnimation(searchAnimation) { searchOpen = false }
        searching = true
    }

    private func appeared() {
        guard !preview else { return }
        library.reloadSnippets()
        library.query = ""
        searchOpen = false
        highlightedID = library.rows.first?.id
        searching = true
    }

    private func openSnippetSettings(adding: Bool = false) {
        service.collapse()
        library.openSettings(adding: adding)
    }

    private func copyExpansion(of snippet: TextSnippet) {
        let clipboard = TextSnippetSupport.needsClipboard(snippet.replacement)
            ? NSPasteboard.general.string(forType: .string) : nil
        let expanded = TextSnippetSupport.expand(snippet.replacement, date: Date(), clipboard: clipboard)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.declareLatticeSource()
        NSPasteboard.general.setString(expanded, forType: .string)
        withAnimation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.7)) {
            copiedID = snippet.id
        }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if copiedID == snippet.id { await MainActor.run { copiedID = nil } }
        }
    }

    private func handleKey(keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags,
                           composing: Bool, editing: Bool) -> Bool {
        if modifiers.contains(.command), let index = SnippetLibraryService.digitIndex(for: keyCode) {
            let rows = library.rows
            if rows.indices.contains(index) { library.insert(rows[index]); return true }
        }
        if !modifiers.isDisjoint(with: [.command, .control, .option]) || composing { return false }
        switch Int(keyCode) {
        case kVK_UpArrow: moveHighlight(by: -1); return true
        case kVK_DownArrow: moveHighlight(by: 1); return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if let snippet = library.rows.first(where: { $0.id == highlightedID }) {
                library.insert(snippet)
                return true
            }
            return false
        default:
            let typed = !characters.isEmpty && !characters.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && characters.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value) }
            if typed {
                if !searchOpen { withAnimation(searchAnimation) { searchOpen = true } }
                // The focus Tab took elsewhere comes back for the keys that follow.
                if !editing { searching = true }
            }
            // The key itself goes on to the field, never into the query as it
            // is: with an input method it only starts a word.
            return false
        }
    }

    private func moveHighlight(by offset: Int) {
        let rows = library.rows
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == highlightedID } ?? 0
        let next = min(max(current + offset, 0), rows.count - 1)
        highlightedID = rows[next].id
    }
}
