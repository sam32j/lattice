// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import QuickLookUI

enum ScreenshotQuickLookTests {
    @MainActor static func run(_ suite: TestSuite, image: CGImage) {
        let owner = NSPanel(contentRect: CGRect(x: 100, y: 100, width: 200, height: 100),
                            styleMask: [.titled], backing: .buffered, defer: true)
        owner.isReleasedWhenClosed = false
        owner.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        let preview = ScreenshotQuickLookController()
        defer { preview.close(); owner.close() }
        suite.expect(preview.show(image: image, scale: 2, owner: owner),
                     "original native Quick Look opens without launching an editor")
        suite.expect(preview.presentationWindow === QLPreviewPanel.shared(),
                     "Quick Look uses the native shared panel, not a custom window")
        suite.expect((preview.presentationWindow?.level.rawValue ?? 0) > owner.level.rawValue,
                     "Quick Look remains above its Dynamic Island owner")
        owner.orderFrontRegardless()
        owner.makeKey()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        suite.expect(preview.isVisible &&
                     (preview.presentationWindow?.level.rawValue ?? 0) > owner.level.rawValue,
                     "Island focus does not leave the native Quick Look window underneath")
        suite.expect((preview.presentationWindow as? QLPreviewPanel)?.currentController as AnyObject? === preview,
                     "the native Quick Look panel still belongs to the capture preview after focus changes")
        // macOS sets the opacity back as it closes the panel, which showed the
        // whole preview once more after its fade: it has to leave clear.
        var opacityOnLeaving: [CGFloat] = []
        let leaving = QLPreviewPanel.shared()?.observe(\.isVisible) { panel, _ in
            if !panel.isVisible { opacityOnLeaving.append(panel.alphaValue) }
        }
        defer { leaving?.invalidate() }
        // Another app opening its own Quick Look ends the fade a step early.
        func leftClear() -> Bool { opacityOnLeaving.last.map { $0 < 0.01 } ?? false }
        // A slow Mac may still be sizing the panel to its picture as it closes,
        // so its place is the last one it had before it left the screen.
        var shownAt = preview.presentationWindow?.frame.origin
        let moves = [NSWindow.didMoveNotification, NSWindow.didResizeNotification].map {
            NotificationCenter.default.addObserver(forName: $0, object: preview.presentationWindow, queue: nil) { note in
                guard opacityOnLeaving.isEmpty, let window = note.object as? NSWindow, window.frame.minX > -20_000 else { return }
                shownAt = window.frame.origin
            }
        }
        defer { moves.forEach(NotificationCenter.default.removeObserver) }
        let url = preview.previewURL
        suite.expect(url != nil && FileManager.default.fileExists(atPath: url!.path),
                     "Quick Look owns a preview file for its visible lifetime")
        preview.cancelOperation(nil)
        suite.expect(!preview.isVisible && preview.previewURL == nil,
                     "Escape dismisses native Quick Look and releases its screenshot")
        suite.expect(url.map { !FileManager.default.fileExists(atPath: $0.path) } == true,
                     "dismissing Quick Look removes its temporary preview file")
        let gone = Date().addingTimeInterval(3)
        while !leftClear(), Date() < gone { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        suite.expect(leftClear() && opacityOnLeaving.count == 1, "Escape fades Quick Look out before it leaves the screen")
        // Quick Look puts a panel it still counts as open back in front as the
        // app stops being active, as it does when the island closes.
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        NotificationCenter.default.post(name: NSApplication.willResignActiveNotification, object: NSApp)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        suite.expect(QLPreviewPanel.shared()?.isVisible == false,
                     "a closed preview stays closed when Lattice stops being the active app")
        suite.expect(shownAt != nil && QLPreviewPanel.shared()?.frame.origin == shownAt,
                     "a closed preview keeps the place it was opened at for the next one")
        suite.expect(preview.show(image: image, scale: 2, owner: owner), "Quick Look opens again after its fade")
        // Closed and asked for again while it fades, once it has opened for good.
        RunLoop.main.run(until: Date().addingTimeInterval(0.9))
        preview.close()
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        // The native close button closes the panel itself: it never asks
        // windowShouldClose, so nothing else says that the preview is gone.
        var dismissals = 0
        suite.expect(preview.show(image: image, scale: 2, owner: owner) { dismissals += 1 }
                     && preview.isShowing(from: owner) && !preview.isShowing(from: nil),
                     "Quick Look knows which window it was opened from")
        // The first preview would have finished fading out by now, and taken
        // the panel they share along.
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        suite.expect(preview.isVisible && dismissals == 0 && preview.previewURL != nil,
                     "a preview opened right after another one closed stays open")
        let closing = preview.previewURL
        let button = preview.presentationWindow?.standardWindowButton(.closeButton)
        suite.expect(button != nil, "the native Quick Look panel has a close button")
        opacityOnLeaving = []
        button?.performClick(nil)
        // The panel leaves on its own time.
        let deadline = Date().addingTimeInterval(3)
        while dismissals == 0, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        suite.expect(dismissals == 1 && !preview.isVisible && !preview.isShowing(from: owner)
                     && preview.presentationWindow == nil && preview.previewURL == nil,
                     "the close button of Quick Look tells the window it came from, once")
        suite.expect(closing.map { !FileManager.default.fileExists(atPath: $0.path) } == true,
                     "the close button of Quick Look removes the temporary preview file too")
        while !leftClear(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        suite.expect(leftClear() && opacityOnLeaving.count == 1, "the close button fades Quick Look out before it leaves the screen")
        // Closed before the panel has even begun to appear.
        opacityOnLeaving = []
        suite.expect(preview.show(image: image, scale: 2, owner: owner), "Quick Look opens once more")
        preview.close()
        let settled = Date().addingTimeInterval(3)
        // Opening hides the panel for a moment as well, still at full opacity.
        while !leftClear(), Date() < settled { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        suite.expect(leftClear() && QLPreviewPanel.shared()?.isVisible == false,
                     "a preview closed as it opens does not stay behind")
    }
}
