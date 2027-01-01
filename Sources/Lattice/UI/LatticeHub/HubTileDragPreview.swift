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
    @ViewBuilder
    private static func dragTileView(for item: HubDragItem, size: CGSize, cornerRadius: CGFloat,
                                     isNotch: Bool, isDark: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let colorScheme: ColorScheme = isDark ? .dark : .light
        ZStack {
            switch item {
            case .tool(let tool):
                let symbol = tool.symbol(recording: ScreenRecorderService.shared.isRecording)
                let tint: Color? = tool == .screenRecorder && ScreenRecorderService.shared.isRecording ? .red : nil
                if isNotch {
                    GlassIcon(symbol: symbol, size: 30, tint: tint)
                } else {
                    VStack(spacing: 5) {
                        GlassIcon(symbol: symbol, size: 26, tint: tint)
                        Text(tool.title(language: L10n.shared.language))
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(isDark ? Color.white.opacity(0.85) : Color.black.opacity(0.85))
                            .padding(.horizontal, 6)
                    }
                }
            case .control(let action):
                GlassIcon(symbol: action.icon(colorScheme: colorScheme), size: HubControlAction.iconSize(isNotch: isNotch),
                          tint: action.isActive(colorScheme: colorScheme) ? HubControlAction.ink(on: action.tint, isNotch: isNotch) : nil)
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
}
