// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The snippet library panel: a search field with the way to the settings, and
/// the snippets grouped by folder, one line each. Selection is driven by the service so the key monitor
/// (arrows, Enter, ⌘digits) and the mouse agree on one source of truth.
struct SnippetLibraryView: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var library = SnippetLibraryService.shared
    @FocusState private var searchFocused: Bool

    private var text: SnippetFeatureStrings {
        FeatureStrings.snippets(l10n.language)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            content
        }
        .frame(width: 460)
        .background(HUDBackdrop(cornerRadius: 22, contrast: .high))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onChange(of: library.presentationID) { _, _ in
            searchFocused = true
        }
        .onChange(of: library.query) { _, _ in
            library.refreshPanelLayout()
        }
        .onAppear {
            searchFocused = true
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(text.librarySearchPlaceholder, text: $library.query)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .focused($searchFocused)
            if !library.query.isEmpty {
                Button {
                    library.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.s.urlCleanerClearButton)
            }
            Button { library.openSettings() } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(text.manageButton)
            .accessibilityLabel(text.manageButton)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private var content: some View {
        let trimmed = library.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !library.rows.isEmpty {
            list
        } else if !trimmed.isEmpty {
            VStack {
                Text(text.libraryNoResults)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
        } else {
            emptyState
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.badge.plus")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text(library.snippets.isEmpty ? text.emptyList : text.libraryEmpty)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(library.snippets.isEmpty ? text.addButton : text.manageButton) {
                library.openSettings(adding: library.snippets.isEmpty)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private var list: some View {
        let places = Dictionary(uniqueKeysWithValues: library.rows.enumerated().map { ($0.element.id, $0.offset) })
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(library.sections.enumerated()), id: \.element.folder) { index, section in
                        if !section.folder.isEmpty {
                            folderHeader(section.folder, topPadding: index == 0 ? 4 : 10)
                        } else if index > 0 {
                            // Snippets in no folder close the list, apart
                            // from the last folder's.
                            Divider().padding(.horizontal, 10).padding(.vertical, 5)
                        }
                        ForEach(section.snippets) { snippet in
                            row(snippet, place: places[snippet.id] ?? .max)
                                .id(snippet.id)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(maxHeight: 330)
            .onChange(of: library.selectedID) { _, id in
                guard let id else { return }
                proxy.scrollTo(id)
            }
        }
    }

    private func folderHeader(_ name: String, topPadding: CGFloat) -> some View {
        Text(name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.top, topPadding)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ snippet: TextSnippet, place: Int) -> some View {
        let selected = library.selectedID == snippet.id
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            library.insert(snippet)
        } label: {
            HStack(spacing: 10) {
                Text(snippet.title)
                    .font(.system(size: 13, weight: .medium, design: snippet.name.isEmpty ? .monospaced : .default))
                    .lineLimit(1)
                    .layoutPriority(1)
                Text(snippet.preview)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !snippet.name.isEmpty { SnippetTriggerChip(trigger: snippet.trigger) }
                Group {
                    if place < 9 {
                        Text("⌘\(place + 1)").monospacedDigit()
                    } else if selected {
                        Image(systemName: "return")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .frame(width: 24, alignment: .trailing)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .contentShape(shape)
            .background(shape.fill(selected ? Color.accentColor.opacity(0.18) : .clear))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { library.select(snippet.id) }
        }
    }
}
