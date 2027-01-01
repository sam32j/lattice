// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

/// The icon of a page, a tool or a setting, in two layers of glass: a dark one
/// behind, and a frosted light pane in front of it with the icon's mark. Drawn in
/// code from the symbol name the thing has everywhere; a name without a drawing
/// shows as the plain symbol, in the same ink.
///
/// A name that is another state of the same thing (`mic` and `mic.slash`) moves
/// there, see `GlassIconPair`. Transport, arrows, levels and passing notices stay
/// plain symbols, see `LatticeSymbol`.
struct GlassIcon: View {
    /// The tools SF Symbols has no symbol for.
    static let appManager = "lattice.app.manager"
    static let videoDownloader = "lattice.video.downloader"
    static let media = "lattice.media"
    static let cleaner = "lattice.cleaner"

    /// In the header of the island and the floating window.
    static let headerSize: CGFloat = 18

    let symbol: String
    var size: CGFloat = 20
    var selected = false
    /// In place of the graphite, where a colour says something.
    var tint: Color? = nil
    /// On a control, whose icon is its state: a change is seen even where the
    /// host holds its animations, and fades where another thing is drawn.
    var isControl = false
    /// Goes up with each press of a control that has no state to show for it.
    var presses = 0
    /// On a row the system fills with colour the icon is white.
    @Environment(\.backgroundProminence) private var prominence
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Goes up by one each time the icon is picked; see `GlassIconMotion`.
    @State private var turns: CGFloat = 0
    /// The last tint, for as long as it takes to fade.
    @State private var lastTint: Color?

    var body: some View {
        ZStack {
            if isControl {
                icon.id(GlassIconForm(symbol)?.name ?? symbol).transition(.opacity)
            } else {
                icon
            }
        }
        .frame(width: size, height: size)
        .animation(isControl && !reduceMotion ? .smooth(duration: 0.3) : nil, value: GlassIconForm(symbol)?.name ?? symbol)
        .transaction { if isControl, !reduceMotion { $0.disablesAnimations = false } }
        .onChange(of: selected) { _, selected in
            // A control's icon with two states has moved to the other already.
            if selected, !(isControl && GlassIconForm(symbol)?.pair != nil) { move() }
        }
        .onChange(of: presses) { move() }
        .onChange(of: tint, initial: true) { if let tint { lastTint = tint } }
    }

    @ViewBuilder private var icon: some View {
        let filled = selected && prominence == .increased
        let shown = filled ? .white : tint
        if let form = GlassIconForm(symbol) {
            GlassIconCanvas(form: form, size: size, tint: shown ?? lastTint, progress: form.progress,
                            tinted: shown == nil ? 0 : 1, emphasis: selected ? 1 : 0, turns: turns)
                .animation(reduceMotion || filled ? nil : .smooth(duration: 0.35), value: selected)
                .animation(reduceMotion || filled ? nil : .smooth(duration: 0.35), value: tint == nil)
                .animation(reduceMotion ? nil : GlassIconMotion.change, value: form.progress)
                // Room around the grid for a layer on the move, in whole points
                // so the drawing stays on the pixels.
                .padding(-(size / 6).rounded(.up))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            LatticeSymbol(symbol)
                .font(.system(size: size * 0.68, weight: isControl ? .semibold : .regular))
                .foregroundStyle(shown ?? (selected ? GlassIconInk.strong : GlassIconInk.symbol))
                .frame(width: size, height: size)
        }
    }

    private func move() {
        guard !reduceMotion else { return }
        withAnimation(.linear(duration: GlassIconMotion.duration)) { turns += 1 }
    }
}

enum GlassIconInk {
    /// Graphite, for symbols beside the drawn icons.
    static let symbol = Color(nsColor: NSColor(name: nil) { ink(dark: isDark($0), emphasis: 0) })
    /// The same ink at full strength, for what is picked.
    static let strong = Color(nsColor: NSColor(name: nil) { ink(dark: isDark($0), emphasis: 1) })

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private static func ink(dark: Bool, emphasis: CGFloat) -> NSColor {
        let (soft, strong): ([CGFloat], [CGFloat]) = dark ? ([0.80, 0.797, 0.79], [1, 0.995, 0.985])
                                                          : ([0.335, 0.332, 0.325], [0.145, 0.142, 0.137])
        let mixed = zip(soft, strong).map { $0 + ($1 - $0) * min(1, max(0, emphasis)) }
        return NSColor(srgbRed: mixed[0], green: mixed[1], blue: mixed[2], alpha: 1)
    }

    static func graphite(dark: Bool, emphasis: CGFloat) -> Color { Color(nsColor: ink(dark: dark, emphasis: emphasis)) }

    static let card = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance)
            ? NSColor(srgbRed: 1, green: 0.94, blue: 0.86, alpha: 0.06)
            : NSColor(srgbRed: 0.42, green: 0.34, blue: 0.22, alpha: 0.065)
    })
}

/// The icon of a row or a card on a Settings page.
struct SettingsRowSymbol: View {
    static let width: CGFloat = 20
    let symbol: String

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        GlassIcon(symbol: symbol, size: Self.width)
            .frame(height: 26)
    }
}

extension ShapeStyle where Self == Color {
    /// The fill of a card on a Settings page: a warm grey, barely there.
    static var settingsCard: Color { GlassIconInk.card }
    /// A picked choice on a Settings page: ink where the system would use its
    /// accent colour, which is left to its own controls.
    static var settingsPicked: Color { GlassIconInk.strong }
}

/// The one movement of an icon being picked: its layers part, the pane rising
/// a little as the glass behind slides out, light crosses them, and they come
/// to rest. One curve from start to end, still at both, so nothing jerks.
struct GlassIconMotion {
    static let duration = 0.62
    /// From one state of an icon to the other.
    static let change = Animation.timingCurve(0.4, 0, 0.15, 1, duration: changeDuration)
    static let changeDuration = 0.45
    /// From 0 to 1 and back, how far the layers are apart.
    let parting: CGFloat
    /// Where the light is, from 0 before the icon to 1 past it.
    let light: CGFloat

    init(turns: CGFloat) {
        let time = turns - turns.rounded(.down)
        // Out in the first third, and home in the rest.
        let wave = sin(.pi * (1 - pow(1 - time, 1.6)))
        parting = wave * wave
        light = time * time * (3 - 2 * time)
    }
}

struct GlassIconCanvas: View, Animatable {
    @Environment(\.colorScheme) private var scheme
    let form: GlassIconForm
    let size: CGFloat
    let tint: Color?
    /// Between the two states of the icon.
    var progress: CGFloat = 0
    /// From graphite at 0 to the tint at 1.
    var tinted: CGFloat = 0
    /// From 0 to 1 as its page opens: darker glass behind a clearer pane.
    var emphasis: CGFloat
    var turns: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(progress, tinted), AnimatablePair(emphasis, turns)) }
        set {
            (progress, tinted) = (newValue.first.first, newValue.first.second)
            (emphasis, turns) = (newValue.second.first, newValue.second.second)
        }
    }

    /// The layers where they are at this moment. Every edge, gap and shadow is
    /// taken from these, so the two always meet cleanly.
    private struct Layers {
        let back, pane, mark, lines, front: Path
        let lean: CGSize
        let motion: GlassIconMotion
        let scale: CGFloat
        let ring: CGFloat
        /// Room for the finer lines of a big icon.
        var large: Bool { scale > 1.6 }

        init(_ drawing: GlassIconDrawing, motion: GlassIconMotion, scale: CGFloat) {
            func grown(_ path: Path, by amount: CGFloat, moved: CGSize = .zero) -> CGAffineTransform {
                let centre = CGPoint(x: path.boundingRect.midX, y: path.boundingRect.midY)
                return CGAffineTransform(translationX: centre.x + moved.width, y: centre.y + moved.height)
                    .scaledBy(x: 1 + amount, y: 1 + amount)
                    .translatedBy(x: -centre.x, y: -centre.y)
            }
            let parting = motion.parting
            if let lean = drawing.lean {
                back = drawing.back.applying(grown(drawing.back, by: 0, moved: CGSize(
                    width: lean.width * 1.5 * parting, height: lean.height * 1.5 * parting)))
                let rise = grown(drawing.pane, by: 0.03 * parting, moved: CGSize(
                    width: lean.width * -0.6 * parting, height: lean.height * -0.6 * parting))
                pane = drawing.pane.applying(rise)
                mark = drawing.mark.applying(rise)
                lines = drawing.lines.applying(rise)
                front = drawing.front.applying(rise)
            } else {
                back = drawing.back.applying(grown(drawing.back, by: 0.08 * parting))
                // A pane by itself comes forward; over a layer that grows it gives way.
                let rise = grown(drawing.pane, by: (drawing.back.isEmpty ? 0.06 : -0.04) * parting)
                pane = drawing.pane.applying(rise)
                mark = drawing.mark.applying(rise)
                lines = drawing.lines.applying(rise)
                front = drawing.front.applying(rise)
            }
            self.lean = drawing.lean ?? CGSize(width: 0, height: -1)
            self.motion = motion
            self.scale = scale
            ring = drawing.ring
        }
    }

    var body: some View {
        let dark = scheme == .dark
        Canvas { context, canvas in
            let scale = size / GlassIconDrawing.grid
            context.translateBy(x: (canvas.width - size) / 2, y: (canvas.height - size) / 2)
            context.scaleBy(x: scale, y: scale)
            let layers = Layers(form.drawing(at: progress), motion: GlassIconMotion(turns: turns), scale: scale)
            guard let tint, tinted > 0 else { return draw(layers, in: context, tint: nil, dark: dark) }
            guard tinted < 1 else { return draw(layers, in: context, tint: tint, dark: dark) }
            // The two add up to one icon all the way, with no dip between.
            context.drawLayer { both in
                both.opacity = 1 - tinted
                both.drawLayer { draw(layers, in: $0, tint: nil, dark: dark) }
                both.opacity = tinted
                both.blendMode = .plusLighter
                both.drawLayer { draw(layers, in: $0, tint: tint, dark: dark) }
            }
        }
    }

    private func draw(_ layers: Layers, in context: GraphicsContext, tint: Color?, dark: Bool) {
        let ink = tint ?? GlassIconInk.graphite(dark: dark, emphasis: emphasis)
        func icon(_ context: GraphicsContext) {
            drawBack(layers, in: context, tint: tint, ink: ink, dark: dark)
            drawPane(layers, in: context, tint: tint, ink: ink, dark: dark)
            drawMark(layers, in: context, tint: tint, dark: dark)
        }
        guard !layers.front.isEmpty else { return icon(context) }
        context.drawLayer { layer in
            icon(layer)
            layer.blendMode = .destinationOut
            layer.fill(layers.front, with: .color(.black))
            layer.stroke(layers.front, with: .color(.black), style: StrokeStyle(lineWidth: 3 * layers.ring, lineJoin: .round))
        }
        context.fill(layers.front, with: .color(tint ?? GlassIconInk.strong))
    }

    /// Whether the pane is light with a dark mark on it, as on every dark
    /// surface, or, with white, on one filled with colour. Black ink is for a
    /// surface too light for that.
    private func lightGlass(_ tint: Color?, dark: Bool) -> Bool {
        tint == .white || (dark && tint != .black)
    }

    /// Deepest at its far edge, thinning out toward the pane that lies over it.
    private func drawBack(_ layers: Layers, in context: GraphicsContext, tint: Color?, ink: Color, dark: Bool) {
        guard !layers.back.isEmpty else { return }
        let bounds = layers.back.boundingRect, lean = layers.lean, parting = layers.motion.parting
        let deep = !dark ? 0.92 : tint != nil ? 0.72 : 0.62 + 0.1 * emphasis
        let thin = !dark ? 0.5 : tint != nil ? 0.42 : 0.34 + 0.08 * emphasis
        context.drawLayer { layer in
            layer.fill(layers.back, with: .linearGradient(
                Gradient(colors: [ink.opacity(deep), ink.opacity(thin)]),
                startPoint: CGPoint(x: bounds.midX + lean.width * bounds.width * 0.6, y: bounds.midY + lean.height * bounds.height * 0.5),
                endPoint: CGPoint(x: bounds.midX - lean.width * bounds.width * 0.6, y: bounds.midY - lean.height * bounds.height * 0.5)))
            layer.drawLayer { surface in
                surface.clip(to: layers.back)
                surface.stroke(layers.back, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.55), .white.opacity(0)]),
                    startPoint: CGPoint(x: bounds.midX, y: bounds.minY),
                    endPoint: CGPoint(x: bounds.midX, y: bounds.maxY)), lineWidth: layers.large ? 0.5 : 0.8)
                drawLight(layers, in: surface, strength: dark ? 0.5 : 0.4)
                // The shadow the pane throws on it, softer the higher it is.
                surface.addFilter(.blur(radius: (1 + 0.7 * parting) * layers.scale))
                surface.translateBy(x: lean.width * (1.1 + 0.6 * parting), y: lean.height * (1.1 + 0.6 * parting))
                surface.fill(layers.pane, with: .color(.black.opacity(dark ? 0.5 : 0.35)))
            }
            // A hairline of nothing around the pane keeps the layers apart
            // where there is no room for a shadow to do it.
            layer.blendMode = .destinationOut
            layer.fill(layers.pane, with: .color(.black))
            if !layers.large { layer.stroke(layers.pane, with: .color(.black), lineWidth: 1.4) }
        }
    }

    /// White light at the top, thicker glass toward the bottom, and what is
    /// behind it blurred through.
    private func drawPane(_ layers: Layers, in context: GraphicsContext, tint: Color?, ink: Color, dark: Bool) {
        let bounds = layers.pane.boundingRect
        // With no darker layer behind it, a pane on a white page carries the ink itself.
        let alone = layers.back.isEmpty
        func down(_ stops: Gradient.Stop...) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: bounds.midX, y: bounds.minY),
                            endPoint: CGPoint(x: bounds.midX, y: bounds.maxY))
        }
        context.drawLayer { layer in
            layer.clip(to: layers.pane)
            if let tint, lightGlass(tint, dark: dark) {
                layer.fill(layers.pane, with: down(.init(color: tint.opacity(0.98), location: 0), .init(color: tint.opacity(0.8), location: 1)))
                layer.fill(layers.pane, with: down(.init(color: .white.opacity(0.28), location: 0), .init(color: .white.opacity(0.04), location: 1)))
            } else if tint != nil {
                layer.fill(layers.pane, with: down(.init(color: ink.opacity(alone ? 0.78 : 0.4), location: 0),
                                                   .init(color: ink.opacity(alone ? 0.96 : 0.24), location: 1)))
            } else if dark {
                layer.fill(layers.pane, with: down(.init(color: .white.opacity(0.96 + 0.04 * emphasis), location: 0),
                                                   .init(color: .white.opacity(0.72 + 0.14 * emphasis), location: 1)))
            } else {
                layer.fill(layers.pane, with: down(.init(color: .white, location: 0), .init(color: .white.opacity(0.8), location: 1)))
                layer.fill(layers.pane, with: down(.init(color: GlassIconInk.symbol.opacity(alone ? 0.5 : 0.18), location: 0),
                                                   .init(color: GlassIconInk.symbol.opacity((alone ? 0.8 : 0.48) + 0.08 * emphasis), location: 1)))
            }
            layer.drawLayer { through in
                through.addFilter(.blur(radius: (layers.large ? 1.3 : 1.5) * layers.scale))
                through.opacity = layers.large ? 0.45 : 0.3
                through.fill(layers.back, with: .color(tint ?? Color(white: dark ? 0.25 : 0.33)))
            }
            drawLight(layers, in: layer, strength: 0.8)
            layer.stroke(layers.pane, with: down(.init(color: .white, location: 0), .init(color: .white.opacity(0.08), location: 0.6),
                                                 .init(color: .white.opacity(0.45), location: 1)), lineWidth: layers.large ? 0.55 : 0.9)
        }
        // On a white page the pane needs an edge to hold its shape.
        if !dark, tint == nil {
            context.stroke(layers.pane, with: down(.init(color: ink.opacity(0.34), location: 0), .init(color: ink.opacity(0.6), location: 1)),
                           lineWidth: layers.large ? 0.3 : 0.45)
        }
    }

    /// Dark on the pane, whose glass is light; what reaches past it is in the
    /// ink that shows on the page.
    private func drawMark(_ layers: Layers, in context: GraphicsContext, tint: Color?, dark: Bool) {
        func draw(_ context: GraphicsContext, _ colour: Color) {
            context.fill(layers.mark, with: .color(colour))
            context.stroke(layers.lines, with: .color(colour),
                           style: StrokeStyle(lineWidth: layers.large ? 1.4 : 1.7, lineCap: .round, lineJoin: .round))
        }
        draw(context, tint ?? GlassIconInk.strong)
        if lightGlass(tint, dark: dark) {
            var onPane = context
            onPane.clip(to: layers.pane)
            draw(onPane, Color(white: 0.1))
        }
    }

    /// A soft band of light on its way across, from the upper left.
    private func drawLight(_ layers: Layers, in context: GraphicsContext, strength: Double) {
        let parting = layers.motion.parting
        guard parting > 0.001 else { return }
        let grid = GlassIconDrawing.grid, at = -0.35 * grid + layers.motion.light * 1.7 * grid, reach = 0.3 * grid
        context.fill(Path(CGRect(x: -grid, y: -grid, width: 3 * grid, height: 3 * grid)), with: .linearGradient(
            Gradient(colors: [.white.opacity(0), .white.opacity(strength * parting), .white.opacity(0)]),
            startPoint: CGPoint(x: at - reach, y: at - reach * 0.6), endPoint: CGPoint(x: at + reach, y: at + reach * 0.6)))
    }
}
