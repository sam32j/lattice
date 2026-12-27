// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Always-on-top floating capsule window for Screen Watcher when not hosted
/// inside the Dynamic Island. Matches pinned-screenshot layering and stays
/// fixed-size while the user zooms or pans the preview inside the viewport.
final class ScreenWatcherFloatingPanel: OverlayPanel {
    static let defaultSize = CGSize(width: 440, height: 274)

    init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
        level = ScreenshotPinWindow.pinLevel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            orderFrontRegardless()
        }
        super.sendEvent(event)
    }
}

/// Manages the single Screen Watcher floating capsule panel.
final class ScreenWatcherFloatingController {
    static let shared = ScreenWatcherFloatingController()

    private var panel: ScreenWatcherFloatingPanel?
    private var lastOrigin: CGPoint?
    private var visibility = ScreenWatcherFloatingVisibility()

    private init() {}

    var isVisible: Bool {
        panel?.isVisible == true
    }

    @discardableResult
    func hideForSelection() -> Bool {
        guard visibility.hideForSelection(hasVisiblePanel: panel?.isVisible == true) == .orderOut,
              let panel else { return false }
        panel.orderOut(nil)
        CATransaction.flush()
        return true
    }

    func restoreAfterSelection() {
        switch visibility.restoreAfterSelection(hasPanel: panel != nil) {
        case .none, .orderOut:
            return
        case .orderFront:
            panel?.orderFrontRegardless()
        case .createAndShow:
            createAndShowPanel()
        }
    }

    func show() {
        switch visibility.show(hasPanel: panel != nil) {
        case .none, .orderOut:
            return
        case .orderFront:
            panel?.orderFrontRegardless()
        case .createAndShow:
            createAndShowPanel()
        }
    }

    func bringToFront() {
        switch visibility.bringToFront(hasPanel: panel != nil, isPanelVisible: panel?.isVisible == true) {
        case .none, .orderOut:
            return
        case .orderFront:
            panel?.orderFrontRegardless()
        case .createAndShow:
            createAndShowPanel()
        }
    }

    func close() {
        visibility.close()
        if let panel {
            lastOrigin = panel.frame.origin
            panel.orderOut(nil)
            panel.contentView = nil
        }
        panel = nil
    }

    private func createAndShowPanel() {
        let size = ScreenWatcherFloatingPanel.defaultSize
        let origin = initialOrigin(for: size)
        let frame = CGRect(origin: origin, size: size)
        let panel = ScreenWatcherFloatingPanel(contentRect: frame)
        let rootView = ScreenWatcherFloatingCapsuleContent(size: size)
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = CGRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        self.panel = panel
        panel.orderFrontRegardless()
    }

    private func initialOrigin(for size: CGSize) -> CGPoint {
        let screen = NSScreen.withMouse ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        if let saved = lastOrigin {
            let clampedX = min(max(saved.x, visible.minX + 12), max(visible.minX + 12, visible.maxX - size.width - 12))
            let clampedY = min(max(saved.y, visible.minY + 12), max(visible.minY + 12, visible.maxY - size.height - 12))
            return CGPoint(x: clampedX, y: clampedY)
        }
        let x = visible.midX - size.width / 2
        let y = visible.maxY - size.height - 28
        return CGPoint(x: x, y: max(visible.minY + 12, y))
    }
}

private struct ScreenWatcherFloatingCapsuleContent: View {
    let size: CGSize

    var body: some View {
        ScreenWatcherView(size: CGSize(width: size.width - 24, height: size.height - 24),
                       isFloatingCapsule: true)
            .padding(12)
            .frame(width: size.width, height: size.height)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.01))
                    .background(Color.black.opacity(0.92),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .preferredColorScheme(.dark)
    }
}
