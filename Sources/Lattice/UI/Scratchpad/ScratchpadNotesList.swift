// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Every note in one list, the pinned ones first and then the latest edited.
/// A row opens its note; what else can be done with it is under the pointer
/// and in its menu.
struct ScratchpadNotesList: View {
    let host: ScratchpadHost
    var window: () -> NSWindow? = { nil }

    @ObservedObject private var service = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searching: Bool

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }
    private var inset: CGFloat { host == .pad ? 12 : 0 }

    var body: some View {
        let notes = ScratchpadSupport.summaries(of: service.pads, matching: service.query, untitled: text.newNote)
        VStack(spacing: 8) {
            if service.searchOpen {
                searchField(first: notes.first?.id)
                    .padding(.horizontal, inset)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            ZStack {
                if notes.isEmpty {
                    empty(searching: service.hasNotes)
                        .transition(Self.swap)
                } else {
                    list(notes)
                        .transition(Self.swap)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(ScratchpadMotion.search(reduceMotion), value: service.searchOpen)
        .animation(ScratchpadMotion.rows(reduceMotion), value: notes.map(\.id))
        .onChange(of: service.searchSerial) { _, _ in searching = true }
        // Left empty, the field goes once the keyboard does.
        .onChange(of: searching) { _, focused in
            if !focused, service.query.allSatisfy(\.isWhitespace) { service.closeSearch() }
        }
    }

    /// The list and what stands in for it never show through each other.
    private static let swap = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.08)),
        removal: .opacity.animation(.easeOut(duration: 0.08)))

    private func list(_ notes: [ScratchpadNoteSummary]) -> some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(notes) { note in
                    ScratchpadNoteRow(note: note, host: host, window: window)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                }
            }
            .padding(.horizontal, host == .pad ? 8 : 0)
            .padding(.bottom, 10)
        }
        .scrollIndicators(.never)
        .notchScrollEdgeFade()
    }

    private func searchField(first: UUID?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(text.searchNotes, text: $service.query)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($searching)
                .onSubmit {
                    if let first, !service.query.isEmpty { service.openNote(first) }
                }
            if !service.query.isEmpty {
                Button { service.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.s.menuClose)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: host == .pad ? 30 : 28)
        .modifier(ScratchpadSurface(host: host, cornerRadius: host == .pad ? 15 : 14))
        .contentShape(Rectangle())
        .onTapGesture { searching = true }
        .onAppear { DispatchQueue.main.async { searching = true } }
    }

    private func empty(searching: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: searching ? "magnifyingglass" : "note.text")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(searching ? text.noMatches : text.emptyTitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            // The island has the button right above, and no room under it.
            if !searching, host == .pad {
                Button { service.createPad(defaultName: text.pageTitle) } label: {
                    Text(text.newNote)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(.primary.opacity(0.1), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 14))
            }
        }
        .padding(.bottom, host == .pad ? 24 : 0)
    }
}

/// One note: what it is called, when it was last edited and how it goes on.
private struct ScratchpadNoteRow: View {
    let note: ScratchpadNoteSummary
    let host: ScratchpadHost
    let window: () -> NSWindow?

    @ObservedObject private var service = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    @State private var anchor = NotchMenuAnchor()

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }
    private var renaming: Bool { service.renamingID == note.id }
    private var pad: ScratchpadPad? { service.pads.first { $0.id == note.id } }

    var body: some View {
        Button { if !renaming { service.openNote(note.id) } } label: { label }
            .buttonStyle(RowStyle(hovered: hovered))
            .overlay(alignment: .trailing) { controls }
            // Always there: the menu may be opened without a pointer over the row.
            .background(alignment: .trailing) { NotchMenuAnchorView(anchor: anchor).frame(width: 70) }
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : .smooth(duration: 0.16), value: hovered)
            .contextMenu { menu }
            .accessibilityAction(named: Text(note.isPinned ? text.unpinNote : text.pinNote)) {
                service.setPinned(note.id, !note.isPinned)
            }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 3) {
            Group {
                if renaming, let pad {
                    ScratchpadRenameField(pad: pad, title: note.title)
                } else {
                    Text(note.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .frame(height: 16)
            HStack(spacing: 6) {
                if let date = note.modifiedAt {
                    Text(Self.date(date, locale: l10n.language.formattingLocale()))
                        .foregroundStyle(.primary.opacity(0.75))
                        .layoutPriority(1)
                }
                Text(note.preview.isEmpty ? text.noText : note.preview)
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 11.5))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 12)
        .padding(.trailing, hovered && !renaming ? 70 : note.isPinned ? 34 : 12)
        .padding(.vertical, host == .pad ? 9 : 7)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private var controls: some View {
        ZStack(alignment: .trailing) {
            if note.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.trailing, 14)
                    .opacity(hovered ? 0 : 1)
                    .accessibilityLabel(text.pinNote)
            }
            // Made only under the pointer: a page of rows has to appear in one
            // frame for the list to slide in smoothly.
            if hovered, !renaming {
                HStack(spacing: 2) {
                    NotchIconButton(symbol: note.isPinned ? "pin.slash" : "pin",
                                    title: note.isPinned ? text.unpinNote : text.pinNote) {
                        service.setPinned(note.id, !note.isPinned)
                    }
                    CaptureDeleteConfirmationButton(presentation: .control, title: text.deleteNote) {
                        service.deleteNote(note.id)
                    }
                }
                .padding(.trailing, 8)
                .transition(.opacity)
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var menu: some View {
        if let pad {
            Button(note.isPinned ? text.unpinNote : text.pinNote) { service.setPinned(note.id, !note.isPinned) }
            Button(text.renameNote) { service.renamingID = note.id }
            Button(text.copyAll) { service.copy(pad.text) }
            Divider()
            Menu(text.export) {
                ForEach(ScratchpadExportFormat.allCases, id: \.self) { format in
                    Button(text.name(of: format)) { service.export(pad, as: format, from: window()) }
                }
            }
            Button(text.share) {
                DispatchQueue.main.async { service.share(pad, from: anchor.view) }
            }
            Divider()
            // The menu asks twice as well: nothing brings a note back.
            Menu(text.deleteNote) {
                Button(CaptureInterfaceStrings.localized(l10n.language).confirmDelete, role: .destructive) {
                    service.deleteNote(note.id)
                }
            }
        }
    }

    /// The time today, "Yesterday", then the date.
    private static func date(_ date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        let today = Calendar.current.isDateInToday(date)
        formatter.dateStyle = today ? .none : .short
        formatter.timeStyle = today ? .short : .none
        formatter.doesRelativeDateFormatting = !today
        return formatter.string(from: date)
    }

    private struct RowStyle: ButtonStyle {
        let hovered: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(.primary.opacity(configuration.isPressed ? 0.12 : hovered ? 0.07 : 0),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
