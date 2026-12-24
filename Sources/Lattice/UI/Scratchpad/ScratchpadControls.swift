// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Where the notes are drawn: in their own window, or on the island. The two
/// share everything but the surface their controls stand on.
enum ScratchpadHost {
    case pad, island

    /// The island is dark whatever the Mac is, so its menus are too.
    var menuAppearance: NSAppearance? { self == .island ? NSAppearance(named: .darkAqua) : nil }
}

struct ScratchpadSurface: ViewModifier {
    let host: ScratchpadHost
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        switch host {
        case .pad:
            content.modifier(HubFloatingGlass(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                                              emphasis: 0.5, interactive: false))
        case .island:
            content.modifier(NotchControlSurface(cornerRadius: cornerRadius, interactive: false))
        }
    }
}

/// How the list and a note trade places: each keeps to its own side and
/// slides only a little way while it fades, so nothing is laid out again on
/// the way and the text never crosses the glass behind it.
enum ScratchpadMotion {
    static let travel: CGFloat = 26
    static let settle: TimeInterval = 0.4

    static func page(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.34)
    }

    /// The search field, which opens as it does over the snippets.
    static func search(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .snappy(duration: 0.26, extraBounce: 0)
    }

    static func rows(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .smooth(duration: 0.3)
    }

    static func list(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .offset(x: -travel).combined(with: .opacity)
    }

    static func note(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .offset(x: travel).combined(with: .opacity)
    }
}

/// What can be done with the note on screen: export it and delete it.
struct ScratchpadNoteActions: View {
    let host: ScratchpadHost
    /// The window dialogs belong to; the pad's own without one.
    var window: () -> NSWindow? = { nil }

    @ObservedObject private var service = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var exportAnchor = NotchMenuAnchor()

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }

    var body: some View {
        let pad = service.selectedPad
        let blank = pad.map(ScratchpadSupport.isBlank) ?? true
        HStack(spacing: host == .pad ? 2 : 6) {
            NotchIconButton(symbol: "square.and.arrow.up", title: text.export) {
                guard let pad = service.selectedPad else { return }
                exportAnchor.popUp(exportItems(pad), appearance: host.menuAppearance)
            }
            .background(NotchMenuAnchorView(anchor: exportAnchor))
            .disabled(service.text.isEmpty)
            CaptureDeleteConfirmationButton(presentation: .control, title: text.deleteNote) {
                if let id = service.selectedPadID { service.deleteNote(id) }
            }
            // Asked about one note, it doesn't delete the next.
            .id(service.selectedPadID)
            .disabled(blank)
        }
    }

    private func exportItems(_ pad: ScratchpadPad) -> [NotchMenuItem] {
        ScratchpadExportFormat.allCases.map { format in
            NotchMenuItem(title: text.name(of: format)) { service.export(pad, as: format, from: window()) }
        } + [
            .separator,
            NotchMenuItem(title: text.share) {
                // The menu has to be gone before the share menu can open.
                DispatchQueue.main.async { service.share(pad, from: exportAnchor.view) }
            },
        ]
    }
}

/// What can be done with the notes as a whole: start one, or look for one.
struct ScratchpadListActions: View {
    let host: ScratchpadHost

    @ObservedObject private var service = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }

    var body: some View {
        HStack(spacing: host == .pad ? 2 : 6) {
            NotchIconButton(symbol: "square.and.pencil", title: service.canCreatePad
                ? text.newNote : String(format: text.padLimitFormat, ScratchpadDocument.maximumPadCount)) {
                service.createPad(defaultName: text.pageTitle)
            }
            .disabled(!service.canCreatePad)
            NotchIconButton(symbol: "magnifyingglass", title: text.searchNotes, selected: service.searchOpen) {
                if service.searchOpen { service.closeSearch() } else { service.requestSearch() }
            }
            .focusable(false)
            .disabled(!service.hasNotes)
        }
    }
}

/// A note's name while it is being changed. Return or a click elsewhere keeps
/// it, Esc doesn't.
struct ScratchpadRenameField: View {
    let pad: ScratchpadPad
    let title: String

    @ObservedObject private var service = ScratchpadService.shared
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $draft)
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .semibold))
            .focused($focused)
            .padding(.horizontal, 6)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .padding(.horizontal, -6)
            .onAppear {
                draft = title
                DispatchQueue.main.async { focused = true }
            }
            .onSubmit(commit)
            .onChange(of: focused) { _, focused in
                if !focused { commit() }
            }
    }

    private func commit() {
        guard service.renamingID == pad.id else { return }
        service.renamingID = nil
        if draft != title { service.renamePad(pad.id, to: draft) }
    }
}

extension ScratchpadFeatureStrings {
    func name(of format: ScratchpadExportFormat) -> String {
        switch format {
        case .markdown: return formatMarkdown
        case .plainText: return formatPlainText
        case .richText: return formatRichText
        case .pdf: return formatPDF
        }
    }
}
