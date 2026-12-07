// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// A file proxy, separate from the image's move gesture and click-through mode.
final class ScreenshotPinDragView: NSVisualEffectView, NSDraggingSource {
    private weak var pin: ScreenshotPinWindow?
    private var mouseDownEvent: NSEvent?
    private var keptAtStart = false
    private var prewrittenDragURL: URL?
    private var prewriteGeneration: UInt64 = 0
    private var didDrag = false
    private let icon = NSImageView(frame: CGRect(x: 42, y: 5, width: 16, height: 16))
    private var grips: [NSView] = []
    static let regularSize = CGSize(width: 100, height: 26)
    static let compactSize = CGSize(width: 40, height: 14)

    init(pin: ScreenshotPinWindow) {
        self.pin = pin
        super.init(frame: CGRect(x: 0, y: 0, width: 100, height: 26))
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        appearance = NSAppearance(named: .darkAqua)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.masksToBounds = true
        icon.image = NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
        icon.contentTintColor = .white
        addSubview(icon)
        for x: CGFloat in [17, 66] {
            let grip = NSView(frame: CGRect(x: x, y: 12, width: 17, height: 2))
            grip.wantsLayer = true
            grip.layer?.cornerRadius = 1
            grip.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.65).cgColor
            addSubview(grip)
            grips.append(grip)
        }
        let title = ScreenshotPinStrings.localized(L10n.shared.language).drag
        toolTip = title
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(title)

        refreshPrewrittenDragImage()
    }

    /// Invalidates any stale prewritten PNG (including an in-flight export)
    /// and pre-writes a fresh temporary PNG for the pin's current image.
    func refreshPrewrittenDragImage() {
        prewriteGeneration &+= 1
        let generation = prewriteGeneration
        if let staleURL = prewrittenDragURL {
            prewrittenDragURL = nil
            if !didDrag {
                let folder = staleURL.deletingLastPathComponent()
                DispatchQueue.global(qos: .utility).async {
                    try? FileManager.default.removeItem(at: folder)
                }
            }
        }
        didDrag = false
        guard let pin, !pin.isClosed else { return }
        let image = pin.image
        let scale = pin.captureScale
        let fileName = ScreenshotSupport.fileName(prefix: FeatureStrings.screenshot(L10n.shared.language).fileNamePrefix,
                                                  date: Date())
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let data = ScreenshotRenderer.pngData(from: image, scale: scale),
                  let url = try? ScreenshotSupport.temporaryDragFile(data: data, name: fileName) else {
                return
            }
            let folder = url.deletingLastPathComponent()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.prewriteGeneration == generation,
                      let pin = self.pin, !pin.isClosed else {
                    try? FileManager.default.removeItem(at: folder)
                    return
                }
                self.prewrittenDragURL = url
            }
        }
    }

    deinit {
        if !didDrag, let url = prewrittenDragURL {
            let folder = url.deletingLastPathComponent()
            DispatchQueue.global(qos: .utility).async {
                try? FileManager.default.removeItem(at: folder)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// A pin too small for its controls keeps only a small grip.
    func setCompact(_ compact: Bool) {
        let size = compact ? Self.compactSize : Self.regularSize
        setFrameSize(size)
        layer?.cornerRadius = size.height / 2
        icon.isHidden = compact
        if compact {
            grips[0].frame = CGRect(x: 12, y: 6, width: 16, height: 2)
            grips[1].isHidden = true
        } else {
            grips[0].frame = CGRect(x: 17, y: 12, width: 17, height: 2)
            grips[1].frame = CGRect(x: 66, y: 12, width: 17, height: 2)
            grips[1].isHidden = false
        }
        window?.invalidateCursorRects(for: self)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
        pin?.orderFrontRegardless()
        mouseDownEvent = event
    }

    override func mouseDragged(with event: NSEvent) {
        guard let initial = mouseDownEvent, let pin, !pin.isClosed else { return }
        let distance = hypot(event.locationInWindow.x - initial.locationInWindow.x,
                             event.locationInWindow.y - initial.locationInWindow.y)
        guard distance >= 4 else { return }
        mouseDownEvent = nil
        keptAtStart = initial.modifierFlags.contains(.option) || event.modifierFlags.contains(.option)
        didDrag = true
        if let url = prewrittenDragURL {
            let folder = url.deletingLastPathComponent()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3600) {
                try? FileManager.default.removeItem(at: folder)
            }
        }
        let strings = FeatureStrings.screenshot(L10n.shared.language)
        let provider = ScreenshotPinFilePromise.make(image: pin.image, scale: pin.captureScale,
            fileName: ScreenshotSupport.fileName(prefix: strings.fileNamePrefix, date: Date()),
            prewrittenURL: prewrittenDragURL)
        let item = NSDraggingItem(pasteboardWriter: provider)
        let preview = NSImage(cgImage: pin.image, size: CGSize(width: pin.frame.width, height: pin.frame.height))
        item.setDraggingFrame(CGRect(x: bounds.midX - 60, y: bounds.midY - 30, width: 120, height: 60), contents: preview)
        NotificationCenter.default.post(name: .screenshotPinDragDidBegin, object: pin)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        var modifiers = NSEvent.modifierFlags
        if keptAtStart { modifiers.insert(.option) }
        completeDrag(operation: operation, modifiers: modifiers)
    }

    func completeDrag(operation: NSDragOperation, modifiers: NSEvent.ModifierFlags) {
        mouseDownEvent = nil
        keptAtStart = false
        NotificationCenter.default.post(name: .screenshotPinDragDidEnd, object: pin)
        if operation.contains(.copy), !modifiers.contains(.option) { pin?.closePin() }
    }
}
