// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The scratchpad inside the island: its list of notes and the note that is
/// open trade places on the page, as they do in the floating pad, and the
/// island's top row holds what can be done with either. The tools for writing
/// float over the text.
struct NotchScratchpadView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var pad = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loadFailed = false
    @State private var editor = EditorHandle()
    /// Whether the list has fully taken the note's place, when the editor
    /// under it can hide.
    @State private var editorRests = false
    @State private var findBarShows = false
    @AppStorage(DefaultsKey.scratchpadTextSize) private var storedTextSize = ScratchpadSupport.defaultTextSize
    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }
    private var textSize: CGFloat { CGFloat(ScratchpadSupport.sanitizedTextSize(storedTextSize)) }
    private static let editorInset = NSSize(width: 8, height: 8)

    /// Holds the editor's text view so a change of note can aim the caret at
    /// it and a mark or a checkbox click can go through its undo. Weak, since
    /// the view belongs to the editor.
    private final class EditorHandle {
        weak var view: NSTextView?
    }

    var body: some View {
        Group {
            if loadFailed {
                NotchEmptyView(symbol: "exclamationmark.triangle", message: text.loadFailed)
            } else {
                ZStack {
                    note
                        .offset(x: pad.showsNotes && !reduceMotion ? ScratchpadMotion.travel : 0)
                        .opacity(pad.showsNotes ? 0 : 1)
                        .allowsHitTesting(!pad.showsNotes)
                        .accessibilityHidden(pad.showsNotes)
                    if pad.showsNotes {
                        ScratchpadNotesList(host: .island, window: { service.presentationWindow })
                            .transition(ScratchpadMotion.list(reduceMotion))
                    }
                }
                .animation(ScratchpadMotion.page(reduceMotion), value: pad.showsNotes)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notchBand(trailing: {
            if !loadFailed {
                if pad.showsNotes {
                    ScratchpadListActions(host: .island)
                } else {
                    ScratchpadNoteActions(host: .island, window: { service.presentationWindow })
                }
            }
        })
        .onAppear { loadFailed = !pad.loadForEmbedding() }
        .onDisappear { pad.commitEdits() }
        .onChange(of: pad.selectedPadID) { _, _ in
            DispatchQueue.main.async { focusEditor() }
        }
        .onChange(of: pad.isPreviewing) { _, previewing in
            guard let view = editor.view else { return }
            if previewing {
                pad.hideFindBar(in: view)
                if view.window?.firstResponder === view || PlainTextEditor.findBarHasKeyboard(in: view.window) {
                    view.window?.makeFirstResponder(nil)
                }
            } else {
                DispatchQueue.main.async {
                    // Preview closed the bar and took the keyboard, so a bar
                    // up now was opened by Command-F and a focused text was
                    // given the keyboard by Command-G, both on their way out
                    // of preview. Either keeps its focus and the match.
                    guard view.enclosingScrollView?.isFindBarVisible != true,
                          view.window?.firstResponder !== view else { return }
                    focusEditor()
                }
            }
        }
        .onChange(of: pad.showsNotes) { _, showsNotes in
            guard let view = editor.view else { return }
            if showsNotes {
                pad.hideFindBar(in: view)
                if view.window?.firstResponder === view { view.window?.makeFirstResponder(nil) }
            } else {
                DispatchQueue.main.async { focusEditor() }
            }
        }
        .task(id: pad.showsNotes) {
            guard pad.showsNotes else { editorRests = false; return }
            try? await Task.sleep(for: .seconds(ScratchpadMotion.settle))
            if !Task.isCancelled { editorRests = true }
        }
        // Esc puts away a search or a new name before it closes the island.
        .onChange(of: pad.renamingID != nil || (pad.showsNotes && pad.searchOpen), initial: true) { _, editing in
            service.setPageLayer(.scratchpad, close: editing ? { _ = ScratchpadService.shared.handleEscape() } : nil)
        }
        .onDisappear { service.setPageLayer(.scratchpad, close: nil) }
        .onChange(of: service.scratchpadFindSerial) { _, _ in
            pad.performFind(service.scratchpadFindAction, in: editor.view)
        }
    }

    private var note: some View {
        VStack(spacing: 6) {
            if pad.saveFailed {
                Label(text.saveFailed, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ZStack(alignment: .topLeading) {
                PlainTextEditor(text: $pad.text, document: pad.selectedPadID, fontSize: textSize,
                                textColor: .white,
                                textContainerInset: Self.editorInset,
                                bottomRoom: ScratchpadToolbar.room(.island),
                                usesFindBar: true,
                                completesTaskBoxes: true,
                                continuesLists: true,
                                stylesMarkdown: true,
                                onCommandReturn: { pad.togglePreview() },
                                onFindBar: { findBarShows = $0 },
                                isActive: !pad.isPreviewing && !(pad.showsNotes && editorRests)) { view in
                    view.insertionPointColor = .white
                    editor.view = view
                    DispatchQueue.main.async { focusEditor() }
                }
                .opacity(pad.isPreviewing ? 0 : 1)
                .allowsHitTesting(!pad.isPreviewing)
                .accessibilityHidden(pad.isPreviewing)
                if pad.isPreviewing {
                    MarkdownPreview(blocks: ScratchpadSupport.markdownPreview(pad.text),
                                    baseSize: textSize,
                                    inset: Self.editorInset,
                                    bottomRoom: ScratchpadToolbar.room(.island),
                                    taskStates: (done: text.taskDone, notDone: text.taskNotDone),
                                    onToggleTask: { pad.toggleTask(box: $0, through: editor.view) })
                } else if pad.text.isEmpty {
                    Text(text.placeholder)
                        .font(.system(size: textSize))
                        .foregroundStyle(.white.opacity(0.35))
                        .padding(.leading, Self.editorInset.width + PlainTextEditor.lineFragmentPadding)
                        .padding(.top, Self.editorInset.height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(ScratchpadToolbarOverlay(host: .island, topFade: findBarShows ? 0 : Self.editorInset.height,
                                               editor: { editor.view }))
            .modifier(NotchControlSurface(cornerRadius: 22, interactive: false))
        }
    }

    /// The caret lands at the end of the pad's text, as the floating pad
    /// puts it after a change of note.
    private func focusEditor() {
        guard !pad.isPreviewing, !pad.showsNotes, let view = editor.view, let window = view.window, window.isKeyWindow else { return }
        window.makeFirstResponder(view)
        let end = NSRange(location: (view.string as NSString).length, length: 0)
        view.setSelectedRange(end)
        view.scrollRangeToVisible(end)
    }
}

/// The way back from the scratchpad's page: from a note to the list, and from
/// the list to the tools. It watches the notes on its own, so typing never
/// redraws the island around it.
struct NotchScratchpadBackButton: View {
    let leave: () -> Void
    @ObservedObject private var pad = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchBandBackButton(title: pad.showsNotes
            ? SettingsFollowupStrings.text(.allTools, l10n.language)
            : FeatureStrings.scratchpad(l10n.language).allNotes) {
            if pad.showsNotes { leave() } else { pad.showNotes() }
        }
    }
}
