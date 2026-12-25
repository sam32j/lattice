// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import SwiftUI

struct HubDragModifier: ViewModifier {
    let item: HubDragItem
    let session: HubDragSession
    let isEnabled: Bool
    var onClick: () -> Void = {}
    @State private var isPressed = false
    @State private var isDragged = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let pressed = isEnabled && isPressed && !isDragged
        content
            .modifier(HubGlassScale(scale: pressed && !reduceMotion ? 0.92 : 1))
            .overlay {
                HubDragView(destination: .item(item), session: session, isEnabled: isEnabled,
                            onClick: onClick, onPressChange: { pressedItem, animated in
                    let next = pressedItem == item
                    guard isPressed != next else { return }
                    if animated && !reduceMotion {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.62)) {
                            isPressed = next
                        }
                    } else {
                        var t = Transaction(animation: nil)
                        t.disablesAnimations = true
                        withTransaction(t) { isPressed = next }
                    }
                })
            }
            .environment(\.hubGlassLifted, isDragged)
            .opacity(isDragged ? 0.4 : 1)
            .onReceive(session.$active.map { $0 == item }.removeDuplicates()) { active in
                isDragged = active
            }
    }
}
