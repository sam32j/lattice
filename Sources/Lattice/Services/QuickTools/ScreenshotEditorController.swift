// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import SwiftUI
import Vision

/// Everything the annotation editor can do to one capture: the mutable
/// document (image, annotations, undo history) and the export paths. The
/// SwiftUI editor view observes this model; geometry is in image pixels.
final class ScreenshotEditorModel: ObservableObject, BackdropEditing {
    @Published private(set) var baseImage: CGImage
    @Published var annotations: [ScreenshotSupport.Annotation] = []
    @Published var selectedIDs: Set<UUID> = [] {
        didSet {
            if let selectedID, let annotation = annotations.first(where: { $0.id == selectedID }) {
                if annotation.tool == .rect || annotation.tool == .redact {
                    cornerRadiusEnabled = annotation.isRounded
                }
            }
        }
    }
    /// Single-object tools are unavailable for a mixed selection.
    var selectedID: UUID? {
        get { selectedIDs.count == 1 ? selectedIDs.first : nil }
        set { selectedIDs = newValue.map { [$0] } ?? [] }
    }
    @Published var editingTextID: UUID?
    @Published var tool: ScreenshotSupport.Tool {
        didSet {
            UserDefaults.standard.set(tool.rawValue, forKey: DefaultsKey.screenshotLastTool)
            if tool != .select { textSelectionEnabled = false; clearTextSelection() }
            if tool != oldValue, tool != .select {
                selectedID = nil
                editingTextID = nil
            }
            if tool == .crop, oldValue != .crop {
                selectedID = nil
                let bounds = CGRect(origin: .zero, size: imageSize)
                cropDraft = cropAspect.fitted(bounds, within: bounds, imageSize: imageSize)
            } else if oldValue == .crop {
                cropDraft = nil
                cropLoupePoint = nil
            }
        }
    }
    @Published var textSelectionEnabled = false { didSet { if !textSelectionEnabled { clearTextSelection() } } }
    @Published var cropAspect = ScreenshotCropAspect.free {
        didSet {
            if let cropDraft {
                self.cropDraft = cropAspect.fitted(cropDraft, within: CGRect(origin: .zero, size: imageSize), imageSize: imageSize)
            }
        }
    }
    /// Words recognized locally, selected only through the explicit OCR mode.
    @Published private(set) var textWords: [ScreenshotSupport.RecognizedWord] = []
    /// The recognized words joined into the runs text only blur areas cover,
    /// or nil until recognition has read all of the current capture.
    @Published private(set) var textRuns: [CGRect]?
    /// Runs a crop carried over to the capture it made. Recognition misses a
    /// line the crop cut through, so the cropped capture's runs keep these
    /// once it is read, and after an undo or redo back to it.
    private var carriedRuns: [ObjectIdentifier: [CGRect]] = [:]
    @Published private(set) var selectedWordIndexes: [Int] = []
    private var textSelectionAnchor: CGPoint?
    /// A QR code found in the capture, offered as a copy or open action.
    @Published private(set) var qrReading: BarcodeDetector.Reading?
    @Published var color: ScreenshotSupport.ColorID {
        didSet {
            UserDefaults.standard.set(color.rawValue, forKey: DefaultsKey.screenshotLastColor)
            applyStyleToSelection()
        }
    }
    @Published var stroke: ScreenshotSupport.StrokeID {
        didSet {
            UserDefaults.standard.set(stroke.rawValue, forKey: DefaultsKey.screenshotLastStroke)
            applyStyleToSelection()
        }
    }
    @Published var textSize: Int {
        didSet {
            UserDefaults.standard.set(textSize, forKey: DefaultsKey.screenshotLastTextSize)
            applyStyleToSelection()
        }
    }
    @Published var blurLevel: Int {
        didSet {
            UserDefaults.standard.set(blurLevel, forKey: DefaultsKey.screenshotLastBlurLevel)
            applyBlurToSelection()
        }
    }
    @Published var blurStyle: ScreenshotSupport.BlurStyleID {
        didSet {
            UserDefaults.standard.set(blurStyle.rawValue, forKey: DefaultsKey.screenshotLastBlurStyle)
            applyBlurToSelection()
        }
    }
    @Published var blurTextOnly: Bool {
        didSet {
            UserDefaults.standard.set(blurTextOnly, forKey: DefaultsKey.screenshotLastBlurTextOnly)
            applyBlurToSelection()
        }
    }
    @Published var arrowStyle: ScreenshotSupport.ArrowStyleID {
        didSet {
            UserDefaults.standard.set(arrowStyle.rawValue,
                                      forKey: DefaultsKey.screenshotLastArrowStyle)
            applyStyleToSelection()
        }
    }
    @Published var sticker: ScreenshotSupport.StickerID {
        didSet {
            UserDefaults.standard.set(sticker.rawValue,
                                      forKey: DefaultsKey.screenshotLastSticker)
            applyStickerToSelection()
        }
    }
    @Published var annotationShadowsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(annotationShadowsEnabled,
                                      forKey: DefaultsKey.screenshotAnnotationShadows)
            refreshDirtyState()
        }
    }
    @Published var cornerRadiusEnabled: Bool {
        didSet {
            UserDefaults.standard.set(cornerRadiusEnabled,
                                      forKey: DefaultsKey.screenshotLastCornerRadius)
            applyCornerRadiusToSelection()
        }
    }
    private func applyCornerRadiusToSelection() {
        guard let selectedID, let idx = annotations.firstIndex(where: { $0.id == selectedID }) else { return }
        if (annotations[idx].tool == .rect || annotations[idx].tool == .redact),
           annotations[idx].isRounded != cornerRadiusEnabled {
            registerUndo()
            annotations[idx].isRounded = cornerRadiusEnabled
            refreshDirtyState()
        }
    }
    /// The full backdrop configuration (kind, colors or image, margin and
    /// corner sliders), persisted as JSON and applied live on the canvas.
    @Published var backdropStyle: ScreenshotSupport.BackdropStyle {
        didSet {
            UserDefaults.standard.set(backdropStyle.encoded(),
                                      forKey: DefaultsKey.screenshotBackdropStyle)
            reloadBackdropImageIfNeeded()
            refreshDirtyState()
        }
    }
    /// Custom backdrops the user chose to keep.
    @Published private(set) var backdropPresets: [ScreenshotSupport.BackdropStyle] {
        didSet {
            UserDefaults.standard.set(
                ScreenshotSupport.encodedBackdropPresets(backdropPresets),
                forKey: DefaultsKey.screenshotBackdropPresets)
        }
    }
    /// Loaded image for an image-kind backdrop; nil when missing on disk,
    /// which quietly renders as no backdrop.
    @Published private(set) var backdropImage: CGImage?
    /// A mark of your own over the capture, persisted as JSON like the
    /// backdrop and applied live on the canvas.
    @Published var watermarkStyle: ScreenshotSupport.WatermarkStyle {
        didSet {
            UserDefaults.standard.set(watermarkStyle.encoded(),
                                      forKey: DefaultsKey.screenshotWatermarkStyle)
            reloadWatermarkImageIfNeeded()
            refreshDirtyState()
        }
    }
    /// Loaded picture for an image-kind watermark; nil when missing on disk,
    /// which quietly draws nothing.
    @Published private(set) var watermarkImage: CGImage?
    /// Watermarks the user chose to keep.
    @Published private(set) var watermarkPresets: [ScreenshotSupport.WatermarkStyle] {
        didSet {
            UserDefaults.standard.set(
                ScreenshotSupport.encodedWatermarkPresets(watermarkPresets),
                forKey: DefaultsKey.screenshotWatermarkPresets)
        }
    }
    @Published var cropDraft: CGRect?
    /// Exact image pixel under a crop resize grip. Nil while moving the
    /// whole crop so the loupe appears only when it adds precision.
    @Published private(set) var cropLoupePoint: CGPoint?
    /// Continuous zoom (view points per image pixel); nil fits the window.
    @Published var zoomOverride: CGFloat?
    /// What the view actually laid out last, so pinch and scroll zoom start
    /// from the visible scale even in fit mode. Plain var on purpose: the
    /// view writes it during layout.
    var currentDisplayZoom: CGFloat = 0.5
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    /// True while there is work that never left the app: closing then asks.
    @Published private(set) var isDirty = false

    let scale: CGFloat
    /// Sampled mosaics of the base image, one per blur level in use.
    private(set) var pixelated: [Int: CGImage] = [:]
    /// Small soft blurs of the base image, one per blur level in use.
    private(set) var softBlurred: [Int: CGImage] = [:]
    private let eraseCache = ScreenshotRenderer.EraseCache()

    /// What blur areas paint from, shared by the canvas and the exporter.
    var blurSources: ScreenshotRenderer.BlurSources {
        ScreenshotRenderer.BlurSources(mosaics: pixelated,
                                       softBlurs: softBlurred,
                                       image: baseImage,
                                       eraseCache: eraseCache,
                                       textRuns: textRuns)
    }

    private var undoStack: [(image: CGImage, annotations: [ScreenshotSupport.Annotation])] = []
    private var redoStack: [(image: CGImage, annotations: [ScreenshotSupport.Annotation])] = []
    private static let undoLimit = 60
    /// Undo also stops by memory, so a few full captures on a 5K or 6K
    /// display cannot pile up into gigabytes of history.
    private static let undoByteBudget = 256 << 20
    /// A mark costs far less than a frame, but a long session adds up and
    /// should not be free. An estimate, not a measurement.
    private static let undoAnnotationBytes = 512
    private weak var cleanImage: CGImage?
    private var cleanAnnotations: [ScreenshotSupport.Annotation] = []
    private var cleanBackdropStyle = ScreenshotSupport.BackdropStyle()
    private var cleanWatermarkStyle = ScreenshotSupport.WatermarkStyle()
    private var cleanAnnotationShadowsEnabled = false

    // Gesture state, in image pixels.
    private var dragStart: CGPoint = .zero
    /// The shape a drag is drawing, until it lands.
    @Published private(set) var draftID: UUID?
    private var moveOrigin: CGRect = .zero
    private var movePoints: [CGPoint] = []
    private var duplicateOnDrag = false
    private var additiveSelectionClick = false
    private var movingSelection: [ScreenshotSupport.Annotation] = []
    private var moveTextSize = 18
    private var activeHandle: ScreenshotSupport.Handle?
    private var cropResizeOrigin: CGRect?
    private var cropMoveOrigin: CGRect?
    private var cropSelectionOrigin: CGRect?
    private var dragRegistered = false
    private var editingSelectedAnnotation = false
    private var newTextID: UUID?
    /// System uptime of the last press, drag or release in the editor window.
    /// Nothing on screen reads it, so it is not published.
    private(set) var lastPointerActivityUptime: TimeInterval = -.infinity

    func notePointerActivity() {
        lastPointerActivityUptime = ProcessInfo.processInfo.systemUptime
    }

    var imageSize: CGSize {
        CGSize(width: baseImage.width, height: baseImage.height)
    }

    /// Natural on-screen size in points (pixels over capture scale).
    var pointSize: CGSize {
        CGSize(width: CGFloat(baseImage.width) / scale, height: CGFloat(baseImage.height) / scale)
    }

    init(image: CGImage, scale: CGFloat, annotations: [ScreenshotSupport.Annotation] = []) {
        baseImage = image
        self.scale = scale
        self.annotations = annotations
        let defaults = UserDefaults.standard
        tool = .select
        color = ScreenshotSupport.ColorID.sanitized(
            defaults.string(forKey: DefaultsKey.screenshotLastColor))
        stroke = ScreenshotSupport.StrokeID.sanitized(
            defaults.string(forKey: DefaultsKey.screenshotLastStroke))
        textSize = ScreenshotSupport.sanitizedTextSize(
            defaults.integer(forKey: DefaultsKey.screenshotLastTextSize))
        blurLevel = ScreenshotSupport.BlurStrength.startingLevel(
            remembered: defaults.integer(forKey: DefaultsKey.screenshotLastBlurLevel))
        blurStyle = ScreenshotSupport.BlurStyleID.sanitized(
            defaults.string(forKey: DefaultsKey.screenshotLastBlurStyle))
        blurTextOnly = defaults.bool(forKey: DefaultsKey.screenshotLastBlurTextOnly)
        arrowStyle = ScreenshotSupport.ArrowStyleID.sanitized(
            defaults.string(forKey: DefaultsKey.screenshotLastArrowStyle))
        sticker = ScreenshotSupport.StickerID.sanitized(
            defaults.string(forKey: DefaultsKey.screenshotLastSticker))
        annotationShadowsEnabled = defaults.bool(
            forKey: DefaultsKey.screenshotAnnotationShadows)
        cornerRadiusEnabled = defaults.bool(
            forKey: DefaultsKey.screenshotLastCornerRadius)
        let rawStyle = defaults.string(forKey: DefaultsKey.screenshotBackdropStyle) ?? ""
        backdropStyle = ScreenshotSupport.BackdropStyle.decoded(rawStyle)
        backdropPresets = ScreenshotSupport.decodedBackdropPresets(
            defaults.string(forKey: DefaultsKey.screenshotBackdropPresets))
        watermarkStyle = ScreenshotSupport.WatermarkStyle.decoded(
            defaults.string(forKey: DefaultsKey.screenshotWatermarkStyle))
        watermarkPresets = ScreenshotSupport.decodedWatermarkPresets(
            defaults.string(forKey: DefaultsKey.screenshotWatermarkPresets)).filter { $0.kind == .image }
        pixelated = [:]
        ensureBlurSamplesForAnnotations()
        reloadBackdropImageIfNeeded()
        reloadWatermarkImageIfNeeded()
        recordCleanState()
    }

    /// Backdrop margin in image pixels for the current settings; zero while
    /// the backdrop is off. The live canvas and the exporter share this.
    var backdropPaddingPixels: CGFloat {
        showsBackdrop
            ? ScreenshotSupport.backdropPadding(for: imageSize,
                                                factor: CGFloat(backdropStyle.padding))
            : 0
    }

    /// Corner rounding of the capture card in image pixels.
    var cardCornerPixels: CGFloat {
        ScreenshotSupport.cardCornerRadius(for: imageSize,
                                           factor: CGFloat(backdropStyle.cornerRadius))
    }

    /// True when something actually paints behind the capture (an image
    /// backdrop whose file vanished counts as nothing).
    var showsBackdrop: Bool {
        if case .none = backdropFill { return false }
        return true
    }

    /// The style resolved into what the renderer paints, shared by the live
    /// canvas and the exporter.
    var backdropFill: ScreenshotRenderer.BackdropFill {
        let style = backdropStyle.sanitized()
        switch style.kind {
        case .none:
            return .none
        case .preset:
            guard let id = style.presetID,
                  let preset = ScreenshotSupport.BackdropID(rawValue: id)
            else { return .none }
            return .colors(preset.stops)
        case .solid, .gradient:
            let colors = (style.colors ?? []).map {
                (red: $0[0], green: $0[1], blue: $0[2])
            }
            return colors.isEmpty ? .none : .colors(colors)
        case .image:
            guard let backdropImage else { return .none }
            return .image(backdropImage)
        }
    }

    private func reloadBackdropImageIfNeeded() {
        guard backdropStyle.kind == .image, let path = backdropStyle.imagePath else {
            backdropImage = nil
            return
        }
        if backdropImage != nil, loadedBackdropPath == path { return }
        loadedBackdropPath = path
        backdropImage = Self.loadImageFile(path)
    }

    private var loadedBackdropPath: String?

    /// True when a mark actually draws: text with something typed, or a
    /// picture that loaded.
    var showsWatermark: Bool {
        switch watermarkStyle.sanitized().kind {
        case .none: return false
        case .text: return true
        case .image: return watermarkImage != nil
        }
    }

    private func reloadWatermarkImageIfNeeded() {
        guard watermarkStyle.kind == .image, let path = watermarkStyle.imagePath else {
            watermarkImage = nil
            return
        }
        if watermarkImage != nil, loadedWatermarkPath == path { return }
        loadedWatermarkPath = path
        watermarkImage = Self.loadImageFile(path)
    }

    private var loadedWatermarkPath: String?

    /// Loads and caps a backdrop or watermark picture; wallpapers can be 6K
    /// and neither needs more than the export canvas.
    private static func loadImageFile(_ path: String) -> CGImage? {
        let url = URL(fileURLWithPath: path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: - Backdrop presets

    /// Keeps the current custom backdrop (colors or image) in the presets
    /// row; duplicates are ignored.
    func saveCurrentBackdropAsPreset() {
        let style = backdropStyle.sanitized()
        guard style.kind != .none, style.kind != .preset else { return }
        var snapshot = style
        // A preset is the look, not this capture's sliders.
        snapshot.padding = 0.5
        snapshot.cornerRadius = 0.1
        snapshot.blur = 0
        guard !backdropPresets.contains(where: {
            var candidate = $0
            candidate.padding = 0.5
            candidate.cornerRadius = 0.1
            candidate.blur = 0
            return candidate == snapshot
        }) else { return }
        backdropPresets = Array((backdropPresets + [snapshot])
            .suffix(ScreenshotSupport.backdropPresetLimit))
    }

    func removeBackdropPreset(at index: Int) {
        guard backdropPresets.indices.contains(index) else { return }
        backdropPresets.remove(at: index)
    }

    // MARK: - Watermark presets

    func addWatermarkPreset(_ preset: ScreenshotSupport.WatermarkStyle) {
        let style = preset.sanitized()
        guard style.kind == .image else { return }
        if let existing = watermarkPresets.firstIndex(where: {
            $0.kind == .image && $0.imagePath == style.imagePath
        }) {
            watermarkPresets[existing] = style
            return
        }
        watermarkPresets = Array((watermarkPresets + [style])
            .suffix(ScreenshotSupport.backdropPresetLimit))
    }

    func removeWatermarkPreset(at index: Int) {
        guard watermarkPresets.indices.contains(index) else { return }
        watermarkPresets.remove(at: index)
    }

    // MARK: - Selectable text on the canvas

    var selectedText: String {
        ScreenshotSupport.joinedWords(textWords, selected: selectedWordIndexes)
    }

    func clearTextSelection() {
        textSelectionAnchor = nil
        if !selectedWordIndexes.isEmpty { selectedWordIndexes = [] }
    }

    func wordIndex(at point: CGPoint) -> Int? {
        textWords.firstIndex { $0.rect.insetBy(dx: -2 * scale, dy: -2 * scale).contains(point) }
    }

    func selectableTextHeight(at point: CGPoint) -> CGFloat? {
        if let idx = wordIndex(at: point) {
            return textWords[idx].rect.height
        }
        let maxVerticalDistance = 8.0 * scale
        let maxHorizontalDistance = 24.0 * scale
        var closestWord: ScreenshotSupport.RecognizedWord?
        var minDistance = CGFloat.greatestFiniteMagnitude
        for word in textWords {
            let box = word.rect
            let dy = max(box.minY - point.y, point.y - box.maxY, 0)
            let dx = max(box.minX - point.x, point.x - box.maxX, 0)
            if dy <= maxVerticalDistance && dx <= maxHorizontalDistance {
                let dist = hypot(dx, dy)
                if dist < minDistance {
                    minDistance = dist
                    closestWord = word
                }
            }
        }
        return closestWord?.rect.height
    }

    /// Word-level recognition of the base capture, off the main thread; the
    /// boxes land in image pixels with their line index.
    func recognizeText() {
        let image = baseImage
        let width = CGFloat(image.width)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let tiles = ScreenshotSupport.recognitionTiles(width: image.width, height: image.height)
            // One read per band, nil for a band recognition failed on. A band
            // left out or failed keeps text only areas covering all of
            // themselves, because its text is unknown.
            var reads: [[ScreenshotSupport.BandWord]?] = []
            var lineOffset = 0
            for band in tiles {
                guard let current = self, image === current.baseImage else { return }
                let tileY = band.rect.minY
                let currentHeight = band.rect.height
                guard let tile = image.cropping(to: band.rect) else { break }
                guard let observations = VisionTextRecognition.observations(in: tile) else {
                    reads.append(nil)
                    continue
                }
                func imageRect(_ box: CGRect) -> CGRect {
                    CGRect(x: box.minX * width,
                           y: tileY + (1 - box.maxY) * currentHeight,
                           width: box.width * width,
                           height: box.height * currentHeight)
                }
                var read: [ScreenshotSupport.BandWord] = []
                for (line, observation) in observations.enumerated() {
                    let lineBox = imageRect(observation.boundingBox)
                    // A line read without any text is still text to cover.
                    guard let candidate = observation.topCandidates(1).first else {
                        read.append(ScreenshotSupport.BandWord(text: "", rect: nil, lineBox: lineBox,
                                                               line: lineOffset + line))
                        continue
                    }
                    let text = candidate.string
                    var searchStart = text.startIndex
                    for raw in text.split(separator: " ") {
                        let word = String(raw)
                        guard let range = text.range(of: word,
                                                   range: searchStart..<text.endIndex)
                        else { continue }
                        searchStart = range.upperBound
                        let box = try? candidate.boundingBox(for: range)?.boundingBox
                        read.append(ScreenshotSupport.BandWord(
                            text: word,
                            rect: box.map(imageRect),
                            lineBox: lineBox,
                            line: lineOffset + line))
                    }
                }
                reads.append(read)
                lineOffset += observations.count
            }
            let merged = ScreenshotSupport.mergedRecognition(reads, tiles: tiles)
            DispatchQueue.main.async { [weak self] in
                guard let self, image === self.baseImage else { return }
                self.textWords = merged.words
                self.textRuns = merged.runs.map { $0 + (self.carriedRuns[ObjectIdentifier(image)] ?? []) }
            }
        }
    }

    /// Scans the capture for a QR code off the main thread; the result drives
    /// the copy or open action in the toolbar. Re-run whenever the base image
    /// changes (crop, undo) so a cropped out code stops being offered.
    func recognizeQRCodes() {
        let image = baseImage
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let current = self, image === current.baseImage else { return }
            let reading = BarcodeDetector.read(image)
            DispatchQueue.main.async { [weak self] in
                guard let self, image === self.baseImage else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    self.qrReading = reading
                }
            }
        }
    }

    // MARK: - Zoom

    static let zoomRange: ClosedRange<CGFloat> = 0.05...3

    /// Multiplies the current zoom (pinch, ⌃ scroll, ⌘ plus and minus).
    func adjustZoom(by factor: CGFloat) {
        let current = zoomOverride ?? currentDisplayZoom
        zoomOverride = min(max(current * factor, Self.zoomRange.lowerBound),
                           Self.zoomRange.upperBound)
    }

    /// Absolute zoom for pinch gestures anchored at the gesture's start.
    func setZoom(_ zoom: CGFloat) {
        zoomOverride = min(max(zoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
    }

    // MARK: - Undo

    private func registerUndo() {
        undoStack.append((baseImage, annotations))
        redoStack.removeAll()
        trimHistory(afterUndo: false)
        refreshUndoFlags()
        isDirty = true
    }

    /// Both directions share one budget. Drop the most distant step first,
    /// preserving the immediate reverse operation even for an oversized image.
    private func trimHistory(afterUndo: Bool) {
        var references = [ObjectIdentifier: Int]()
        var bytes = 0
        func count(_ image: CGImage, by delta: Int) {
            let id = ObjectIdentifier(image)
            let previous = references[id, default: 0]
            let next = previous + delta
            references[id] = next
            if previous == 0 { bytes += image.bytesPerRow * image.height }
            if next == 0 { bytes -= image.bytesPerRow * image.height }
        }
        func count(_ state: (image: CGImage, annotations: [ScreenshotSupport.Annotation]), by delta: Int) {
            count(state.image, by: delta)
            bytes += delta * state.annotations.count * Self.undoAnnotationBytes
        }
        for state in undoStack { count(state, by: 1) }
        for state in redoStack { count(state, by: 1) }
        while undoStack.count + redoStack.count > 1,
              undoStack.count + redoStack.count > Self.undoLimit || bytes > Self.undoByteBudget {
            if undoStack.count > redoStack.count || (undoStack.count == redoStack.count && afterUndo) {
                count(undoStack.removeFirst(), by: -1)
            } else {
                count(redoStack.removeFirst(), by: -1)
            }
        }
    }

    func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append((baseImage, annotations))
        trimHistory(afterUndo: true)
        restore(last)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append((baseImage, annotations))
        trimHistory(afterUndo: false)
        restore(next)
    }

    /// Keeps carried runs only for captures the editor can still show.
    private func pruneCarriedRuns() {
        let live = Set([ObjectIdentifier(baseImage)] + (undoStack + redoStack).map { ObjectIdentifier($0.image) })
        carriedRuns = carriedRuns.filter { live.contains($0.key) }
    }

    private func restore(_ state: (image: CGImage, annotations: [ScreenshotSupport.Annotation])) {
        if state.image !== baseImage {
            baseImage = state.image
            pixelated = [:]
            softBlurred = [:]
            // The runs belong to the other image. Text only areas cover all
            // of themselves until this one is read.
            textRuns = nil
            clearTextSelection()
            recognizeText()
            recognizeQRCodes()
        }
        annotations = state.annotations
        ensureBlurSamplesForAnnotations()
        selectedID = nil
        editingTextID = nil
        newTextID = nil
        cropDraft = nil
        refreshUndoFlags()
        refreshDirtyState()
    }

    private func refreshUndoFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    func markExported() {
        recordCleanState()
    }

    private func recordCleanState() {
        cleanImage = baseImage
        cleanAnnotations = annotations
        cleanBackdropStyle = backdropStyle.sanitized()
        cleanWatermarkStyle = watermarkStyle.sanitized()
        cleanAnnotationShadowsEnabled = annotationShadowsEnabled
        isDirty = false
    }

    private func refreshDirtyState() {
        isDirty = baseImage !== cleanImage
            || annotations != cleanAnnotations
            || backdropStyle.sanitized() != cleanBackdropStyle
            || watermarkStyle.sanitized() != cleanWatermarkStyle
            || annotationShadowsEnabled != cleanAnnotationShadowsEnabled
    }

    // MARK: - Selection styling

    /// Applies color, thickness, text size, or arrow style changes to the
    /// selected annotation.
    private var coalescingTextSize = false
    private var textSizeUndoRegistered = false

    func textSizeEditingChanged(_ editing: Bool) {
        coalescingTextSize = editing
        textSizeUndoRegistered = false
    }

    private func applyStyleToSelection() {
        guard let selectedID,
              let index = annotations.firstIndex(where: { $0.id == selectedID })
        else { return }
        let arrowStyleChanged = annotations[index].tool == .arrow
            && annotations[index].arrowStyle != arrowStyle
        let textSizeChanged = annotations[index].tool == .text
            && annotations[index].textSize != textSize
        // Marks without a thickness control keep theirs, so picking one never
        // records an edit nobody made.
        let usesStroke = ScreenshotSupport.selectionStyle(for: annotations[index]).stroke != nil
        let strokeChanged = usesStroke && annotations[index].stroke != stroke
        guard annotations[index].color != color
                || strokeChanged
                || arrowStyleChanged
                || textSizeChanged
        else { return }
        if newTextID != selectedID, !coalescingTextSize || !textSizeUndoRegistered {
            registerUndo()
            if coalescingTextSize { textSizeUndoRegistered = true }
        }
        annotations[index].color = color
        if usesStroke { annotations[index].stroke = stroke }
        if annotations[index].tool == .arrow {
            if arrowStyleChanged, arrowStyle == .scribbly {
                annotations[index].scribbleSeed = ScreenshotSupport.randomScribbleSeed()
            }
            annotations[index].arrowStyle = arrowStyle
        }
        if annotations[index].tool == .text {
            annotations[index].textSize = textSize
            if !annotations[index].isBounded {
                annotations[index].rect = ScreenshotRenderer.textBounds(
                    annotations[index].text, at: annotations[index].rect.origin,
                    textSize: textSize, scale: scale)
            }
        }
    }

    private func applyBlurToSelection() {
        guard let selectedID,
              let index = annotations.firstIndex(where: { $0.id == selectedID }),
              annotations[index].tool == .pixelate
        else { return }
        let mark = annotations[index]
        guard mark.blurLevel != blurLevel
                || mark.blurStyle != blurStyle
                || mark.blurTextOnly != blurTextOnly
        else { return }
        // The sample must exist before the mark points at it, or the redraw
        // would show the area uncovered. Without one the area keeps its look.
        guard ensureBlurSample(blurStyle, level: blurLevel) else {
            self.selectedID = nil
            syncControls(to: mark)
            self.selectedID = selectedID
            return
        }
        registerUndo()
        annotations[index].blurLevel = blurLevel
        annotations[index].blurStyle = blurStyle
        annotations[index].blurTextOnly = blurTextOnly
        ensureBlurSamplesForAnnotations()
    }

    private func applyStickerToSelection() {
        guard let selectedID,
              let index = annotations.firstIndex(where: { $0.id == selectedID }),
              annotations[index].tool == .sticker,
              annotations[index].text != sticker.rawValue
        else { return }
        registerUndo()
        annotations[index].text = sticker.rawValue
    }

    /// Copies only the controls that have meaning for the picked annotation.
    /// Unused values remain available as defaults for the next new mark.
    private func syncControls(to annotation: ScreenshotSupport.Annotation) {
        let style = ScreenshotSupport.selectionStyle(for: annotation)
        if let color = style.color { self.color = color }
        if let stroke = style.stroke { self.stroke = stroke }
        if let textSize = style.textSize { self.textSize = textSize }
        if let blurLevel = style.blurLevel { self.blurLevel = blurLevel }
        if let blurStyle = style.blurStyle { self.blurStyle = blurStyle }
        if let blurTextOnly = style.blurTextOnly { self.blurTextOnly = blurTextOnly }
        if let arrowStyle = style.arrowStyle { self.arrowStyle = arrowStyle }
        if annotation.tool == .sticker {
            sticker = ScreenshotSupport.StickerID.sanitized(annotation.text)
        }
    }

    // MARK: - Gestures (image-pixel coordinates)

    func beginDrag(at point: CGPoint, modifiers: NSEvent.ModifierFlags = []) {
        dragStart = point
        duplicateOnDrag = modifiers.contains(.option)
        dragRegistered = false
        editingSelectedAnnotation = false
        additiveSelectionClick = false
        movingSelection = []
        if modifiers.contains(.command), tool != .crop {
            tool = .select
            textSelectionEnabled = false
            beginSelectDrag(at: point, extending: true)
            return
        }
        if tool != .select, tool != .crop, selectedAnnotationOwns(point) {
            editingSelectedAnnotation = true
            beginSelectDrag(at: point)
            return
        }
        if tool != .select, tool != .crop {
            selectedID = nil
        }
        switch tool {
        case .select:
            beginSelectDrag(at: point)
        case .crop:
            let bounds = CGRect(origin: .zero, size: imageSize)
            if let draft = cropDraft,
               let handle = ScreenshotSupport.handle(at: point, rect: draft,
                                                     tolerance: 14 * scale) {
                activeHandle = handle
                cropResizeOrigin = draft
                cropLoupePoint = handle.position(in: draft)
            } else if let draft = cropDraft,
                      ScreenshotSupport.startsNewCropSelection(
                        at: point, draft: draft, within: bounds) {
                cropSelectionOrigin = draft
            } else if let draft = cropDraft, draft.contains(point) {
                cropMoveOrigin = draft
            }
        case .arrow, .line:
            registerUndo()
            dragRegistered = true
            let annotation = ScreenshotSupport.Annotation(
                tool: tool, points: [point, point], color: color, stroke: stroke,
                arrowStyle: arrowStyle)
            annotations.append(annotation)
            draftID = annotation.id
        case .freehand:
            registerUndo()
            dragRegistered = true
            let annotation = ScreenshotSupport.Annotation(
                tool: tool, points: [point], color: color, stroke: stroke)
            annotations.append(annotation)
            draftID = annotation.id
        case .rect, .ellipse, .highlight, .pixelate, .redact, .text:
            if tool == .pixelate { ensureBlurSample(blurStyle, level: blurLevel) }
            if tool != .text {
                registerUndo()
                dragRegistered = true
            }
            let annotation = ScreenshotSupport.Annotation(
                tool: tool, rect: CGRect(origin: point, size: .zero),
                color: color, stroke: stroke, textSize: textSize,
                blurLevel: blurLevel, blurStyle: blurStyle, blurTextOnly: blurTextOnly,
                hasCornerRadius: (tool == .rect || tool == .redact) ? cornerRadiusEnabled : false)
            annotations.append(annotation)
            if tool == .text { isDirty = true }
            draftID = annotation.id
        case .sticker, .counter:
            break
        }
    }

    func resizeHandle(at point: CGPoint) -> ScreenshotSupport.Handle? {
        if tool == .crop {
            return activeHandle ?? cropDraft.flatMap { ScreenshotSupport.handle(at: point, rect: $0, tolerance: 14 * scale) }
        }
        guard let selectedID, editingTextID != selectedID,
              let mark = annotations.first(where: { $0.id == selectedID }), mark.tool.resizesWithHandles else { return nil }
        return activeHandle ?? ScreenshotEditorGeometry.selectionHandle(at: point, mark: mark, tolerance: 12 * scale)
    }

    private func beginSelectDrag(at point: CGPoint, extending: Bool = false) {
        additiveSelectionClick = extending
        movingSelection = []
        if extending {
            var selection = selectedIDs
            if let hit = hitTest(point) { selection.formSymmetricDifference([hit]) }
            if selection.count == 1, let id = selection.first,
               let mark = annotations.first(where: { $0.id == id }) {
                // Style setters edit the selected annotation. Clear selection
                // while reading its controls so selection itself is not an edit.
                selectedID = nil
                syncControls(to: mark)
            }
            selectedIDs = selection
            editingTextID = nil
            clearTextSelection()
            return
        }
        if textSelectionEnabled {
            selectedID = nil
            if let word = wordIndex(at: point) {
                textSelectionAnchor = point
                selectedWordIndexes = [word]
            }
            return
        }
        if selectedIDs.count > 1, let hit = hitTest(point), selectedIDs.contains(hit) {
            movingSelection = annotations.filter { selectedIDs.contains($0.id) }
            return
        }
        if let selectedID,
           let selected = annotations.first(where: { $0.id == selectedID }) {
            let tolerance = 12 * scale
            if let handle = ScreenshotEditorGeometry.selectionHandle(at: point, mark: selected, tolerance: tolerance) {
                activeHandle = handle
                moveOrigin = selected.rect
                moveTextSize = selected.textSize
                return
            }
            if selected.tool == .line || selected.tool == .arrow, selected.points.count >= 2 {
                if hypot(point.x - selected.points[0].x, point.y - selected.points[0].y) < tolerance {
                    activeHandle = .topLeft
                    movePoints = selected.points
                    return
                }
                if hypot(point.x - selected.points[1].x, point.y - selected.points[1].y) < tolerance {
                    activeHandle = .bottomRight
                    movePoints = selected.points
                    return
                }
            }
        }
        let hitID = hitTest(point)
        self.selectedID = nil
        if let hitID, let hit = annotations.first(where: { $0.id == hitID }) {
            syncControls(to: hit)
            self.selectedID = hitID
            moveOrigin = hit.rect
            movePoints = hit.points
            clearTextSelection()
        }
    }

    func continueDrag(to rawPoint: CGPoint, constrained: Bool = false) {
        if editingSelectedAnnotation {
            continueSelectDrag(to: rawPoint, constrained: constrained)
            return
        }
        let point = ScreenshotEditorGeometry.shapeEnd(from: dragStart, to: rawPoint, tool: tool, constrained: constrained)
        switch tool {
        case .select:
            continueSelectDrag(to: point, constrained: constrained)
        case .crop:
            let bounds = CGRect(origin: .zero, size: imageSize)
            if let handle = activeHandle, let origin = cropResizeOrigin {
                let rect = cropAspect.resized(origin, handle: handle, to: point, within: bounds, imageSize: imageSize)
                let snapped = ScreenshotSupport.pixelSnappedCropRect(rect, within: bounds)
                cropDraft = snapped
                cropLoupePoint = handle.position(in: snapped)
            } else if cropSelectionOrigin != nil {
                let rect = cropAspect.resized(CGRect(origin: dragStart, size: .zero), handle: .bottomRight,
                    to: point, within: bounds, imageSize: imageSize)
                cropDraft = ScreenshotSupport.pixelSnappedCropRect(
                    rect, within: bounds)
            } else if let origin = cropMoveOrigin {
                let delta = CGPoint(x: point.x - dragStart.x, y: point.y - dragStart.y)
                cropDraft = ScreenshotSupport.pixelSnappedCropRect(
                    ScreenshotSupport.movedRect(origin, by: delta, within: bounds),
                    within: bounds)
            }
        case .arrow, .line:
            updateDraft { $0.points = [dragStart, point] }
        case .freehand:
            updateDraft { $0.points.append(point) }
        case .highlight:
            let runs = ScreenshotEditorGeometry.highlightRuns(anchor: dragStart, current: point,
                words: textWords.map(\.rect), padding: 2 * scale)
            updateDraft {
                $0.rect = runs.reduce(CGRect.null) { $0.union($1) }
                $0.points = runs.flatMap { [CGPoint(x: $0.minX, y: $0.minY), CGPoint(x: $0.maxX, y: $0.maxY)] }
            }
        case .rect, .ellipse, .pixelate, .redact, .text:
            updateDraft { $0.rect = ScreenshotSupport.selectionRect(from: dragStart, to: point) }
        case .sticker, .counter:
            break
        }
    }

    private func continueSelectDrag(to point: CGPoint, constrained: Bool = false) {
        guard !additiveSelectionClick else { return }
        if let anchor = textSelectionAnchor {
            selectedWordIndexes = ScreenshotSupport.wordSelection(
                anchor: anchor, current: point, boxes: textWords.map(\.rect))
            return
        }
        if !movingSelection.isEmpty {
            guard hypot(point.x - dragStart.x, point.y - dragStart.y) > 0.5 * scale else { return }
            if !dragRegistered { registerUndo(); dragRegistered = true }
            if duplicateOnDrag {
                movingSelection = movingSelection.map(ScreenshotEditorGeometry.duplicate)
                annotations.append(contentsOf: movingSelection)
                selectedIDs = Set(movingSelection.map(\.id))
                annotations = ScreenshotSupport.renumberingCounters(annotations)
                duplicateOnDrag = false
            }
            let delta = CGPoint(x: point.x - dragStart.x, y: point.y - dragStart.y)
            for origin in movingSelection {
                guard let index = annotations.firstIndex(where: { $0.id == origin.id }) else { continue }
                annotations[index].rect = origin.rect.offsetBy(dx: delta.x, dy: delta.y)
                annotations[index].points = origin.points.map { CGPoint(x: $0.x + delta.x, y: $0.y + delta.y) }
            }
            return
        }
        guard var selectedID,
              var index = annotations.firstIndex(where: { $0.id == selectedID }),
              hypot(point.x - dragStart.x, point.y - dragStart.y) > 0.5 * scale
        else { return }
        if !dragRegistered {
            registerUndo()
            dragRegistered = true
        }
        if duplicateOnDrag, activeHandle == nil {
            let copy = ScreenshotEditorGeometry.duplicate(annotations[index])
            annotations.append(copy)
            annotations = ScreenshotSupport.renumberingCounters(annotations)
            selectedID = copy.id
            self.selectedID = selectedID
            index = annotations.count - 1
            duplicateOnDrag = false
        }
        if let handle = activeHandle {
            if annotations[index].tool == .text {
                var annotation = annotations[index]
                if handle == .bottomRight {
                    let factor = max(0.2, hypot(max(0, point.x - moveOrigin.minX), max(0, point.y - moveOrigin.minY))
                        / max(1, hypot(moveOrigin.width, moveOrigin.height)))
                    annotation.textSize = ScreenshotSupport.sanitizedTextSize(
                        Int((CGFloat(moveTextSize) * factor).rounded()))
                    annotation.rect = ScreenshotRenderer.textBounds(annotation.text, at: moveOrigin.origin,
                        textSize: annotation.textSize, scale: scale,
                        boundingWidth: annotation.isBounded ? max(40, moveOrigin.width * factor) : nil)
                } else {
                    let resized = ScreenshotSupport.resizedRect(moveOrigin, dragging: handle, to: point)
                    annotation.isBounded = true
                    annotation.rect = ScreenshotRenderer.textBounds(annotation.text, at: resized.origin,
                        textSize: annotation.textSize, scale: scale, boundingWidth: max(40, resized.width))
                }
                annotations[index] = annotation
            } else if annotations[index].tool == .line || annotations[index].tool == .arrow {
                var points = movePoints
                if handle == .topLeft { points[0] = point } else { points[1] = point }
                annotations[index].points = points
            } else {
                annotations[index].rect = ScreenshotEditorGeometry.resizedShape(
                    moveOrigin, handle: handle, to: point, tool: annotations[index].tool, constrained: constrained)
            }
            return
        }
        let delta = CGPoint(x: point.x - dragStart.x, y: point.y - dragStart.y)
        annotations[index].rect = moveOrigin.offsetBy(dx: delta.x, dy: delta.y)
        annotations[index].points = movePoints.map {
            CGPoint(x: $0.x + delta.x, y: $0.y + delta.y)
        }
    }

    /// `isTap` is decided by the view in screen points, so a click stays a
    /// click at any zoom level; deciding it here in image pixels made taps
    /// on zoomed-out Retina captures read as drags (the text tool bug).
    func endDrag(at point: CGPoint, isTap: Bool) {
        defer {
            draftID = nil
            activeHandle = nil
            cropResizeOrigin = nil
            cropMoveOrigin = nil
            cropSelectionOrigin = nil
            cropLoupePoint = nil
            dragRegistered = false
            editingSelectedAnnotation = false
            duplicateOnDrag = false
            additiveSelectionClick = false
            movingSelection = []
        }
        if additiveSelectionClick { return }
        if editingSelectedAnnotation {
            finishSelectDrag(at: point, isTap: isTap)
            return
        }
        switch tool {
        case .text:
            if isTap {
                if let draftID, let draftIndex = annotations.firstIndex(where: { $0.id == draftID }) {
                    annotations.remove(at: draftIndex)
                    refreshUndoFlags()
                    refreshDirtyState()
                }
                if selectExistingAnnotation(at: point) { return }
                let clampedX = max(0, min(point.x, imageSize.width - 40))
                let clampedY = max(0, min(point.y, imageSize.height - 24))
                var annotation = ScreenshotSupport.Annotation(
                    tool: .text, color: color, stroke: stroke, textSize: textSize, isBounded: false)
                annotation.rect = CGRect(x: clampedX, y: clampedY, width: 0, height: 0)
                annotations.append(annotation)
                isDirty = true
                newTextID = annotation.id
                selectedID = annotation.id
                editingTextID = annotation.id
            } else {
                guard let draftID, let draftIndex = annotations.firstIndex(where: { $0.id == draftID }) else { return }
                let rect = annotations[draftIndex].rect
                if rect.width < 15 || rect.height < 15 {
                    annotations.remove(at: draftIndex)
                    refreshUndoFlags()
                    refreshDirtyState()
                    return
                }
                annotations[draftIndex].isBounded = true
                newTextID = draftID
                selectedID = draftID
                editingTextID = draftID
            }
        case .sticker:
            guard isTap else { return }
            if selectExistingAnnotation(at: point) { return }
            registerUndo()
            let bounds = CGRect(origin: .zero, size: imageSize)
            let side = ScreenshotSupport.stickerSide(for: imageSize, scale: scale)
            let annotation = ScreenshotSupport.Annotation(
                tool: .sticker,
                rect: ScreenshotSupport.stickerRect(centeredAt: point,
                                                     side: side,
                                                     within: bounds),
                text: sticker.rawValue,
                color: color,
                stroke: stroke)
            annotations.append(annotation)
            selectedID = annotation.id
        case .counter:
            guard isTap else { return }
            if selectExistingAnnotation(at: point) { return }
            registerUndo()
            let annotation = ScreenshotSupport.Annotation(
                tool: .counter,
                rect: CGRect(x: point.x, y: point.y, width: 0, height: 0),
                color: color, stroke: stroke, number: 1)
            annotations.append(annotation)
            annotations = ScreenshotSupport.renumberingCounters(annotations)
            selectedID = annotation.id
        case .arrow, .line, .rect, .ellipse, .pixelate, .redact, .freehand:
            if isTap {
                // A tap never leaves a degenerate shape behind; treat it as
                // picking whatever is under the cursor instead.
                annotations.removeAll { $0.id == draftID }
                if !undoStack.isEmpty { undoStack.removeLast() }
                refreshUndoFlags()
                refreshDirtyState()
                _ = selectExistingAnnotation(at: point)
            } else if let draftID {
                selectedID = draftID
            }
        case .highlight:
            if isTap || (draftID != nil && annotations.first(where: { $0.id == draftID })?.points.isEmpty == true) {
                annotations.removeAll { $0.id == draftID }
                if !undoStack.isEmpty { undoStack.removeLast() }
                refreshUndoFlags()
                refreshDirtyState()
                _ = selectExistingAnnotation(at: point)
            } else if let draftID {
                selectedID = draftID
            }
        case .select:
            finishSelectDrag(at: point, isTap: isTap)
        case .crop:
            if isTap, let origin = cropSelectionOrigin {
                cropDraft = origin
            }
        }
    }

    /// The visible selection remains directly editable after creation. A new
    /// tool or a gesture outside it ends that priority and creates normally.
    func selectedAnnotationOwns(_ point: CGPoint) -> Bool {
        guard let selectedID,
              let selected = annotations.first(where: { $0.id == selectedID })
        else { return false }
        let tolerance = 12 * scale
        if ScreenshotEditorGeometry.selectionHandle(at: point, mark: selected, tolerance: tolerance) != nil {
            return true
        }
        if (selected.tool == .line || selected.tool == .arrow), selected.points.prefix(2).contains(where: {
            hypot(point.x - $0.x, point.y - $0.y) < tolerance
        }) {
            return true
        }
        return hitTest(point) == selectedID
    }

    private func finishSelectDrag(at point: CGPoint, isTap: Bool) {
        textSelectionAnchor = nil
        if additiveSelectionClick { additiveSelectionClick = false; return }
        if dragRegistered, let selectedID, let mark = annotations.first(where: { $0.id == selectedID }) {
            self.selectedID = nil
            syncControls(to: mark)
            self.selectedID = selectedID
        }
        guard isTap, !dragRegistered else { return }
        let hitID = hitTest(point)
        self.selectedID = nil
        if let hitID, let hit = annotations.first(where: { $0.id == hitID }) {
            syncControls(to: hit)
            self.selectedID = hitID
            if editingTextID != hitID {
                editingTextID = nil
            }
            clearTextSelection()
        } else if textSelectionEnabled, let word = wordIndex(at: point) {
            selectedWordIndexes = [word]
        } else {
            clearTextSelection()
        }
    }

    /// A click on an existing mark always means "edit this", even while a
    /// creation tool is active. Real drags still create with the active tool.
    /// Sticker selection updates the style picker without mutating the mark;
    /// text enters its inline editor immediately.
    @discardableResult
    private func selectExistingAnnotation(at point: CGPoint) -> Bool {
        guard let hitID = hitTest(point, includeShapeInteriors: false),
              let hit = annotations.first(where: { $0.id == hitID })
        else {
            selectedID = nil
            return false
        }
        self.selectedID = nil
        syncControls(to: hit)
        selectedID = hitID
        editingTextID = nil
        clearTextSelection()
        tool = .select
        return true
    }

    func editText(at point: CGPoint) {
        guard let id = hitTest(point), let annotation = annotations.first(where: { $0.id == id }),
              annotation.tool == .text else { return }
        tool = .select
        textSelectionEnabled = false
        selectedID = id
        editingTextID = id
    }

    private func updateDraft(_ mutate: (inout ScreenshotSupport.Annotation) -> Void) {
        guard let draftID,
              let index = annotations.firstIndex(where: { $0.id == draftID })
        else { return }
        mutate(&annotations[index])
    }

    /// `includeShapeInteriors: false` is the creation-tap variant: area
    /// shapes (boxes, ellipses, highlights, censors) only answer near their
    /// edge, so their inside stays free for placing a new text, sticker or
    /// counter — the tap that used to create one there must keep doing so.
    func hitTest(_ point: CGPoint, includeShapeInteriors: Bool = true) -> UUID? {
        let tolerance = 10 * scale
        for annotation in annotations.reversed() {
            switch annotation.tool {
            case .arrow, .line:
                guard annotation.points.count >= 2 else { continue }
                if ScreenshotSupport.distance(from: point,
                                              toSegment: annotation.points[0],
                                              annotation.points[1])
                    <= tolerance + annotation.stroke.width * scale / 2 {
                    return annotation.id
                }
            case .freehand:
                let hitArea = ScreenshotEditorGeometry.freehandPath(annotation.points).copy(
                    strokingWithWidth: tolerance * 2 + annotation.stroke.width * scale,
                    lineCap: .round, lineJoin: .round, miterLimit: 10)
                if hitArea.contains(point) {
                    return annotation.id
                }
            case .counter:
                let radius = ScreenshotSupport.counterDiameter(for: imageSize, scale: 1) / 2
                if hypot(point.x - annotation.rect.midX, point.y - annotation.rect.midY)
                    <= radius + 4 * scale {
                    return annotation.id
                }
            case .highlight:
                if ScreenshotEditorGeometry.highlightRects(annotation).contains(where: { rect in
                    guard rect.insetBy(dx: -tolerance / 2, dy: -tolerance / 2).contains(point) else { return false }
                    if includeShapeInteriors { return true }
                    let edgeBand = min(tolerance, min(rect.width, rect.height) / 4)
                    let inner = rect.insetBy(dx: edgeBand, dy: edgeBand)
                    return inner.isEmpty || inner.width <= 0 || inner.height <= 0 || !inner.contains(point)
                }) { return annotation.id }
            case .rect, .ellipse, .pixelate, .redact:
                let outer = annotation.rect.insetBy(dx: -tolerance / 2, dy: -tolerance / 2)
                guard outer.contains(point) else { continue }
                if includeShapeInteriors {
                    return annotation.id
                }
                // Edge ring only: a shape too small to have a meaningful
                // interior stays fully tappable.
                let inner = annotation.rect.insetBy(dx: tolerance, dy: tolerance)
                if inner.isEmpty || inner.width <= 0 || inner.height <= 0
                    || !inner.contains(point) {
                    return annotation.id
                }
            case .text, .sticker:
                if annotation.rect.insetBy(dx: -tolerance / 2, dy: -tolerance / 2)
                    .contains(point) {
                    return annotation.id
                }
            case .select, .crop:
                continue
            }
        }
        return nil
    }

    // MARK: - Edits

    func deleteSelected() {
        let ids = selectedIDs.intersection(annotations.map(\.id))
        guard !ids.isEmpty else { return }
        registerUndo()
        annotations.removeAll { ids.contains($0.id) }
        annotations = ScreenshotSupport.renumberingCounters(annotations)
        self.selectedID = nil
        editingTextID = nil
        if let newTextID, ids.contains(newTextID) { self.newTextID = nil }
    }

    /// Moves the selected annotation one step through the drawing order, so a
    /// box drawn last can sit behind text written first. Counters are numbered
    /// by their place in the array, so moving one past another renumbers both,
    /// the same way deleting one already does.
    func moveSelected(_ move: ScreenshotSupport.LayerMove) {
        guard let selectedID else { return }
        let reordered = ScreenshotSupport.reordering(annotations, moving: selectedID, move)
        guard reordered.map(\.id) != annotations.map(\.id) else { return }
        registerUndo()
        annotations = ScreenshotSupport.renumberingCounters(reordered)
    }

    func commitText(_ id: UUID, text: String) {
        guard let index = annotations.firstIndex(where: { $0.id == id }) else { return }
        editingTextID = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isNew = newTextID == id
        if isNew, trimmed.isEmpty {
            annotations.remove(at: index)
            if selectedID == id { selectedID = nil }
            newTextID = nil
            refreshUndoFlags()
            refreshDirtyState()
            return
        }
        guard annotations[index].text != trimmed else {
            newTextID = nil
            return
        }
        if isNew {
            // The live draft is not an edit until nonempty text commits.
            let draft = annotations.remove(at: index)
            registerUndo()
            annotations.insert(draft, at: index)
        } else {
            registerUndo()
        }
        guard !trimmed.isEmpty else {
            annotations.remove(at: index)
            if selectedID == id { selectedID = nil }
            return
        }
        annotations[index].text = trimmed
        if !annotations[index].isBounded {
            annotations[index].rect = ScreenshotRenderer.textBounds(
                trimmed, at: annotations[index].rect.origin,
                textSize: annotations[index].textSize, scale: scale)
        }
        newTextID = nil
    }

    func applyCrop() {
        guard let draft = cropDraft else {
            tool = .select
            return
        }
        let cropRect = ScreenshotSupport.pixelSnappedCropRect(
            draft,
            within: CGRect(origin: .zero, size: imageSize))
        guard cropRect != CGRect(origin: .zero, size: imageSize),
              cropRect.width >= 8, cropRect.height >= 8,
              let crop = baseImage.cropping(to: cropRect)
        else {
            tool = .select
            return
        }
        // The crop keeps its own pixels, so the frame it came from can go.
        let cropped = ScreenshotSupport.independentImage(crop) ?? crop
        registerUndo()
        let previousImage = baseImage
        baseImage = cropped
        pixelated = [:]
        softBlurred = [:]
        clearTextSelection()
        let croppedBounds = CGRect(origin: .zero, size: CGSize(width: cropped.width,
                                                               height: cropped.height))
        textWords = textWords.compactMap { word in
            let moved = word.rect.offsetBy(dx: -cropRect.minX, dy: -cropRect.minY)
            guard moved.intersects(croppedBounds) else { return nil }
            return ScreenshotSupport.RecognizedWord(text: word.text, rect: moved, line: word.line)
        }
        // Moved runs still cover the cropped capture's text, including what
        // the words alone miss, and stay once it is read again. If the old
        // one was never read, text only areas keep waiting for recognition.
        let previousCarried = carriedRuns[ObjectIdentifier(previousImage)]
        textRuns = ScreenshotSupport.croppedRuns(textRuns, by: cropRect)
        if let carried = textRuns ?? ScreenshotSupport.croppedRuns(previousCarried, by: cropRect), !carried.isEmpty {
            carriedRuns[ObjectIdentifier(cropped)] = carried
        }
        pruneCarriedRuns()
        annotations = annotations.map { annotation in
            var moved = annotation
            moved.rect = annotation.rect.offsetBy(dx: -cropRect.minX, dy: -cropRect.minY)
            moved.points = annotation.points.map {
                CGPoint(x: $0.x - cropRect.minX, y: $0.y - cropRect.minY)
            }
            return moved
        }
        ensureBlurSamplesForAnnotations()
        cropDraft = nil
        selectedID = nil
        tool = .select
        recognizeText()
        recognizeQRCodes()
    }

    // MARK: - Output

    func exportImage(withBackdrop: Bool = true, downscaleTo1x: Bool? = nil) -> ScreenshotRenderer.Export? {
        ensureBlurSamplesForAnnotations()
        let downscale = downscaleTo1x ?? UserDefaults.standard.bool(forKey: DefaultsKey.screenshotDownscale)
        return ScreenshotRenderer.renderExport(
            baseImage: baseImage,
            annotations: annotations,
            blurSources: blurSources,
            scale: scale,
            annotationShadowsEnabled: annotationShadowsEnabled,
            watermark: watermarkStyle,
            watermarkImage: watermarkImage,
            style: backdropStyle.sanitized(),
            fill: withBackdrop ? backdropFill : .none,
            downscaleTo1x: downscale)
    }

    /// Makes the sample a blur area of this style and level paints from, and
    /// says whether it is there. Erasing reads the capture and needs none.
    @discardableResult
    private func ensureBlurSample(_ style: ScreenshotSupport.BlurStyleID, level: Int) -> Bool {
        switch style {
        case .pixelate:
            if pixelated[level] == nil {
                pixelated[level] = ScreenshotRenderer.pixelatedImage(from: baseImage, level: level)
            }
            return pixelated[level] != nil
        case .blur:
            if softBlurred[level] == nil {
                softBlurred[level] = ScreenshotRenderer.softBlurredImage(from: baseImage, level: level)
            }
            return softBlurred[level] != nil
        case .erase:
            return true
        }
    }

    /// Keeps a sample for each style and level in use and drops the rest.
    private func ensureBlurSamplesForAnnotations() {
        let mosaicLevels = ScreenshotSupport.mosaicLevels(for: annotations)
        let softBlurLevels = ScreenshotSupport.softBlurLevels(for: annotations)
        pixelated = pixelated.filter { mosaicLevels.contains($0.key) }
        softBlurred = softBlurred.filter { softBlurLevels.contains($0.key) }
        for level in mosaicLevels { ensureBlurSample(.pixelate, level: level) }
        for level in softBlurLevels { ensureBlurSample(.blur, level: level) }
    }
}

// MARK: - Window controller

/// Hosts one editor window per capture and owns everything with a side
/// effect: clipboard, files, pins, text recognition and the close-confirm.
/// Keeps the traffic lights aligned inside the editor's floating action band.
final class ScreenshotEditorWindow: NSWindow {
    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        adjustTrafficLightPosition()
    }

    private func adjustTrafficLightPosition() {
        guard !styleMask.contains(.fullScreen),
              let closeButton = standardWindowButton(.closeButton),
              let titlebarView = closeButton.superview,
              let containerView = titlebarView.superview else {
            return
        }
        let targetHeight: CGFloat = 54
        var containerFrame = containerView.frame
        if containerFrame.size.height != targetHeight {
            containerFrame.origin.y = frame.size.height - targetHeight
            containerFrame.size.height = targetHeight
            containerView.frame = containerFrame
        }
        var titlebarFrame = titlebarView.frame
        if titlebarFrame.size.height != targetHeight {
            titlebarFrame.origin.y = 0
            titlebarFrame.size.height = targetHeight
            titlebarView.frame = titlebarFrame
        }

        let targetY: CGFloat = 23.0
        var currentX: CGFloat = 13.0
        let buttonSpacing: CGFloat = 9.0

        for buttonType in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let button = standardWindowButton(buttonType) {
                var f = button.frame
                f.origin.x = currentX
                f.origin.y = targetY
                button.frame = f
                currentX += f.width + buttonSpacing
            }
        }
    }
}

final class ScreenshotEditorController: NSObject, NSWindowDelegate {
    let model: ScreenshotEditorModel
    let capture: ScreenshotSelectionController.Capture
    weak var originatingPin: ScreenshotPinWindow?
    private var window: NSWindow?
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    private var pointerMonitor: Any?
    private var doneSaveInFlight = false
    /// The last file the editor actually exported. Done only persists editable
    /// history, and must not be mistaken for an external Save operation.
    private(set) var lastSavedExportURL: URL?
    /// Done persisted changed pixels/annotations without an exported file.
    private(set) var didPersistImageChanges = false

    var protectedWindowIDs: Set<CGWindowID> {
        guard let window, window.isVisible, window.windowNumber > 0 else { return [] }
        return [CGWindowID(window.windowNumber)]
    }
    private var strings: ScreenshotFeatureStrings {
        FeatureStrings.screenshot(L10n.shared.language)
    }

    init(capture: ScreenshotSelectionController.Capture) {
        self.capture = capture
        model = ScreenshotEditorModel(image: capture.image, scale: capture.scale, annotations: capture.annotations)
        super.init()
    }

    func show(above owner: NSWindow? = nil) {
        let screen = NSScreen.pointerVisibleFrame
        let minimumSize = ScreenshotSupport.editorMinimumContentSize(visibleSize: screen.size)
        // The hosting view rewrites the window's size limits on its first
        // layout pass, so a contentMinSize set on the window is silently
        // lost. Declare the minimum on the hosted view and track just that:
        // the hosting controller then maintains contentMinSize itself.
        let content = ScreenshotEditorView(model: model, controller: self)
            .frame(minWidth: minimumSize.width, minHeight: minimumSize.height)
        let host = NSHostingController(rootView: content)
        host.sizingOptions = [.minSize]
        let window = ScreenshotEditorWindow(contentViewController: host)
        window.level = ScreenshotWindowLayering.editorLevel(above: owner)
        observeActivation(of: window, owner: owner)
        // One continuous surface: the canvas fills the window and the
        // controls float over it, so the editor reads as a single object.
        window.title = strings.editorTitle
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // Content drags edit annotations. Only the title strip moves the window.
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]

        // Chrome must equal the view's designed margins exactly (rail 64 +
        // sides, action band above, style band below), so a fresh window
        // opens with zero leftover stage around the capture.
        let contentSize = ScreenshotSupport.editorContentSize(
            imagePointSize: model.pointSize,
            visibleSize: screen.size)
        window.setContentSize(contentSize)
        window.center()

        self.window = window
        installKeyMonitor()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Let the window appear before starting competing Vision workloads.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window?.isVisible == true else { return }
            self.model.recognizeText()
            self.model.recognizeQRCodes()
        }
    }

    private var activationObservers: [NSObjectProtocol] = []

    /// The editor clears pins only while Lattice is in front. In another app
    /// it is an ordinary window and falls behind that app's windows.
    private func observeActivation(of window: NSWindow, owner: NSWindow?) {
        let center = NotificationCenter.default
        let raised = ScreenshotWindowLayering.editorLevel(above: owner)
        activationObservers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak window] _ in
                window?.level = .normal
            },
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak window] _ in
                window?.level = raised
            }
        ]
    }

    func endInlineTextEditing() {
        ScreenshotAnnotationTextEditor.endEditing(in: window)
    }

    func close() {
        window?.close()
    }


    // MARK: Keyboard

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window,
                  ScreenshotSupport.editorOwnsKeyEvent(
                    eventWindowNumber: event.windowNumber,
                    editorWindowNumber: window.windowNumber,
                    editorIsKey: window.isKeyWindow)
            else { return event }
            // The recorder owns every key, including editor commands.
            if ShortcutCapture.isCapturing { return event }
            // While a text field edits, every key belongs to it.
            if window.firstResponder is NSText || self.model.editingTextID != nil {
                return event
            }
            return self.handleKey(event) ? nil : event
        }
        // A stroke, a slider or the drag-out handle can draw a select-to-copy
        // utility's posted ⌘C; see `ScreenshotSupport.editorIgnoresPostedCopy`.
        pointerMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            if let self, let window = self.window, event.windowNumber == window.windowNumber {
                self.model.notePointerActivity()
            }
            return event
        }
        // Control-scroll adjusts canvas zoom.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let window = self.window,
                  ScreenshotSupport.editorOwnsKeyEvent(
                    eventWindowNumber: event.windowNumber,
                    editorWindowNumber: window.windowNumber,
                    editorIsKey: window.isKeyWindow),
                  event.modifierFlags.contains(.control)
            else { return event }
            let delta = event.scrollingDeltaY
            guard delta != 0 else { return nil }
            let clamped = max(-24, min(24, delta))
            self.model.adjustZoom(by: 1 + clamped * 0.014)
            return nil
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = Int(event.keyCode)
        if ScreenshotSupport.editorIgnoresRepeatedOutputKey(
            keyCode: key, command: flags.contains(.command), isRepeat: event.isARepeat) {
            return true
        }

        let bindingsRaw = UserDefaults.standard.string(forKey: DefaultsKey.screenshotToolShortcuts)
        let enabled = UserDefaults.standard.bool(forKey: DefaultsKey.screenshotToolShortcutsEnabled)
        let number = event.characters?.first.flatMap { Int(String($0)) }
        if let tool = ScreenshotSupport.Tool.shortcutTool(
            keyCode: Int64(key), modifiers: GlobalShortcutModifiers(eventFlags: flags),
            number: number, bindingsRaw: bindingsRaw, enabled: enabled,
            capsLockOn: flags.contains(.capsLock)) {
            model.textSelectionEnabled = false
            model.tool = tool
            return true
        }

        if flags.contains(.command) {
            switch key {
            case kVK_ANSI_C:
                // Text selected on the canvas copies as text and keeps the
                // editor open; otherwise the capture leaves as an image.
                if !model.selectedWordIndexes.isEmpty {
                    copySelectedText()
                } else if !ScreenshotSupport.editorIgnoresPostedCopy(
                    sourceProcessID: event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) ?? 0,
                    ownProcessID: Int64(getpid()),
                    now: ProcessInfo.processInfo.systemUptime,
                    lastPointerActivity: model.lastPointerActivityUptime) {
                    copyToClipboard()
                }
                return true
            case kVK_ANSI_S:
                // ⌘S keeps the edits and the editor open; Done closes.
                if flags.contains(.shift) { save() } else { saveChanges() }
                return true
            case kVK_ANSI_Z:
                if flags.contains(.shift) { model.redo() } else { model.undo() }
                return true
            case kVK_Delete, kVK_ForwardDelete:
                if model.annotations.contains(where: { model.selectedIDs.contains($0.id) }) { model.deleteSelected() }
                else { window?.performClose(nil) }
                return true
            case kVK_ANSI_0: model.zoomOverride = nil; return true
            case kVK_ANSI_1: model.zoomOverride = 1 / model.scale; return true
            case kVK_ANSI_Equal: model.adjustZoom(by: 1.25); return true
            case kVK_ANSI_Minus: model.adjustZoom(by: 0.8); return true
            default:
                return false
            }
        }
        guard flags.isDisjoint(with: [.command, .control, .option]) else { return false }

        switch key {
        case kVK_Delete, kVK_ForwardDelete:
            model.deleteSelected()
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if model.tool == .crop, model.cropDraft != nil {
                model.applyCrop()
            } else {
                done()
            }
            return true
        case kVK_Escape:
            if model.tool == .crop, model.cropDraft != nil {
                model.tool = .select
            } else if !model.selectedWordIndexes.isEmpty {
                model.clearTextSelection()
            } else if !model.selectedIDs.isEmpty {
                model.selectedID = nil
            } else {
                window?.performClose(nil)
            }
            return true
        case kVK_ANSI_T:
            model.tool = .select
            model.selectedID = nil
            model.textSelectionEnabled.toggle()
            return true
        case kVK_ANSI_S:
            saveAs()
            return true
        case kVK_ANSI_P:
            pin()
            return true
        default:
            return false
        }
    }

    // MARK: Export actions

    /// Uploads the rendered editor result without copying the URL or closing
    /// the editor. The view presents the owner controls after it succeeds.
    func share(duration: ScreenshotShareDuration,
               completion: @escaping (ScreenshotShareRecord?) -> Void) {
        guard let export = model.exportImage() else {
            QuickToolHUD.show(icon: "link", message: strings.shareFailedHUD)
            completion(nil)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else {
                completion(nil)
                return
            }
            let data = await Task.detached(priority: .userInitiated) {
                ScreenshotRenderer.pngData(from: export.image, scale: export.scale)
            }.value
            guard let data else {
                QuickToolHUD.show(icon: "link", message: self.strings.shareFailedHUD)
                completion(nil)
                return
            }
            // Rendering may outlive the editor or the feature. Recheck before
            // transmitting the capture, not only when the server answers.
            guard self.window != nil,
                  AppFeature.screenshot.isAvailable,
                  UserDefaults.standard.bool(forKey: DefaultsKey.screenshotSharingEnabled) else {
                completion(nil)
                return
            }
            do {
                let record = try await ScreenshotShareService.shared.createLink(
                    pngData: data, duration: duration)
                guard self.window != nil,
                      AppFeature.screenshot.isAvailable,
                      UserDefaults.standard.bool(forKey: DefaultsKey.screenshotSharingEnabled) else {
                    try? await ScreenshotShareService.shared.delete(record)
                    completion(nil)
                    return
                }
                self.model.markExported()
                completion(record)
            } catch {
                QuickToolHUD.show(icon: "link", message: self.strings.shareFailedHUD)
                NSSound.beep()
                completion(nil)
            }
        }
    }

    /// The edited image as it would be saved, in a temporary file for the
    /// system share sheet.
    func shareFile() -> URL? {
        guard let export = model.exportImage() else { return nil }
        return ScreenshotService.temporaryExportFile(image: export.image, scale: export.scale,
                                                     strings: strings)
    }

    /// Every final output closes the editor: the capture leaves the app
    /// and the window's job is done, so nothing lingers to tidy up.
    func copyToClipboard() {
        guard let export = model.exportImage() else { return }
        guard Self.copyImage(export, fileNamePrefix: strings.fileNamePrefix) else {
            NSSound.beep()
            return
        }
        model.markExported()
        QuickToolHUD.show(icon: "camera.viewfinder", message: strings.copiedHUD)
        window?.close()
    }

    @discardableResult
    static func copyImage(_ export: ScreenshotRenderer.Export, fileNamePrefix: String) -> Bool {
        guard let data = ScreenshotRenderer.pngData(from: export.image, scale: export.scale),
              let base = FileManager.default.urls(for: .cachesDirectory,
                                                  in: .userDomainMask).first,
              let bundleID = Bundle.main.bundleIdentifier
        else { return false }
        let folder = base.appendingPathComponent(bundleID, isDirectory: true)
            .appendingPathComponent("Copied Screenshots", isDirectory: true)
        let name = ScreenshotSupport.fileName(prefix: fileNamePrefix, date: Date())
        guard let url = try? ScreenshotSupport.copiedFile(data: data, name: name,
                                                         directory: folder) else {
            return false
        }
        guard copyFile(url, payload: clipboardPayload(from: export, png: data)) else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        ScreenshotSupport.pruneCopiedFiles(in: folder, preserving: url)
        return true
    }

    @discardableResult
    static func copyFile(_ url: URL, payload: ClipboardPayload? = nil) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        guard item.setString(url.absoluteString, forType: .fileURL) else { return false }
        if let png = payload?.png {
            item.setData(png, forType: .png)
        }
        if let tiff = payload?.tiff {
            item.setData(tiff, forType: .tiff)
        }
        guard pasteboard.writeObjects([item]) else { return false }
        pasteboard.declareLatticeSource()
        return true
    }

    struct ClipboardPayload: Sendable {
        let png: Data?
        let tiff: Data?
    }

    static func clipboardPayload(from export: ScreenshotRenderer.Export) -> ClipboardPayload {
        clipboardPayload(from: export,
                         png: ScreenshotRenderer.pngData(from: export.image, scale: export.scale))
    }

    static func clipboardPayload(from export: ScreenshotRenderer.Export,
                                 png: Data?) -> ClipboardPayload {
        ClipboardPayload(png: png,
                         tiff: ScreenshotRenderer.tiffData(from: export.image, scale: export.scale))
    }

    func save() {
        guard let export = model.exportImage(),
              let data = ScreenshotRenderer.pngData(from: export.image, scale: export.scale)
        else { return }
        do {
            let url = try ScreenshotService.saveImageData(data, at: capture.capturedAt)
            ScreenshotSupport.markAsScreenCapture(url)
            lastSavedExportURL = url
            model.markExported()
            QuickToolHUD.show(icon: "camera.viewfinder",
                              message: String(format: strings.savedHUDFormat,
                                              url.deletingLastPathComponent().lastPathComponent))
            window?.close()
        } catch {
            CaptureSaveLocation.presentSaveError(error)
        }
    }

    func saveAs() {
        guard let window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ScreenshotSupport.fileName(
            prefix: strings.fileNamePrefix, date: Date())
        let response = ScreenshotWindowLayering.runModalPanel(panel, above: window)
        guard response == .OK, let url = panel.url else { return }
        guard let export = model.exportImage(),
              let data = ScreenshotRenderer.pngData(from: export.image, scale: export.scale)
        else { return }
        do {
            try data.write(to: url, options: .atomic)
            lastSavedExportURL = url
            model.markExported()
            self.window?.close()
        } catch {
            NSSound.beep()
        }
    }

    /// The edited image goes to the shelf as a file named like a saved
    /// capture, and the editor closes as it does after Save.
    func addToShelf() {
        guard let export = model.exportImage(),
              let data = ScreenshotRenderer.pngData(from: export.image, scale: export.scale)
        else { return }
        let name = ScreenshotSupport.fileName(prefix: strings.fileNamePrefix, date: Date())
        guard FileCacheService.shared.shelveGeneratedFile(data, named: name) != nil else {
            NSSound.beep()
            return
        }
        model.markExported()
        QuickToolHUD.show(icon: "tray.full", message: L10n.shared.s.fileCacheName)
        window?.close()
    }

    func done() { persistEdits(closing: true) }

    /// Keeps the edits in the capture's history and leaves the editor open.
    func saveChanges() { persistEdits(closing: false) }

    private func persistEdits(closing: Bool) {
        guard !doneSaveInFlight else { return }
        if window?.firstResponder is NSText || model.editingTextID != nil {
            model.editingTextID = nil
        }
        // History and pins keep canonical source pixels. Output downscaling
        // belongs at Copy/Save, never alongside original-pixel annotations.
        guard let export = model.exportImage(withBackdrop: false, downscaleTo1x: false) else { return }
        let original = model.baseImage
        let annotations = model.annotations
        let backdrop = model.backdropStyle.sanitized()
        let watermark = model.watermarkStyle.sanitized()
        let shadows = model.annotationShadowsEnabled
        doneSaveInFlight = true
        RecentCaptureService.shared.saveEditedCapture(
            id: capture.id,
            renderedImage: export.image,
            baseImage: original,
            scale: export.scale,
            annotations: annotations
        ) { [weak self] saved in
            guard let self else { return }
            self.doneSaveInFlight = false
            guard saved else { NSSound.beep(); return }
            // Persistence is asynchronous. Never close over newer unsaved edits.
            guard self.model.baseImage === original, self.model.annotations == annotations,
                  self.model.backdropStyle.sanitized() == backdrop,
                  self.model.watermarkStyle.sanitized() == watermark,
                  self.model.annotationShadowsEnabled == shadows else { return }
            let pin = self.originatingPin ?? ScreenshotPinController.shared.findPin(for: self.capture.id)
            pin?.updateImage(export.image, baseImage: original, annotations: annotations)
            pin?.showPin(orderFront: closing)
            if self.model.isDirty { self.didPersistImageChanges = true }
            self.model.markExported()
            if closing {
                self.window?.close()
            } else {
                ScreenshotService.shared.editorDidSaveChanges(self)
            }
        }
    }

    /// Pins the current export and closes the editor. Unsaved edits are saved
    /// to the capture's history first, the same way Done saves them.
    func pin() {
        guard !doneSaveInFlight,
              let export = model.exportImage(withBackdrop: false, downscaleTo1x: false) else { return }
        let hasUnsavedEdits = model.isDirty
        let pinned = ScreenshotPinController.shared.pin(
            image: export.image,
            scale: export.scale,
            baseImage: model.baseImage,
            annotations: model.annotations,
            captureID: capture.id
        )
        if originatingPin == nil {
            originatingPin = pinned
        }
        if hasUnsavedEdits {
            // Saves, refreshes the new pin, then closes.
            persistEdits(closing: true)
        } else {
            model.markExported()
            window?.close()
        }
    }

    /// Copies the words selected on the canvas as plain text.
    func copySelectedText() {
        let text = model.selectedText
        guard !text.isEmpty else { return }
        ScreenTextService.copyToPasteboard(text)
        QuickToolHUD.show(icon: "text.viewfinder", message: L10n.shared.s.ocrCopied)
    }

    /// Shows the detected code's content in the shared result panel; the
    /// editor stays open behind it so the capture can still be worked on.
    func showQRResult() {
        guard let reading = model.qrReading else { return }
        QRResultController.shared.show(reading: reading)
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard model.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = strings.discardTitle
        alert.informativeText = strings.discardMessage
        alert.addButton(withTitle: strings.discardConfirm)
        alert.addButton(withTitle: strings.cancel)
        alert.alertStyle = .warning
        return NotchIslandAlert.run(alert, above: sender) == .alertFirstButtonReturn
    }

    func windowWillClose(_ notification: Notification) {
        if let pointerMonitor {
            NSEvent.removeMonitor(pointerMonitor)
            self.pointerMonitor = nil
        }
        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        activationObservers.forEach { NotificationCenter.default.removeObserver($0) }
        activationObservers.removeAll()
        window?.delegate = nil
        window = nil
        ScreenshotService.shared.editorDidClose(self)
    }
}
