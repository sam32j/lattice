// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// Laid over the Settings page title in the toolbar: dragging it moves the
/// window and a double-click does what the system does for a title bar
/// (zoom or minimize, as chosen in Desktop & Dock). A toolbar item takes the
/// mouse-down and an AppKit view inside SwiftUI never receives it, so this
/// is a SwiftUI gesture that moves the window itself, as the Hub's header is.
struct SettingsTitleDragArea: View {
    @State private var window = WindowReference()
    @State private var start: (mouse: NSPoint, origin: NSPoint)?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .background(WindowReader(reference: window))
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { _ in
                        guard let window = window.value else { return }
                        // The screen position: the window moves under the
                        // gesture's own frame.
                        let mouse = NSEvent.mouseLocation
                        if start == nil { start = (mouse, window.frame.origin) }
                        guard let start else { return }
                        window.setFrameOrigin(NSPoint(x: start.origin.x + mouse.x - start.mouse.x,
                                                      y: start.origin.y + mouse.y - start.mouse.y))
                    }
                    .onEnded { _ in start = nil }
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                guard let window = window.value else { return }
                switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
                case "Minimize": window.performMiniaturize(nil)
                case "None": break
                default: window.performZoom(nil)
                }
            })
            .accessibilityHidden(true)
    }

    final class WindowReference {
        weak var value: NSWindow?
    }

    /// Finds the window the title sits in once it is in one.
    private struct WindowReader: NSViewRepresentable {
        let reference: WindowReference

        final class ReaderView: NSView {
            var onWindow: ((NSWindow?) -> Void)?
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                onWindow?(window)
            }
            override func hitTest(_ point: NSPoint) -> NSView? { nil }
        }

        func makeNSView(context: Context) -> ReaderView {
            let view = ReaderView()
            view.onWindow = { [reference] window in reference.value = window }
            return view
        }

        func updateNSView(_ nsView: ReaderView, context: Context) {
            if let window = nsView.window { reference.value = window }
        }
    }
}
