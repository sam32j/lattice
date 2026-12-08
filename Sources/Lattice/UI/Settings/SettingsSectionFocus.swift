// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

enum SettingsHighlightTarget: Hashable {
    case anchor(SettingsSectionAnchor)
    case title(String)
}

private struct SettingsSectionBounds {
    let anchor: Anchor<CGRect>
    let cornerRadius: CGFloat
    let padding: CGFloat
}

private struct SettingsSectionBoundsKey: PreferenceKey {
    static var defaultValue: [SettingsHighlightTarget: [SettingsSectionBounds]] = [:]

    static func reduce(value: inout Value, nextValue: () -> Value) {
        for (target, bounds) in nextValue() {
            value[target, default: []].append(contentsOf: bounds)
        }
    }
}

/// A Form distributes modifiers on a Section to its rows. Collect their
/// bounds so the landing highlight can frame the whole section once.
private struct SettingsSectionAnchorModifier: ViewModifier {
    let target: SettingsHighlightTarget
    let cornerRadius: CGFloat
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .id(target)
            .transformAnchorPreference(key: SettingsSectionBoundsKey.self, value: .bounds) { value, bounds in
                value[target, default: []].append(SettingsSectionBounds(anchor: bounds, cornerRadius: cornerRadius,
                                                                        padding: padding))
            }
    }
}

private struct SettingsSectionFocusModifier: ViewModifier {
    let page: SettingsPage

    @ObservedObject private var router = SettingsRouter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focusedTarget: SettingsHighlightTarget?
    @State private var lastFocusedTarget: SettingsHighlightTarget?
    @State private var highlightID = UUID()

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .overlayPreferenceValue(SettingsSectionBoundsKey.self) { sections in
                    GeometryReader { geometry in
                        if let target = lastFocusedTarget,
                           let bounds = sections[target],
                           let first = bounds.first {
                            let boundsRect = bounds.dropFirst().reduce(geometry[first.anchor]) {
                                $0.union(geometry[$1.anchor])
                            }
                            let rect = boundsRect.insetBy(dx: -first.padding, dy: -first.padding)
                            RoundedRectangle(cornerRadius: first.cornerRadius, style: .continuous)
                                .fill(Color.accentColor.opacity(0.10))
                                .overlay {
                                    RoundedRectangle(cornerRadius: first.cornerRadius, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 2)
                                        .shadow(color: Color.accentColor.opacity(0.5), radius: 14)
                                }
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                                .opacity(focusedTarget == target ? 1 : 0)
                        }
                    }
                    .clipped()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .onAppear {
                    consumePendingRequest(using: proxy)
                }
                .onChange(of: page) { _, _ in
                    consumePendingRequest(using: proxy)
                }
                .onChange(of: router.requestID) { _, _ in
                    consumePendingRequest(using: proxy)
                }
        }
    }

    private func consumePendingRequest(using proxy: ScrollViewProxy) {
        guard let request = router.pendingDestinationRequest,
              request.destination.page == page else { return }

        let target: SettingsHighlightTarget? =
            request.destination.sectionAnchor.map(SettingsHighlightTarget.anchor)
            ?? router.pendingHighlightTitle.map(SettingsHighlightTarget.title)
        router.consumeDestinationRequest(id: request.id)
        highlightID = request.id
        guard let target else {
            focusedTarget = nil
            return
        }
        lastFocusedTarget = target

        // A page-changing request publishes before the replacement view has
        // completed layout. Retry once after the first run-loop turn so both
        // ScrollViews and grouped Forms have registered their target IDs.
        DispatchQueue.main.async {
            guard self.highlightID == request.id else { return }
            focus(target, highlight: request.highlight, using: proxy)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                guard self.highlightID == request.id else { return }
                focus(target, highlight: request.highlight, using: proxy)
                guard request.highlight else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                    guard self.highlightID == request.id else { return }
                    if reduceMotion {
                        focusedTarget = nil
                    } else {
                        withAnimation(.easeOut(duration: 0.4)) {
                            focusedTarget = nil
                        }
                    }
                }
            }
        }
    }

    /// Centered, so the section lands in the middle of the eye line rather
    /// than at an edge of the window.
    private func focus(_ target: SettingsHighlightTarget, highlight: Bool, using proxy: ScrollViewProxy) {
        // Keep Awake renders alone on `.energy` at the top; Displays cards
        // (Brightness, Extra Brightness, Wallpaper, Bluetooth) share one
        // ScrollView and scroll/highlight normally.
        if page == .energy, target == .anchor(.keepAwake) {
            focusedTarget = nil
            return
        }
        if reduceMotion {
            proxy.scrollTo(target, anchor: .center)
            focusedTarget = highlight ? target : nil
        } else {
            withAnimation(.easeInOut(duration: 0.3)) {
                proxy.scrollTo(target, anchor: .center)
                focusedTarget = highlight ? target : nil
            }
        }
    }
}

extension View {
    /// Marks a stable destination inside a Settings page. The corner radius
    /// is the destination's own, so the landing outline hugs it. Inner-card
    /// sections (`cornerRadius <= 12`) receive breathing room around their
    /// unpadded text and controls so the highlight ring never clips them.
    func settingsSectionAnchor(_ anchor: SettingsSectionAnchor, cornerRadius: CGFloat = 7, padding: CGFloat? = nil) -> some View {
        let resolvedPadding = padding ?? (cornerRadius <= 12 ? 8 : 0)
        return modifier(SettingsSectionAnchorModifier(target: .anchor(anchor), cornerRadius: cornerRadius, padding: resolvedPadding))
    }

    /// Grouped Forms inset their headers and rows from the section background.
    func settingsFormSectionAnchor(_ anchor: SettingsSectionAnchor) -> some View {
        modifier(SettingsSectionAnchorModifier(target: .anchor(anchor), cornerRadius: 10, padding: 10))
    }

    /// Registers an automatic scroll-and-highlight anchor for a `.settingsSearchable(...)`
    /// row or card that has no dedicated `SettingsSectionAnchor`.
    func settingsSearchHighlightAnchor(_ title: String, cornerRadius: CGFloat = 12, padding: CGFloat? = nil) -> some View {
        let resolvedPadding = padding ?? (cornerRadius <= 12 ? 8 : 0)
        return modifier(SettingsSectionAnchorModifier(target: .title(title), cornerRadius: cornerRadius, padding: resolvedPadding))
    }

    /// Handles one-shot destination requests for one Settings page.
    func settingsSectionFocus(for page: SettingsPage) -> some View {
        modifier(SettingsSectionFocusModifier(page: page))
    }
}
