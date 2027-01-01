// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

private enum SwitcherIconStyle {
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let surfaceRaised = Color(nsColor: .windowBackgroundColor)
    static let tile = Color.primary.opacity(0.045)
    static let stroke = Color.primary.opacity(0.12)
    static let text = Color.primary
    static let secondaryText = Color.secondary
    static let thumbnailBackground = Color.black.opacity(0.46)

    static func thumbnailBackground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(white: 0.06).opacity(0.44) : Color(white: 0.95).opacity(0.68)
    }
}

/// Frosted-look card backdrop for each window/application tile using pure Metal
/// gradients and highlights (zero per-card `CABackdropLayer` blurs) so scrolling
/// 20+ cards over the panel's `NSGlassEffectView` stays locked at 120 Hz ProMotion
/// while giving thumbnails and empty wells a calm, readable frosted surface.
private struct SwitcherCardBackdrop: View {
    var cornerRadius: CGFloat = 12
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = colorScheme == .dark
        if reduceTransparency {
            shape.fill(isDark ? Color(white: 0.16) : Color(white: 0.90))
        } else {
            ZStack {
                shape.fill(isDark
                           ? Color(white: 0.13).opacity(0.76)
                           : Color(white: 0.96).opacity(0.84))
                shape.fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.08), Color.white.opacity(0.02)]
                            : [Color.white.opacity(0.45), Color.white.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .allowsHitTesting(false)
        }
    }
}

/// The switcher's backdrop: Dynamic Glass, matching the Dynamic Island's
/// smoked-top to clear-glass bottom fade (`NotchSurfaceBackground`), adapted
/// to smoked graphite in Dark Mode and soft pearl in Light Mode so the upper
/// half stays subtly translucent rather than a stark flat black/white slab.
///
/// The clear lens (`NSGlassEffectView` variant 11), shade gradient, top sheen,
/// and border are unified in one AppKit container driven by an `Animatable`
/// size wrapper so reflow resizes (row/column drops and Large Icons preview
/// closes) animate glass and shade in exact lockstep with zero paint tearing.
struct SwitcherGlassBackdrop: View {
    let cornerRadius: CGFloat
    var contrast: HUDBackdrop.Contrast = .standard

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { proxy in
            SwitcherAnimatedGlassLayer(
                size: proxy.size,
                cornerRadius: cornerRadius,
                colorScheme: colorScheme,
                colorSchemeContrast: colorSchemeContrast,
                reduceTransparency: reduceTransparency,
                contrast: contrast
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Calm, high-readability graphite (dark) or soft pearl (light) across the
    /// upper body so busy windows behind don't bleed through, opening smoothly
    /// into clear refractive lens glass across the lower quarter.
    static func shade(contrast: ColorSchemeContrast, colorScheme: ColorScheme = .dark) -> [Gradient.Stop] {
        let isDark = colorScheme == .dark
        let base: Color = isDark ? Color(white: 0.08) : Color(white: 0.94)
        let ceiling: Double = isDark
            ? (contrast == .increased ? 0.99 : 0.97)
            : (contrast == .increased ? 0.98 : 0.96)
        let floor: Double = isDark
            ? (contrast == .increased ? 0.74 : 0.34)
            : (contrast == .increased ? 0.78 : 0.38)
        let fadeStart: Double = isDark ? 0.34 : 0.38
        let exponent: Double = isDark ? 2.4 : 2.5
        return (0...96).map { index in
            let t = Double(index) / 96
            let u = min(1, max(0, (t - fadeStart) / (1 - fadeStart)))
            return Gradient.Stop(
                color: base.opacity(ceiling - (ceiling - floor) * pow(u, exponent)),
                location: t)
        }
    }

    /// Raw `(alpha, location)` stops for Core Animation's `CAGradientLayer`
    /// inside `SwitcherDynamicGlassView`, using the exact same curve as `shade`.
    static func cgShadeParameters(contrast: ColorSchemeContrast, colorScheme: ColorScheme)
        -> (white: CGFloat, colors: [CGColor], locations: [NSNumber]) {
        let isDark = colorScheme == .dark
        let white: CGFloat = isDark ? 0.08 : 0.94
        let ceiling: Double = isDark
            ? (contrast == .increased ? 0.99 : 0.97)
            : (contrast == .increased ? 0.98 : 0.96)
        let floor: Double = isDark
            ? (contrast == .increased ? 0.74 : 0.34)
            : (contrast == .increased ? 0.78 : 0.38)
        let fadeStart: Double = isDark ? 0.34 : 0.38
        let exponent: Double = isDark ? 2.4 : 2.5
        var colors: [CGColor] = []
        var locations: [NSNumber] = []
        colors.reserveCapacity(65)
        locations.reserveCapacity(65)
        for index in 0...64 {
            let t = Double(index) / 64
            let u = min(1, max(0, (t - fadeStart) / (1 - fadeStart)))
            let alpha = CGFloat(ceiling - (ceiling - floor) * pow(u, exponent))
            colors.append(NSColor(calibratedWhite: white, alpha: alpha).cgColor)
            locations.append(NSNumber(value: t))
        }
        return (white, colors, locations)
    }
}

/// Interpolates the backdrop's `(width, height)` per display refresh frame
/// during SwiftUI reflow animations so the AppKit lens view and its gradient
/// layers resize in 100% pixel lockstep with the surrounding cards.
private struct SwitcherAnimatedGlassLayer: View, Animatable {
    var size: CGSize
    let cornerRadius: CGFloat
    let colorScheme: ColorScheme
    let colorSchemeContrast: ColorSchemeContrast
    let reduceTransparency: Bool
    let contrast: HUDBackdrop.Contrast

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(size.width, size.height) }
        set { size = CGSize(width: newValue.first, height: newValue.second) }
    }

    var body: some View {
        let clamped = CGSize(width: max(0, size.width), height: max(0, size.height))
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
#if compiler(>=6.2)
            if #available(macOS 26.0, *),
               HUDBackdrop.drawsLiquidGlass(reduceTransparency: reduceTransparency) {
                SwitcherDynamicGlassView(
                    cornerRadius: cornerRadius,
                    colorScheme: colorScheme,
                    colorSchemeContrast: colorSchemeContrast
                )
            } else {
                fallback(shape: shape)
            }
#else
            fallback(shape: shape)
#endif
        }
        .frame(width: clamped.width, height: clamped.height)
    }

    @ViewBuilder
    private func fallback(shape: RoundedRectangle) -> some View {
        let gradient = LinearGradient(stops: SwitcherGlassBackdrop.shade(contrast: colorSchemeContrast, colorScheme: colorScheme),
                                      startPoint: .top, endPoint: .bottom)
        if reduceTransparency {
            shape.fill(colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.94))
        } else {
            HUDBackdrop(cornerRadius: cornerRadius, contrast: .standard)
                .overlay {
                    gradient
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
        }
    }
}

#if compiler(>=6.2)
/// Unified clear lens glass (`NSGlassEffectView` variant 11) + Dynamic Glass
/// shade, top specular sheen, and 0.5pt border in a single AppKit container.
/// All visual properties are cached so scrolling, hover, and selection updates
/// never trigger redundant `NSAppearance` or layout invalidations, while size
/// changes update glass and layers atomically with implicit animations off.
@available(macOS 26.0, *)
private struct SwitcherDynamicGlassView: NSViewRepresentable {
    let cornerRadius: CGFloat
    let colorScheme: ColorScheme
    let colorSchemeContrast: ColorSchemeContrast

    static let lensVariant = 11
    static let rimOverhang: CGFloat = 4

    final class OverlayView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    final class Container: NSView {
        let glass = NSGlassEffectView()
        let overlayView = OverlayView()
        let shadeLayer = CAGradientLayer()
        let sheenLayer = CAGradientLayer()
        let borderLayer = CALayer()

        var appliedCornerRadius: CGFloat = -1
        var appliedColorScheme: ColorScheme?
        var appliedContrast: ColorSchemeContrast?
        var appliedBounds: CGRect = .zero

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.cornerCurve = .continuous

            glass.style = .clear
            if glass.responds(to: NSSelectorFromString("set_variant:")) {
                glass.setValue(SwitcherDynamicGlassView.lensVariant, forKey: "_variant")
            }
            addSubview(glass)

            overlayView.wantsLayer = true
            overlayView.layer?.masksToBounds = true
            overlayView.layer?.cornerCurve = .continuous

            // Standard macOS CALayer coordinates: y=1 is top, y=0 is bottom.
            shadeLayer.startPoint = CGPoint(x: 0.5, y: 1)
            shadeLayer.endPoint = CGPoint(x: 0.5, y: 0)

            sheenLayer.startPoint = CGPoint(x: 0.5, y: 1)
            sheenLayer.endPoint = CGPoint(x: 0.5, y: 0)
            sheenLayer.locations = [0, 0.28]

            borderLayer.cornerCurve = .continuous
            borderLayer.borderWidth = 0.5

            overlayView.layer?.addSublayer(shadeLayer)
            overlayView.layer?.addSublayer(sheenLayer)
            overlayView.layer?.addSublayer(borderLayer)
            addSubview(overlayView)
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            guard bounds != appliedBounds else { return }
            appliedBounds = bounds
            let overhang = SwitcherDynamicGlassView.rimOverhang
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glass.frame = bounds.insetBy(dx: -overhang, dy: -overhang)
            overlayView.frame = bounds
            shadeLayer.frame = bounds
            sheenLayer.frame = bounds
            borderLayer.frame = bounds
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> Container {
        let view = Container(frame: .zero)
        apply(to: view)
        return view
    }

    func updateNSView(_ view: Container, context: Context) {
        apply(to: view)
    }

    private func apply(to view: Container) {
        let schemeChanged = view.appliedColorScheme != colorScheme
        let contrastChanged = view.appliedContrast != colorSchemeContrast
        let radiusChanged = view.appliedCornerRadius != cornerRadius

        guard schemeChanged || contrastChanged || radiusChanged else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if schemeChanged {
            view.appliedColorScheme = colorScheme
            view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        }

        if radiusChanged {
            view.appliedCornerRadius = cornerRadius
            view.layer?.cornerRadius = cornerRadius
            view.overlayView.layer?.cornerRadius = cornerRadius
            view.borderLayer.cornerRadius = cornerRadius
            view.glass.cornerRadius = cornerRadius + Self.rimOverhang
        }

        if schemeChanged || contrastChanged {
            view.appliedContrast = colorSchemeContrast
            let params = SwitcherGlassBackdrop.cgShadeParameters(contrast: colorSchemeContrast, colorScheme: colorScheme)
            view.shadeLayer.colors = params.colors
            view.shadeLayer.locations = params.locations

            let sheenAlpha: CGFloat = colorScheme == .dark ? 0.07 : 0.24
            view.sheenLayer.colors = [
                NSColor(calibratedWhite: 1, alpha: sheenAlpha).cgColor,
                NSColor(calibratedWhite: 1, alpha: 0).cgColor
            ]

            let edgeColor = colorScheme == .dark
                ? NSColor(calibratedWhite: 1, alpha: 0.12).cgColor
                : NSColor(calibratedWhite: 0, alpha: 0.12).cgColor
            view.borderLayer.borderColor = edgeColor
        }

        CATransaction.commit()
    }
}

/// Lightweight lens glass for the search pill, caching appearance and corner
/// radius so hover/selection updates never force redundant `NSGlassEffectView`
/// repaints.
@available(macOS 26.0, *)
private struct SwitcherLensGlass: NSViewRepresentable {
    let cornerRadius: CGFloat
    var colorScheme: ColorScheme = .dark

    static let lensVariant = 11
    static let rimOverhang: CGFloat = 4

    final class Container: NSView {
        let glass = NSGlassEffectView()
        var appliedColorScheme: ColorScheme?
        var appliedCornerRadius: CGFloat = -1
        var appliedBounds: CGRect = .zero

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.cornerCurve = .continuous
            glass.style = .clear
            if glass.responds(to: NSSelectorFromString("set_variant:")) {
                glass.setValue(SwitcherLensGlass.lensVariant, forKey: "_variant")
            }
            addSubview(glass)
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            guard bounds != appliedBounds else { return }
            appliedBounds = bounds
            let overhang = SwitcherLensGlass.rimOverhang
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glass.frame = bounds.insetBy(dx: -overhang, dy: -overhang)
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> Container {
        let view = Container(frame: .zero)
        apply(to: view)
        return view
    }

    func updateNSView(_ view: Container, context: Context) {
        apply(to: view)
    }

    private func apply(to view: Container) {
        if view.appliedColorScheme != colorScheme {
            view.appliedColorScheme = colorScheme
            view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        }
        if view.appliedCornerRadius != cornerRadius {
            view.appliedCornerRadius = cornerRadius
            view.layer?.cornerRadius = cornerRadius
            view.glass.cornerRadius = cornerRadius + Self.rimOverhang
            view.needsLayout = true
        }
    }
}
#endif

/// A window's name laid over the bottom of its thumbnail: white on a dark,
/// rounded plate, so it reads over any picture and over any glass, and the
/// thumbnail keeps the room a band under it would take.
private struct SwitcherWindowTitlePill: View {
    let title: String
    /// The app's icon at the start of the line, standing in for its name so
    /// the label stays one row.
    var icon: NSImage? = nil
    let isSelected: Bool
    /// When set, a name longer than this scrolls while `scrolls` is on (the
    /// pointer is on the card) instead of losing its middle to an ellipsis.
    var maxTitleWidth: CGFloat? = nil
    var scrolls = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let pillFill: Color = colorScheme == .dark
            ? Color(white: 0.06).opacity(isSelected ? 0.78 : 0.66)
            : Color(white: 0.10).opacity(isSelected ? 0.74 : 0.62)
        HStack(spacing: 6) {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 18, height: 18)
            }
            if let maxTitleWidth {
                let weight: Font.Weight = isSelected ? .semibold : .regular
                ScrollingTitle(text: title,
                               weight: weight,
                               width: min(maxTitleWidth,
                                          SwitcherSupport.titleWidth(title, weight: isSelected ? .semibold : .regular)
                                              .rounded(.up) + 1),
                               alignment: .center,
                               scrolls: scrolls)
            } else {
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
            }
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .foregroundStyle(Color.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(pillFill)
        )
    }
}

/// Where the shown window sits among its app's windows in a grouped grid
/// cell: one dash per window, the current one longer and brighter. The long
/// dash slides to the next window as the card cross-fades.
private struct SwitcherWindowPageDots: View {
    let position: Int
    let count: Int

    /// At most eight dashes, the window that keeps the current one in view.
    private static let maximumDots = 8

    private var visibleRange: Range<Int> {
        guard count > Self.maximumDots else { return 0..<count }
        let start = min(max(position - Self.maximumDots / 2, 0), count - Self.maximumDots)
        return start..<(start + Self.maximumDots)
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(visibleRange, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(index == position ? 0.95 : 0.42))
                    .frame(width: index == position ? 16 : 6, height: 3)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.55)))
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: position)
        .accessibilityHidden(true)
    }
}

/// The search field's text cursor: a thin bar that blinks at the usual text
/// cursor pace (on, then off, about half a second each), shown while the
/// field is active.
private struct SwitcherSearchCaret: View {
    static let blinkInterval: TimeInterval = 0.53

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.periodic(from: start, by: Self.blinkInterval)) { context in
            let phase = Int(context.date.timeIntervalSince(start) / Self.blinkInterval)
            RoundedRectangle(cornerRadius: 0.75)
                .fill(Color.accentColor)
                .frame(width: 1.5, height: 14)
                .opacity(reduceMotion || phase % 2 == 0 ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// A window card's close button: a red-tinted glass button with a plain x.
/// The glass supplies the circle and its edge, so the x has no outline of
/// its own; hovering keeps the same button and lets the glass respond.
private struct SwitcherCloseButtonLabel: View {
    let size: CGFloat

    private static let red = Color(red: 1.0, green: 0.36, blue: 0.32)

    var body: some View {
        Image(systemName: "xmark")
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: size, height: size)
            .background(fill)
            .contentShape(Circle())
    }

    @ViewBuilder
    private var fill: some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Circle()
                .fill(Color.clear)
                .glassEffect(.regular.tint(Self.red).interactive(), in: Circle())
        } else {
            Circle().fill(Self.red)
        }
#else
        Circle().fill(Self.red)
#endif
    }
}

/// Frosted selection highlight for icon-row tiles over clear dynamic glass:
/// uses native frosted material paired with a soft highlight and hairline so
/// the active icon stands out cleanly in both light and dark mode.
private struct SwitcherSelectionBackdrop: View {
    let isSelected: Bool
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = colorScheme == .dark
        Group {
            if isSelected {
                ZStack {
                    if reduceTransparency {
                        shape.fill(isDark ? Color(white: 0.24) : Color(white: 0.84))
                    } else {
                        if #available(macOS 15.0, *) {
                            shape
                                .fill(.thinMaterial)
                                .materialActiveAppearance(.active)
                        } else {
                            shape.fill(.thinMaterial)
                        }
                        shape.fill(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
                    }
                }
                .overlay(
                    shape.strokeBorder(isDark ? Color.white.opacity(0.24) : Color.black.opacity(0.16),
                                       lineWidth: 0.75)
                )
            } else {
                Color.clear
            }
        }
        .allowsHitTesting(false)
    }
}

/// Crisp selection rim drawn directly on a window card's single surface so
/// selected previews don't stack a second nested backdrop around the card.
private struct SwitcherCardSelectionRim: View {
    let isSelected: Bool
    let minimalPreviews: Bool
    var cornerRadius: CGFloat = 12

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = colorScheme == .dark
        if isSelected {
            ZStack {
                shape
                    .strokeBorder(isDark ? Color.black.opacity(0.28) : Color.white.opacity(0.50),
                                  lineWidth: 2.5)
                shape
                    .strokeBorder(isDark ? Color.white.opacity(0.76) : Color.black.opacity(0.58),
                                  lineWidth: 1.5)
            }
            .allowsHitTesting(false)
        } else if !minimalPreviews {
            shape
                .strokeBorder(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.09),
                              lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
}

/// Floating control surface (such as the search pill): the same clear lens
/// glass as the panel under a tinted plate matching the current appearance,
/// so text stays crisp over bright or dark windows without frosted blur.
private struct SwitcherIconRowSurface: View {
    let cornerRadius: CGFloat
    let fill: Color
    var stroke: Color = SwitcherIconStyle.stroke
    var contrast: HUDBackdrop.Contrast = .standard

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = colorScheme == .dark
#if compiler(>=6.2)
        if #available(macOS 26.0, *),
           HUDBackdrop.drawsLiquidGlass(reduceTransparency: reduceTransparency) {
            let plateColor: Color = isDark
                ? Color(white: 0.12).opacity(colorSchemeContrast == .increased ? 0.82 : (contrast == .high ? 0.58 : 0.50))
                : Color(white: 0.88).opacity(colorSchemeContrast == .increased ? 0.90 : (contrast == .high ? 0.72 : 0.64))
            let strokeColor: Color = isDark
                ? Color.white.opacity(colorSchemeContrast == .increased ? 0.24 : 0.12)
                : Color.black.opacity(colorSchemeContrast == .increased ? 0.24 : 0.12)
            SwitcherLensGlass(cornerRadius: cornerRadius, colorScheme: colorScheme)
                .overlay {
                    shape.fill(plateColor)
                        .allowsHitTesting(false)
                }
                .overlay {
                    shape.strokeBorder(strokeColor, lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
        } else {
            fallback(shape: shape)
        }
#else
        fallback(shape: shape)
#endif
    }

    private func fallback(shape: RoundedRectangle) -> some View {
        shape
            .fill(fill)
            .overlay(
                shape.strokeBorder(stroke, lineWidth: 1)
            )
    }
}

private struct SwitcherHiddenAppBadge: ViewModifier {
    let isHidden: Bool
    let size: CGFloat
    let inset: CGFloat

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            if isHidden {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: size, height: size)
                    .background(Circle().fill(Color.black.opacity(0.72)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.68), lineWidth: 1))
                    .padding([.bottom, .trailing], inset)
                    .accessibilityHidden(true)
            }
        }
    }
}

private extension View {
    func switcherHiddenAppBadge(_ isHidden: Bool, size: CGFloat, inset: CGFloat = 0) -> some View {
        modifier(SwitcherHiddenAppBadge(isHidden: isHidden, size: size, inset: inset))
    }

    /// The badge on an icon-row tile, applied to its selection square.
    func switcherIconRowHiddenAppBadge(_ isHidden: Bool) -> some View {
        switcherHiddenAppBadge(isHidden,
                               size: SwitcherIconRowLayout.hiddenAppBadgeSize,
                               inset: SwitcherIconRowLayout.hiddenAppBadgeInset)
    }
}

/// Content of the switcher panel: a grid of large window cards with live
/// thumbnails, hover/keyboard selection and an optional springy highlight.
struct SwitcherView: View {
    @EnvironmentObject private var switcher: AppSwitcher
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.minimalWindowPreviews) private var minimalPreviews = false
    @AppStorage(DefaultsKey.switcherIconRowMode) private var iconRowMode = false
    @AppStorage(DefaultsKey.switcherSimpleMode) private var simpleMode = false
    @AppStorage(DefaultsKey.switcherInstantSelection) private var instantSelection = false
    @AppStorage(DefaultsKey.switcherCurrentSpaceOnly) private var currentSpaceOnly = false
    @AppStorage(DefaultsKey.switcherShortcut) private var switcherShortcutStorage = GlobalShortcut.switcherDefault.storageValue
    @AppStorage(DefaultsKey.switcherWindowShortcut) private var switcherWindowShortcutStorage = GlobalShortcut.switcherWindowDefault.storageValue
    @State private var lastPreviewPID: pid_t?
    @State private var lastSearchQuery = ""
    @State private var gridScrollOffset: CGFloat = 0
    @State private var wrappedIconScrollOffset: CGFloat = 0

    private var isSearchQueryTransition: Bool {
        switcher.searchQuery != lastSearchQuery
    }

    /// Suppresses all spring/slide/scroll/transition animations while search
    /// is active (and on the frame clearing search back to empty) so results
    /// never fly in or bounce.
    private var suppressesAnimation: Bool {
        instantSelection || !switcher.searchQuery.isEmpty || isSearchQueryTransition
    }

    var body: some View {
        // The icon layouts keep their own panel even with nothing to list, so
        // a search with no matches never swaps the row for a different shape.
        Group {
            if SwitcherSupport.usesIconRowLayout(iconRowMode: iconRowMode,
                                                 simpleMode: simpleMode,
                                                 sessionScope: switcher.sessionScope) {
                iconRowPanel
            } else {
                standardPanel
            }
        }
        .onAppear {
            lastSearchQuery = switcher.searchQuery
        }
        .onChange(of: switcher.searchQuery) { _, newQuery in
            DispatchQueue.main.async {
                lastSearchQuery = newQuery
            }
        }
    }

    private var standardPanel: some View {
        ZStack(alignment: .top) {
            cardGrid
                .opacity(switcher.windows.isEmpty ? 0 : 1)
                .allowsHitTesting(!switcher.windows.isEmpty)
            if switcher.windows.isEmpty {
                emptyState
            }
        }
        .transaction { transaction in
            if suppressesAnimation || switcher.windows.isEmpty {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .padding(SwitcherGrid.padding)
        .padding(.top, switcher.searchTopInset)
        // The grid keeps the size it opened with while a search thins it out:
        // matches fill it from the top, and no matches show inside it.
        .frame(width: switcher.grid.panelSize.width,
               height: switcher.grid.panelSize.height + switcher.searchTopInset,
               alignment: .top)
        // Clip the cards, not the glass: clipping the glass renders it
        // offscreen and frosts it. The glass rounds its own corners and draws
        // its own specular edge without an opaque border painted over it.
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .background(SwitcherGlassBackdrop(cornerRadius: 24, contrast: .high))
        .overlay(alignment: .top) {
            searchChip
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        let shadowColor = colorScheme == .dark ? Color.black.opacity(0.45) : Color.white.opacity(0.65)
        if switcher.searchQuery.isEmpty {
            Text(l10n.s.switcherNoWindows)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .shadow(color: shadowColor, radius: 2.5, y: colorScheme == .dark ? 1 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(switcher.searchQuery)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: SwitcherGrid.cardWidth - 36)
                Text("0/\(switcher.totalWindowCount)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .shadow(color: shadowColor, radius: 2.5, y: colorScheme == .dark ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var iconRowPanel: some View {
        iconRowSwitcher
            .padding(.top, switcher.searchTopInset)
            .frame(width: iconRowPanelSize.width,
                   height: iconRowPanelSize.height + switcher.searchTopInset,
                   alignment: .top)
            .overlay(alignment: .top) {
                // The simple layout shows the field only once something is
                // typed; at rest it is just the row, like the system switcher.
                if !simpleMode || !switcher.searchQuery.isEmpty {
                    searchChip
                }
            }
    }

    /// Always on screen and centered, like a search field waiting for input:
    /// it stays subdued until the first character typed fills it.
    @ViewBuilder
    private var searchChip: some View {
        let isSearching = !switcher.searchQuery.isEmpty || switcher.isSearchActivated
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .fixedSize()
            let hasQuery = !switcher.searchQuery.isEmpty
            HStack(spacing: 1) {
                // An empty active field shows the cursor where typing will
                // start, ahead of the placeholder, as a text field does.
                if isSearching, !hasQuery { SwitcherSearchCaret() }
                Text(hasQuery ? switcher.searchQuery : l10n.s.switcherSearchPlaceholder)
                    .font(.system(size: 12, weight: hasQuery ? .semibold : .regular))
                    .foregroundStyle(hasQuery ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .truncationMode(.head)
                if hasQuery { SwitcherSearchCaret() }
            }
            .frame(minWidth: 0, maxWidth: 220)
            if hasQuery {
                Text("\(switcher.windows.count)/\(switcher.totalWindowCount)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .foregroundStyle(isSearching ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        .padding(.horizontal, 12)
        .frame(minWidth: SwitcherSearchLayout.minimumWidth, minHeight: SwitcherSearchLayout.chipHeight,
               maxHeight: SwitcherSearchLayout.chipHeight)
        .background(
            SwitcherIconRowSurface(cornerRadius: SwitcherSearchLayout.chipHeight / 2,
                                   fill: SwitcherIconStyle.surfaceRaised,
                                   contrast: .high)
        )
        .animation(.easeOut(duration: 0.15), value: isSearching)
        .contentShape(Capsule(style: .continuous))
        // Clicking the field activates it and pins the panel, like typing.
        .onTapGesture { switcher.activateSearch() }
        .padding(SwitcherSearchLayout.edgeInset)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isSearchField)
    }

    /// One grid cell: a window, or with "Group windows by app" an app showing
    /// the window currently picked among its own.
    private struct GridCell: Identifiable {
        let id: AnyHashable
        let index: Int
        let windowPosition: Int
        let windowCount: Int
    }

    private var gridCells: [GridCell] {
        guard switcher.groupsGridByApp else {
            return switcher.windows.indices.map {
                GridCell(id: AnyHashable(switcher.windows[$0].id), index: $0, windowPosition: 0, windowCount: 1)
            }
        }
        let windows = switcher.windows
        // One pass over the windows, not one per app.
        let membersByPID = Dictionary(grouping: windows.indices, by: { windows[$0].pid })
        return appGroups.map { group in
            let members = membersByPID[group.pid] ?? []
            let shown = members.contains(switcher.selectedIndex) ? switcher.selectedIndex : group.representativeIndex
            return GridCell(id: AnyHashable(group.pid), index: shown,
                            windowPosition: members.firstIndex(of: shown) ?? 0,
                            windowCount: members.count)
        }
    }

    private func gridScrollID(for index: Int) -> AnyHashable? {
        guard switcher.windows.indices.contains(index) else { return nil }
        return switcher.groupsGridByApp ? AnyHashable(switcher.windows[index].pid)
                                        : AnyHashable(switcher.windows[index].id)
    }

    private var cardGrid: some View {
        let grouped = switcher.groupsGridByApp
        let cells = gridCells
        let columns = max(1, switcher.grid.columns)
        let visibleRows = max(1, switcher.grid.visibleRows)
        let cardHeight = SwitcherGridCard.height
        let spacing = SwitcherGrid.spacing
        let rowStride = cardHeight + spacing
        let viewportHeight = CGFloat(visibleRows) * cardHeight + CGFloat(max(visibleRows - 1, 0)) * spacing
        let contentHeight = CGFloat(max(1, switcher.grid.rows)) * cardHeight
            + CGFloat(max(switcher.grid.rows - 1, 0)) * spacing
        let maxOffset = max(0, contentHeight - viewportHeight)
        let selectedID = gridScrollID(for: switcher.selectedIndex)
        let selectedCellIndex = selectedID.flatMap { id in cells.firstIndex { $0.id == id } } ?? 0
        let selectedRow = selectedCellIndex / columns
        let rowTop = CGFloat(selectedRow) * rowStride
        let rowBottom = rowTop + cardHeight

        func resolvedOffset(from current: CGFloat) -> CGFloat {
            var next = min(max(0, current), maxOffset)
            if rowTop < next {
                next = rowTop
            } else if rowBottom > next + viewportHeight {
                next = rowBottom - viewportHeight
            }
            return min(max(0, next), maxOffset)
        }

        // Pure GPU-offset viewport instead of `NSScrollView` + `proxy.scrollTo`:
        // macOS `AppSwitcher` handles all scroll-wheel/keyboard navigation via
        // `selectedIndex`, and driving `.offset(y:)` directly gives true 120 Hz
        // velocity-preserving spring retargeting with zero AppKit scroll-clip lag.
        return SwitcherCardGridLayout(columns: columns,
                                      cardSize: CGSize(width: SwitcherGrid.cardWidth,
                                                       height: cardHeight),
                                      spacing: spacing) {
            ForEach(cells) { cell in
                let index = cell.index
                let window = switcher.windows[index]
                let isSelected = index == switcher.selectedIndex
                let card = WindowCard(window: window,
                                      preview: window.previewWindowID.flatMap { switcher.previews[$0] },
                                      isSelected: isSelected,
                                      animatesSelection: !suppressesAnimation,
                                      onCommit: {
                                          if let current = switcher.windows.firstIndex(where: { $0.id == window.id }) {
                                              switcher.select(index: current)
                                          }
                                          switcher.commitSession()
                                      },
                                      onClose: {
                                          switcher.closeWindow(window)
                                      })
                    .equatable()
                Group {
                    if grouped {
                        // In a grouped cell the window shortcut swaps
                        // the card's window in place with a cross-fade.
                        card
                            .id(window.id)
                            .transition(suppressesAnimation ? .identity : .opacity)
                            .overlay(alignment: .top) {
                                if cell.windowCount > 1 {
                                    SwitcherWindowPageDots(position: cell.windowPosition, count: cell.windowCount)
                                        .padding(.top, SwitcherGridCard.padding + 6)
                                }
                            }
                            .frame(width: SwitcherGrid.cardWidth, height: cardHeight)
                            .clipped()
                            .animation(suppressesAnimation ? nil : .easeInOut(duration: 0.20),
                                       value: window.id)
                    } else {
                        card
                            .frame(width: SwitcherGrid.cardWidth, height: cardHeight)
                    }
                }
                .id(cell.id)
                .zIndex(isSelected ? 1 : 0)
                // A closed window's card fades and scales down cleanly
                // while the rest glide into place without fighting.
                .transition(suppressesAnimation
                            ? .identity
                            : .asymmetric(insertion: .opacity,
                                          removal: .opacity.combined(with: .scale(scale: 0.88))))
                .onHover { hovering in
                    if hovering {
                        switcher.hoverSelect(index: index)
                    } else {
                        switcher.hoverSelectEnded(index: index)
                    }
                }
            }
        }
        .offset(y: -min(max(0, gridScrollOffset), maxOffset))
        .frame(maxWidth: .infinity, minHeight: viewportHeight, maxHeight: viewportHeight, alignment: .top)
        .clipped()
        .onAppear {
            gridScrollOffset = resolvedOffset(from: 0)
        }
        .onChange(of: selectedRow) { _, _ in
            let next = resolvedOffset(from: gridScrollOffset)
            guard abs(next - gridScrollOffset) > 0.5 else { return }
            if suppressesAnimation {
                gridScrollOffset = next
            } else {
                withAnimation(.spring(duration: 0.24, bounce: 0)) {
                    gridScrollOffset = next
                }
            }
        }
        .onChange(of: maxOffset) { _, _ in
            let next = resolvedOffset(from: gridScrollOffset)
            if abs(next - gridScrollOffset) > 0.5 {
                gridScrollOffset = next
            }
        }
    }

    /// The app row is its own glass container, like the system switcher.
    /// For Large icons the selected app's windows float in a second, separate
    /// panel under the row and follow the selected icon: keeping the two apart
    /// keeps the row light, and putting the thumbnails below leaves the icons
    /// near the middle of the screen, where ⌘Tab puts them.
    private var iconRowSwitcher: some View {
        VStack(spacing: SwitcherIconRowLayout.previewGap) {
            iconRow
                .padding(.horizontal, SwitcherIconRowLayout.rowHorizontalPadding)
                .frame(width: switcher.iconRowLayout.appRowSurfaceWidth,
                       height: switcher.iconRowLayout.iconAreaHeight)
                .background(
                    SwitcherGlassBackdrop(cornerRadius: SwitcherIconRowLayout.containerCornerRadius)
                )
            if !simpleMode {
                selectedAppPreviewPanel
            }
        }
        .frame(width: iconRowContentWidth, alignment: .top)
        .padding(SwitcherIconRowLayout.padding)
        .transaction { transaction in
            if suppressesAnimation || switcher.windows.isEmpty {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }

    private var iconRowPanelSize: CGSize {
        simpleMode ? switcher.iconRowLayout.simplePanelSize : switcher.iconRowLayout.panelSize
    }

    private var usesWindowRow: Bool {
        SwitcherSupport.usesWindowRow(simpleMode: simpleMode,
                                      sessionScope: switcher.sessionScope)
    }

    /// The selected app's windows, in a panel of their own under the row
    /// that slides to sit beneath the selected icon. Keeps one persistent
    /// `ScrollView` across app switches so switching apps never tears down
    /// AppKit's scroll view, while window closes smoothly fade and reflow.
    @ViewBuilder
    private var selectedAppPreviewPanel: some View {
        if selectedWindow != nil {
            let appWindows = selectedAppWindows
            let placement = selectedPreviewPlacement
            ZStack(alignment: .topLeading) {
                Group {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: SwitcherIconRowLayout.spacing) {
                                ForEach(appWindows, id: \.element.id) { index, window in
                                    SwitcherWindowPreviewTile(window: window,
                                                              preview: window.previewWindowID.flatMap { switcher.previews[$0] },
                                                              isSelected: index == switcher.selectedIndex,
                                                              instantSelection: suppressesAnimation,
                                                              onCommit: {
                                                                  switcher.select(index: index)
                                                                  switcher.commitSession()
                                                              },
                                                              onClose: {
                                                                  switcher.closeWindow(window)
                                                              })
                                        .id(window.id)
                                        .transition(suppressesAnimation
                                                    ? .identity
                                                    : .asymmetric(insertion: .opacity,
                                                                  removal: .opacity.combined(with: .scale(scale: 0.88))))
                                        .onHover { hovering in
                                            if hovering {
                                                switcher.hoverSelect(index: index)
                                            } else {
                                                switcher.hoverSelectEnded(index: index)
                                            }
                                        }
                                    }
                                }
                            .frame(height: SwitcherIconRowLayout.previewCardHeight, alignment: .center)
                        }
                        .scrollDisabled(switcher.iconRowLayout.previewFitsWithoutScrolling(cardCount: appWindows.count))
                        .frame(width: switcher.iconRowLayout.previewContentWidth,
                               height: SwitcherIconRowLayout.previewCardHeight)
                        .onAppear { revealSelection(in: proxy, animated: false) }
                        .onChange(of: selectedWindow?.id) { oldID, _ in
                            let sameApp = oldID.map { id in appWindows.contains { $0.element.id == id } } ?? false
                            revealSelection(in: proxy, animated: sameApp && !suppressesAnimation)
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                            DispatchQueue.main.async {
                                revealSelection(in: proxy, animated: false)
                            }
                        }
                    }
                }
                .overlay {
                    SwitcherHorizontalScrollDriver(
                        targetX: selectedPreviewScrollTargetX(appWindows: appWindows),
                        animated: !suppressesAnimation && lastPreviewPID == selectedWindow?.pid,
                        snapKey: AnyHashable(selectedWindow?.pid)
                    )
                    .allowsHitTesting(false)
                }
                .padding(SwitcherIconRowLayout.previewPanelPadding)
                .frame(width: switcher.iconRowLayout.previewSurfaceWidth,
                       height: SwitcherIconRowLayout.previewHeight)
                .background(
                    SwitcherGlassBackdrop(cornerRadius: SwitcherIconRowLayout.previewPanelCornerRadius,
                                          contrast: .high)
                )
                .offset(x: placement.leading)
            }
            .frame(width: placement.contentWidth,
                   height: SwitcherIconRowLayout.previewHeight,
                   alignment: .topLeading)
            // Snappy glide when sliding beneath another app or reflowing width
            // after a close; skip while searching or reappearing from empty.
            .animation((suppressesAnimation || lastPreviewPID == nil) ? nil : .snappy(duration: 0.18, extraBounce: 0),
                       value: selectedWindow?.pid)
            .onAppear {
                lastPreviewPID = selectedWindow?.pid
            }
            .onChange(of: selectedWindow?.pid) { _, newPID in
                lastPreviewPID = newPID
            }
            .onDisappear {
                lastPreviewPID = nil
            }
        }
    }

    @ViewBuilder
    private var iconRow: some View {
        ZStack {
            Group {
                if usesWindowRow {
                    windowIconRow
                } else {
                    appIconRow
                }
            }
            .opacity(switcher.windows.isEmpty ? 0 : 1)
            .allowsHitTesting(!switcher.windows.isEmpty)
            if switcher.windows.isEmpty {
                iconRowEmptyState
            }
        }
    }

    /// Nothing to list, or nothing matching the search: said inside the row,
    /// which keeps its size.
    private var iconRowEmptyState: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .opacity(switcher.searchQuery.isEmpty ? 0 : 1)
            Text(switcher.searchQuery.isEmpty ? l10n.s.switcherNoWindows : switcher.searchQuery)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(.secondary)
        .shadow(color: colorScheme == .dark ? Color.black.opacity(0.45) : Color.white.opacity(0.65),
                radius: 2.5, y: colorScheme == .dark ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var appIconRow: some View {
        let groups = appGroups
        let dividerPIDs = SwitcherSupport.windowlessAppDividerPIDs(items: switcher.windows)
        return overflowingIconRow(
            itemCount: groups.count,
            tileWidth: SwitcherIconRowLayout.appTileWidth
        ) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { position, group in
                let index = group.representativeIndex
                let window = switcher.windows[index]
                SwitcherSystemTile(window: window,
                                   isSelected: group.pid == selectedWindow?.pid,
                                   animatesSelection: !suppressesAnimation,
                                   onCommit: {
                                       switcher.select(index: index)
                                       switcher.commitSession()
                                   })
                    .overlay(alignment: .leading) {
                        // A wrapped row's first icon has no gap to its left
                        // to draw in; the divider would land outside the grid.
                        if dividerPIDs.contains(group.pid),
                           position % switcher.iconRowLayout.columns != 0 || !switcher.iconRowLayout.isWrapped {
                            Rectangle()
                                .fill(Color(nsColor: .separatorColor))
                                .frame(width: 1, height: SwitcherIconRowLayout.selectedIconSize * 0.6)
                                // Occupy the existing gap so scrolling and hit targets stay aligned.
                                .offset(x: -(SwitcherIconRowLayout.spacing + 1) / 2)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .id(group.pid)
                    .onHover { hovering in
                        if hovering {
                            switcher.hoverSelectIconRow(index: index)
                        } else {
                            switcher.hoverSelectIconRowEnded(index: index)
                        }
                    }
            }
        }
    }

    private var windowIconRow: some View {
        overflowingIconRow(
            itemCount: switcher.windows.count,
            tileWidth: SwitcherIconRowLayout.windowTileWidth
        ) {
            ForEach(Array(switcher.windows.enumerated()), id: \.element.id) { index, window in
                SwitcherIconTile(
                    window: window,
                    isSelected: index == switcher.selectedIndex,
                    animatesSelection: !suppressesAnimation,
                    onCommit: {
                        switcher.select(index: index)
                        switcher.commitSession()
                    }
                )
                .id(window.id)
                .onHover { hovering in
                    if hovering {
                        switcher.hoverSelectIconRow(index: index)
                    } else {
                        switcher.hoverSelectIconRowEnded(index: index)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func overflowingIconRow<Content: View>(itemCount: Int,
                                                   tileWidth: CGFloat,
                                                   @ViewBuilder content: () -> Content) -> some View {
        if switcher.iconRowLayout.isWrapped {
            wrappedIconRows(tileWidth: tileWidth, content: content)
        } else {
            singleIconRow(itemCount: itemCount, tileWidth: tileWidth, content: content)
        }
    }

    /// The icons wrapped at the user's column cap. Uses a GPU-offset viewport
    /// driven by a velocity-preserving spring rather than `proxy.scrollTo` so
    /// row jumps stay 120 Hz smooth on rapid navigation.
    private func wrappedIconRows<Content: View>(tileWidth: CGFloat,
                                                @ViewBuilder content: () -> Content) -> some View {
        let layout = switcher.iconRowLayout
        let columns = max(1, layout.columns)
        let rowHeight = SwitcherIconRowLayout.rowHeight
        let viewportHeight = layout.iconAreaHeight
        let contentHeight = CGFloat(max(1, layout.rows)) * rowHeight
        let maxOffset = max(0, contentHeight - viewportHeight)
        let selectedRow: Int = {
            if usesWindowRow {
                return switcher.selectedIndex / columns
            }
            let pid = selectedWindow?.pid
            let appIndex = appGroups.firstIndex { $0.pid == pid } ?? 0
            return appIndex / columns
        }()
        let rowTop = CGFloat(selectedRow) * rowHeight
        let rowBottom = rowTop + rowHeight

        func resolvedOffset(from current: CGFloat) -> CGFloat {
            var next = min(max(0, current), maxOffset)
            if rowTop < next {
                next = rowTop
            } else if rowBottom > next + viewportHeight {
                next = rowBottom - viewportHeight
            }
            return min(max(0, next), maxOffset)
        }

        let tiles = content()
        return LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(tileWidth),
                                               spacing: SwitcherIconRowLayout.spacing),
                           count: columns),
            spacing: 0
        ) {
            tiles
                .frame(height: rowHeight)
        }
        .offset(y: -min(max(0, wrappedIconScrollOffset), maxOffset))
        .frame(width: layout.appRowContentWidth, height: viewportHeight, alignment: .top)
        .clipped()
        .contentShape(Rectangle())
        .onAppear {
            wrappedIconScrollOffset = resolvedOffset(from: 0)
        }
        .onChange(of: selectedRow) { _, _ in
            let next = resolvedOffset(from: wrappedIconScrollOffset)
            guard abs(next - wrappedIconScrollOffset) > 0.5 else { return }
            if suppressesAnimation {
                wrappedIconScrollOffset = next
            } else {
                withAnimation(.spring(duration: 0.24, bounce: 0)) {
                    wrappedIconScrollOffset = next
                }
            }
        }
        .onChange(of: maxOffset) { _, _ in
            let next = resolvedOffset(from: wrappedIconScrollOffset)
            if abs(next - wrappedIconScrollOffset) > 0.5 {
                wrappedIconScrollOffset = next
            }
        }
    }

    private func singleIconRow<Content: View>(itemCount: Int,
                                              tileWidth: CGFloat,
                                              @ViewBuilder content: () -> Content) -> some View {
        let layout = switcher.iconRowLayout
        let overflow = itemCount > layout.visibleIconCount
        // Tiles are laid out at full size, then shrunk as one so every app
        // fits on the row, the way the system switcher shrinks its icons.
        let scale = max(layout.tileScale, SwitcherIconRowLayout.minimumTileScale)
        return HStack(alignment: .center, spacing: SwitcherIconRowLayout.spacing) {
            content()
        }
        .frame(height: SwitcherIconRowLayout.rowHeight, alignment: .center)
        .offset(x: overflow ? iconRowOverflowOffset(tileWidth: tileWidth) : 0)
        .animation(suppressesAnimation ? nil : .easeOut(duration: SwitcherSupport.iconRowEdgeHoverAnimationDuration),
                   value: switcher.iconRowFirstVisibleIndex)
        // A search can leave fewer tiles than the row was sized for; they
        // gather in the middle rather than against one end.
        .frame(width: layout.appRowContentWidth / scale,
               height: SwitcherIconRowLayout.rowHeight,
               alignment: overflow ? .leading : .center)
        .clipped()
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: layout.appRowContentWidth,
               height: SwitcherIconRowLayout.rowHeight * scale,
               alignment: .topLeading)
        .contentShape(Rectangle())
    }

    private func iconRowOverflowOffset(tileWidth: CGFloat) -> CGFloat {
        let first = switcher.iconRowFirstVisibleIndex
        return -CGFloat(first) * (tileWidth + SwitcherIconRowLayout.spacing)
    }

    private var selectedWindow: SwitcherItem? {
        guard switcher.windows.indices.contains(switcher.selectedIndex) else { return nil }
        return switcher.windows[switcher.selectedIndex]
    }

    /// A search can resize the strip without moving the selection, and closing
    /// a window can replace the selected item at the same index. Reveal after
    /// the viewport's actual geometry changes, allowing its native scroll view
    /// to finish resizing before the queued reveal reads the current selection.
    /// Resize corrections are unanimated. Live animated moves on macOS 26+ are
    /// driven by `SwitcherHorizontalScrollDriver`'s 120 Hz spring so AppKit's
    /// `NSClipView.animator()` never stutters or fights rapid retargeting.
    private func revealSelection(in proxy: ScrollViewProxy, animated: Bool) {
        let index = switcher.selectedIndex
        guard switcher.windows.indices.contains(index) else { return }
        let id = switcher.windows[index].id
        guard animated, !instantSelection, NSApp.activationPolicy() != .prohibited, #available(macOS 26, *) else {
            proxy.scrollTo(id, anchor: .center)
            return
        }
    }

    private func selectedPreviewScrollTargetX(appWindows: [(offset: Int, element: SwitcherItem)]) -> CGFloat {
        let localIndex = appWindows.firstIndex { $0.offset == switcher.selectedIndex } ?? 0
        let cardWidth = SwitcherIconRowLayout.previewCardWidth
        let spacing = SwitcherIconRowLayout.spacing
        let contentWidth = SwitcherIconRowLayout.naturalPreviewWidth(cardCount: appWindows.count)
        let viewportWidth = switcher.iconRowLayout.previewContentWidth
        let maxOffset = max(0, contentWidth - viewportWidth)
        let cardCenter = CGFloat(localIndex) * (cardWidth + spacing) + cardWidth / 2
        return min(max(0, cardCenter - viewportWidth / 2), maxOffset)
    }

    private var selectedAppWindows: [(offset: Int, element: SwitcherItem)] {
        guard let selectedWindow else { return [] }
        return Array(switcher.windows.enumerated()).filter { $0.element.pid == selectedWindow.pid }
    }

    private var appGroups: [SwitcherAppGroup] {
        SwitcherSupport.appGroups(items: switcher.windows, currentSpaceOnly: currentSpaceOnly)
    }

    private var iconRowContentWidth: CGFloat {
        switcher.iconRowLayout.contentWidth(simpleMode: simpleMode)
    }

    private var selectedPreviewPlacement: SwitcherIconRowPreviewPlacement {
        let groups = appGroups
        let selectedIndex = selectedWindow
            .flatMap { selected in groups.firstIndex { $0.pid == selected.pid } }
            ?? 0
        let placement = SwitcherSupport.selectedPreviewPlacement(
            appCount: groups.count,
            selectedAppIndex: selectedIndex,
            selectedWindowIndex: selectedAppWindows.firstIndex { $0.offset == switcher.selectedIndex } ?? 0,
            selectedWindowCount: selectedAppWindows.count,
            visibleIconCount: switcher.iconRowLayout.visibleIconCount,
            appRowContentWidth: switcher.iconRowLayout.appRowContentWidth,
            appRowSurfaceWidth: switcher.iconRowLayout.appRowSurfaceWidth,
            previewContentWidth: switcher.iconRowLayout.previewContentWidth,
            previewSurfaceWidth: switcher.iconRowLayout.previewSurfaceWidth,
            columns: switcher.iconRowLayout.isWrapped ? switcher.iconRowLayout.columns : nil,
            tileScale: switcher.iconRowLayout.tileScale
        )
        // A search can leave fewer icons than the row was sized for, and they
        // sit centered in it; shift the panel by the same amount so it stays
        // under the selected icon.
        let layout = switcher.iconRowLayout
        guard groups.count <= layout.visibleIconCount, !layout.isWrapped else { return placement }
        let natural = (CGFloat(groups.count) * SwitcherIconRowLayout.appTileWidth
            + CGFloat(max(0, groups.count - 1)) * SwitcherIconRowLayout.spacing) * layout.tileScale
        let shift = max(0, (layout.appRowContentWidth - natural) / 2)
        let leading = min(max(0, placement.leading + shift),
                          max(0, placement.contentWidth - layout.previewSurfaceWidth))
        return SwitcherIconRowPreviewPlacement(contentWidth: placement.contentWidth, leading: leading)
    }
}

/// The app tile of both icon layouts, drawn like the system ⌘Tab switcher:
/// a large icon, a soft gray square behind the selected one, and the app's
/// name under the selection only, kept inside the tile.
private struct SwitcherSystemTile: View {
    let window: SwitcherItem
    let isSelected: Bool
    let animatesSelection: Bool
    let onCommit: () -> Void

    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme

    private var box: CGFloat { SwitcherIconRowLayout.appTileWidth }
    /// The system square's corner follows the icon's own curve outward.
    private var cornerRadius: CGFloat { SwitcherIconRowLayout.selectionCornerRadius }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: SwitcherIconRowLayout.rowBand)
            // The square is the tile's own size. The icon's frame is larger
            // (its image carries a transparent margin), so it overhangs the
            // square instead of the square growing to the frame and spilling
            // past the tile, where the row's edge would cut it off.
            Color.clear
                .frame(width: box, height: box)
                .background(SwitcherSelectionBackdrop(isSelected: isSelected, cornerRadius: cornerRadius))
                .overlay {
                    if let icon = window.appIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: SwitcherIconRowLayout.iconSize,
                                   height: SwitcherIconRowLayout.iconSize)
                    }
                }
                .switcherIconRowHiddenAppBadge(window.isAppHidden)
            // Only the selection is named, within its own tile so the row's
            // edge never cuts it off.
            Text(isSelected ? window.appName : " ")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SwitcherIconStyle.text)
                .shadow(color: colorScheme == .dark ? Color.black.opacity(0.60) : Color.white.opacity(0.75),
                        radius: colorScheme == .dark ? 3 : 2, y: colorScheme == .dark ? 1 : 0)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: box, height: SwitcherIconRowLayout.rowBand)
        }
        .frame(width: box, height: SwitcherIconRowLayout.rowHeight)
        .contentShape(Rectangle())
        .onTapGesture(perform: onCommit)
        .animation(animatesSelection ? .easeOut(duration: 0.12) : nil, value: isSelected)
        .accessibilityLabel(window.isAppHidden ? "\(window.appName), \(l10n.s.panelHiddenItem)" : window.appName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A window in the window row (⌘` in the simple layout): the app's icon with
/// the window's own title under it, kept inside the tile, and the same gray
/// selection as the app tiles.
private struct SwitcherIconTile: View {
    let window: SwitcherItem
    let isSelected: Bool
    let animatesSelection: Bool
    let onCommit: () -> Void

    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: SwitcherIconRowLayout.iconTileSpacing) {
            ZStack(alignment: .topTrailing) {
                if let icon = window.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: SwitcherIconRowLayout.iconSize,
                               height: SwitcherIconRowLayout.iconSize)
                }
                if window.isOnHiddenSpace {
                    Image(systemName: "rectangle.stack")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 18, height: 16)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.gray))
                        .offset(x: 1, y: -1)
                } else if window.isMinimized || window.isFullscreen {
                    Circle()
                        .fill(Color.gray)
                        .frame(width: 12, height: 12)
                        .offset(x: 1, y: -1)
                }
            }
            .frame(width: SwitcherIconRowLayout.selectedIconSize,
                   height: SwitcherIconRowLayout.selectedIconSize)
            .switcherIconRowHiddenAppBadge(window.isAppHidden)
            // Like the app tiles, the selection wraps the icon alone, its
            // corner running parallel to the icon's.
            .background(SwitcherSelectionBackdrop(isSelected: isSelected,
                                                  cornerRadius: SwitcherIconRowLayout.selectionCornerRadius))
            Text(window.displayTitle)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? SwitcherIconStyle.text : SwitcherIconStyle.secondaryText)
                .shadow(color: colorScheme == .dark ? Color.black.opacity(0.55) : Color.white.opacity(0.75),
                        radius: colorScheme == .dark ? 2.5 : 2, y: colorScheme == .dark ? 1 : 0)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: SwitcherIconRowLayout.windowLabelWidth,
                       height: SwitcherIconRowLayout.iconTitleHeight)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, SwitcherIconRowLayout.iconTileVerticalPadding)
        .contentShape(Rectangle())
        .onTapGesture(perform: onCommit)
        .animation(animatesSelection ? .easeOut(duration: 0.12) : nil, value: isSelected)
        .accessibilityLabel(window.spokenLabel(noOpenWindow: l10n.s.switcherNoOpenWindow,
                                               hiddenApp: l10n.s.panelHiddenItem,
                                               otherDesktop: l10n.s.switcherOtherDesktop))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SwitcherWindowPreviewTile: View {
    let window: SwitcherItem
    let preview: CGImage?
    let isSelected: Bool
    let instantSelection: Bool
    let onCommit: () -> Void
    let onClose: () -> Void

    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(DefaultsKey.minimalWindowPreviews) private var minimalPreviews = false
    @State private var isHovering = false
    @State private var suppressNextCommit = false

    private var hasStatusBadges: Bool {
        window.isMinimized || window.isFullscreen || window.isOnHiddenSpace
    }

    private var showsCloseButton: Bool {
        !minimalPreviews && isHovering && window.windowID != nil
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if !minimalPreviews {
                    SwitcherCardBackdrop(cornerRadius: 12)
                }

                if let preview {
                    Image(decorative: preview, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(5)
                } else if window.isAppEntry, let icon = window.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: SwitcherIconRowLayout.appEntryIconSize,
                               height: SwitcherIconRowLayout.appEntryIconSize)
                        .switcherHiddenAppBadge(window.isAppHidden, size: 18)
                } else if let icon = window.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 72, height: 72)
                        .switcherHiddenAppBadge(window.isAppHidden, size: 20)
                }

                // The window's name, one line, centered along the bottom of
                // the picture; its state in the top corner. The selected icon
                // already names the app, so a window with no name of its own
                // gets no label.
                if !minimalPreviews {
                    VStack(spacing: 0) {
                        HStack {
                            if hasStatusBadges {
                                HStack(spacing: 5) {
                                    statusBadges
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        Spacer(minLength: 0)
                        if let detail = window.windowDetail(noOpenWindow: l10n.s.switcherNoOpenWindow) {
                            SwitcherWindowTitlePill(title: detail, isSelected: isSelected)
                        }
                    }
                    .padding(8)
                }

                VStack {
                    HStack {
                        Spacer()
                        closeButton
                            .padding(5)
                    }
                    Spacer()
                }
            }
            .overlay {
                SwitcherCardSelectionRim(isSelected: isSelected, minimalPreviews: minimalPreviews)
            }
            .frame(width: SwitcherIconRowLayout.previewCardWidth - 8,
                   height: SwitcherIconRowLayout.previewCardHeight - 8)
        }
        .padding(4)
        .frame(width: SwitcherIconRowLayout.previewCardWidth,
               height: SwitcherIconRowLayout.previewCardHeight)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            guard !suppressNextCommit else { return }
            onCommit()
        }
        .onHover { isHovering = $0 }
        .scaleEffect(isSelected ? 1.0 : 0.97)
        .animation(instantSelection ? nil : .spring(response: 0.25, dampingFraction: 0.8),
                   value: isSelected)
        .animation(instantSelection ? nil : .easeOut(duration: 0.12), value: showsCloseButton)
        .accessibilityLabel(window.spokenLabel(noOpenWindow: l10n.s.switcherNoOpenWindow,
                                               hiddenApp: l10n.s.panelHiddenItem,
                                               otherDesktop: l10n.s.switcherOtherDesktop))
    }

    @ViewBuilder
    private var closeButton: some View {
        if showsCloseButton {
            Button {
                suppressNextCommit = true
                onClose()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    suppressNextCommit = false
                }
            } label: {
                SwitcherCloseButtonLabel(size: 22)
            }
            .buttonStyle(.plain)
            .help(l10n.s.dockPreviewCloseWindow)
            .accessibilityLabel(l10n.s.dockPreviewCloseWindow)
        }
    }

    private var statusBadges: some View {
        HStack(spacing: 4) {
            if window.isMinimized {
                statusBadge(systemName: "minus.rectangle")
            }
            if window.isFullscreen {
                statusBadge(systemName: "arrow.up.left.and.arrow.down.right")
            }
            if window.isOnHiddenSpace {
                statusBadge(systemName: "rectangle.stack")
            }
        }
    }

    private func statusBadge(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.9))
            .frame(width: 20, height: 18)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black.opacity(0.46))
            )
            .accessibilityHidden(true)
    }
}

private struct WindowCard: View, Equatable {
    let window: SwitcherItem
    let preview: CGImage?
    let isSelected: Bool
    let animatesSelection: Bool
    let onCommit: () -> Void
    let onClose: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.window.id == rhs.window.id
            && lhs.window.displayTitle == rhs.window.displayTitle
            && lhs.window.isMinimized == rhs.window.isMinimized
            && lhs.window.isFullscreen == rhs.window.isFullscreen
            && lhs.window.isOnHiddenSpace == rhs.window.isOnHiddenSpace
            && lhs.window.isAppHidden == rhs.window.isAppHidden
            && lhs.window.isAppEntry == rhs.window.isAppEntry
            && lhs.preview === rhs.preview
            && lhs.isSelected == rhs.isSelected
            && lhs.animatesSelection == rhs.animatesSelection
    }

    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(DefaultsKey.minimalWindowPreviews) private var minimalPreviews = false
    @State private var isHovering = false
    @State private var suppressNextCommit = false

    private var showsCloseButton: Bool {
        !minimalPreviews && isHovering && window.windowID != nil
    }

    private var hasStatusBadges: Bool {
        window.isMinimized || window.isFullscreen || window.isOnHiddenSpace
    }

    /// Without a thumbnail the app icon already fills the card, so the small
    /// corner badge would only repeat it.
    private var showsAppBadge: Bool {
        preview != nil
    }


    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if !minimalPreviews {
                    SwitcherCardBackdrop(cornerRadius: 12)
                }

                if let preview {
                    Image(decorative: preview, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(5)
                } else if window.isAppEntry {
                    appEntryMark
                } else if let icon = window.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: SwitcherGridCard.fallbackIconSize,
                               height: SwitcherGridCard.fallbackIconSize)
                        .switcherHiddenAppBadge(window.isAppHidden, size: 22 * PreviewSizing.switcherScale)
                }

                // The name, one line, centered along the bottom of the picture,
                // led by the app's icon so the app needs no second line. The
                // window's state sits in the top corner, away from the name.
                if !minimalPreviews {
                    VStack(spacing: 0) {
                        HStack {
                            if hasStatusBadges {
                                HStack(spacing: 5) {
                                    statusBadges
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        Spacer(minLength: 0)
                        SwitcherWindowTitlePill(title: window.displayTitle,
                                                icon: showsAppBadge ? window.appIcon : nil,
                                                isSelected: isSelected,
                                                maxTitleWidth: SwitcherGridCard.titleWidth - 40,
                                                scrolls: isHovering)
                    }
                    .padding(8)
                }

                VStack {
                    HStack {
                        Spacer()
                        closeButton
                            .padding(6)
                    }
                    Spacer()
                }
            }
            .overlay {
                SwitcherCardSelectionRim(isSelected: isSelected, minimalPreviews: minimalPreviews)
            }
            .frame(width: SwitcherGridCard.thumbnailWidth,
                   height: SwitcherGridCard.thumbnailHeight)
        }
        .padding(SwitcherGridCard.padding)
        .frame(width: SwitcherGridCard.width, height: SwitcherGridCard.height)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            guard !suppressNextCommit else { return }
            onCommit()
        }
        .onHover { isHovering = $0 }
        .scaleEffect(isSelected ? 1.0 : 0.97)
        .animation(animatesSelection ? .spring(response: 0.25, dampingFraction: 0.8) : nil,
                   value: isSelected)
        .accessibilityLabel(window.spokenLabel(noOpenWindow: l10n.s.switcherNoOpenWindow,
                                               hiddenApp: l10n.s.panelHiddenItem,
                                               otherDesktop: l10n.s.switcherOtherDesktop))
    }

    /// An app with no window has nothing to take a thumbnail of. Saying so
    /// under a larger icon is what separates this card from a capture that did
    /// not arrive, which is exactly what a lone icon in an empty well reads as.
    private var appEntryMark: some View {
        VStack(spacing: 9) {
            if let icon = window.appIcon {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 84 * PreviewSizing.switcherScale, height: 84 * PreviewSizing.switcherScale)
                    .switcherHiddenAppBadge(window.isAppHidden, size: 22 * PreviewSizing.switcherScale)
            }
            Text(l10n.s.switcherNoOpenWindow)
                .font(.system(size: 11 * PreviewSizing.switcherScale, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var statusBadges: some View {
        if window.isMinimized {
            statusBadge(systemName: "minus.rectangle")
        }
        if window.isFullscreen {
            statusBadge(systemName: "arrow.up.left.and.arrow.down.right")
        }
        if window.isOnHiddenSpace {
            statusBadge(systemName: "rectangle.stack")
        }
    }

    private func statusBadge(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.9))
            .frame(width: 22, height: 20)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black.opacity(0.46))
            )
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var closeButton: some View {
        // Mount the glass close button only while hovered so 20+ cards don't
        // each hold a live `.glassEffect` backdrop pass during scrolling.
        if showsCloseButton {
            Button {
                suppressNextCommit = true
                onClose()
                DispatchQueue.main.async {
                    suppressNextCommit = false
                }
            } label: {
                SwitcherCloseButtonLabel(size: 24)
            }
            .buttonStyle(.plain)
            .transition(.opacity)
            .help(l10n.s.dockPreviewCloseWindow)
            .accessibilityLabel(l10n.s.dockPreviewCloseWindow)
        }
    }
}

/// Critically-damped 120 Hz `CADisplayLink` spring driver for the Large Icons
/// horizontal preview `NSScrollView`. Preserves velocity across rapid `⌘\`` /
/// arrow / scroll-wheel presses instead of relying on AppKit's non-retargeting
/// `NSClipView.animator()` from SwiftUI `ScrollViewProxy.scrollTo`.
private struct SwitcherHorizontalScrollDriver: NSViewRepresentable {
    let targetX: CGFloat
    let animated: Bool
    let snapKey: AnyHashable

    final class ProbeView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    final class Coordinator: NSObject {
        weak var probeView: NSView?
        weak var scrollView: NSScrollView?
        var displayLink: CADisplayLink?
        var lastTimestamp: CFTimeInterval = 0
        var position: CGFloat = 0
        var velocity: CGFloat = 0
        var target: CGFloat = 0
        var lastSnapKey: AnyHashable?
        var initialized = false

        deinit { stop() }

        func update(targetX: CGFloat, animated: Bool, snapKey: AnyHashable) {
            let scroll = resolveScrollView()
            let snapped = !initialized || lastSnapKey != snapKey || !animated
            lastSnapKey = snapKey
            initialized = true
            target = targetX

            guard let scroll else {
                position = targetX
                velocity = 0
                stop()
                return
            }

            if snapped {
                stop()
                position = targetX
                velocity = 0
                apply(position, to: scroll)
                return
            }

            if displayLink == nil {
                position = scroll.contentView.bounds.origin.x
            }
            guard abs(target - position) > 0.25 || abs(velocity) > 1 else {
                stop()
                apply(target, to: scroll)
                return
            }
            start(on: scroll)
        }

        private func resolveScrollView() -> NSScrollView? {
            if let scrollView, scrollView.window != nil { return scrollView }
            guard let probe = probeView else { return nil }
            var ancestor: NSView? = probe.superview
            while let current = ancestor {
                if let found = findPreviewScrollView(in: current) {
                    scrollView = found
                    return found
                }
                ancestor = current.superview
            }
            return nil
        }

        private func findPreviewScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView,
               abs(scroll.bounds.height - SwitcherIconRowLayout.previewCardHeight) < 12 {
                return scroll
            }
            for subview in view.subviews {
                if let found = findPreviewScrollView(in: subview) { return found }
            }
            return nil
        }

        private func start(on scroll: NSScrollView) {
            guard displayLink == nil else { return }
            lastTimestamp = 0
            let link = scroll.displayLink(target: self, selector: #selector(step(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func stop() {
            displayLink?.invalidate()
            displayLink = nil
            lastTimestamp = 0
        }

        @objc private func step(_ link: CADisplayLink) {
            guard let scroll = scrollView, scroll.window != nil else {
                stop()
                return
            }
            let now = link.timestamp
            let dt: CGFloat = lastTimestamp == 0 ? (1.0 / 120.0) : CGFloat(min(max(now - lastTimestamp, 1.0 / 240.0), 1.0 / 20.0))
            lastTimestamp = now

            // Analytical critically-damped spring: zero overshoot, stable at
            // any frame rate, smooth velocity preservation on rapid retargeting.
            let omega: CGFloat = 24.0
            let expTerm = exp(-omega * dt)
            let delta = position - target
            let nextDelta = (delta + (velocity + omega * delta) * dt) * expTerm
            let nextVelocity = (velocity - omega * (velocity + omega * delta) * dt) * expTerm
            position = target + nextDelta
            velocity = nextVelocity

            if abs(target - position) < 0.25 && abs(velocity) < 1 {
                position = target
                velocity = 0
                apply(position, to: scroll)
                stop()
                return
            }
            apply(position, to: scroll)
        }

        private func apply(_ x: CGFloat, to scroll: NSScrollView) {
            let docWidth = scroll.documentView?.bounds.width ?? 0
            let clipWidth = scroll.contentView.bounds.width
            let clampedX = min(max(0, x), max(0, docWidth - clipWidth))
            let origin = CGPoint(x: clampedX, y: scroll.contentView.bounds.origin.y)
            guard abs(scroll.contentView.bounds.origin.x - clampedX) > 0.05 else { return }
            scroll.contentView.setBoundsOrigin(origin)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        context.coordinator.probeView = view
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        context.coordinator.probeView = view
        let coordinator = context.coordinator
        if view.window != nil {
            coordinator.update(targetX: targetX, animated: animated, snapKey: snapKey)
        } else {
            let targetX = targetX
            let animated = animated
            let snapKey = snapKey
            DispatchQueue.main.async {
                coordinator.update(targetX: targetX, animated: animated, snapKey: snapKey)
            }
        }
    }

    static func dismantleNSView(_ nsView: ProbeView, coordinator: Coordinator) {
        coordinator.stop()
    }
}

/// Lays out switcher cards in rows of `columns`, centered in the width it is
/// given. Unlike a lazy grid it places every card itself, so when the grid
/// reflows (a window closed, a column dropped) each card animates from its old
/// place to its new one under the change's animation.
struct SwitcherCardGridLayout: Layout {
    var columns: Int
    var cardSize: CGSize
    var spacing: CGFloat

    private var columnCount: Int { max(1, columns) }

    private func gridSize(count: Int) -> CGSize {
        let rows = (count + columnCount - 1) / columnCount
        let width = CGFloat(columnCount) * cardSize.width + CGFloat(columnCount - 1) * spacing
        let height = CGFloat(rows) * cardSize.height + CGFloat(max(rows - 1, 0)) * spacing
        return CGSize(width: width, height: max(height, 0))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = gridSize(count: subviews.count)
        return CGSize(width: max(proposal.width ?? size.width, size.width), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = gridSize(count: subviews.count)
        let originX = bounds.minX + max(0, (bounds.width - size.width) / 2)
        for (index, subview) in subviews.enumerated() {
            let row = index / columnCount
            let column = index % columnCount
            subview.place(at: CGPoint(x: originX + CGFloat(column) * (cardSize.width + spacing),
                                      y: bounds.minY + CGFloat(row) * (cardSize.height + spacing)),
                          anchor: .topLeading,
                          proposal: ProposedViewSize(cardSize))
        }
    }
}
