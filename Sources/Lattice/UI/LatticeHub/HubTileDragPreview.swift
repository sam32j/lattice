// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

enum HubTileDragPreview {
    /// Render the dragged tile directly via SwiftUI `ImageRenderer` so Liquid
    /// Glass and Metal-backed SwiftUI symbol layers (which `cacheDisplay`
    /// captures as blank/transparent on macOS 26+) always produce a crisp,
    /// solid drag preview matching the tile on screen.
    @MainActor
    static func image(in view: NSView, rect: CGRect, cornerRadius: CGFloat,
                      item: HubDragItem? = nil, isNotch: Bool = false) -> NSImage? {
        guard rect.width > 0, rect.height > 0 else { return nil }
        let isDark = isNotch || view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if let item {
            let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
            if let fast = fastCoreGraphicsImage(for: item, size: rect.size, cornerRadius: cornerRadius,
                                                isNotch: isNotch, isDark: isDark, scale: scale) {
                return fast
            }
            let content = dragTileView(for: item, size: rect.size, cornerRadius: cornerRadius,
                                       isNotch: isNotch, isDark: isDark)
            let renderer = ImageRenderer(content: content)
            renderer.scale = scale
            if let cgImage = renderer.cgImage {
                return NSImage(cgImage: cgImage, size: rect.size)
            }
        }
        guard let renderer = view.enclosingScrollView?.documentView ?? view.window?.contentView else { return nil }
        let region = renderer.convert(rect, from: view)
        guard let bitmap = renderer.bitmapImageRepForCachingDisplay(in: region) else { return nil }
        renderer.cacheDisplay(in: region, to: bitmap)
        guard let source = bitmap.cgImage,
              let context = CGContext(data: nil, width: source.width, height: source.height,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: CGFloat(source.width) / rect.width, y: CGFloat(source.height) / rect.height)
        let bounds = CGRect(origin: .zero, size: rect.size)
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
        context.clip()
        context.setFillColor(isDark ? CGColor(gray: 0.16, alpha: 0.94) : CGColor(gray: 0.96, alpha: 0.94))
        context.fill(bounds)
        context.draw(source, in: bounds)
        guard let image = context.makeImage() else { return nil }
        return NSImage(cgImage: image, size: rect.size)
    }

    @MainActor
    private static func fastCoreGraphicsImage(for item: HubDragItem, size: CGSize, cornerRadius: CGFloat,
                                              isNotch: Bool, isDark: Bool, scale: CGFloat) -> NSImage? {
        let colorScheme: ColorScheme = isDark ? .dark : .light
        let symbolName: String
        let pointSize: CGFloat
        let weight: NSFont.Weight
        let symbolColor: NSColor
        var activeTint: NSColor? = nil

        switch item {
        case .tool(let tool):
            guard isNotch else { return nil }
            let name = toolSymbol(for: tool)
            guard !LatticeSymbol.isCustom(name) else { return nil }
            symbolName = name
            pointSize = 22
            weight = .medium
            symbolColor = (tool == .screenRecorder && ScreenRecorderService.shared.isRecording)
                ? .systemRed : (isDark ? NSColor.white.withAlphaComponent(0.88) : NSColor.black.withAlphaComponent(0.85))
        case .control(let action):
            let active = action.isActive(colorScheme: colorScheme)
            symbolName = action.icon(colorScheme: colorScheme)
            pointSize = isNotch ? 11 : 13
            weight = .semibold
            let tintNS = NSColor(action.tint)
            if active {
                activeTint = tintNS.withAlphaComponent(isNotch ? 0.36 : 0.52)
                symbolColor = isNotch ? tintNS : (action.tint == .yellow ? NSColor.black.withAlphaComponent(0.85) : .white)
            } else {
                symbolColor = isDark ? NSColor.white.withAlphaComponent(0.88) : NSColor.black.withAlphaComponent(0.85)
            }
        }

        guard let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else { return nil }
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(.init(paletteColors: [symbolColor]))
        let symbolImage = base.withSymbolConfiguration(config) ?? base

        let pixelW = max(1, Int((size.width * scale).rounded()))
        let pixelH = max(1, Int((size.height * scale).rounded()))
        guard let ctx = CGContext(data: nil, width: pixelW, height: pixelH, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: CGFloat(pixelW) / size.width, y: CGFloat(pixelH) / size.height)
        let bounds = CGRect(origin: .zero, size: size)
        let rounded = CGPath(roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        ctx.addPath(rounded)
        ctx.clip()
        ctx.setFillColor(isDark ? CGColor(gray: 0.16, alpha: 0.94) : CGColor(gray: 0.96, alpha: 0.94))
        ctx.fill(bounds)
        if let activeTint {
            ctx.setFillColor(activeTint.cgColor)
            ctx.fill(bounds)
        }
        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext
        let symSize = symbolImage.size
        let symRect = CGRect(x: (size.width - symSize.width) / 2, y: (size.height - symSize.height) / 2,
                             width: symSize.width, height: symSize.height)
        symbolImage.draw(in: symRect, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()

        ctx.addPath(CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                           cornerWidth: max(0, cornerRadius - 0.5),
                           cornerHeight: max(0, cornerRadius - 0.5), transform: nil))
        ctx.setStrokeColor(isDark ? CGColor(gray: 1, alpha: 0.18) : CGColor(gray: 0, alpha: 0.12))
        ctx.setLineWidth(1)
        ctx.strokePath()
        guard let cg = ctx.makeImage() else { return nil }
        return NSImage(cgImage: cg, size: size)
    }

    @MainActor
    @ViewBuilder
    private static func dragTileView(for item: HubDragItem, size: CGSize, cornerRadius: CGFloat,
                                     isNotch: Bool, isDark: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let colorScheme: ColorScheme = isDark ? .dark : .light
        ZStack {
            switch item {
            case .tool(let tool):
                let symbol = toolSymbol(for: tool)
                let tint: Color = (tool == .screenRecorder && ScreenRecorderService.shared.isRecording)
                    ? .red : (isDark ? Color.white.opacity(0.88) : Color.black.opacity(0.85))
                if isNotch {
                    LatticeSymbol(symbol)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(tint)
                } else {
                    VStack(spacing: 5) {
                        LatticeSymbol(symbol)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(tint)
                            .frame(height: 24)
                        Text(tool.title(language: L10n.shared.language))
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(isDark ? Color.white.opacity(0.85) : Color.black.opacity(0.85))
                            .padding(.horizontal, 6)
                    }
                }
            case .control(let action):
                let active = action.isActive(colorScheme: colorScheme)
                let symbol = action.icon(colorScheme: colorScheme)
                let fg: Color = active
                    ? (isNotch ? action.tint : (action.tint == .yellow ? Color.black.opacity(0.85) : .white))
                    : (isDark ? Color.white.opacity(0.88) : Color.black.opacity(0.85))
                Image(systemName: symbol)
                    .font(.system(size: isNotch ? 11 : 13, weight: .semibold))
                    .foregroundStyle(fg)
            }
        }
        .frame(width: size.width, height: size.height)
        .background {
            if case .control(let action) = item, action.isActive(colorScheme: colorScheme) {
                shape.fill(isDark ? Color(white: 0.16, opacity: 0.94) : Color(white: 0.96, opacity: 0.94))
                    .overlay(shape.fill(action.tint.opacity(isNotch ? 0.36 : 0.52)))
            } else {
                shape.fill(isDark ? Color(white: 0.16, opacity: 0.94) : Color(white: 0.96, opacity: 0.94))
            }
        }
        .overlay {
            shape.strokeBorder(isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.12), lineWidth: 1)
        }
        .environment(\.colorScheme, colorScheme)
    }

    @MainActor
    private static func toolSymbol(for item: LatticeHubItem) -> String {
        switch item {
        case .screenshot: return "camera.viewfinder"
        case .screenRecorder: return ScreenRecorderService.shared.isRecording ? "stop.circle" : "record.circle"
        case .recentCaptures: return "photo.stack"
        case .clipboard: return "doc.on.clipboard"
        case .windowLayout: return "rectangle.3.group"
        case .media: return LatticeSymbol.mediaSymbol
        case .urlCleaner: return "link"
        case .appManager: return LatticeSymbol.appManagerSymbol
        case .cleaner: return LatticeSymbol.cleanerSymbol
        case .scratchpad: return "note.text"
        case .videoDownloader: return "lattice.video.downloader"
        case .shelf: return "tray.full"
        case .textSnippets: return "text.append"
        case .killProcess: return "waveform.path.ecg"
        case .wallpaper: return "photo.tv"
        case .deviceControls: return "slider.horizontal.3"
        case .aiUsage: return "apple.intelligence"
        case .watch: return "photo.badge.magnifyingglass"
        case .system: return "cpu"
        }
    }
}
