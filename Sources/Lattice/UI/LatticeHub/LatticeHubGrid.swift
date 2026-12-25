// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

extension LatticeHubView {
    var islandRailRows: Int {
        HubStripLayout.rows(for: launcher.visibleItems.count, columns: NotchService.shared.expandedGeometry.hubColumns)
    }

    var islandWidgetsHeight: CGFloat {
        let hasWidget = NotchService.shared.modules.contains { [.music, .calendar, .timer].contains($0) }
        return hasWidget ? NotchLayout.hubWidgetTileHeight : 0
    }

    var islandMainHeight: CGFloat {
        NotchService.shared.expandedGeometry.hubContentHeight(toolCount: launcher.visibleItems.count,
            controlsHeight: launcher.notchControlsHeight, editing: false,
            widgetsHeight: islandWidgetsHeight)
    }

    @ViewBuilder var grid: some View {
        if let notchSize {
            HubIslandStripView(items: launcher.visibleItems,
                               notchWidth: notchSize.width,
                               columns: NotchService.shared.expandedGeometry.hubColumns,
                               isEditing: launcher.isEditing,
                               launcher: launcher,
                               session: dragSession,
                               visible: stripPage,
                               onTap: { handleToolTap($0) }) { item, tapAction in
                cell(item, onTap: tapAction)
            }
            .frame(height: NotchLayout.railHeight(rows: islandRailRows,
                                                 rowHeight: NotchLayout.toolHeight,
                                                 spacing: NotchLayout.toolSpacing))
        } else {
            HubFloatingToolGrid(items: launcher.visibleItems, isEditing: launcher.isEditing,
                session: dragSession, onTap: handleToolTap, onManage: { launcher.isEditing = true }) { item in
                cell(item)
            }
        }
    }

    private func handleToolTap(_ item: LatticeHubItem) {
        guard !launcher.isEditing else { return }
        launcher.run(item)
    }

    func cell(_ item: LatticeHubItem, titleInset: CGFloat = 0, onTap: (() -> Void)? = nil) -> some View {
        let index = launcher.visibleItems.firstIndex(of: item)
        let showsFocus = launcher.keyboardIndex != nil
        let isSelected = !launcher.isEditing && showsFocus && index != nil && index == launcher.selectedIndex

        return HubToolCellView(
            item: item,
            isNotch: notchSize != nil,
            isEditing: launcher.isEditing,
            isSelected: isSelected,
            titleInset: titleInset,
            isDragging: launcher.isEditing,
            onTap: onTap ?? { handleToolTap(item) },
            onManage: { launcher.isEditing = true },
            onHide: { launcher.setHidden(item, true) },
            iconName: icon(for: item),
            itemTitle: title(for: item),
            iconColor: iconColor(item)
        )
    }
}

/// Whether the pointer is over a tile, kept without redrawing it.
private final class HubTilePointer {
    var isInside = false
}

struct HubToolCellView: View {
    let item: LatticeHubItem
    let isNotch: Bool
    let isEditing: Bool
    let isSelected: Bool
    let titleInset: CGFloat
    let isDragging: Bool
    let onTap: () -> Void
    let onManage: () -> Void
    let onHide: () -> Void
    let iconName: String
    let itemTitle: String
    let iconColor: Color

    @State private var isHovered = false
    @State private var pointer = HubTilePointer()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var l10n = L10n.shared
    private static var lastMouseLocation: NSPoint? = nil

    private var customizationText: HubCustomizationStrings { FeatureStrings.hubCustomization(l10n.language) }

    var body: some View {
        let radius: CGFloat = isNotch ? 26 : HubFloatingRadius.tile
        let tileContent = Group {
            if isNotch {
                LatticeSymbol(iconName)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(iconColor)
                    .frame(height: NotchLayout.toolHeight)
            } else {
                VStack(spacing: 5) {
                    LatticeSymbol(iconName)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(iconColor)
                        .frame(height: 24)
                    Text(itemTitle)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(Color.primary.opacity(0.85))
                        .padding(.horizontal, titleInset)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isNotch ? NotchLayout.toolHeight : 64)
        .padding(.horizontal, 4)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.accentColor.opacity(isNotch ? 0.22 : 0.2))
            }
        }
        .modifier(NotchHubTileSurface(enabled: isNotch, cornerRadius: radius, selected: isSelected || isHovered))
        .overlay {
            // Drawn inside the tile: a centred stroke put half the ring outside
            // it, where the grid's clip cut it off along the first and last rows.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                .modifier(HubGlassOverlayScale())
        }
        // The whole tile takes a click or a long press, not only its icon.
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))

        return Button(action: onTap) { tileContent }
            .buttonStyle(HubControlPressStyle(reduceMotion: reduceMotion, pressedScale: isNotch ? 0.93 : 0.96))
            .focusable(false)
            .contextMenu {
                NotchHubItemContextMenu(kind: .tool, isNotch: isNotch, onHide: onHide) {
                    withAnimation(.easeInOut(duration: 0.22)) { onManage() }
                }
            }
            .help(isEditing ? customizationText.dragHint : itemTitle)
            .accessibilityLabel(itemTitle)
            .onReceive(HubStripMotion.shared.rested) {
                if isNotch, pointer.isInside, !isDragging, !isHovered { isHovered = true }
            }
            .onHover { hovering in
                pointer.isInside = hovering
                if isNotch, HubStripMotion.shared.isMoving {
                    if !hovering, isHovered { isHovered = false }
                    return
                }
                guard !isDragging else {
                    if isHovered { isHovered = false }
                    return
                }
                if isHovered != hovering { isHovered = hovering }
                let currentLocation = NSEvent.mouseLocation
                let mouseActuallyMoved = Self.lastMouseLocation != nil && Self.lastMouseLocation != currentLocation
                Self.lastMouseLocation = currentLocation

                let now = ProcessInfo.processInfo.systemUptime
                let recentKeyboard = now - LatticeHubService.shared.lastKeyboardActionTimestamp < 0.8
                if hovering, !isEditing, mouseActuallyMoved, !recentKeyboard, LatticeHubService.shared.keyboardIndex != nil {
                    LatticeHubService.shared.keyboardIndex = nil
                }
            }
    }
}

/// Shared right-click menu for all three Dynamic Island Hub item types
/// (quick toggles, live widgets, and utility tools), followed by the
/// standard Dynamic Island actions when presented inside the island.
struct NotchHubItemContextMenu: View {
    enum Kind {
        case control
        case tool
        case widget
    }

    let kind: Kind
    let isNotch: Bool
    let onHide: (() -> Void)?
    let onEdit: () -> Void
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var notch = NotchService.shared

    private var hideTitle: String {
        switch kind {
        case .control: return NotchQuickActionsCopy.hideThisControlMenu(l10n.language)
        case .tool, .widget: return NotchQuickActionsCopy.hideThisToolMenu(l10n.language)
        }
    }

    var body: some View {
        Button(hideTitle) { onHide?() }
            .disabled(kind == .widget || onHide == nil)
        Button(NotchQuickActionsCopy.editToolsMenu(l10n.language)) { onEdit() }
        if isNotch {
            let notchText = FeatureStrings.notch(l10n.language)
            Divider()
            Button {
                notch.pinned.toggle()
            } label: {
                Label(notch.pinned ? notchText.unpinIsland : notchText.pinIsland,
                      systemImage: notch.pinned ? "pin.slash" : "pin")
            }
            Button(action: notch.collapse) {
                Label(notchText.closeIsland, systemImage: "xmark")
            }
            Divider()
            Button {
                NSApp.terminate(nil)
            } label: {
                Label(notchText.quitLattice, systemImage: "power")
            }
        }
    }
}
