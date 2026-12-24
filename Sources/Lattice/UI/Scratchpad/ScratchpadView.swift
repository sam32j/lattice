// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The floating pad: its list of notes and the note that is open, which trade
/// places under one header, with the tools for writing over the note's last lines.
struct ScratchpadView: View {
    static let minimumSize = NSSize(width: 300, height: 260)
    static let cornerRadius: CGFloat = 22

    @ObservedObject private var service = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DefaultsKey.scratchpadTextSize) private var storedTextSize = ScratchpadSupport.defaultTextSize
    /// Whether the list has fully taken the note's place. The editor stays in
    /// place under it with its undo history, and is hidden only then.
    @State private var editorRests = false
    @State private var findBarShows = false

    private var text: ScratchpadFeatureStrings { FeatureStrings.scratchpad(l10n.language) }
    private var textSize: CGFloat { CGFloat(ScratchpadSupport.sanitizedTextSize(storedTextSize)) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if service.saveFailed {
                Label(text.saveFailed, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.bottom, 8)
            }
            ZStack {
                note
                    .offset(x: service.showsNotes && !reduceMotion ? ScratchpadMotion.travel : 0)
                    .opacity(service.showsNotes ? 0 : 1)
                    .allowsHitTesting(!service.showsNotes)
                    .accessibilityHidden(service.showsNotes)
                if service.showsNotes {
                    ScratchpadNotesList(host: .pad)
                        .transition(ScratchpadMotion.list(reduceMotion))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(ScratchpadMotion.page(reduceMotion), value: service.showsNotes)
        .environment(\.notchForeground, .primary)
        .environment(\.notchRoundControls, true)
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        .background(HUDBackdrop(cornerRadius: Self.cornerRadius, contrast: .high))
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .overlay(ScratchpadResizeOverlay())
        .task(id: service.showsNotes) {
            guard service.showsNotes else { editorRests = false; return }
            try? await Task.sleep(for: .seconds(ScratchpadMotion.settle))
            if !Task.isCancelled { editorRests = true }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 2) {
            ZStack(alignment: .leading) {
                if service.showsNotes {
                    listHeader.transition(ScratchpadMotion.list(reduceMotion))
                } else {
                    noteHeader.transition(ScratchpadMotion.note(reduceMotion))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            NotchIconButton(symbol: "xmark", title: l10n.s.menuClose) { service.hide() }
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: 44)
        .background(ScratchpadDragHandle())
    }

    private var listHeader: some View {
        HStack(spacing: 8) {
            Text(text.allNotes)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .padding(.leading, 12)
                .allowsHitTesting(false)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            ScratchpadListActions(host: .pad)
        }
    }

    private var noteHeader: some View {
        HStack(spacing: 4) {
            Button { service.showNotes() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(text.allNotes)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .contentShape(Capsule())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 14))
            .layoutPriority(1)
            // A note opens with its own first line, so only a name that was
            // given to it is worth saying here.
            if let pad = service.selectedPad, !ScratchpadSupport.hasAutomaticName(pad) {
                Text(pad.name)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .allowsHitTesting(false)
            }
            Spacer(minLength: 0)
            ScratchpadNoteActions(host: .pad)
        }
    }

    // MARK: Note

    /// The editor's text inset, shared with the placeholder overlay below
    /// so the two cannot be moved independently.
    private static let editorInset = NSSize(width: 11, height: 10)

    private var note: some View {
        ZStack {
            PlainTextEditor(text: $service.text,
                            document: service.selectedPadID,
                            fontSize: textSize,
                            textColor: .labelColor,
                            textContainerInset: Self.editorInset,
                            bottomRoom: ScratchpadToolbar.room(.pad),
                            usesFindBar: true,
                            completesTaskBoxes: true,
                            continuesLists: true,
                            stylesMarkdown: true,
                            onCommandReturn: { service.togglePreview() },
                            onFindBar: { findBarShows = $0 },
                            isActive: !service.isPreviewing && !(service.showsNotes && editorRests),
                            onCreate: { ScratchpadService.shared.registerTextView($0) })
                .opacity(service.isPreviewing ? 0 : 1)
                .allowsHitTesting(!service.isPreviewing)
                .accessibilityHidden(service.isPreviewing)
                .overlay(alignment: .topLeading) {
                    if service.text.isEmpty, !service.isPreviewing {
                        // NSTextView has no placeholder of its own; this sits at
                        // the exact spot of the first line and never takes clicks.
                        Text(text.placeholder)
                            .font(.system(size: textSize))
                            .foregroundStyle(.tertiary)
                            .padding(.leading,
                                     Self.editorInset.width + PlainTextEditor.lineFragmentPadding)
                            .padding(.top, Self.editorInset.height)
                            .allowsHitTesting(false)
                    }
                }

            if service.isPreviewing {
                MarkdownPreview(blocks: ScratchpadSupport.markdownPreview(service.text),
                                baseSize: textSize,
                                inset: Self.editorInset,
                                bottomRoom: ScratchpadToolbar.room(.pad),
                                taskStates: (done: text.taskDone, notDone: text.taskNotDone),
                                onToggleTask: { service.toggleTask(box: $0) })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.16), value: service.isPreviewing)
        .modifier(ScratchpadToolbarOverlay(host: .pad, topFade: findBarShows ? 0 : Self.editorInset.height))
    }
}

/// A transparent strip over the header that moves the whole panel when
/// dragged; everything below it stays free for text selection.
private struct ScratchpadDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> DragHandleView {
        DragHandleView()
    }

    func updateNSView(_ nsView: DragHandleView, context: Context) {}

    final class DragHandleView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

/// An invisible border overlay that gives the borderless panel generous resize
/// hitboxes on all four edges and corners, keeps the resize cursors visible,
/// and enforces the minimum pad size during interactive dragging.
private struct ScratchpadResizeOverlay: NSViewRepresentable {
    func makeNSView(context: Context) -> ResizeBorderOverlayView {
        ResizeBorderOverlayView()
    }

    func updateNSView(_ nsView: ResizeBorderOverlayView, context: Context) {}

    final class ResizeBorderOverlayView: NSView {
        private let borderThickness: CGFloat = 6
        private let cornerSize: CGFloat = 12

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            guard bounds.width > cornerSize * 2, bounds.height > cornerSize * 2 else { return }

            let bottomLeft = NSRect(x: 0, y: 0, width: cornerSize, height: cornerSize)
            let bottomRight = NSRect(x: bounds.maxX - cornerSize, y: 0, width: cornerSize, height: cornerSize)
            let topLeft = NSRect(x: 0, y: bounds.maxY - cornerSize, width: cornerSize, height: cornerSize)
            let topRight = NSRect(x: bounds.maxX - cornerSize, y: bounds.maxY - cornerSize, width: cornerSize, height: cornerSize)

            let left = NSRect(x: 0, y: cornerSize, width: borderThickness, height: bounds.height - cornerSize * 2)
            let right = NSRect(x: bounds.maxX - borderThickness, y: cornerSize, width: borderThickness, height: bounds.height - cornerSize * 2)
            let bottom = NSRect(x: cornerSize, y: 0, width: bounds.width - cornerSize * 2, height: borderThickness)
            let top = NSRect(x: cornerSize, y: bounds.maxY - borderThickness, width: bounds.width - cornerSize * 2, height: borderThickness)

            addCursorRect(left, cursor: .resizeLeftRight)
            addCursorRect(right, cursor: .resizeLeftRight)
            addCursorRect(top, cursor: .resizeUpDown)
            addCursorRect(bottom, cursor: .resizeUpDown)

            addCursorRect(topLeft, cursor: .resizeLeftRight)
            addCursorRect(topRight, cursor: .resizeLeftRight)
            addCursorRect(bottomLeft, cursor: .resizeLeftRight)
            addCursorRect(bottomRight, cursor: .resizeLeftRight)
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = superview != nil ? convert(point, from: superview) : convert(point, from: nil)
            guard bounds.contains(local) else { return nil }

            let isLeft = local.x <= borderThickness
            let isRight = local.x >= bounds.width - borderThickness
            let isBottom = local.y <= borderThickness
            let isTop = local.y >= bounds.height - borderThickness

            let isCornerLeft = local.x <= cornerSize
            let isCornerRight = local.x >= bounds.width - cornerSize
            let isCornerBottom = local.y <= cornerSize
            let isCornerTop = local.y >= bounds.height - cornerSize

            let isCorner = (isCornerLeft && (isCornerTop || isCornerBottom))
                || (isCornerRight && (isCornerTop || isCornerBottom))

            if isLeft || isRight || isBottom || isTop || isCorner {
                return self
            }
            return nil
        }

        private enum ResizeEdge {
            case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight
        }

        private func resizeEdge(at point: NSPoint) -> ResizeEdge? {
            let isLeft = point.x <= borderThickness
            let isRight = point.x >= bounds.width - borderThickness
            let isBottom = point.y <= borderThickness
            let isTop = point.y >= bounds.height - borderThickness

            let isCornerLeft = point.x <= cornerSize
            let isCornerRight = point.x >= bounds.width - cornerSize
            let isCornerBottom = point.y <= cornerSize
            let isCornerTop = point.y >= bounds.height - cornerSize

            if isCornerLeft && isCornerTop { return .topLeft }
            if isCornerRight && isCornerTop { return .topRight }
            if isCornerLeft && isCornerBottom { return .bottomLeft }
            if isCornerRight && isCornerBottom { return .bottomRight }

            if isLeft { return .left }
            if isRight { return .right }
            if isTop { return .top }
            if isBottom { return .bottom }

            return nil
        }

        override func mouseDown(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            guard let window, let edge = resizeEdge(at: point) else {
                super.mouseDown(with: event)
                return
            }

            let initialFrame = window.frame
            let initialMouse = NSEvent.mouseLocation
            let minWidth = ScratchpadView.minimumSize.width
            let minHeight = ScratchpadView.minimumSize.height

            while true {
                guard let nextEvent = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else { break }
                if nextEvent.type == .leftMouseUp { break }

                let currentMouse = NSEvent.mouseLocation
                let deltaX = currentMouse.x - initialMouse.x
                let deltaY = currentMouse.y - initialMouse.y

                var newFrame = initialFrame

                switch edge {
                case .left:
                    let clampedDeltaX = min(deltaX, initialFrame.width - minWidth)
                    newFrame.origin.x = initialFrame.origin.x + clampedDeltaX
                    newFrame.size.width = initialFrame.width - clampedDeltaX

                case .right:
                    newFrame.size.width = max(minWidth, initialFrame.width + deltaX)

                case .top:
                    newFrame.size.height = max(minHeight, initialFrame.height + deltaY)

                case .bottom:
                    let clampedDeltaY = min(deltaY, initialFrame.height - minHeight)
                    newFrame.origin.y = initialFrame.origin.y + clampedDeltaY
                    newFrame.size.height = initialFrame.height - clampedDeltaY

                case .topLeft:
                    let clampedDeltaX = min(deltaX, initialFrame.width - minWidth)
                    newFrame.origin.x = initialFrame.origin.x + clampedDeltaX
                    newFrame.size.width = initialFrame.width - clampedDeltaX
                    newFrame.size.height = max(minHeight, initialFrame.height + deltaY)

                case .topRight:
                    newFrame.size.width = max(minWidth, initialFrame.width + deltaX)
                    newFrame.size.height = max(minHeight, initialFrame.height + deltaY)

                case .bottomLeft:
                    let clampedDeltaX = min(deltaX, initialFrame.width - minWidth)
                    let clampedDeltaY = min(deltaY, initialFrame.height - minHeight)
                    newFrame.origin.x = initialFrame.origin.x + clampedDeltaX
                    newFrame.size.width = initialFrame.width - clampedDeltaX
                    newFrame.origin.y = initialFrame.origin.y + clampedDeltaY
                    newFrame.size.height = initialFrame.height - clampedDeltaY

                case .bottomRight:
                    let clampedDeltaY = min(deltaY, initialFrame.height - minHeight)
                    newFrame.size.width = max(minWidth, initialFrame.width + deltaX)
                    newFrame.origin.y = initialFrame.origin.y + clampedDeltaY
                    newFrame.size.height = initialFrame.height - clampedDeltaY
                }

                window.setFrame(newFrame, display: true, animate: false)
            }
        }
    }
}
