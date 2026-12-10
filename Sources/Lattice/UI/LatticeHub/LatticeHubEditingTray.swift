// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

extension LatticeHubView {
    var hiddenTray: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(customizationText.availableTools)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .frame(height: 12, alignment: .leading)
            if launcher.hiddenControls.isEmpty && launcher.hiddenItems.isEmpty {
                Label(customizationText.dragToHide, systemImage: "arrow.down.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(trayOutline)
            } else if notchSize != nil {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) { hiddenButtons }
                        .padding(.horizontal, 6)
                        .frame(height: 36)
                }
                .scrollIndicators(.hidden)
                .frame(height: 36)
                .background(trayOutline)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityIdentifier("hub-available-tools-scroll")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) { hiddenButtons }
                    .padding(6)
                    .background(trayOutline)
            }
        }
        .overlay {
            HubDragView(destination: .hiddenTray, session: dragSession, isEnabled: launcher.isEditing)
        }
        .accessibilityIdentifier("hub-available-tools")
    }

    /// The tray is a pane of glass; while a tool is dragged it takes a
    /// dashed accent edge, and the accent's tint once the tool is over it.
    private var trayOutline: some View {
        HubHiddenTrayOutlineView(session: dragSession, isNotch: notchSize != nil)
    }

    @ViewBuilder private var hiddenButtons: some View {
        ForEach(launcher.hiddenControls) { control in
            restoreButton(control.title(l10n: l10n, colorScheme: colorScheme)) {
                launcher.setControlHidden(control, false)
            }
        }
        ForEach(launcher.hiddenItems) { item in
            restoreButton(title(for: item)) { launcher.setHidden(item, false) }
        }
    }

    private func restoreButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus.circle.fill")
                .font(.system(size: 10.5, weight: .medium))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(minWidth: 100, maxWidth: notchSize == nil ? .infinity : nil, alignment: .leading)
                .frame(height: 26)
                .modifier(HubEditingGlass(shape: RoundedRectangle(cornerRadius: 8, style: .continuous),
                                          isNotch: notchSize != nil, emphasis: 1, interactive: true))
        }
        .buttonStyle(.plain)
    }
}

/// Dedicated leaf observer for the hidden tray outline so drag hover updates
/// never invalidate `LatticeHubView` or any quick controls/tool tiles.
private struct HubHiddenTrayOutlineView: View {
    let session: HubDragSession
    let isNotch: Bool
    @State private var isDragActive = false
    @State private var isTargeted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Color.clear
            .modifier(HubEditingGlass(shape: shape, isNotch: isNotch,
                                      tint: isTargeted ? Color.accentColor : nil))
            .overlay {
                if isDragActive {
                    shape.strokeBorder(Color.accentColor.opacity(isTargeted ? 1 : 0.55),
                                       style: StrokeStyle(lineWidth: isTargeted ? 1.5 : 1, dash: [4, 4]))
                }
            }
            .onReceive(session.$active.map { $0 != nil }.removeDuplicates()) { isDragActive = $0 }
            .onReceive(session.$targetsHiddenTray.removeDuplicates()) { isTargeted = $0 }
    }
}

/// Glass for the Hub's editing surfaces: the island's dark tinted glass in
/// the notch, the floating panel's own glass elsewhere.
struct HubEditingGlass<S: Shape>: ViewModifier {
    let shape: S
    let isNotch: Bool
    var emphasis: Double = 0
    var tint: Color? = nil
    var interactive = false

    func body(content: Content) -> some View {
        if isNotch {
            content.modifier(NotchTintedGlass(shape: shape, emphasis: emphasis, tint: tint,
                                              tintOpacity: tint == nil ? 0 : 0.3, interactive: interactive))
        } else {
            content.modifier(HubFloatingGlass(shape: shape, emphasis: emphasis, tint: tint,
                                              tintOpacity: tint == nil ? 0 : 0.3, interactive: interactive))
        }
    }
}
