// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import SwiftUI
import UniformTypeIdentifiers

/// A floating pad for short-lived text: meeting notes, numbers, fragments on
/// their way somewhere else. Summoned from the panel, the quick panel or a
/// global shortcut, it saves every edit by itself in a small document of notes, so
/// nothing runs at rest and edits remain available between openings. It steps
/// aside on a click outside, and an option keeps it floating over other apps
/// instead.
final class ScratchpadService: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = ScratchpadService()

    @Published private(set) var shortcutRegistrationFailed = false
    @Published private(set) var isPreviewing = false
    /// Whether the pad is on its list of notes rather than in one of them. It
    /// opens where it was left, and at first in the last note, ready to type.
    @Published private(set) var showsNotes = false
    /// Whether the list shows its search field.
    @Published private(set) var searchOpen = false
    /// Bumped when Command-F asks for the keyboard in that field.
    @Published private(set) var searchSerial = 0
    @Published private(set) var pads: [ScratchpadPad] = []
    @Published private(set) var selectedPadID: UUID?
    /// What the list is searched for.
    @Published var query = ""
    /// The note whose name is being changed in its row.
    @Published var renamingID: UUID?
    /// Both pads show this in place until a write succeeds again.
    @Published private(set) var saveFailed = false
    @Published var text = "" {
        didSet {
            guard hasLoaded, !isReplacingText, var document else { return }
            document.updateSelectedText(text, modifiedAt: Date())
            self.document = document
            pads = document.pads
            scheduleSave()
        }
    }

    private let hotkey = QuickToolHotkey(id: 18)
    private let sharePresenter = FileCacheSharePresenter()
    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var localClickMonitor: Any?
    private var outsideClickMonitor: Any?
    private weak var textView: NSTextView?
    private var pendingSave: DispatchWorkItem?
    /// Set while the panel fades out, when it is still on screen but gone for
    /// everyone who asks, and where it comes back if it is opened again.
    private var isClosing = false
    private var restingOrigin: NSPoint?
    private var document: ScratchpadDocument?
    private var store = ScratchpadStore(directoryURL: PrivateFileStore.containerURL,
                                        defaults: .standard)
    private var hasLoaded = false
    private var isReplacingText = false
    private(set) var modalInteractionActive = false

    private override init() {
        super.init()
        hotkey.onPress = { [weak self] in self?.toggle() }
    }

    func syncWithPreferences() {
        let available = AppFeature.scratchpad.isAvailable
        let enabled = available
            && UserDefaults.standard.bool(forKey: DefaultsKey.scratchpadShortcutEnabled)
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.scratchpadShortcut,
                                            fallback: .scratchpadDefault)
        shortcutRegistrationFailed = !hotkey.sync(enabled: enabled, shortcut: shortcut,
                                                  storageKey: DefaultsKey.scratchpadShortcut)
        if !available {
            hide(animated: false)
            // Uninstalled in the hub: nothing stays resident.
            panel = nil
        }
    }

    func suspend() {
        hotkey.unregister()
        hide(animated: false)
    }

    var isVisible: Bool {
        panel?.isVisible == true && !isClosing
    }

    /// The shortcut is a strict toggle only while the pad has the keyboard:
    /// visible but unfocused, it grabs focus instead of closing, so one press
    /// always lands the caret in the text.
    func toggle() {
        guard !modalInteractionActive else { return }
        if isVisible, panel?.isKeyWindow == true {
            hide()
            return
        }
        if IslandPageRouting.scratchpad.opensInIsland(origin: .external),
           NotchService.shared.showScratchpad(toggle: true) {
            if isVisible { hide(animated: false) }
            return
        }
        show()
    }

    func show(origin: CapturePresentationRouting.Origin = .external) {
        guard AppFeature.scratchpad.isAvailable, !modalInteractionActive else { return }
        if IslandPageRouting.scratchpad.opensInIsland(origin: origin), NotchService.shared.showScratchpad() {
            if isVisible { hide(animated: false) }
            return
        }
        if isVisible {
            focusText(requiresKeyWindow: false)
            return
        }
        // The island hands its page over rather than keep a second caret in it.
        let island = NotchService.shared
        if island.expanded, island.selected == .scratchpad { island.collapse() }
        isPreviewing = false
        endListEditing()
        guard loadApplyingRetention() else {
            QuickToolHUD.show(
                icon: "exclamationmark.triangle",
                message: FeatureStrings.scratchpad(L10n.shared.language).loadFailed)
            return
        }
        let panel = ensurePanel()
        installMonitors(for: panel)
        // The pad keeps the spot and size the user gave it while the app
        // runs; it only re-centers when that spot is no longer on any screen.
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
            center(panel)
        }
        present(panel)
    }

    /// The island edits the same document in place: load it (or the current
    /// copy) without showing the floating pad, and commit when it leaves.
    func loadForEmbedding() -> Bool {
        guard AppFeature.scratchpad.isAvailable else { return false }
        endListEditing()
        return loadApplyingRetention()
    }

    private func endListEditing() {
        closeSearch()
        renamingID = nil
    }

    /// Esc puts away what is open in the list before it closes the pad.
    func handleEscape() -> Bool {
        if renamingID != nil {
            renamingID = nil
            return true
        }
        guard showsNotes, searchOpen else { return false }
        closeSearch()
        return true
    }

    /// The inline warning leaves with the pad or the island, so a final
    /// write that fails on the way out falls back to the HUD.
    func commitEdits() {
        flushSave()
        if saveFailed {
            QuickToolHUD.show(
                icon: "exclamationmark.triangle",
                message: FeatureStrings.scratchpad(L10n.shared.language).saveFailed)
        }
    }

    func hide(animated: Bool = true) {
        guard let panel, !isClosing else { return }
        commitEdits()
        removeMonitors()
        modalInteractionActive = false
        guard animated, panel.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.orderOut(nil)
            isPreviewing = false
            return
        }
        isClosing = true
        let origin = panel.frame.origin
        restingOrigin = origin
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(panel.frame.offsetBy(dx: 0, dy: -Self.travel / 2), display: true)
        }, completionHandler: { [weak self] in
            guard let self, self.isClosing else { return }
            self.isClosing = false
            self.restingOrigin = nil
            panel.orderOut(nil)
            panel.setFrameOrigin(origin)
            self.isPreviewing = false
        })
    }

    /// How far the panel rises as it opens.
    private static let travel: CGFloat = 10

    /// Rises into place as it fades in. Opened again while it is still on its
    /// way out, it turns back from where it is.
    private func present(_ panel: NSPanel) {
        let origin = restingOrigin ?? panel.frame.origin
        let turnsBack = isClosing
        isClosing = false
        restingOrigin = nil
        let moves = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !turnsBack {
            panel.alphaValue = 0
            if moves { panel.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - Self.travel)) }
        }
        panel.orderFrontRegardless()
        focusText(requiresKeyWindow: false)
        // On the list nothing asks for the keyboard yet, so no button of the
        // header takes it as the first control in the window.
        if showsNotes { panel.makeFirstResponder(nil) }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = moves ? 0.26 : 0.13
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(NSRect(origin: origin, size: panel.frame.size), display: true)
        }
    }

    // MARK: - Document

    @discardableResult
    private func loadApplyingRetention() -> Bool {
        if hasLoaded, let document, document != store.lastSavedDocument {
            flushSave()
            return true
        }
        let defaults = UserDefaults.standard
        let defaultName = FeatureStrings.scratchpad(L10n.shared.language).pageTitle
        let retention = ScratchpadRetention.sanitized(
            defaults.string(forKey: DefaultsKey.scratchpadRetention))
        do {
            let loaded = try store.load(defaultName: defaultName, retention: retention, now: Date())
            apply(loaded)
            hasLoaded = true
            return true
        } catch {
            hasLoaded = false
            return false
        }
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushSave() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func flushSave() {
        pendingSave?.cancel()
        pendingSave = nil
        guard hasLoaded, let document else { return }
        _ = save(document)
    }

    /// A failed write keeps the edits in memory and retries on the next change.
    private func save(_ next: ScratchpadDocument) -> Bool {
        saveFailed = !store.save(next)
        return !saveFailed
    }

    private func apply(_ document: ScratchpadDocument, focus: Bool = false) {
        self.document = document
        pads = document.pads
        selectedPadID = document.selectedID
        let selectedText = document.pads.first(where: { $0.id == document.selectedID })?.text ?? ""
        isReplacingText = true
        text = selectedText
        isReplacingText = false
        if text.isEmpty { isPreviewing = false }
        if focus { focusText() }
    }

    /// A blank page is taken over rather than added to, so there is always
    /// room while one is left.
    var canCreatePad: Bool {
        pads.count < ScratchpadDocument.maximumPadCount || pads.contains(where: ScratchpadSupport.isBlank)
    }

    var selectedPad: ScratchpadPad? { pads.first { $0.id == selectedPadID } }

    func createPad(defaultName: String) {
        settleComposition()
        guard let document else { return }
        let blank = document.pads.first(where: ScratchpadSupport.isBlank)
        guard let next = blank.flatMap({ document.selecting($0.id) }) ?? document.addingPad(defaultName: defaultName),
              save(next) else { return }
        showsNotes = false
        renamingID = nil
        isPreviewing = false
        apply(next, focus: true)
    }

    func openNote(_ id: UUID) {
        settleComposition()
        guard let document, let next = document.selecting(id), next == document || save(next) else { return }
        showsNotes = false
        renamingID = nil
        isPreviewing = false
        apply(next, focus: true)
    }

    func showNotes() {
        guard !showsNotes else { return }
        settleComposition()
        flushSave()
        endListEditing()
        if let textView, textView.window === panel {
            hideFindBar(in: textView)
            panel?.makeFirstResponder(nil)
        }
        showsNotes = true
    }

    /// Whether there is any note to look through.
    var hasNotes: Bool { !pads.allSatisfy(ScratchpadSupport.isBlank) }

    func requestSearch() {
        guard hasNotes else { return }
        searchOpen = true
        searchSerial += 1
    }

    func closeSearch() {
        query = ""
        searchOpen = false
    }

    /// An empty name gives the note back to its first line.
    func renamePad(_ id: UUID, to name: String) {
        guard let document else { return }
        let name = ScratchpadSupport.sanitizedPadName(name).isEmpty
            ? ScratchpadSupport.nextPadName(defaultName: FeatureStrings.scratchpad(L10n.shared.language).pageTitle,
                                            existingNames: document.pads.map(\.name))
            : name
        guard let next = document.renaming(id, to: name), save(next) else { return }
        apply(next)
    }

    func setPinned(_ id: UUID, _ pinned: Bool) {
        guard let document, let next = document.pinning(id, pinned), save(next) else { return }
        apply(next)
    }

    /// Deletes for good and lands on the list. Whoever calls has asked first.
    func deleteNote(_ id: UUID) {
        settleComposition()
        let name = FeatureStrings.scratchpad(L10n.shared.language).pageTitle
        guard let document, let next = document.removing(id, defaultName: name), save(next) else { return }
        // Before the list, which saves what is in the editor on its way.
        apply(next)
        showNotes()
        if !hasNotes { closeSearch() }
    }

    /// Text an input method is still composing belongs to the note it was
    /// typed in, so it is committed before another takes the editor.
    private func settleComposition() {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.hasMarkedText() else { return }
        editor.unmarkText()
    }

    func setModalInteractionActive(_ active: Bool) {
        modalInteractionActive = active
    }

    /// Settings export asks for a current document only when the user invokes
    /// it; normal app launch still performs no scratchpad content read.
    func prepareForSettingsBackup() {
        if hasLoaded { flushSave() } else { loadApplyingRetention() }
    }

    /// Import intentionally replaces settings. Drop the in-memory document so
    /// the termination flush cannot overwrite the restored backup on the way out.
    func prepareForSettingsRestore() {
        pendingSave?.cancel()
        pendingSave = nil
        hasLoaded = false
        document = nil
        store = ScratchpadStore(directoryURL: PrivateFileStore.containerURL, defaults: .standard)
    }

    // MARK: - Actions

    func copyAll() {
        copy(text)
    }

    func copy(_ text: String) {
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareLatticeSource()
        pasteboard.setString(text, forType: .string)
    }

    /// A checkbox clicked in the formatted reading flips its box through the
    /// text view when it is up, so the click is one edit that Cmd+Z takes
    /// back and the history typed before it stays. The island passes its own
    /// editor for the same undo there.
    func toggleTask(box: Int, through editor: NSTextView? = nil) {
        if let textView = editor ?? textView.flatMap({ $0.window === panel ? $0 : nil }) {
            // A live input-method composition holds a marked range into the
            // storage; editing around it leaves that range pointing at nothing.
            if textView.hasMarkedText() { textView.unmarkText() }
            guard let edit = ScratchpadSupport.taskToggleEdit(box: box, in: textView.string) else { return }
            // Its own undo step, never folded into the typing before it.
            textView.breakUndoCoalescing()
            guard textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return }
            textView.replaceCharacters(in: edit.range, with: edit.replacement)
            textView.didChangeText()
        } else {
            guard let edit = ScratchpadSupport.taskToggleEdit(box: box, in: text) else { return }
            text = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        }
        flushSave()
    }

    /// The toolbar types the Markdown the user would have typed, through the
    /// text view so one Cmd+Z takes the whole mark back. The island passes its
    /// own editor for the same undo there.
    func apply(_ mark: ScratchpadMark, through editor: NSTextView? = nil) {
        guard !isPreviewing else { return }
        guard let textView = editor ?? textView.flatMap({ $0.window === panel ? $0 : nil }) else { return }
        // A live input-method composition holds a marked range into the
        // storage; editing around it leaves that range pointing at nothing.
        if textView.hasMarkedText() { textView.unmarkText() }
        // Clicking a button takes first responder away from the editor, and a
        // selection set on a view that is not first responder does not show.
        textView.window?.makeFirstResponder(textView)
        let edit = ScratchpadSupport.edit(applying: mark,
                                          to: textView.string,
                                          selection: textView.selectedRange())
        guard (textView.string as NSString).substring(with: edit.range) != edit.replacement else { return }
        guard textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return }
        textView.replaceCharacters(in: edit.range, with: edit.replacement)
        textView.didChangeText()
        textView.setSelectedRange(edit.selection)
        textView.scrollRangeToVisible(edit.selection)
        flushSave()
    }

    func togglePreview() {
        guard !text.isEmpty else { return }
        isPreviewing.toggle()
        if isPreviewing {
            if let textView = textView, textView.window === panel { hideFindBar(in: textView) }
            panel?.makeFirstResponder(nil)
        } else {
            focusText()
        }
    }

    /// Activate for dialog input and return focus to the originating host.
    /// The island's dialog floats just above it: a sheet would move and
    /// reskin the borderless surface.
    func exportText(suggestedName: String, format: ScratchpadExportFormat = .plainText,
                    padID: UUID? = nil, from window: NSWindow? = nil) {
        guard !modalInteractionActive, let padID = padID ?? selectedPadID,
              document?.pads.first(where: { $0.id == padID })?.text.isEmpty == false,
              let sourceWindow = window ?? panel, sourceWindow.isVisible else { return }
        modalInteractionActive = true
        flushSave()
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [format.contentType]
        savePanel.canCreateDirectories = true
        savePanel.isExtensionHidden = false
        savePanel.nameFieldStringValue = suggestedName
        let complete: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            self?.modalInteractionActive = false
            if response == .OK, let url = savePanel.url {
                do {
                    // The island's dialog leaves the pad editable, so the file
                    // gets the note as it is when the save is confirmed. A note
                    // deleted meanwhile is reported like any failed write.
                    guard let content = self?.document?.pads.first(where: { $0.id == padID })?.text else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    try ScratchpadExport.data(for: content, as: format).write(to: url, options: .atomic)
                } catch {
                    // A read-only volume or a full disk used to end here in
                    // silence, with the save panel closed and nothing written.
                    QuickToolHUD.show(
                        icon: "exclamationmark.triangle",
                        message: FeatureStrings.scratchpad(L10n.shared.language).exportFailed)
                }
            }
            // Dismissal restores the previous key window after completion.
            DispatchQueue.main.async {
                if sourceWindow.isVisible { sourceWindow.makeKey() }
            }
        }
        if sourceWindow === NotchService.shared.presentationWindow {
            // modalInteractionActive keeps the island's working surface
            // while its independent dialog is up.
            savePanel.level = NSWindow.Level(rawValue: sourceWindow.level.rawValue + 1)
            // Like the sheet it replaces, it stays up while another app is active.
            savePanel.hidesOnDeactivate = false
            savePanel.begin(completionHandler: complete)
            NSApp.activate(ignoringOtherApps: true)
            // Activation alone can leave the nonactivating island holding focus.
            savePanel.makeKeyAndOrderFront(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.async { complete(savePanel.runModal()) }
        }
    }

    func export(_ pad: ScratchpadPad, as format: ScratchpadExportFormat, from window: NSWindow? = nil) {
        let title = ScratchpadSupport.summary(
            of: pad, untitled: FeatureStrings.scratchpad(L10n.shared.language).pageTitle).title
        exportText(suggestedName: ScratchpadSupport.exportFileName(title: title, date: Date(), format: format),
                   format: format, padID: pad.id, from: window)
    }

    /// Every note as its own Markdown file, in a folder the user picks. Files
    /// already there keep their names and their contents.
    func exportAll() {
        guard !modalInteractionActive else { return }
        let text = FeatureStrings.scratchpad(L10n.shared.language)
        if hasLoaded { flushSave() }
        // Asked for in Settings, where no note may have been read yet. Notes
        // due to be cleared are still there to export: only opening the pad
        // clears them.
        guard let source = hasLoaded ? document : try? store.stored(defaultName: text.pageTitle) else {
            QuickToolHUD.show(icon: "exclamationmark.triangle", message: text.loadFailed)
            return
        }
        let notes = source.pads.filter { !$0.text.allSatisfy(\.isWhitespace) }
        guard !notes.isEmpty else {
            QuickToolHUD.show(icon: "note.text", message: text.emptyTitle)
            return
        }
        modalInteractionActive = true
        let sourceWindow = NSApp.keyWindow
        let folderPanel = NSOpenPanel()
        folderPanel.canChooseFiles = false
        folderPanel.canChooseDirectories = true
        folderPanel.canCreateDirectories = true
        folderPanel.prompt = text.export
        folderPanel.begin { [weak self] response in
            guard let self else { return }
            self.modalInteractionActive = false
            if response == .OK, let folder = folderPanel.url {
                do {
                    let files = try Self.write(notes, to: folder)
                    NSWorkspace.shared.activateFileViewerSelecting(files)
                    return
                } catch {
                    QuickToolHUD.show(icon: "exclamationmark.triangle", message: text.exportFailed)
                }
            }
            DispatchQueue.main.async {
                if let sourceWindow, sourceWindow.isVisible { sourceWindow.makeKey() }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        folderPanel.makeKeyAndOrderFront(nil)
    }

    /// All of them or none: a second try after a failure would otherwise put
    /// copies next to the files the first one left.
    private static func write(_ notes: [ScratchpadPad], to folder: URL) throws -> [URL] {
        let text = FeatureStrings.scratchpad(L10n.shared.language)
        let names = ScratchpadSupport.exportFileNames(
            titles: notes.map { ScratchpadSupport.summary(of: $0, untitled: text.pageTitle).title },
            format: .markdown,
            taken: { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) })
        var written: [URL] = []
        do {
            for (note, name) in zip(notes, names) {
                let url = folder.appendingPathComponent(name)
                try ScratchpadExport.data(for: note.text, as: .markdown).write(to: url, options: .withoutOverwriting)
                written.append(url)
            }
        } catch {
            written.forEach { try? FileManager.default.removeItem(at: $0) }
            throw error
        }
        return written
    }

    /// The system's share menu, from the control that asked for it.
    func share(_ pad: ScratchpadPad, from view: NSView?) {
        guard let view, !pad.text.isEmpty, !modalInteractionActive else { return }
        modalInteractionActive = true
        let shows = sharePresenter.present(for: [pad.text], from: view) { [weak self] _ in
            self?.modalInteractionActive = false
        }
        if !shows { modalInteractionActive = false }
    }

    // MARK: - Focus

    /// The editor registers itself while the pad's view is alive; the service
    /// only ever aims focus and undoable edits at it.
    func registerTextView(_ view: NSTextView) {
        textView = view
    }

    /// Document actions keep focus in their host. Only an explicit show may
    /// bring the floating pad forward while the island or another app is key.
    private func focusText(requiresKeyWindow: Bool = true) {
        guard let panel, panel.isVisible, !requiresKeyWindow || panel.isKeyWindow else { return }
        panel.makeKey()
        guard !showsNotes else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, panel.isVisible, panel.isKeyWindow,
                  let textView = self.textView else { return }
            panel.makeFirstResponder(textView)
            let end = NSRange(location: (textView.string as NSString).length, length: 0)
            textView.setSelectedRange(end)
            textView.scrollRangeToVisible(end)
        }
    }

    // MARK: - Panel

    /// Borderless panels refuse key status by default; the pad needs it so
    /// typing and Esc work without activating the app.
    private final class KeyableScratchpadPanel: OverlayPanel {
        override var canBecomeKey: Bool { true }
    }

    private static let openingSize = NSSize(width: 400, height: 440)

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = KeyableScratchpadPanel(contentRect: NSRect(origin: .zero, size: Self.openingSize),
                                           styleMask: [.borderless, .nonactivatingPanel, .resizable],
                                           backing: .buffered,
                                           defer: false)
        panel.title = "Lattice"
        panel.isReleasedWhenClosed = false
        // Dragging inside the pad must select text, never move the window;
        // the header strip is the handle.
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentMinSize = ScratchpadView.minimumSize
        panel.minSize = ScratchpadView.minimumSize
        panel.delegate = self
        let host = NSHostingController(rootView: ScratchpadView())
        // No preferred-size tracking: the pad is user-resizable and the view
        // fills whatever frame the panel has.
        host.sizingOptions = []
        panel.contentViewController = host
        // Assigning the content controller shrinks the window to the view's
        // minimum; restore the pad's starting size.
        panel.setContentSize(Self.openingSize)
        center(panel)
        self.panel = panel
        return panel
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        NSSize(width: max(ScratchpadView.minimumSize.width, frameSize.width),
               height: max(ScratchpadView.minimumSize.height, frameSize.height))
    }

    private func center(_ panel: NSPanel) {
        let size = panel.frame.size
        let screen = NSScreen.pointerVisibleFrame
        let x = screen.midX - size.width / 2
        let y = screen.minY + (screen.height - size.height) * 0.58
        panel.setFrame(NSRect(x: max(screen.minX + 16, min(x, screen.maxX - size.width - 16)),
                              y: max(screen.minY + 16, min(y, screen.maxY - size.height - 16)),
                              width: size.width,
                              height: size.height),
                       display: true,
                       animate: false)
    }

    // MARK: - Monitors

    /// Esc always closes the pad, and so does a click anywhere outside it
    /// unless the user asked for a pad that stays put while working in other
    /// apps. The choice is read at click time, so flipping it in Settings
    /// takes effect on an open pad.
    private var closesOnClickOutside: Bool {
        UserDefaults.standard.bool(forKey: DefaultsKey.scratchpadCloseOnClickOutside)
    }

    /// The export dialog is a click outside the pad by geometry, so saving to
    /// a file must never be what closes it.
    private var dismissesOnOutsideClick: Bool {
        ScratchpadSupport.dismissesOnOutsideClick(isPinned: !closesOnClickOutside,
                                                  exportModalActive: modalInteractionActive)
    }

    private func perform(_ action: ScratchpadFocusedShortcut.Action) {
        switch action {
        case .createPad:
            createPad(defaultName: FeatureStrings.scratchpad(L10n.shared.language).pageTitle)
        case .showNotes:
            showNotes()
        case .hidePad:
            hide()
        case .search:
            requestSearch()
        case .find:
            performFind(.showFindInterface)
        case .findNext:
            performFind(.nextMatch)
        case .findPrevious:
            performFind(.previousMatch)
        }
    }

    /// The text view runs the find itself; it only has to be told which of the
    /// finder's actions was asked for, and that arrives as a sender's tag.
    func performFind(_ action: NSTextFinder.Action, in editor: NSTextView? = nil) {
        guard let textView = editor ?? textView.flatMap({ $0.window === panel ? $0 : nil }) else { return }
        // Both hosts keep the editor at zero opacity while previewing. Finding
        // there would open a bar or select a match nobody can see, over a
        // source nobody is reading, so the pad comes back to the text first.
        let leftPreview = isPreviewing
        if isPreviewing {
            isPreviewing = false
        }
        let sender = NSMenuItem()
        sender.tag = action.rawValue
        // Stepping through matches leaves the keyboard where it is, so
        // Command-G from the search field keeps typing in the field. Preview
        // took the keyboard from the text, so a step out of it gives it back.
        if action == .showFindInterface || leftPreview {
            textView.window?.makeFirstResponder(textView)
        }
        textView.performTextFinderAction(sender)
    }

    /// Both hosts draw the editor at zero opacity in preview, and its find bar
    /// with it, so the bar closes rather than keep a search nobody can see.
    func hideFindBar(in editor: NSTextView) {
        guard editor.enclosingScrollView?.isFindBarVisible == true else { return }
        let sender = NSMenuItem()
        sender.tag = NSTextFinder.Action.hideFindInterface.rawValue
        editor.performTextFinderAction(sender)
    }

    private func installMonitors(for panel: NSPanel) {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let self, let panel, event.window === panel else { return event }
            if event.keyCode == UInt16(kVK_Escape) {
                // Mid-composition Esc belongs to the input method, not the pad.
                if let textView = self.textView, textView.hasMarkedText() {
                    return event
                }
                // The find bar puts itself away on Esc and hands the keyboard
                // back to the text; the pad hides on the next one.
                if PlainTextEditor.findBarHasKeyboard(in: panel) { return event }
                if self.handleEscape() { return nil }
                self.hide()
                return nil
            }
            guard !self.modalInteractionActive else { return event }
            let commandOnly = event.modifierFlags
                .intersection([.command, .option, .control]) == .command
            let shift = event.modifierFlags.contains(.shift)
            if let action = ScratchpadFocusedShortcut.action(
                charactersIgnoringModifiers: event.charactersIgnoringModifiers,
                commandOnly: commandOnly,
                shift: shift,
                canCreatePad: self.canCreatePad,
                showsNotes: self.showsNotes
            ) {
                self.perform(action)
                return nil
            }
            // With no room left, the keys still belong to the pad, not the text.
            if commandOnly, !shift, ["t", "n"].contains(event.charactersIgnoringModifiers?.lowercased()) {
                return nil
            }
            return event
        }
        let mouseEvents: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseEvents) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible, self.dismissesOnOutsideClick else { return event }
            if event.window !== panel, !Self.mouseIsInside(panel) {
                self.hide()
            }
            return event
        }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseEvents) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible, self.dismissesOnOutsideClick else { return }
            if event.windowNumber != panel.windowNumber, !Self.mouseIsInside(panel),
               // Every key on the Accessibility Keyboard is a click outside this
               // panel. Dismissing on those makes the panel impossible to type into.
               !AssistiveKeyboard.ownsCocoaPoint(NSEvent.mouseLocation) {
                self.hide()
            }
        }
    }

    /// A click on the pad's own edge (its resize border) still belongs to it.
    private static func mouseIsInside(_ panel: NSPanel) -> Bool {
        panel.frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation)
    }

    private func removeMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
    }
}
