// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// A segmented control as wide as the space it is given, with equal segments.
/// SwiftUI's segmented picker on macOS keeps to its labels' width, which reads
/// as a small switch rather than the page's own sections.
///
/// One thumb stays on screen and slides to the selected segment's place, so a
/// new choice made mid-slide carries on from where the thumb is, in either
/// direction.
struct SettingsFullWidthSegmentedControl<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    /// A dot after a segment's label, for a section that wants attention.
    var dot: (Value) -> Color? = { _ in nil }
    /// Liquid Glass track and thumb, for the floating Hub's glass panel.
    var glass = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndex: Int {
        options.firstIndex { $0.value == selection } ?? 0
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                segment(options[index])
            }
        }
        .background(alignment: .leading) {
            GeometryReader { proxy in
                let width = proxy.size.width / CGFloat(max(options.count, 1))
                Group {
                    if glass {
                        Color.clear.modifier(HubFloatingGlass(
                            shape: RoundedRectangle(cornerRadius: 7, style: .continuous), emphasis: 1))
                    } else {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                    }
                }
                .frame(width: width)
                .offset(x: width * CGFloat(selectedIndex))
            }
        }
        .padding(2)
        .modifier(SegmentedTrack(glass: glass))
        .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1), value: selectedIndex)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func segment(_ option: (value: Value, label: String)) -> some View {
        let selected = option.value == selection
        return Button {
            selection = option.value
        } label: {
            HStack(spacing: 5) {
                Text(option.label)
                    .lineLimit(1)
                if let color = dot(option.value) {
                    Circle().fill(color).frame(width: 6, height: 6)
                }
            }
            .font(.system(size: 12, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct SegmentedTrack: ViewModifier {
    let glass: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: glass ? 9 : 8, style: .continuous)
        if glass {
            content.modifier(HubFloatingGlass(shape: shape, interactive: false))
        } else {
            content.background(Color.primary.opacity(0.06), in: shape)
        }
    }
}

extension View {
    /// Puts a page's segmented control in the header. On macOS 26 it joins the
    /// native Liquid Glass scroll-edge bar with a soft edge (no separation line
    /// at rest) and draws a divider only once scrolled; on older macOS it falls
    /// back to a shared `.bar` surface when scrolled.
    func settingsHeaderBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(SettingsHeaderBar(bar: bar()))
    }
}

/// Whether the Settings page on screen has scrolled, for its header bar.
struct SettingsDetailScrolledKey: EnvironmentKey {
    static let defaultValue = false
}

/// Set by a page with a header bar, so the window leaves the scrolled
/// toolbar background to that bar and draws no line of its own between them.
struct SettingsHasHeaderBarKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension EnvironmentValues {
    var settingsDetailScrolled: Bool {
        get { self[SettingsDetailScrolledKey.self] }
        set { self[SettingsDetailScrolledKey.self] = newValue }
    }
}

private struct SettingsHeaderBar<Bar: View>: ViewModifier {
    let bar: Bar
    @Environment(\.settingsDetailScrolled) private var scrolled

    func body(content: Content) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) {
                    bar
                }
                .preference(key: SettingsHasHeaderBarKey.self, value: true)
        } else {
            legacyBody(content)
        }
#else
        legacyBody(content)
#endif
    }

    private func legacyBody(_ content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                bar
                    .background {
                        if scrolled {
                            // Reaches up behind the toolbar, so the two read
                            // as one surface.
                            Rectangle().fill(.bar).ignoresSafeArea(edges: .top)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if scrolled { Divider() }
                    }
            }
            .preference(key: SettingsHasHeaderBarKey.self, value: true)
    }
}

/// The header bar's layout: the page column's width and margins.
struct SettingsHeaderBarLayout: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 760)
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
    }
}
