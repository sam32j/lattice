// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct FanControlCurveEditor: View {
    let strings: FanControlFeatureStrings
    @Binding var curves: [FanControlCurve]
    let snapshot: FanControlSnapshot
    let disabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(curves.indices, id: \.self) { index in
                if index > 0 { Divider() }
                curveRule(at: index)
            }
            if let source = nextAvailableSource {
                Divider()
                Button {
                    curves.append(FanControlCurve(sensor: source,
                                                  points: FanControlConfiguration.defaultCurve.points))
                } label: {
                    Label(strings.addSensor, systemImage: "plus")
                }
                .disabled(disabled)
            }
        }
    }

    @ViewBuilder
    private func curveRule(at curveIndex: Int) -> some View {
        let curve = curveBinding(at: curveIndex)
        VStack(alignment: .leading, spacing: 10) {
            SettingsControlRow(title: strings.sensor) {
                HStack(spacing: 10) {
                    if let temperature = temperature(for: curve.wrappedValue.sensor) {
                        Text(formattedTemperature(temperature))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Picker(strings.sensor, selection: curve.sensor) {
                        ForEach(sourceOptions(at: curveIndex)) { source in
                            Text(Self.sourceName(source, strings)).tag(source)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                    .disabled(disabled)
                    if curves.count > 1 {
                        removeButton(strings.removeSensor) { curves.remove(at: curveIndex) }
                            .disabled(disabled)
                    }
                }
            }

            FanControlCurveGraph(points: curve.points,
                                 reading: temperature(for: curve.wrappedValue.sensor),
                                 accessibilityLabel: strings.curveGraph,
                                 disabled: disabled)
                .frame(height: 150)

            HStack(spacing: Self.columnSpacing) {
                Text(strings.temperature).frame(maxWidth: .infinity, alignment: .leading)
                Text(strings.fanSpeed).frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: Self.removeWidth, height: 1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            ForEach(curve.wrappedValue.points.indices, id: \.self) { pointIndex in
                pointRow(curveIndex: curveIndex, pointIndex: pointIndex)
            }

            if curve.wrappedValue.points.count < FanControlPolicy.maximumCurvePointCount,
               FanControlPolicy.nextCurvePoint(for: curve.wrappedValue.points) != nil {
                Button {
                    guard let updated = FanControlPolicy.addingCurvePoint(to: curves[curveIndex].points) else { return }
                    curves[curveIndex].points = updated
                } label: {
                    Label(strings.addPoint, systemImage: "plus")
                }
                .disabled(disabled)
            }
        }
    }

    private static let columnSpacing: CGFloat = 12
    private static let removeWidth: CGFloat = 16

    /// One point as two equal columns, each value right under its heading.
    private func pointRow(curveIndex: Int, pointIndex: Int) -> some View {
        let point = curves[curveIndex].points[pointIndex]
        return HStack(spacing: Self.columnSpacing) {
            valueCell(formattedTemperature(Double(point.temperature)), label: strings.temperature,
                      value: pointBinding(curveIndex: curveIndex, pointIndex: pointIndex, \.temperature),
                      range: temperatureRange(curveIndex: curveIndex, pointIndex: pointIndex), step: 1)
            valueCell("\(point.coolingLevel)%", label: strings.fanSpeed,
                      value: pointBinding(curveIndex: curveIndex, pointIndex: pointIndex, \.coolingLevel),
                      range: levelRange(curveIndex: curveIndex, pointIndex: pointIndex),
                      step: FanControlPolicy.coolingLevelStep)
            removeButton(strings.removePoint) {
                var points = curves[curveIndex].points
                points.remove(at: pointIndex)
                curves[curveIndex].points = points
            }
            .disabled(disabled
                      || curves[curveIndex].points.count <= FanControlPolicy.minimumCurvePointCount)
        }
    }

    private func valueCell(_ text: String, label: String, value: Binding<Int>,
                           range: ClosedRange<Int>, step: Int) -> some View {
        HStack(spacing: 6) {
            Text(text)
                .monospacedDigit()
                .frame(width: 52, alignment: .leading)
            Stepper(label, value: value, in: range, step: step)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(text)
                .disabled(disabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func removeButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: "minus.circle") }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .frame(width: Self.removeWidth)
            .help(title)
            .accessibilityLabel(title)
    }

    // SwiftUI can read a removed row's binding once more while it goes away,
    // so none of these may assume their curve or point still exists.
    private func curveBinding(at index: Int) -> Binding<FanControlCurve> {
        Binding(
            get: { curves.indices.contains(index) ? curves[index] : FanControlConfiguration.defaultCurve },
            set: { if curves.indices.contains(index) { curves[index] = $0 } }
        )
    }

    private func pointBinding(curveIndex: Int, pointIndex: Int,
                              _ value: WritableKeyPath<FanControlCurvePoint, Int>) -> Binding<Int> {
        let shown = curves[curveIndex].points[pointIndex][keyPath: value]
        func exists() -> Bool {
            curves.indices.contains(curveIndex) && curves[curveIndex].points.indices.contains(pointIndex)
        }
        return Binding(
            get: { exists() ? curves[curveIndex].points[pointIndex][keyPath: value] : shown },
            set: { if exists() { curves[curveIndex].points[pointIndex][keyPath: value] = $0 } }
        )
    }

    private func temperatureRange(curveIndex: Int, pointIndex: Int) -> ClosedRange<Int> {
        let points = curves[curveIndex].points
        let lower = pointIndex == 0
            ? FanControlPolicy.minimumCurveTemperature
            : points[pointIndex - 1].temperature + 1
        let upper = pointIndex == points.count - 1
            ? FanControlPolicy.maximumCurveTemperature
            : points[pointIndex + 1].temperature - 1
        return lower...max(lower, upper)
    }

    private func levelRange(curveIndex: Int, pointIndex: Int) -> ClosedRange<Int> {
        let points = curves[curveIndex].points
        let lower = pointIndex == 0
            ? FanControlPolicy.minimumCoolingLevel
            : points[pointIndex - 1].coolingLevel
        let upper = pointIndex == points.count - 1
            ? FanControlPolicy.maximumCoolingLevel
            : points[pointIndex + 1].coolingLevel
        return lower...max(lower, upper)
    }

    private func sourceOptions(at index: Int) -> [FanControlTemperatureSource] {
        let current = curves[index].sensor
        let detected = snapshot.availableTemperatureSources
        let base = detected.isEmpty ? Set(FanControlTemperatureSource.allCases) : detected
        let used = Set(curves.enumerated().compactMap { $0.offset == index ? nil : $0.element.sensor })
        return FanControlTemperatureSource.allCases.filter {
            ($0 == current || (base.contains($0) && !used.contains($0)))
        }
    }

    private var nextAvailableSource: FanControlTemperatureSource? {
        let used = Set(curves.map(\.sensor))
        let detected = snapshot.availableTemperatureSources
        let candidates = detected.isEmpty ? FanControlTemperatureSource.allCases
                                          : FanControlTemperatureSource.allCases.filter(detected.contains)
        return candidates.first { !used.contains($0) }
    }

    private func temperature(for source: FanControlTemperatureSource) -> Double? {
        snapshot.temperatures?.first { $0.source == source }?.celsius
    }

    private func formattedTemperature(_ celsius: Double) -> String {
        MetricFormat.temperature(celsius)
    }

    static func sourceName(_ source: FanControlTemperatureSource, _ strings: FanControlFeatureStrings) -> String {
        switch source {
        case .averageSoC: return strings.averageSoC
        case .hottestSoC: return strings.hottestSoC
        case .averageCPU: return strings.averageCPU
        case .hottestCPU: return strings.hottestCPU
        case .hottestGPU: return strings.hottestGPU
        }
    }
}

private struct FanControlCurveGraph: View {
    @Binding var points: [FanControlCurvePoint]
    let reading: Double?
    let accessibilityLabel: String
    let disabled: Bool
    @State private var draggedPoint: Int?

    private static let levelTicks = [0, 50, 100]
    private static let temperatureTicks = [20, 50, 80, 110]

    var body: some View {
        GeometryReader { geometry in
            let plot = Self.plot(in: geometry.size)
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.035))

                Path { path in
                    for level in Self.levelTicks {
                        let y = position(temperature: 0, level: level, in: plot).y
                        path.move(to: CGPoint(x: plot.minX, y: y))
                        path.addLine(to: CGPoint(x: plot.maxX, y: y))
                    }
                    for temperature in Self.temperatureTicks {
                        let x = position(temperature: Double(temperature), level: 0, in: plot).x
                        path.move(to: CGPoint(x: x, y: plot.minY))
                        path.addLine(to: CGPoint(x: x, y: plot.maxY))
                    }
                }
                .stroke(Color.secondary.opacity(0.18), lineWidth: 0.5)

                Group {
                    ForEach(Self.levelTicks, id: \.self) { level in
                        Text("\(level)%")
                            .frame(width: Self.levelWidth, alignment: .trailing)
                            .position(x: plot.minX - 6 - Self.levelWidth / 2,
                                      y: position(temperature: 0, level: level, in: plot).y)
                    }
                    ForEach(Self.temperatureTicks, id: \.self) { temperature in
                        Text(MetricFormat.temperature(Double(temperature)))
                            .position(x: position(temperature: Double(temperature), level: 0, in: plot).x,
                                      y: plot.maxY + 12)
                    }
                }
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)

                if let reading {
                    Path { path in
                        let x = position(temperature: reading, level: 0, in: plot).x
                        path.move(to: CGPoint(x: x, y: plot.minY))
                        path.addLine(to: CGPoint(x: x, y: plot.maxY))
                    }
                    .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }

                // The speed holds before the first point and after the last one.
                Path { path in
                    guard let first = points.first, let last = points.last else { return }
                    path.move(to: CGPoint(x: plot.minX, y: position(for: first, in: plot).y))
                    for point in points { path.addLine(to: position(for: point, in: plot)) }
                    path.addLine(to: CGPoint(x: plot.maxX, y: position(for: last, in: plot).y))
                }
                .stroke(Color.accentColor,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                ForEach(points.indices, id: \.self) { index in
                    Circle()
                        .fill(Color.accentColor)
                        .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1))
                        .frame(width: draggedPoint == index ? 10 : 8,
                               height: draggedPoint == index ? 10 : 8)
                        .position(position(for: points[index], in: plot))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if draggedPoint == nil {
                        draggedPoint = nearestPoint(to: value.location, in: plot)
                    }
                    guard let draggedPoint else { return }
                    movePoint(at: draggedPoint, to: value.location, in: plot)
                }
                .onEnded { _ in draggedPoint = nil })
            .allowsHitTesting(!disabled)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private static let levelWidth: CGFloat = 34

    /// The drawing area, leaving room for the scales.
    private static func plot(in size: CGSize) -> CGRect {
        CGRect(x: 48, y: 12, width: max(1, size.width - 48 - 24), height: max(1, size.height - 12 - 26))
    }

    private func position(for point: FanControlCurvePoint, in plot: CGRect) -> CGPoint {
        position(temperature: Double(point.temperature), level: point.coolingLevel, in: plot)
    }

    private func position(temperature: Double, level: Int, in plot: CGRect) -> CGPoint {
        let lowest = Double(FanControlPolicy.minimumCurveTemperature)
        let x = (temperature - lowest) / (Double(FanControlPolicy.maximumCurveTemperature) - lowest)
        let y = 1 - Double(level) / Double(FanControlPolicy.maximumCoolingLevel)
        return CGPoint(x: plot.minX + CGFloat(min(1, max(0, x))) * plot.width,
                       y: plot.minY + CGFloat(y) * plot.height)
    }

    private func nearestPoint(to location: CGPoint, in plot: CGRect) -> Int? {
        points.indices.min { left, right in
            squaredDistance(position(for: points[left], in: plot), location)
                < squaredDistance(position(for: points[right], in: plot), location)
        }
    }

    private func squaredDistance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        let x = lhs.x - rhs.x
        let y = lhs.y - rhs.y
        return x * x + y * y
    }

    private func movePoint(at index: Int, to location: CGPoint, in plot: CGRect) {
        guard points.indices.contains(index) else { return }
        let x = min(1, max(0, (location.x - plot.minX) / plot.width))
        let y = min(1, max(0, (location.y - plot.minY) / plot.height))
        let temperatureRange = FanControlPolicy.maximumCurveTemperature
            - FanControlPolicy.minimumCurveTemperature
        var temperature = FanControlPolicy.minimumCurveTemperature
            + Int((x * CGFloat(temperatureRange)).rounded())
        var level = Int(((1 - y) * CGFloat(FanControlPolicy.maximumCoolingLevel)
                         / CGFloat(FanControlPolicy.coolingLevelStep)).rounded())
            * FanControlPolicy.coolingLevelStep

        if index > 0 {
            temperature = max(temperature, points[index - 1].temperature + 1)
            level = max(level, points[index - 1].coolingLevel)
        }
        if index + 1 < points.count {
            temperature = min(temperature, points[index + 1].temperature - 1)
            level = min(level, points[index + 1].coolingLevel)
        }
        temperature = min(FanControlPolicy.maximumCurveTemperature,
                          max(FanControlPolicy.minimumCurveTemperature, temperature))
        level = min(FanControlPolicy.maximumCoolingLevel,
                    max(FanControlPolicy.minimumCoolingLevel, level))
        points[index] = FanControlCurvePoint(temperature: temperature, coolingLevel: level)
    }
}
