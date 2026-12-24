// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

final class KeyableHubPanel: OverlayPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// How much of its window the floating Hub fills from the top; all of it at
/// rest. Only the glass and the page's clip follow it, so a page on its way
/// in or out is never laid out again for the panel's sake.
final class HubPanelSurface: ObservableObject {
    @Published fileprivate(set) var height: CGFloat?
}

/// Owns the *only* HUD resize animation. Resizing a window is dear enough to
/// miss frames, so it is resized once, to hold the taller of the two pages,
/// and the surface drawn in it moves from one height to the other. The window
/// closes in on the surface again when that comes to rest.
///
/// The top edge is the invariant: content changes can never make the shared
/// header move, except up when the display has no room left below.
final class HubPanelResizer: NSObject {
    let surface = HubPanelSurface()
    private weak var panel: NSPanel?
    /// In step with the display the panel is on: a timer of its own, at half
    /// the display's rate and out of phase with it, made the edge stutter.
    private var link: CADisplayLink?
    private var lastTick: TimeInterval = 0
    private var height = HubPanelSpring(0)
    /// The top edge, while the panel makes room for itself below.
    private var top: HubPanelSpring?

    /// Where the panel's top edge is, or is heading.
    func restingTop(of window: NSPanel) -> CGFloat {
        panel === window ? top?.target ?? window.frame.maxY : window.frame.maxY
    }

    /// The user has taken hold of the panel: it stays where they put it.
    func releaseTop() { top = nil }

    /// Ends any motion where it was heading.
    func land() {
        guard let panel, link != nil else { return stop() }
        let end = Self.topAnchoredFrame(centerX: panel.frame.midX, top: top?.target ?? panel.frame.maxY,
                                        width: panel.frame.width, height: height.target)
        stop()
        panel.setFrame(end, display: true, animate: false)
        panel.invalidateShadow()
    }

    private func stop() {
        link?.invalidate()
        link = nil
        panel = nil
        top = nil
        if surface.height != nil { surface.height = nil }
    }

    func resize(_ window: NSPanel, to size: CGSize, top newTop: CGFloat, maximumHeight: CGFloat, animated: Bool) {
        let target = min(size.height, maximumHeight)
        guard target >= 100, size.width >= 200 else { return }
        let frame = window.frame, moving = link != nil && panel === window
        let current = moving ? surface.height ?? frame.height : frame.height

        if abs((moving ? height.target : current) - target) <= 0.5,
           abs(frame.width - size.width) <= 0.5,
           abs(restingTop(of: window) - newTop) <= 0.5 { return }

        // The accordion's animatable layout supplies intermediate heights.
        // Follow it directly instead of adding an animation of its own.
        if !animated {
            stop()
            window.setFrame(Self.topAnchoredFrame(centerX: frame.midX, top: newTop, width: size.width, height: target),
                            display: true, animate: false)
            return
        }

        // Sent elsewhere on its way, it turns there without stopping first.
        height = HubPanelSpring(current, target: target, velocity: moving ? height.velocity : 0)
        top = abs(newTop - frame.maxY) <= 0.5 ? nil
            : HubPanelSpring(frame.maxY, target: newTop, velocity: moving ? top?.velocity ?? 0 : 0)
        panel = window
        surface.height = current
        let room = max(current, target) + 2 * HubPanelSpring.give
        if frame.height < room || abs(frame.width - size.width) > 0.5 {
            window.setFrame(Self.topAnchoredFrame(centerX: frame.midX, top: frame.maxY, width: size.width,
                                                  height: max(room, moving ? frame.height : 0)),
                            display: true, animate: false)
        }
        guard !moving else { return }
        lastTick = 0
        link?.invalidate()
        let link = window.displayLink(target: self, selector: #selector(tick(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    private static func topAnchoredFrame(centerX: CGFloat, top: CGFloat,
                                         width: CGFloat, height: CGFloat) -> NSRect {
        NSRect(x: centerX - width / 2, y: top - height,
               width: width, height: height)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let panel, panel.isVisible else { land(); return }
        // The new page's first layout can hold up a few frames. The panel
        // waits them out and goes on from where it is rather than leaping.
        let frame = link.targetTimestamp - link.timestamp
        let elapsed = lastTick == 0 ? frame : min(link.targetTimestamp - lastTick, frame * 1.5)
        lastTick = link.targetTimestamp
        height.advance(elapsed)
        if top != nil {
            top?.advance(elapsed)
            if let top { panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: top.value)) }
        }
        if height.settled, top?.settled ?? true {
            land()
        } else {
            surface.height = height.value
            panel.invalidateShadow()
        }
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
        panelResizer.land()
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
        let requiredTop = screen.minY + 16 + min(size.height, maximumHeight)
        let top = max(panelResizer.restingTop(of: panel), min(screen.maxY - 16, requiredTop))
        // During opening/closing of Manage Tools, the accordion produces
        // intermediate heights already. Later discrete grid/tray edits still
        // deserve a smooth native resize rather than an abrupt jump.
        let now = ProcessInfo.processInfo.systemUptime
        let editingTransitionInFlight = now - editingChangedAt < 0.28
        let contentDrivesResize = now < contentDrivenResizeUntil
        let animate = !editingTransitionInFlight && !contentDrivesResize &&
            !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panelResizer.resize(panel, to: size, top: top, maximumHeight: maximumHeight,
                            animated: animate)
    }
}
