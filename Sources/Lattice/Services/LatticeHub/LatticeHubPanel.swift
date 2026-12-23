// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

final class KeyableHubPanel: OverlayPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the *only* native HUD resize animation. Every intermediate frame is
/// reconstructed using the same top coordinate, so content changes can never
/// make the shared header move vertically. SwiftUI owns opacity/accordion
/// changes; it does not animate the NSPanel frame.
final class HubPanelResizer: NSObject {
    private weak var panel: NSPanel?
    /// In step with the display the panel is on: a timer of its own, at half
    /// the display's rate and out of phase with it, made the edge stutter.
    private var link: CADisplayLink?
    private var lastTick: TimeInterval = 0
    private var height = HubPanelSpring(0)
    private var targetWidth: CGFloat = 0
    private var top: CGFloat = 0
    private var centerX: CGFloat = 0

    func cancel() {
        link?.invalidate()
        link = nil
        panel = nil
    }

    func resize(_ window: NSPanel, to size: CGSize, maximumHeight: CGFloat, animated: Bool) {
        let height = min(size.height, maximumHeight)
        guard height >= 100, size.width >= 200 else { return }

        if animated, link != nil, panel === window,
           abs(self.height.target - height) <= 0.5,
           abs(targetWidth - size.width) <= 0.5 { return }

        // This is sampled from the window, not from SwiftUI content. Once an
        // animation begins, all subsequent frames reuse this fixed top edge.
        let frame = window.frame
        if link == nil,
           abs(frame.height - height) <= 0.5,
           abs(frame.width - size.width) <= 0.5 { return }
        let fixedTop = link == nil ? frame.maxY : top
        let fixedCenter = link == nil ? frame.midX : centerX
        let destination = Self.topAnchoredFrame(centerX: fixedCenter, top: fixedTop,
                                                width: size.width, height: height)

        // The accordion's animatable layout supplies intermediate heights.
        // Follow it directly instead of adding an animation of its own.
        if !animated {
            cancel()
            window.setFrame(destination, display: true, animate: false)
            return
        }

        // Sent elsewhere on its way, it turns there without stopping first.
        let velocity = link == nil ? 0 : self.height.velocity
        cancel()
        panel = window
        top = fixedTop
        centerX = fixedCenter
        self.height = HubPanelSpring(frame.height, target: height, velocity: velocity)
        targetWidth = size.width
        lastTick = 0
        let link = window.displayLink(target: self, selector: #selector(tick(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    // The window's upper edge is the invariant across both direct and
    // animated resizing. Use one calculation for every frame.
    private static func topAnchoredFrame(centerX: CGFloat, top: CGFloat,
                                         width: CGFloat, height: CGFloat) -> NSRect {
        NSRect(x: centerX - width / 2, y: top - height,
               width: width, height: height)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let panel, panel.isVisible else { cancel(); return }
        // The new page's first layout can hold up a few frames. The panel
        // waits them out and goes on from where it is rather than leaping.
        let frame = link.targetTimestamp - link.timestamp
        let elapsed = lastTick == 0 ? frame : min(link.targetTimestamp - lastTick, frame * 1.5)
        lastTick = link.targetTimestamp
        height.advance(elapsed)
        // Only the height moves. The window's top cannot drift, because y is
        // worked out as top - height on every tick.
        panel.setFrame(Self.topAnchoredFrame(centerX: centerX, top: top, width: targetWidth, height: height.value),
                       display: true, animate: false)
        if height.settled { cancel() }
    }
}

extension LatticeHubService {
    func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = KeyableHubPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 380),
                                    styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered,
                                    defer: false)
        panel.title = "Lattice Hub"
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // Explicitly false, not the default: a clear window otherwise lets the
        // pointer through its transparent pixels to whatever is beneath.
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingController(rootView: LatticeHubView())
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentViewController = host
        if let content = panel.contentView {
            content.wantsLayer = true
            content.layer?.cornerRadius = HubDynamicGlassBackdrop.panelCornerRadius
            content.layer?.cornerCurve = .continuous
            content.layer?.masksToBounds = true
        }
        self.panel = panel
        return panel
    }

    func position(_ panel: NSPanel, anchoredBelow anchor: NSRect? = nil) {
        panelResizer.cancel()
        // Never inherit the previous presentation's height limit when opening
        // on a new display or after the user has changed visible tools.
        setFloatingPanelHeightBudget(.greatestFiniteMagnitude)
        panel.contentViewController?.view.layoutSubtreeIfNeeded()
        let raw = panel.contentViewController?.view.fittingSize ?? .zero
        let screen = NSScreen.pointerVisibleFrame
        let maximumOpeningHeight = max(100, screen.height - 32)
        let size = (raw.width >= 200 && raw.height >= 100)
            ? NSSize(width: raw.width, height: min(raw.height, maximumOpeningHeight))
            : NSSize(width: 420, height: min(380, maximumOpeningHeight))
        let x: CGFloat
        let y: CGFloat
        if let anchor {
            x = anchor.midX - size.width / 2
            y = anchor.minY - size.height - 6
        } else {
            x = screen.midX - size.width / 2
            y = screen.minY + (screen.height - size.height) * 0.62
        }
        let frame = NSRect(x: max(screen.minX + 16, min(x, screen.maxX - size.width - 16)),
                           y: min(screen.maxY - size.height - 16, max(screen.minY + 16, y)),
                           width: size.width, height: size.height)
        panel.setFrame(frame, display: true, animate: false)
        // A stable budget is established once on presentation, not recomputed
        // from panel.frame during each animation tick. Content can scroll once
        // this height is reached; the native panel never clips its own corners.
        setFloatingPanelHeightBudget(maximumOpeningHeight)
    }

    func updatePanelSize(_ size: CGSize) {
        guard let panel, panel.isVisible,
              size.width >= 200, size.height >= 100 else { return }
        let screen = panel.screen?.visibleFrame ?? NSScreen.pointerVisibleFrame
        // A moved panel can grow by relocating upward before any clipping is
        // needed. The height budget is screen-relative, never based on the
        // panel's previous top edge (which may have been dragged downward).
        let maximumHeight = max(100, screen.height - 32)
        if panel.frame.maxY - min(size.height, maximumHeight) < screen.minY + 16 {
            let requiredTop = screen.minY + 16 + min(size.height, maximumHeight)
            let safeTop = min(screen.maxY - 16, requiredTop)
            if safeTop > panel.frame.maxY + 0.5 {
                panelResizer.cancel()
                var shifted = panel.frame
                shifted.origin.y += safeTop - panel.frame.maxY
                panel.setFrame(shifted, display: true, animate: false)
            }
        }
        // During opening/closing of Manage Tools, the accordion produces
        // intermediate heights already. Later discrete grid/tray edits still
        // deserve a smooth native resize rather than an abrupt jump.
        let now = ProcessInfo.processInfo.systemUptime
        let editingTransitionInFlight = now - editingChangedAt < 0.28
        let contentDrivesResize = now < contentDrivenResizeUntil
        let animate = !editingTransitionInFlight && !contentDrivesResize &&
            !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panelResizer.resize(panel, to: size, maximumHeight: maximumHeight,
                            animated: animate)
    }
}
