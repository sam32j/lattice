// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import QuickLookUI

/// Use the system's original Quick Look window for screenshots and recordings.
/// The shared QLPreviewPanel follows the key-window responder chain, so its
/// window level needs to be maintained while it is previewing Island content.
final class ScreenshotQuickLookController: NSResponder, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = ScreenshotQuickLookController()
    private(set) var previewURL: URL?
    private weak var owner: NSWindow?
    private var previousResponder: NSResponder?
    private var keyMonitor: Any?
    private var ownerClickMonitor: Any?
    private var previewPanel: QLPreviewPanel?
    /// The panel while it fades out, closed for everyone else already. What it
    /// shows and who controls it stay until it is off the screen.
    private var leavingPanel: QLPreviewPanel?
    /// Where the panel stood before it was moved off the screen to close.
    private var parkedOrigin: NSPoint?
    private static let offScreen = NSPoint(x: -30_000, y: -30_000)
    /// Set while Quick Look fades its panel in.
    private var openingWatch: NSKeyValueObservation?
    private var shownURL: URL?
    private var isTemporaryURL = false
    private var onDismiss: (() -> Void)?
    var presentationWindow: NSWindow? {
        RecorderLiveQuickLookController.shared.isVisible
            ? RecorderLiveQuickLookController.shared.presentationWindow : previewPanel
    }
    var isVisible: Bool {
        RecorderLiveQuickLookController.shared.isVisible || previewPanel?.isVisible == true
    }
    /// Whether the open preview was asked for from this window.
    func isShowing(from window: NSWindow?) -> Bool {
        guard let window, isVisible else { return false }
        return RecorderLiveQuickLookController.shared.isVisible
            ? RecorderLiveQuickLookController.shared.isOwned(by: window) : owner === window
    }
    var protectedWindowIDs: Set<CGWindowID> {
        var ids = RecorderLiveQuickLookController.shared.protectedWindowIDs
        if let previewPanel, previewPanel.isVisible, previewPanel.windowNumber > 0 {
            ids.insert(CGWindowID(previewPanel.windowNumber))
        }
        return ids
    }

    @discardableResult func show(image: CGImage, scale: CGFloat, owner: NSWindow?,
                                 onDismiss: (() -> Void)? = nil) -> Bool {
        close()
        let bitmap = NSBitmapImageRep(cgImage: image)
        bitmap.size = NSSize(width: CGFloat(image.width) / max(1, scale),
                             height: CGFloat(image.height) / max(1, scale))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Lattice-QuickLook-\(UUID().uuidString).png")
        do {
            guard let data = bitmap.representation(using: .png, properties: [:]) else { return false }
            try data.write(to: url, options: .withoutOverwriting)
        } catch { return false }
        return present(url: url, temporary: true, owner: owner, onDismiss: onDismiss)
    }

    @discardableResult func show(url: URL, owner: NSWindow? = nil,
                                 onDismiss: (() -> Void)? = nil) -> Bool {
        close()
        let pointerURL = RecorderTakeStore.sidecarPointerURL(for: url)
        if FileManager.default.fileExists(atPath: pointerURL.path) {
            return RecorderLiveQuickLookController.shared.show(
                url: url, pointerURL: pointerURL, owner: owner, onDismiss: onDismiss)
        }
        return present(url: url, temporary: false, owner: owner, onDismiss: onDismiss)
    }

    private func present(url: URL, temporary: Bool, owner: NSWindow?,
                         onDismiss: (() -> Void)?) -> Bool {
        // Asked for while the last one fades: the panel turns to this one.
        letGoOfPanel()
        self.onDismiss = onDismiss
        previewURL = url
        shownURL = url
        isTemporaryURL = temporary
        self.owner = owner
        // A native Quick Look panel needs the application to be active to
        // receive its keyboard events. Opening from a global shortcut can
        // arrive while another app remains frontmost; make Lattice active
        // before selecting the shared panel's responder-chain controller.
        NSApp.activate(ignoringOtherApps: true)
        // The native QLPreviewPanel discovers its controller through the
        // responder chain. Leave this controller in the chain even when the
        // Island, rather than Quick Look, becomes the key window.
        previousResponder = NSApp.nextResponder
        nextResponder = previousResponder
        NSApp.nextResponder = self
        guard let panel = QLPreviewPanel.shared() else { close(); return false }
        previewPanel = panel
        let opens = !panel.isVisible
        panel.updateController()
        panel.reloadData()
        restoreOpacity()
        panel.makeKeyAndOrderFront(nil)
        if opens { watchOpening(of: panel) }
        maintainPreviewLevel()
        // Quick Look's own way out ends in a flash, see fadeOut(_:).
        if let button = panel.standardWindowButton(.closeButton) {
            button.target = self
            button.action = #selector(closeFromPanel)
        }

        // Quick Look may reset its native window level when the key/main
        // window changes (including a click on the Quick Look title bar).
        // Reassert the level after AppKit completes that transition; do not
        // change the panel's native style, sizing, or responder ownership.
        for notification in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.addObserver(self,
                selector: #selector(windowDidGainFocus(_:)), name: notification, object: nil)
        }
        // Quick Look can still close the panel by itself, and never asks
        // windowShouldClose. Without this the window that opened the preview
        // got no focus back and never heard that the preview was gone.
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
        NotificationCenter.default.addObserver(self,
            selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: panel)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let self, self.isVisible,
                  event.window === panel || (self.owner != nil && event.window === self.owner) else { return event }
            let imageSpace = url.pathExtension.lowercased() == "png" && event.keyCode == 49
                && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            let closeShortcut = event.window === panel && event.charactersIgnoringModifiers?.lowercased() == "w"
                && event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command
            if event.keyCode == 53 || imageSpace || closeShortcut || ScreenshotWindowLayering.isQuickLookShortcut(event) {
                self.close()
                return nil
            }
            return event
        }
        ownerClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self, weak owner] event in
            guard let self, self.isVisible, event.window === owner else { return event }
            // An explicit click on a pinned Island is a request to return
            // focus to Lattice, not only to hide Quick Look. Do this before
            // closing so the keyboard no longer belongs to the background app.
            NSApp.activate(ignoringOtherApps: true)
            self.close()
            // Clicking the Island dismisses Quick Look, not the control below.
            return nil
        }
        return panel.isVisible
    }

    @objc private func windowDidGainFocus(_ notification: Notification) {
        guard let focused = notification.object as? NSWindow,
              focused === previewPanel || focused === owner else { return }
        maintainPreviewLevel()
        // QLPreviewPanel can adjust its level again at the end of the native
        // focus handoff. Restore it once more after that AppKit pass.
        DispatchQueue.main.async { [weak self] in self?.maintainPreviewLevel() }
    }

    @objc func windowWillClose(_ notification: Notification) {
        guard let panel = previewPanel, notification.object as? NSWindow === panel else { return }
        perform(#selector(settleHiddenPanel), with: nil, afterDelay: 0, inModes: [.common])
    }

    /// The panel went away by itself while it still had something to show.
    @objc private func settleHiddenPanel() {
        guard let panel = previewPanel, !panel.isVisible else { return }
        close()
    }

    @objc private func closeFromPanel() { close() }

    /// Fading out while Quick Look still fades in makes the two flicker against
    /// each other, and can leave the panel open with nobody in charge of it. The
    /// opacity is set once more as the fade-in ends, up to a second later for a
    /// file Quick Look has yet to load; the delay is for the case that it never is.
    private func watchOpening(of panel: QLPreviewPanel) {
        openingWatch = panel.observe(\.alphaValue) { [weak self] panel, _ in
            guard let self, panel.isVisible, panel.alphaValue == 1 else { return }
            self.perform(#selector(self.openingEnded), with: nil, afterDelay: 0, inModes: [.common])
        }
        perform(#selector(openingEnded), with: nil, afterDelay: 1.5, inModes: [.common])
    }

    @objc private func openingEnded() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(openingEnded), object: nil)
        openingWatch = nil
        if let leavingPanel { fadeOut(leavingPanel) }
    }

    /// Quick Look fades its panel out too, but then sets the opacity back while
    /// the screen still holds the window, so the whole preview flashed up once
    /// more. Here the panel stands clear of every display, where that cannot
    /// show, while Quick Look closes it.
    private func fadeOut(_ panel: QLPreviewPanel) {
        guard !panel.isInFullScreenMode, !panel.styleMask.contains(.fullScreen) else {
            panel.orderOut(nil)
            letGoOfPanel()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // Taken up again for another preview meanwhile.
            guard let self, self.leavingPanel === panel, self.previewPanel == nil else { return }
            // Quick Look has to close the panel itself. Taken off the screen
            // behind its back, it goes on counting the panel as open, and puts
            // it back in front the next time Lattice stops being the active app.
            self.parkedOrigin = panel.frame.origin
            panel.setFrameOrigin(Self.offScreen)
            panel.orderOut(nil)
            self.letGoOfPanel()
            panel.reloadData()
            self.perform(#selector(self.restoreOpacity), with: nil, afterDelay: 0.25, inModes: [.common])
        })
    }

    @objc private func restoreOpacity() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(restoreOpacity), object: nil)
        // Back where it was, so the next preview opens there.
        if let parkedOrigin {
            self.parkedOrigin = nil
            QLPreviewPanel.shared()?.setFrameOrigin(parkedOrigin)
        }
        // Without a duration this also ends a fade that is still running.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            QLPreviewPanel.shared()?.animator().alphaValue = 1
        }
    }

    /// Leaves the responder chain Quick Look finds its controller through.
    private func letGoOfPanel() {
        leavingPanel = nil
        shownURL = nil
        if NSApp.nextResponder === self { NSApp.nextResponder = previousResponder }
        previousResponder = nil
        nextResponder = nil
    }

    private func maintainPreviewLevel() {
        guard let panel = previewPanel, panel.isVisible else { return }
        let level = ScreenshotWindowLayering.previewLevel(above: owner)
        if panel.level != level { panel.level = level }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { shownURL != nil }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = self
        panel.delegate = self
    }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
        if panel === previewPanel {
            perform(#selector(settleHiddenPanel), with: nil, afterDelay: 0, inModes: [.common])
        }
    }
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { shownURL == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        shownURL.map { $0 as NSURL }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { close(); return false }
    override func cancelOperation(_ sender: Any?) { close() }

    func close() {
        if RecorderLiveQuickLookController.shared.isVisible {
            RecorderLiveQuickLookController.shared.close()
        }
        // Clear this before invoking it; a dismissal callback may open another preview.
        let completion = onDismiss
        onDismiss = nil
        let returnFocus = previewPanel?.isKeyWindow == true
        let level = previewPanel?.level ?? .normal
        for notification in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.removeObserver(self, name: notification, object: nil)
        }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let ownerClickMonitor { NSEvent.removeMonitor(ownerClickMonitor) }
        ownerClickMonitor = nil

        let panel = previewPanel
        previewPanel = nil
        if let url = previewURL, isTemporaryURL { try? FileManager.default.removeItem(at: url) }
        previewURL = nil
        isTemporaryURL = false
        if returnFocus, owner?.isVisible == true { owner?.makeKey() }
        owner = nil
        if let panel, panel.isVisible {
            leavingPanel = panel
            // Losing the focus resets the panel's level, which would drop it
            // under the Island for the rest of its fade.
            panel.level = level
            DispatchQueue.main.async { [weak self] in
                if self?.leavingPanel === panel { panel.level = level }
            }
            if openingWatch == nil { fadeOut(panel) }
        } else if leavingPanel == nil {
            letGoOfPanel()
        }
        completion?()
    }
}
