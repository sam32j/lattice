// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The fan page of the island and the floating Hub: a tile for each fan, and
/// one card with the mode and what belongs to it. The curve is edited in
/// Settings, where there is room for it.
struct FanControlPage: View {
    private static let tileHeight: CGFloat = 78
    private static let spacing: CGFloat = 8
    private static let cardInset: CGFloat = 12
    private static let rowSpacing: CGFloat = 12
    private static let modeHeight: CGFloat = 30
    private static let rowHeight: CGFloat = 28
    private static let curveHeight: CGFloat = 52

    let fitsIsland: Bool
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var monitor = SystemMonitor.shared
    @ObservedObject private var service = FanControlService.shared
    @AppStorage(DefaultsKey.fanControlMode) private var modeRaw = FanControlMode.system.rawValue
    @AppStorage(DefaultsKey.fanControlCoolingLevel) private var savedLevel: Int?
    @AppStorage(DefaultsKey.fanControlCurves) private var curvesRaw = ""
    @State private var draft: Double?

    private var strings: FanControlFeatureStrings { FeatureStrings.fanControl(l10n.language) }

    /// The room the page takes, which the island is sized from.
    static func height(fanCount: Int, state: FanControlCardState) -> CGFloat {
        let tileRows = CGFloat((max(1, fanCount) + 1) / 2)
        let tiles = tileRows * tileHeight + (tileRows - 1) * spacing
        let rows = cardRows(state)
        guard !rows.isEmpty else { return tiles }
        return tiles + spacing + cardInset * 2 + rows.reduce(0, +) + CGFloat(rows.count - 1) * rowSpacing
    }

    private static func cardRows(_ state: FanControlCardState) -> [CGFloat] {
        var rows: [CGFloat] = []
        if state.canConfigure {
            rows.append(modeHeight)
            if state.mode == .manual { rows.append(rowHeight) }
            if state.mode == .curve { rows.append(curveHeight) }
        }
        if hasNextStep(state) { rows.append(rowHeight) }
        return rows
    }

    private static func hasNextStep(_ state: FanControlCardState) -> Bool {
        state.notice != nil || state.action != nil
    }

    var body: some View {
        // The saved choice is read through the state; these redraw on a change.
        _ = (modeRaw, savedLevel, curvesRaw)
        let state = FanControlModel.state
        let speeds = monitor.snapshot.fanSpeeds
        return VStack(spacing: Self.spacing) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.spacing),
                                     count: speeds.count > 1 ? 2 : 1), spacing: Self.spacing) {
                ForEach(0..<max(1, speeds.count), id: \.self) { index in
                    fanTile(index, rpm: speeds.indices.contains(index) ? speeds[index] : nil,
                            count: speeds.count, limits: state.snapshot.fans.first { $0.index == index })
                }
            }
            if !Self.cardRows(state).isEmpty { card(state) }
        }
        .fanControlLive()
        .onChange(of: Self.height(fanCount: speeds.count, state: state)) { _, _ in
            if fitsIsland { NotchService.shared.refreshPresentation() }
        }
    }

    // MARK: - Fans

    private func fanTile(_ index: Int, rpm: Double?, count: Int, limits: FanControlFanReading?) -> some View {
        let share = rpm.flatMap { rpm in limits.map { $0.maximumRPM > 0 ? min(1, rpm / $0.maximumRPM) : 0 } }
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: share ?? 0)
                    .stroke(Color.primary.opacity(0.9), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity((share ?? 0) > 0.002 ? 1 : 0)
                    .animation(.smooth(duration: 0.5), value: share)
                Image(systemName: "fanblades.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(count > 1 ? String(format: strings.fanNameFormat, index + 1) : strings.fanSpeed)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(rpm.map { String(format: strings.rpmFormat, Int($0.rounded())) } ?? "—")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.8)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: Self.tileHeight)
        .modifier(NotchHubTileSurface(enabled: fitsIsland, cornerRadius: 24, interactive: false))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Control

    private func card(_ state: FanControlCardState) -> some View {
        VStack(spacing: Self.rowSpacing) {
            if state.canConfigure {
                FanControlModePicker(mode: state.mode, strings: strings, height: Self.modeHeight)
                    .disabled(state.isBusy)
                if state.mode == .manual { levelRow(state) }
                if state.mode == .curve { curveRow(state) }
            }
            if Self.hasNextStep(state) { nextStep(state) }
        }
        .padding(Self.cardInset)
        .frame(maxWidth: .infinity)
        .modifier(NotchHubTileSurface(enabled: fitsIsland, cornerRadius: 24, interactive: false))
    }

    private func levelRow(_ state: FanControlCardState) -> some View {
        let shown = draft ?? Double(state.level)
        return HStack(spacing: 12) {
            Text(strings.fanSpeed)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .fixedSize()
            DeviceControlsSlider(
                title: strings.fanSpeed,
                value: Binding(get: { shown }, set: { draft = $0 }),
                range: Double(FanControlPolicy.minimumCoolingLevel)...Double(FanControlPolicy.maximumCoolingLevel),
                step: Double(FanControlPolicy.coolingLevelStep),
                onEditingChanged: { editing in
                    // Set on release, so a drag asks the fans for one change.
                    guard !editing, let draft else { return }
                    self.draft = nil
                    FanControlModel.setLevel(Int(draft.rounded()))
                })
            Text("\(Int(shown.rounded()))%")
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
        }
        .disabled(state.isBusy)
        .padding(.horizontal, 6)
        .frame(height: Self.rowHeight)
    }

    private func curveRow(_ state: FanControlCardState) -> some View {
        HStack(spacing: 14) {
            FanControlCurvePreview(curves: state.curves, temperatures: state.snapshot.temperatures ?? [])
                .frame(maxWidth: .infinity)
            if let curve = state.curves.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(FanControlCurveEditor.sourceName(curve.sensor, strings))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(state.snapshot.temperatures?.first { $0.source == curve.sensor }
                        .map { MetricFormat.temperature($0.celsius) } ?? "—")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .fixedSize()
            }
            NotchIconButton(symbol: "slider.horizontal.3",
                            title: FeatureStrings.hubCustomization(l10n.language).openSettings) {
                SettingsRouter.shared.request(AppFeature.fanControl.settingsDestination)
                (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
            }
        }
        .padding(.horizontal, 6)
        .frame(height: Self.curveHeight)
    }

    /// What needs attention, and the one button that deals with it.
    private func nextStep(_ state: FanControlCardState) -> some View {
        HStack(spacing: 12) {
            if let notice = state.notice {
                Text(FanControlModel.text(notice, strings))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .help(FanControlModel.text(notice, strings))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let action = state.action {
                Button { FanControlModel.perform(action) } label: {
                    Text(FanControlModel.title(action, mode: state.mode, strings))
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: state.notice == nil ? .infinity : nil)
                        .frame(height: Self.rowHeight)
                        .background(Color.primary.opacity(0.14), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: state.notice != nil, vertical: false)
            }
        }
        .padding(.leading, state.notice == nil ? 0 : 6)
        .frame(height: Self.rowHeight)
    }
}

/// System, Manual and Curve in one track, the chosen one raised.
private struct FanControlModePicker: View {
    let mode: FanControlMode
    let strings: FanControlFeatureStrings
    let height: CGFloat
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach([FanControlMode.system, .manual, .curve], id: \.self) { choice in
                let selected = choice == mode
                Button { if !selected { FanControlModel.choose(choice) } } label: {
                    Text(FanControlModel.title(choice, strings))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if selected {
                                Capsule().fill(Color.primary.opacity(0.18))
                                    .matchedGeometryEffect(id: "selection", in: selection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .frame(height: height)
        .background(Color.primary.opacity(0.07), in: Capsule())
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(strings.mode)
    }
}

/// The saved curves in small, each with a dot where its sensor is now.
private struct FanControlCurvePreview: View {
    let curves: [FanControlCurve]
    let temperatures: [FanControlTemperatureReading]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(curves, id: \.sensor) { curve in
                    let line = path(curve, in: geometry.size)
                    if curves.count == 1 {
                        fill(under: line, in: geometry.size)
                    }
                    line.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    if let now = temperatures.first(where: { $0.source == curve.sensor })?.celsius {
                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2))
                            .frame(width: 9, height: 9)
                            .position(point(now, level(curve, at: now), in: geometry.size))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func path(_ curve: FanControlCurve, in size: CGSize) -> Path {
        Path { path in
            guard let first = curve.points.first, let last = curve.points.last else { return }
            // Flat before the first point and after the last, as the fans follow it.
            path.move(to: point(Double(FanControlPolicy.minimumCurveTemperature), Double(first.coolingLevel), in: size))
            for item in curve.points {
                path.addLine(to: point(Double(item.temperature), Double(item.coolingLevel), in: size))
            }
            path.addLine(to: point(Double(FanControlPolicy.maximumCurveTemperature), Double(last.coolingLevel), in: size))
        }
    }

    private func fill(under line: Path, in size: CGSize) -> some View {
        var area = line
        area.addLine(to: CGPoint(x: size.width - 5, y: size.height))
        area.addLine(to: CGPoint(x: 5, y: size.height))
        area.closeSubpath()
        return area.fill(LinearGradient(colors: [Color.accentColor.opacity(0.3), .clear],
                                        startPoint: .top, endPoint: .bottom))
    }

    private func level(_ curve: FanControlCurve, at celsius: Double) -> Double {
        guard let first = curve.points.first, let last = curve.points.last else { return 0 }
        if celsius <= Double(first.temperature) { return Double(first.coolingLevel) }
        for (from, to) in zip(curve.points, curve.points.dropFirst()) where celsius <= Double(to.temperature) {
            let share = (celsius - Double(from.temperature)) / Double(to.temperature - from.temperature)
            return Double(from.coolingLevel) + share * Double(to.coolingLevel - from.coolingLevel)
        }
        return Double(last.coolingLevel)
    }

    private func point(_ celsius: Double, _ level: Double, in size: CGSize) -> CGPoint {
        let lower = Double(FanControlPolicy.minimumCurveTemperature), upper = Double(FanControlPolicy.maximumCurveTemperature)
        let x = min(1, max(0, (celsius - lower) / (upper - lower)))
        let y = 1 - min(1, max(0, level / Double(FanControlPolicy.maximumCoolingLevel)))
        return CGPoint(x: 5 + x * (size.width - 10), y: 5 + y * (size.height - 10))
    }
}
