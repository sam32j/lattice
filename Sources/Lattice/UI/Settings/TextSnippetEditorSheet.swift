// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Holds the replacement field's text view so inserted variables can go
/// through it. Weak, since the view belongs to the sheet.
private final class SnippetTextHandle {
    weak var view: NSTextView?
}

/// Adds a snippet or edits one: the trigger, the text it becomes, and the rest
/// under More options. Works on a copy: Save applies it, Cancel and Esc drop it.
struct TextSnippetEditorSheet: View {
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var snippet: TextSnippet
    @State private var showingOptions: Bool
    let isNew: Bool
    let others: [TextSnippet]
    let save: (TextSnippet) -> Void
    let delete: () -> Void
    @FocusState private var triggerFocused: Bool
    @FocusState private var tagFocused: Bool
    /// Stays readable while the line folds away.
    @State private var lastProblem = ""
    @State private var selection: Range<Int>?
    @State private var showingDateBuilder = false
    @State private var editedDate: TextSnippetSupport.DetectedDateToken?
    /// @State so the handle outlives a view rebuild, and a class so the
    /// text view can be stored into it while it is being made without
    /// publishing a change from inside a view update.
    @State private var editor = SnippetTextHandle()

    init(snippet: TextSnippet, isNew: Bool, others: [TextSnippet],
         save: @escaping (TextSnippet) -> Void, delete: @escaping () -> Void) {
        _snippet = State(initialValue: snippet)
        // An option set earlier shows; a tag alone is on the list already.
        _showingOptions = State(initialValue: snippet.expansion != .afterDelimiter || snippet.ignoresCase
                                || snippet.isFavorite)
        self.isNew = isNew
        self.others = others
        self.save = save
        self.delete = delete
    }

    private var text: SnippetFeatureStrings { FeatureStrings.snippets(l10n.language) }
    private var trigger: String { TextSnippetSupport.sanitizedTrigger(snippet.trigger) }

    private var isDuplicate: Bool {
        others.contains { other in
            if snippet.ignoresCase || other.ignoresCase {
                return other.trigger.compare(trigger, options: .caseInsensitive) == .orderedSame
            }
            return other.trigger == trigger
        }
    }

    private var problem: String? {
        if isDuplicate { return text.duplicateTrigger }
        return !snippet.trigger.isEmpty && trigger.count < 2 ? text.triggerTooShort : nil
    }

    private var canSave: Bool {
        trigger.count >= 2 && !isDuplicate && !snippet.replacement.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? text.newTitle : text.editTitle)
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    field(text.triggerLabel, value: $snippet.trigger, prompt: text.triggerPlaceholder)
                        .font(.body.monospaced())
                        .focused($triggerFocused)
                        .frame(width: 150)
                    field(text.nameLabel, value: $snippet.name, prompt: text.namePlaceholder)
                }
                HubAccordion(isExpanded: problem != nil) {
                    Text(problem ?? lastProblem)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
            }
            replacement
            options
            footer
        }
        .padding(20)
        .frame(width: 460)
        .animation(foldAnimation, value: problem)
        .onChange(of: problem, initial: true) { _, problem in
            if let problem { lastProblem = problem }
        }
        .onAppear {
            guard isNew else { return }
            DispatchQueue.main.async { triggerFocused = true }
        }
    }

    private func field(_ title: String, value: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            label(title)
            TextField(title, text: value, prompt: Text(prompt))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .disableAutocorrection(true)
                .accessibilityLabel(title)
        }
    }

    private func label(_ title: String) -> some View {
        Text(title).font(.callout.weight(.medium))
    }

    // MARK: Text

    private var replacement: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                label(text.replacementLabel)
                Spacer()
                insertMenu
            }
            PlainTextEditor(text: $snippet.replacement, selectedRange: $selection,
                            textContainerInset: NSSize(width: 2, height: 7),
                            onCreate: { view in
                                view.setAccessibilityLabel(text.replacementLabel)
                                editor.view = view
                            })
                .frame(height: 110)
                .background(Color(nsColor: .textBackgroundColor),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.15))
                }
        }
    }

    private var dateAtCursor: TextSnippetSupport.DetectedDateToken? {
        let range = TextSnippetSupport.selectionRange(in: snippet.replacement, offsets: selection)
        return TextSnippetSupport.dateToken(in: snippet.replacement, at: range.lowerBound)
    }

    /// What changes each time the snippet is typed, by name, so nobody has to
    /// learn how a variable is written.
    private var insertMenu: some View {
        let date = dateAtCursor
        return Menu {
            Button(text.dateTimeKindDate) { insert("{{date}}") }
            Button(text.dateTimeKindTime) { insert("{{time}}") }
            Button(text.dateTimeKindDateTime) { insert("{{datetime}}") }
            Button(FeatureStrings.clipboard(l10n.language).title) { insert("{{clipboard}}") }
            Divider()
            Button((date == nil ? text.dateTimeInsertButton : text.dateTimeEditButton) + "…") {
                editedDate = date
                showingDateBuilder = true
            }
        } label: {
            Text(text.dateTimeConfirmInsert)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(text.variablesCaption)
        .popover(isPresented: $showingDateBuilder) {
            DateVariableBuilder(text: text, cancelLabel: l10n.s.uninstallerCancel, locale: .current,
                                initial: editedDate,
                                confirm: { token in
                                    insert(token, replacing: editedDate?.offsets)
                                    showingDateBuilder = false
                                },
                                cancel: { showingDateBuilder = false })
                .frame(width: 340)
        }
    }

    /// Puts a variable at the caret, or over `offsets`. Edits through the text
    /// view rather than the binding so the insert joins its undo stack and
    /// leaves the caret after it; going through the binding replaces the whole
    /// string, which drops the caret at the end and discards everything the
    /// user could undo.
    private func insert(_ token: String, replacing offsets: Range<Int>? = nil) {
        let current = snippet.replacement
        let range = TextSnippetSupport.selectionRange(in: current, offsets: offsets ?? selection)
        guard let view = editor.view else {
            snippet.replacement.replaceSubrange(range, with: token)
            return
        }
        let target = NSRange(range, in: current)
        guard view.shouldChangeText(in: target, replacementString: token) else { return }
        view.replaceCharacters(in: target, with: token)
        view.didChangeText()
        view.setSelectedRange(NSRange(location: target.location + (token as NSString).length, length: 0))
        view.window?.makeFirstResponder(view)
    }

    // MARK: Options

    /// The window is as tall as its content, so sections unfold through an
    /// accordion, whose height the window follows on every frame. A plain `if`
    /// would jump the window to its final height at once.
    private var foldAnimation: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.25) }

    private var options: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(foldAnimation) { showingOptions.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(showingOptions ? 90 : 0))
                    Text(FeatureStrings.recorder(l10n.language).moreOptions)
                        .font(.callout.weight(.medium))
                }
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showingOptions ? "1" : "0")
            HubAccordion(isExpanded: showingOptions) {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsControlRow(title: text.expansionLabel) {
                        Picker(text.expansionLabel, selection: $snippet.expansion) {
                            Text(text.expansionDelimiter).tag(TextSnippet.Expansion.afterDelimiter)
                            Text(text.expansionImmediate).tag(TextSnippet.Expansion.immediate)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    SettingsControlRow(title: text.tagLabel) { tagField }
                    SettingsToggleRow(title: text.matchCaseLabel, isOn: matchesCase)
                    SettingsToggleRow(title: text.favoriteLabel, isOn: $snippet.isFavorite)
                }
                .controlSize(.small)
                .padding(12)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.top, 10)
                // Folded away, its controls must not take keyboard focus.
                .disabled(!showingOptions)
            }
        }
    }

    private var matchesCase: Binding<Bool> {
        Binding(get: { !snippet.ignoresCase }, set: { snippet.ignoresCase = !$0 })
    }

    /// Type a tag or pick one already in use. The menu sits inside the field,
    /// so the field keeps its place whether or not there are tags to pick.
    private var tagField: some View {
        let tags = TextSnippetSupport.folderSuggestions(others)
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return HStack(spacing: 5) {
            Image(systemName: "tag")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(text.tagLabel, text: $snippet.folder, prompt: Text(text.tagPlaceholder))
                .textFieldStyle(.plain)
                .labelsHidden()
                .focused($tagFocused)
            if !tags.isEmpty {
                Menu {
                    ForEach(tags, id: \.self) { name in
                        Button(name) { snippet.folder = name }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 20)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(text.tagLabel)
            }
        }
        .padding(.leading, 7)
        .padding(.trailing, tags.isEmpty ? 7 : 2)
        .frame(width: 170, height: 22)
        .background(Color(nsColor: .textBackgroundColor), in: shape)
        .overlay {
            shape.strokeBorder(tagFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.15))
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if !isNew {
                Button(text.deleteButton, role: .destructive) {
                    delete()
                    dismiss()
                }
                .foregroundStyle(.red)
            }
            Spacer()
            Button(l10n.s.uninstallerCancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(isNew ? text.addButton : text.saveButton) {
                var saved = snippet
                saved.trigger = trigger
                saved.name = snippet.name.trimmingCharacters(in: .whitespaces)
                saved.folder = TextSnippetSupport.sanitizedFolder(snippet.folder)
                save(saved)
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
    }
}
