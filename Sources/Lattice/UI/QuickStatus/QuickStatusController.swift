// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import QuartzCore
import SwiftUI

/// Shared height budget between the floating panel and its SwiftUI content.
@MainActor
final class QuickStatusPanelLayoutState: ObservableObject {
    @Published var maxHeight: CGFloat = 640
}

/// Owns the separate Quick Status `NSStatusItem`, its CoreGraphics Retina icon,
/// and its borderless floating panel (inspired by Status Trio's `AnchoredStatusPanel`).
@MainActor
final class QuickStatusController: NSObject {
    static let shared = QuickStatusController()

    var onOpenBatteryInfo: ((NSStatusBarButton) -> Void)?
    var onOpenSettings: (() -> Void)?

    private var statusItem: NSStatusItem?
    private var panel: QuickStatusFloatingPanel?
    private var cancellables: Set<AnyCancellable> = []
    private var defaultsObserver: NSObjectProtocol?
    private var appearanceObservation: NSKeyValueObservation?

    /// The preferences Quick Status reads. `UserDefaults.didChangeNotification`
    /// fires for every write anywhere in the app, so the icon is only redrawn
    /// (and the feature only re-synced) when one of these actually changed.
    private struct PreferenceSnapshot: Equatable {
        var enabled: Bool
        var middleSource: QuickStatusMiddleSource
        var prioritizeNetworkErrors: Bool
        var volumeStyle: QuickStatusVolumeStyle

        static func read() -> PreferenceSnapshot {
            let defaults = UserDefaults.standard
            return PreferenceSnapshot(
                enabled: defaults.bool(forKey: DefaultsKey.quickStatusEnabled),
                middleSource: QuickStatusMiddleSource(
                    rawValue: defaults.string(forKey: DefaultsKey.quickStatusMiddleSource) ?? ""
                ) ?? .bluetoothDevice,
                prioritizeNetworkErrors: defaults.object(forKey: DefaultsKey.quickStatusPrioritizeNetworkErrors) as? Bool ?? true,
                volumeStyle: QuickStatusVolumeStyle(
                    rawValue: defaults.string(forKey: DefaultsKey.quickStatusVolumeStyle) ?? ""
                ) ?? .arc
            )
        }
    }

    private var preferences = PreferenceSnapshot.read()
    private var lastRenderKey: RenderKey?
    private var appearanceRefresh: DispatchWorkItem?

    /// While the item is Command-dragged, AppKit moves it through a drag window
    /// and its effective appearance flips many times a second; redrawing on each
    /// flip made the icon flicker. Appearance changes are coalesced, and held
    /// until the mouse is released.
    private func scheduleAppearanceRefresh() {
        appearanceRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if NSEvent.pressedMouseButtons != 0 {
                self.scheduleAppearanceRefresh()
                return
            }
            self.appearanceRefresh = nil
            self.updateStatusItemIcon()
        }
        appearanceRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private struct RenderKey: Equatable {
        var state: QuickStatusIconState
        var preferences: PreferenceSnapshot
        var scale: CGFloat
        var appearanceName: NSAppearance.Name?
    }

    private override init() {
        super.init()
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let next = PreferenceSnapshot.read()
                guard next != self.preferences else { return }
                self.preferences = next
                self.syncWithPreferences()
                self.updateStatusItemIcon()
            }
        }
    }

    deinit {
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
    }

    func syncWithPreferences() {
        preferences = PreferenceSnapshot.read()
        if preferences.enabled {
            enableIfNeeded()
        } else {
            disable()
        }
    }

    private func enableIfNeeded() {
        QuickStatusStore.shared.start()
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: 28)
        item.autosaveName = "io.github.sam32j.lattice.quickstatus"
        if let button = item.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.title = ""
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone

            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.scheduleAppearanceRefresh() }
            }
        }
        statusItem = item

        // `@Published` emits in willSet, so render from the emitted value.
        QuickStatusStore.shared.$iconState
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.updateStatusItemIcon(state: state)
            }
            .store(in: &cancellables)

        updateStatusItemIcon()
    }

    private func disable() {
        closePopover()
        cancellables.removeAll()
        appearanceObservation?.invalidate()
        appearanceObservation = nil
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
        lastRenderKey = nil
        QuickStatusStore.shared.stop()
    }

    private func updateStatusItemIcon(state: QuickStatusIconState? = nil) {
        guard let button = statusItem?.button else { return }
        // Never swap the image mid-press (a click or a Command-drag of the
        // item); the deferred refresh draws the latest state on release.
        if NSEvent.pressedMouseButtons != 0 {
            scheduleAppearanceRefresh()
            return
        }
        let iconState = state ?? QuickStatusStore.shared.iconState
        // RSSI changes on every Wi-Fi sample, but the icon only draws bars.
        var keyState = iconState
        if case .connected(let bars, let ssid, _, let band) = keyState.wifi {
            keyState.wifi = .connected(bars: bars, ssid: ssid, rssi: nil, band: band)
        }
        let scale = button.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let appearance = button.effectiveAppearance
        let key = RenderKey(
            state: keyState,
            preferences: preferences,
            scale: scale,
            appearanceName: appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark,
                                                        .accessibilityHighContrastAqua,
                                                        .accessibilityHighContrastDarkAqua])
        )
        guard key != lastRenderKey else { return }

        if let img = QuickStatusIconRenderer.menuBarImage(
            state: iconState,
            middleSource: preferences.middleSource,
            prioritizeNetworkErrors: preferences.prioritizeNetworkErrors,
            volumeStyle: preferences.volumeStyle,
            size: 24,
            scale: scale,
            appearance: appearance
        ) {
            button.image = img
            lastRenderKey = key
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        let eventType = NSApp.currentEvent?.type
        if eventType == .rightMouseUp {
            showContextMenu(from: sender)
        } else {
            togglePanel(from: sender)
        }
    }

    private func togglePanel(from button: NSStatusBarButton) {
        if let panel, panel.isVisible {
            closePopover()
            return
        }

        let floatingPanel = QuickStatusFloatingPanel()
        floatingPanel.onClose = { [weak self] in
            self?.panel = nil
            QuickStatusStore.shared.setPopoverOpen(false)
        }
        floatingPanel.shouldIgnoreOutsideClick = { [weak button] screenPoint in
            guard let button, let win = button.window else { return false }
            let rect = win.convertToScreen(button.convert(button.bounds, to: nil))
            return rect.contains(screenPoint)
        }

        let view = QuickStatusPopoverView(
            store: QuickStatusStore.shared,
            layoutState: floatingPanel.layoutState,
            onContentHeightChange: { [weak floatingPanel] height in
                floatingPanel?.scheduleHeightUpdate(height)
            },
            onOpenBatteryInfo: { [weak self, weak button] in
                self?.closePopover()
                if let button { self?.onOpenBatteryInfo?(button) }
            }
        )
        floatingPanel.installContent(view)

        panel = floatingPanel
        QuickStatusStore.shared.setPopoverOpen(true)
        floatingPanel.show(anchoredTo: button)
    }

    func closePopover() {
        panel?.close()
        panel = nil
        QuickStatusStore.shared.setPopoverOpen(false)
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        closePopover()
        let qs = FeatureStrings.quickStatus(L10n.shared.language)
        let menu = NSMenu()
        let openItem = NSMenuItem(title: qs.openQuickStatusSettings, action: #selector(menuOpenSettings), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        menu.addItem(.separator())
        let offItem = NSMenuItem(title: qs.turnOffQuickStatus, action: #selector(menuTurnOff), keyEquivalent: "")
        offItem.target = self
        menu.addItem(offItem)

        statusItem?.menu = menu
        button.performClick(nil)
        DispatchQueue.main.async { [weak self] in
            self?.statusItem?.menu = nil
        }
    }

    @objc private func menuOpenSettings() {
        onOpenSettings?()
    }

    @objc private func menuTurnOff() {
        UserDefaults.standard.set(false, forKey: DefaultsKey.quickStatusEnabled)
        syncWithPreferences()
    }
}

// MARK: - Panel Geometry

/// Geometry shared by the panel window and its SwiftUI card. The window is the
/// card plus transparent insets that leave room for the card's own shadow.
enum QuickStatusPanelMetrics {
    static let cardWidth: CGFloat = 330
    static let cornerRadius: CGFloat = 16
    static let sideInset: CGFloat = 24
    static let topInset: CGFloat = 4
    static let bottomInset: CGFloat = 34
    static var windowWidth: CGFloat { cardWidth + sideInset * 2 }
    static var verticalInsets: CGFloat { topInset + bottomInset }
}

// MARK: - Borderless Floating Panel

/// A transparent borderless panel whose SwiftUI content draws the glass card,
/// its clip and its shadow. The window never resizes on an animation frame:
/// it grows to a new target height at once (the card then animates into the
/// space) and shrinks only after a collapse has settled, so the card's spring
/// is the only thing that moves.
@MainActor
private final class QuickStatusFloatingPanel: NSPanel {
    static let anchorGap: CGFloat = 6
    static let screenMargin: CGFloat = 8
    static let maximumCardHeight: CGFloat = 680

    let layoutState = QuickStatusPanelLayoutState()
    var onClose: (() -> Void)?
    var shouldIgnoreOutsideClick: ((NSPoint) -> Bool)?

    private weak var anchorButton: NSStatusBarButton?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var cancellables: Set<AnyCancellable> = []
    private var pendingReveal = false
    private var revealFallback: DispatchWorkItem?
    private var shrinkWork: DispatchWorkItem?
    /// The card's unclamped natural height reported by SwiftUI.
    private var naturalCardHeight: CGFloat = 0
    /// The card height the content last reported (its clamped animation target).
    private var cardHeight: CGFloat = 0
    /// The card height the window currently has room for.
    private var windowCardHeight: CGFloat = 0

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: QuickStatusPanelMetrics.windowWidth, height: 240),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        // The card draws its own shadow; a window shadow would be computed from
        // the transparent margins and lag behind the animation.
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        animationBehavior = .none
        isMovable = false
        isMovableByWindowBackground = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func installContent<Content: View>(_ rootView: Content) {
        let hosting = NSHostingView(rootView: rootView)
        // Never let the hosting view resize the window from its bottom edge.
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
        contentView = hosting
    }

    func show(anchoredTo button: NSStatusBarButton) {
        anchorButton = button
        updateMaxHeightBudget()
        installObservers()

        // Start with room for the largest card; the first measurement from the
        // content sizes the window exactly before it becomes visible.
        windowCardHeight = layoutState.maxHeight
        setFrame(placementFrame(cardHeight: windowCardHeight), display: false)
        alphaValue = 0
        pendingReveal = true
        orderFrontRegardless()
        makeKey()
        makeFirstResponder(nil)

        let fallback = DispatchWorkItem { [weak self] in self?.reveal() }
        revealFallback = fallback
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: fallback)
    }

    private func reveal() {
        guard isVisible, pendingReveal else { return }
        pendingReveal = false
        revealFallback?.cancel()
        revealFallback = nil
        if cardHeight > 0 {
            windowCardHeight = cardHeight
            setFrame(placementFrame(cardHeight: cardHeight), display: true)
        }
        makeKey()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            alphaValue = 1
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.1
                self.animator().alphaValue = 1
            }
        }
    }

    /// Receives the card's natural height from SwiftUI. Applied on the next
    /// main-actor turn using the current height budget so stale measurements
    /// cannot restore an obsolete size.
    func scheduleHeightUpdate(_ height: CGFloat) {
        guard height.isFinite, height > 0 else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible else { return }
            self.naturalCardHeight = height
            self.cardHeight = min(height, self.layoutState.maxHeight).rounded(.up)
            if self.pendingReveal {
                self.reveal()
            } else {
                self.applyCardHeight()
            }
        }
    }

    private func applyCardHeight() {
        if cardHeight > windowCardHeight + 0.5 {
            // Grow now, in one step, before the card animates into the space.
            shrinkWork?.cancel()
            shrinkWork = nil
            windowCardHeight = cardHeight
            setFrame(placementFrame(cardHeight: cardHeight), display: true)
        } else if cardHeight < windowCardHeight - 0.5 {
            // Keep the room until the collapse has finished animating.
            shrinkWork?.cancel()
            let delay = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                ? 0 : QuickStatusMotion.settleDuration
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.isVisible else { return }
                self.shrinkWork = nil
                self.windowCardHeight = self.cardHeight
                self.setFrame(self.placementFrame(cardHeight: self.cardHeight), display: true)
            }
            shrinkWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    private func updateMaxHeightBudget() {
        let maxH = availableMaxCardHeight()
        if abs(layoutState.maxHeight - maxH) >= 1 {
            layoutState.maxHeight = maxH
        }
    }

    private func anchorGeometry() -> (anchor: NSRect, visible: NSRect)? {
        guard let button = anchorButton, let win = button.window else { return nil }
        let anchorRect = win.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchorRect.midX, y: anchorRect.midY)) }
            ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return (anchorRect, visible)
    }

    private func availableMaxCardHeight() -> CGFloat {
        guard let (anchorRect, visible) = anchorGeometry() else { return 640 }
        let cardTop = min(anchorRect.minY - Self.anchorGap, visible.maxY - Self.anchorGap)
        return max(200, min(Self.maximumCardHeight, cardTop - visible.minY - Self.screenMargin))
    }

    /// The card's top edge sits `anchorGap` below the status button; the card
    /// is centered on the button and kept inside the visible frame. The window
    /// adds the transparent shadow insets around it.
    private func placementFrame(cardHeight: CGFloat) -> NSRect {
        let insets = QuickStatusPanelMetrics.self
        let windowHeight = cardHeight + insets.verticalInsets
        guard let (anchorRect, visible) = anchorGeometry() else {
            return NSRect(x: frame.minX, y: frame.maxY - windowHeight,
                          width: insets.windowWidth, height: windowHeight)
        }
        let cardWidth = insets.cardWidth
        var cardX = anchorRect.midX - cardWidth / 2
        cardX = min(max(cardX, visible.minX + Self.screenMargin), visible.maxX - Self.screenMargin - cardWidth)
        let cardTop = min(anchorRect.minY - Self.anchorGap, visible.maxY - Self.anchorGap)
        let windowTop = cardTop + insets.topInset
        return NSRect(x: (cardX - insets.sideInset).rounded(),
                      y: (windowTop - windowHeight).rounded(),
                      width: insets.windowWidth,
                      height: windowHeight.rounded())
    }

    /// The visible card, in screen coordinates. Clicks outside it (including on
    /// the transparent shadow margins) dismiss the panel.
    private var cardScreenRect: NSRect {
        let insets = QuickStatusPanelMetrics.self
        let top = frame.maxY - insets.topInset
        let height = max(cardHeight, windowCardHeight, 1)
        return NSRect(x: frame.minX + insets.sideInset, y: top - height,
                      width: insets.cardWidth, height: height)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            close()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func close() {
        guard isVisible else { return }
        pendingReveal = false
        revealFallback?.cancel()
        revealFallback = nil
        shrinkWork?.cancel()
        shrinkWork = nil
        removeObservers()
        super.close()
        // Tear the SwiftUI tree down with the window so nothing it owns
        // (observers, focus, timers) outlives the panel.
        contentView = nil
        onClose?()
    }

    private func installObservers() {
        removeObservers()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isVisible else { return }
                let loc = NSEvent.mouseLocation
                if self.cardScreenRect.contains(loc) { return }
                if self.shouldIgnoreOutsideClick?(loc) == true { return }
                self.close()
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.isVisible else { return event }
            let loc = NSEvent.mouseLocation
            if event.window === self, self.cardScreenRect.contains(loc) { return event }
            if self.shouldIgnoreOutsideClick?(loc) == true { return event }
            self.close()
            return event.window === self ? nil : event
        }

        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.isVisible else { return }
                if self.shouldIgnoreOutsideClick?(NSEvent.mouseLocation) == true { return }
                self.close()
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                guard let self, self.isVisible else { return }
                if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                    return
                }
                if self.shouldIgnoreOutsideClick?(NSEvent.mouseLocation) == true { return }
                self.close()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.isVisible else { return }
                self.updateMaxHeightBudget()
                if self.naturalCardHeight > 0 {
                    self.cardHeight = min(self.naturalCardHeight, self.layoutState.maxHeight).rounded(.up)
                } else if self.cardHeight > 0 {
                    self.cardHeight = min(self.cardHeight, self.layoutState.maxHeight).rounded(.up)
                }
                self.shrinkWork?.cancel()
                self.shrinkWork = nil
                self.windowCardHeight = max(self.cardHeight, 1)
                self.setFrame(self.placementFrame(cardHeight: self.windowCardHeight), display: true)
            }
            .store(in: &cancellables)
    }

    private func removeObservers() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        cancellables.removeAll()
    }
}
