// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Adds a quick link or edits one, in the shape of the snippet editor: what
/// it opens, what to call it, where that is, and a script's own options.
struct CommandBarLinkEditor: View {
    @State var draft: CommandBarLink
    let isNew: Bool
    let save: (CommandBarLink) -> Void
    let cancel: () -> Void

    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var nameFocused: Bool

    private var text: CommandBarFeatureStrings { FeatureStrings.commandBar(l10n.language) }
    private var common: SnippetFeatureStrings { FeatureStrings.snippets(l10n.language) }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty
            && !draft.destination.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? text.linkAddButton : text.kindLink)
                .font(.title3.weight(.semibold))
            HStack(spacing: 8) {
                tile(.link, text.linkKindLink)
                tile(.place, text.linkKindPlace)
                tile(.script, text.linkKindScript)
                    .help(text.scriptHint)
            }
            VStack(alignment: .leading, spacing: 6) {
                label(common.nameLabel)
                TextField(common.nameLabel, text: $draft.name, prompt: Text(verbatim: ""))
                    .focused($nameFocused)
            }
            VStack(alignment: .leading, spacing: 0) {
                destination
                // The window is as tall as its content, and follows an accordion
                // on every frame where a plain `if` would make it jump.
                HubAccordion(isExpanded: draft.kind == .script) {
                    VStack(alignment: .leading, spacing: 12) {
                        SettingsToggleRow(title: text.scriptRunsWithoutArgument, isOn: $draft.runsWithoutArgument)
                        SettingsToggleRow(title: text.scriptRunsDirectly, isOn: $draft.runsDirectly)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .padding(12)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.top, 16)
                    // Folded away, its switches must not take keyboard focus.
                    .disabled(draft.kind != .script)
                }
            }
            footer
        }
        .textFieldStyle(.roundedBorder)
        .labelsHidden()
        .padding(20)
        .frame(width: 460)
        .onAppear {
            guard isNew else { return }
            DispatchQueue.main.async { nameFocused = true }
        }
    }

    private func tile(_ kind: CommandBarLink.Kind, _ title: String) -> some View {
        SettingsChoiceTile(title: title, symbol: kind.symbolName, selected: draft.kind == kind) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { draft.kind = kind }
        }
    }

    private func label(_ title: String) -> some View {
        Text(title).font(.callout.weight(.medium))
    }

    private var destination: some View {
        let isLink = draft.kind == .link
        let isScript = draft.kind == .script
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                label(text.linkDestinationLabel)
                Spacer()
                // A script gets what is typed on its own, so it takes no words.
                insertMenu
                    .opacity(isScript ? 0 : 1)
                    .disabled(isScript)
                    .accessibilityHidden(isScript)
            }
            HStack(spacing: 8) {
                TextField(text.linkDestinationLabel, text: $draft.destination,
                          prompt: Text(verbatim: isLink ? "https://" : "~/"))
                    .disableAutocorrection(true)
                if !isLink {
                    // Typing a path by hand is how people get it wrong.
                    Button(FeatureStrings.radialMenu(l10n.language).chooseButton) { chooseDestination() }
                        .fixedSize()
                        .transition(.opacity)
                }
            }
        }
    }

    /// What is filled in when the link opens, by name, so nobody has to learn
    /// how it is written.
    private var insertMenu: some View {
        Menu {
            ForEach(CommandBarLinkPlaceholder.allCases) { placeholder in
                Button(meaning(of: placeholder)) { draft.destination += placeholder.token }
            }
        } label: {
            Text(common.dateTimeConfirmInsert)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(text.linkPlaceholdersHint)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(l10n.s.uninstallerCancel, action: cancel)
                .keyboardShortcut(.cancelAction)
            Button(common.saveButton) {
                var clean = draft
                clean.name = clean.name.trimmingCharacters(in: .whitespaces)
                clean.destination = clean.destination.trimmingCharacters(in: .whitespaces)
                save(clean)
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
    }

    private func meaning(of placeholder: CommandBarLinkPlaceholder) -> String {
        switch placeholder {
        case .query: return text.placeholderQuery
        case .clipboard: return text.placeholderClipboard
        case .selection: return text.placeholderSelection
        case .date: return text.placeholderDate
        }
    }

    private func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        // A script is a file, never a folder; a place can be either.
        panel.canChooseDirectories = draft.kind == .place
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        draft.destination = url.path
        if draft.name.isEmpty { draft.name = url.lastPathComponent }
    }
}
