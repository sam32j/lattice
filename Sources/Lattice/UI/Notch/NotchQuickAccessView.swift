// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Only the transition owns animation state. No timer or display link survives
/// the reveal, and a reversed transition cannot enable a departing button.
final class NotchQuickAccessMotion: ObservableObject {
    @Published private(set) var progress: CGFloat = 0
    @Published private(set) var interactive = false
    @Published private(set) var configuration = NotchQuickAccessConfiguration(side: .left, actions: [.explore])
    @Published private(set) var placements: [NotchQuickAccessPlacement] = []
    /// Each button's place on its side's layer, which the host sets on the
    /// island's edge and carries with it. A new island size moves the layer,
    /// not these, so only a new arrangement animates here.
    @Published private(set) var stagePlacements: [NotchQuickAccessPlacement] = []
    /// Where each side's layer sits on the stage, and the size of each.
    private(set) var origins: [NotchQuickAccessSide: CGPoint] = [:]
    private(set) var layerSize: CGSize = .zero
    /// Shared across all three side views during edit-mode drag so any side
    /// can highlight as a drop target while the carried button floats above.
    @Published var draggedButtonID: UUID?
    /// The layout as it would be if the carried button were let go now.
    @Published private(set) var dropPreview: NotchQuickAccessDropPreview?
    private var body: CGRect = .zero
    private var headerTop: CGFloat = 0
    var stageToScreen: ((CGPoint) -> CGPoint?)?
    weak var sourceWindow: NSWindow?

    /// Follows a carried button. True when it would now land somewhere new.
    @discardableResult
    func previewDrop(of id: UUID, at point: CGPoint) -> Bool {
        guard let target = NotchQuickAccessLayout.dropDestination(for: id, at: point, in: placements) else {
            endDropPreview()
            return false
        }
        guard dropPreview?.side != target.side || dropPreview?.index != target.index else { return false }
        var configuration = NotchQuickAccessConfiguration.stored()
        configuration.move(id, to: target.side, at: target.index)
        let values = NotchQuickAccessLayout.placements(NotchQuickAccessEditing.addingPlaceholders(to: configuration),
                                                       body: body, headerTop: headerTop)
        dropPreview = NotchQuickAccessDropPreview(
            side: target.side, index: target.index,
            placements: Dictionary(uniqueKeysWithValues: values.map { ($0.id, $0.relative(to: origins[$0.side] ?? .zero)) }))
        return true
    }

    func endDropPreview() {
        if dropPreview != nil { dropPreview = nil }
    }

    /// One side's buttons as its layer draws them.
    func layerPlacements(for side: NotchQuickAccessSide) -> [NotchQuickAccessPlacement] {
        stagePlacements.filter { $0.side == side }
    }
    private var visible = false
    private var generation = 0

    func configure(_ configuration: NotchQuickAccessConfiguration, body: CGRect, headerTop: CGFloat,
                   origins: [NotchQuickAccessSide: CGPoint], layerSize: CGSize, animated: Bool) {
        let values = NotchQuickAccessLayout.placements(configuration, body: body, headerTop: headerTop)
        let staged = values.map { $0.relative(to: origins[$0.side] ?? .zero) }
        // A preview is placed for the island it was worked out on. Once that
        // changes, the next move of the carried button works out a new one.
        if self.body != body || self.headerTop != headerTop || self.origins != origins { endDropPreview() }
        self.origins = origins
        self.layerSize = layerSize
        self.body = body
        self.headerTop = headerTop
        guard self.configuration != configuration || placements != values || stagePlacements != staged else { return }
        placements = values
        let animation: Animation? = animated && visible ? .spring(duration: 0.36, bounce: 0.14) : nil
        withAnimation(animation) {
            self.configuration = configuration
            stagePlacements = staged
        }
    }

    var hoverRects: [CGRect] {
        NotchQuickAccessSide.allCases.compactMap { side in
            let values = placements.filter { $0.side == side }
            guard let first = values.first else { return nil }
            return NotchQuickAccessLayout.hoverRect(count: values.count, edge: first.edge, top: first.top, side: side)
        }
    }

    func setVisible(_ visible: Bool, animated: Bool, delay: TimeInterval = 0) {
        guard self.visible != visible else { return }
        self.visible = visible
        generation += 1
        let token = generation
        interactive = false
        let apply = { [weak self] in
            guard let self, self.generation == token else { return }
            // They retract as the island begins to close, riding its edges in,
            // rather than holding the close back until they are gone.
            let animation: Animation? = animated
                ? (visible ? .spring(duration: 0.42, bounce: 0.16).delay(delay)
                    : .easeIn(duration: NotchQuickAccessLayout.withdrawalDuration))
                : nil
            withAnimation(animation, completionCriteria: .logicallyComplete) {
                self.progress = visible ? 1 : 0
            } completion: { [weak self] in
                guard let self, self.generation == token else { return }
                self.interactive = visible
            }
        }
        // When emerging, `configure(...)` often inserts new placements inside
        // the same disabled-actions CATransaction right before `setVisible(true)`.
        // Deferring the reveal animation by one runloop turn lets SwiftUI lay
        // out the circles at `progress == 0` (tucked inside the center island)
        // first, so left/right/bottom emerge symmetrically from the island.
        if animated && visible {
            DispatchQueue.main.async(execute: apply)
        } else {
            apply()
        }
    }

    /// The shown button under `point` on the stage, its remove badge
    /// included, with each side's layer drawn `shifts` from its place, as
    /// the island's motion or the fingers' pull carry it.
    func placement(at point: CGPoint, shifts: [NotchQuickAccessSide: CGSize]) -> NotchQuickAccessPlacement? {
        guard interactive else { return nil }
        return placements.first { value in
            let shift = shifts[value.side] ?? .zero
            let point = CGPoint(x: point.x - shift.width, y: point.y - shift.height)
            let center = value.center(progress: 1)
            if hypot(point.x - center.x, point.y - center.y) <= NotchQuickAccessLayout.diameter / 2 {
                return true
            }
            // During live editing the 18pt red remove badge protrudes 7pt
            // beyond the original circle. Native NSPanel hit-testing must
            // include the complete badge, not just the button's center.
            guard NotchService.shared.expanded, NotchService.shared.selected == .hub,
                  LatticeHubService.shared.isEditing,
                  NotchQuickAccessEditing.placeholderSide(for: value.button.id) == nil else { return false }
            let badge = CGPoint(x: center.x + NotchQuickAccessLayout.diameter / 2 + 7 - 9,
                                y: center.y - NotchQuickAccessLayout.diameter / 2 - 7 + 9)
            return hypot(point.x - badge.x, point.y - badge.y) <= 9
        }
    }
}

/// Where every button would stand once a carried one lands, each on its own
/// side's layer.
struct NotchQuickAccessDropPreview: Equatable {
    let side: NotchQuickAccessSide
    let index: Int
    let placements: [UUID: NotchQuickAccessPlacement]

    func centers(on side: NotchQuickAccessSide) -> [CGPoint] {
        placements.values.filter { $0.side == side }.map { $0.center(progress: 1) }
    }
}

/// One side's buttons. Each side is drawn on its own layer, which the host
/// moves with the island's edge on Core Animation, frame for frame with the
/// island however busy the main thread is.
struct NotchQuickAccessView: View {
    @ObservedObject var service: NotchService
    @ObservedObject var motion: NotchQuickAccessMotion
    let side: NotchQuickAccessSide
    /// The island's backdrop, kept for the host's signature; the buttons
    /// carry their own glass and follow the island through `motion`.
    let backdrop: NotchBackdropPresentation
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var microphone = MicMuteService.shared
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @ObservedObject private var launcher = LatticeHubService.shared
    @ObservedObject private var toggles = QuickTogglesService.shared
    @ObservedObject private var brightness = BrightnessService.shared
    @ObservedObject private var camera = CameraPreviewService.shared
    @ObservedObject private var cleaning = CleaningModeManager.shared
    @State private var suppressNextTap = false
    var body: some View {
        let placements = motion.layerPlacements(for: side)
        ZStack(alignment: .topLeading) {
            dropGuide(placements)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            ForEach(placements) { placement in
                // One container per button keeps its identity across the
                // edit mode change: only its look crossfades, while the
                // emerging transition belongs to buttons added or removed.
                ZStack {
                    if liveEditing {
                        editingBubble(placement)
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    } else {
                        bubble(placement.button)
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }
                }
                .animation(.smooth(duration: 0.24), value: liveEditing)
                // Each button diffuses out of the island's edge, just
                // outside it, rather than sliding out from behind it.
                .modifier(NotchQuickAccessDiffusion(amount: 1 - motion.progress))
                .opacity(dragOpacity(of: placement))
                .position(center(of: placement))
                .transition(emergenceTransition(for: placement))
                .zIndex(motion.draggedButtonID == placement.id ? 1 : 0)
            }
        }
        .animation(.spring(duration: 0.28, bounce: 0.12), value: motion.dropPreview)
        .animation(.easeOut(duration: 0.16), value: motion.draggedButtonID == nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .coordinateSpace(name: "liveQuickAccessStage")
        .environment(\.colorScheme, .dark)
        .environment(\.notchPresentation, true)
        .foregroundStyle(.white)
        .tint(.white)
        .allowsHitTesting(motion.interactive)
        .focusEffectDisabled()
        .accessibilityHidden(!motion.interactive)
        .onChange(of: liveEditing) { _, editing in
            if !editing {
                service.quickAccessEditingPopoverID = nil
                motion.draggedButtonID = nil
                motion.endDropPreview()
                NotchQuickAccessDragOverlay.shared.dismissImmediately()
            }
        }
    }

    private var liveEditing: Bool {
        launcher.isEditing && service.expanded && service.selected == .hub
    }

    /// A button added while the others show, as the editing slots are,
    /// diffuses out of the island's edge on its own side, and one removed is
    /// drawn back into it. It grows and shrinks about its own centre: about
    /// its layer's, it slid in from far below.
    private func emergenceTransition(for placement: NotchQuickAccessPlacement) -> AnyTransition {
        let travel = NotchQuickAccessLayout.emergenceTravel
        let offset: CGSize = switch placement.side {
        case .left: CGSize(width: travel, height: 0)
        case .right: CGSize(width: -travel, height: 0)
        case .bottom: CGSize(width: 0, height: -travel)
        }
        let centre = placement.center(progress: 1)
        let size = motion.layerSize
        let anchor = size.width > 0 && size.height > 0
            ? UnitPoint(x: centre.x / size.width, y: centre.y / size.height) : .center
        // Its own animation, so a button added or removed with a new island
        // size still emerges, while its place follows the island without one.
        return AnyTransition.modifier(active: NotchQuickAccessDiffusion(amount: 1, offset: offset, anchor: anchor),
                                      identity: NotchQuickAccessDiffusion(amount: 0, offset: offset, anchor: anchor))
            .animation(.spring(duration: 0.42, bounce: 0.14))
    }

    @ViewBuilder
    private func editingBubble(_ placement: NotchQuickAccessPlacement) -> some View {
        let button = placement.button
        let isSlot = NotchQuickAccessEditing.placeholderSide(for: button.id) != nil
        let isDragged = motion.draggedButtonID == button.id
        return ZStack(alignment: .topTrailing) {
            Button { service.quickAccessEditingPopoverID = button.id } label: {
                LatticeSymbol(isSlot ? "plus" : (button.action?.symbol ?? "questionmark"))
                    .font(.system(size: 17, weight: isSlot ? .semibold : .medium))
                    .frame(width: NotchQuickAccessLayout.diameter, height: NotchQuickAccessLayout.diameter)
                    .modifier(NotchQuickAccessButtonSurface(tint: isSlot ? .blue : nil))
                    .contentShape(Circle())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: NotchQuickAccessLayout.diameter / 2))
            .focusEffectDisabled()
            .accessibilityLabel(isSlot
                ? "\(FeatureStrings.notchEditor(l10n.language).addButton) · \(sideName(button.side))"
                : "\(FeatureStrings.notchEditor(l10n.language).editButton) · \(button.action?.title(l10n) ?? button.label)")
            .popover(isPresented: Binding(
                get: { service.quickAccessEditingPopoverID == button.id },
                set: { if !$0, service.quickAccessEditingPopoverID == button.id { service.quickAccessEditingPopoverID = nil } }
            )) {
                NotchQuickActionPicker(selected: isSlot ? nil : button.action) { action in
                    var configuration = NotchQuickAccessConfiguration.stored()
                    if let side = NotchQuickAccessEditing.placeholderSide(for: button.id) {
                        guard configuration.hasRoom(on: side) else { return }
                        configuration.buttons.append(NotchQuickButton(action: action, side: side))
                    } else if let index = configuration.buttons.firstIndex(where: { $0.id == button.id }) {
                        configuration.buttons[index].actionID = action.id
                    }
                    saveEditingConfiguration(configuration)
                    service.quickAccessEditingPopoverID = nil
                }
            }
            if !isSlot {
                Button {
                    var configuration = NotchQuickAccessConfiguration.stored()
                    configuration.buttons.removeAll { $0.id == button.id }
                    saveEditingConfiguration(configuration)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 18, height: 18)
                        .foregroundStyle(.white)
                        .background(.red, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 9))
                .focusEffectDisabled()
                .accessibilityLabel("\(FeatureStrings.notchEditor(l10n.language).removeButton) · \(button.action?.title(l10n) ?? button.label)")
                .offset(x: 7, y: -7)
            }
        }
        .opacity(isDragged ? 0 : 1)
        .highPriorityGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("liveQuickAccessStage"))
                .onChanged { value in
                    guard !isSlot else { return }
                    service.quickAccessEditingPopoverID = nil
                    let origin = motion.origins[side] ?? .zero
                    let stagePoint = CGPoint(x: value.location.x + origin.x, y: value.location.y + origin.y)
                    let screenCenter = NSEvent.mouseLocation
                    if motion.draggedButtonID != button.id {
                        motion.draggedButtonID = button.id
                        NotchQuickAccessDragOverlay.shared.begin(
                            symbol: button.action?.symbol ?? "questionmark",
                            screenCenter: screenCenter,
                            sourceWindow: motion.sourceWindow)
                    } else {
                        NotchQuickAccessDragOverlay.shared.move(to: screenCenter)
                    }
                    if motion.previewDrop(of: button.id, at: stagePoint) { service.provideHapticFeedback() }
                }
                .onEnded { value in
                    guard !isSlot else { return }
                    let origin = motion.origins[side] ?? .zero
                    let stagePoint = CGPoint(x: value.location.x + origin.x, y: value.location.y + origin.y)
                    moveEditingButton(button, to: stagePoint)
                    motion.endDropPreview()
                    let landedStage = motion.placements.first(where: { $0.button.id == button.id })?.center(progress: 1)
                    let landedScreen = landedStage.flatMap { motion.stageToScreen?($0) }
                    NotchQuickAccessDragOverlay.shared.finish(landingAt: landedScreen) {
                        if motion.draggedButtonID == button.id {
                            motion.draggedButtonID = nil
                        }
                    }
                }
        )
        .accessibilityIdentifier(isSlot ? "notch.quickAccess.add.\(button.side.rawValue)" : "notch.quickAccess.edit.\(button.id.uuidString)")
    }

    private func sideName(_ side: NotchQuickAccessSide) -> String {
        let strings = FeatureStrings.notchMascot(l10n.language)
        switch side {
        case .left: return strings.left
        case .right: return strings.right
        case .bottom: return FeatureStrings.notchEditor(l10n.language).bottom
        }
    }

    /// Drawn while a button is carried: the ground each side offers it, the
    /// one it would land on lit, and an outline of the button at its place.
    @ViewBuilder
    private func dropGuide(_ placements: [NotchQuickAccessPlacement]) -> some View {
        if liveEditing, let dragged = motion.draggedButtonID {
            let targeted = motion.dropPreview?.side == side
            let accepts = NotchQuickAccessLayout.accepts(dragged, on: side, in: motion.placements)
            let previewed = motion.dropPreview?.centers(on: side)
            if let zone = NotchQuickAccessLayout.dropZone(
                centers: previewed ?? placements.map { $0.center(progress: 1) }) {
                let shape = RoundedRectangle(cornerRadius: NotchQuickAccessLayout.diameter / 2
                                             + NotchQuickAccessLayout.dropZonePadding, style: .continuous)
                shape.fill(targeted ? Color.blue.opacity(0.28) : Color.black.opacity(0.22))
                    .overlay {
                        shape.strokeBorder(targeted ? Color.blue : Color.white.opacity(0.45),
                                           style: StrokeStyle(lineWidth: 1.5, dash: targeted ? [] : [5, 4]))
                    }
                    .frame(width: zone.width, height: zone.height)
                    .position(x: zone.midX, y: zone.midY)
                    .opacity(accepts ? 1 : 0)
                    .transition(.opacity)
            }
            // Off every side, it goes back to where it was picked up.
            if let landing = motion.dropPreview == nil
                ? placements.first(where: { $0.id == dragged })?.center(progress: 1)
                : (targeted ? motion.dropPreview?.placements[dragged]?.center(progress: 1) : nil) {
                Circle()
                    .strokeBorder(targeted ? Color.white : Color.white.opacity(0.55),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: NotchQuickAccessLayout.diameter, height: NotchQuickAccessLayout.diameter)
                    .position(landing)
                    .transition(.opacity)
            }
        }
    }

    /// Where a button stands now: moved aside while another is about to land.
    private func center(of placement: NotchQuickAccessPlacement) -> CGPoint {
        if placement.id != motion.draggedButtonID, let moved = motion.dropPreview?.placements[placement.id] {
            return moved.center(progress: motion.progress)
        }
        return placement.center(progress: motion.progress)
    }

    /// A side with no room fades back while a button is carried, and a free
    /// place about to be taken gives way to it.
    private func dragOpacity(of placement: NotchQuickAccessPlacement) -> Double {
        guard liveEditing, let dragged = motion.draggedButtonID, placement.id != dragged else { return 1 }
        if let preview = motion.dropPreview, preview.placements[placement.id] == nil { return 0 }
        return NotchQuickAccessLayout.accepts(dragged, on: side, in: motion.placements) ? 1 : 0.4
    }

    private func moveEditingButton(_ button: NotchQuickButton, to point: CGPoint) {
        guard let target = NotchQuickAccessLayout.dropDestination(for: button.id, at: point, in: motion.placements)
        else { return }
        var configuration = NotchQuickAccessConfiguration.stored()
        configuration.move(button.id, to: target.side, at: target.index)
        saveEditingConfiguration(configuration)
    }

    private func saveEditingConfiguration(_ configuration: NotchQuickAccessConfiguration) {
        UserDefaults.standard.set(configuration.sanitized().encoded, forKey: DefaultsKey.notchQuickAccessLayout)
        service.refreshPresentation(animated: true)
    }

    private func bubble(_ button: NotchQuickButton) -> some View {
        let action = button.action ?? .explore
        let selected: Bool = {
            if action == .explore { return service.selected == .hub && launcher.activeUtility == nil }
            if action == .pin { return service.pinned }
            if action == .control(.keepAwake) { return awake.isActive }
            if action == .control(.microphone) { return microphone.isMuted }
            if action == .control(.recording) { return recorder.isRecording }
            if case .module(let module) = action {
                if module == .hub { return service.selected == .hub && launcher.activeUtility == nil }
                return service.selected == module
            }
            if case .utility(let utility) = action {
                return utility.isSelected(selectedModule: service.selected,
                                          matchesHubItem: launcher.activeUtility == utility.hubItem,
                                          availableModules: service.modules)
            }
            if case .quickControl(let control) = action {
                let _ = (toggles.systemAppearanceIsDark, toggles.hiddenFilesShown, toggles.desktopIconsShown,
                         brightness.keyboardLightEnabled, camera.isVisible, camera.isEmbeddedPresented, cleaning.isActive)
                return control.hubControl.isActive(colorScheme: .dark)
            }
            return false
        }()
        var actionTitle = action.title(l10n)
        var symbol = action.symbol
        switch action {
        case .explore: symbol = "house"
        case .pin:
            actionTitle = service.pinned ? FeatureStrings.notch(l10n.language).unpin : FeatureStrings.notch(l10n.language).pin
            if service.pinned { symbol = "pin.fill" }
        case .control(.microphone):
            actionTitle = microphone.isMuted ? l10n.s.micUnmuteName : l10n.s.micMuteName
            symbol = microphone.controlSymbol
        case .control(.keepAwake) where awake.isActive: symbol = "bolt.fill"
        case .control(.recording) where recorder.isRecording: symbol = "stop.circle.fill"
        case .quickControl(let control):
            actionTitle = control.hubControl.title(l10n: l10n, colorScheme: .dark)
            symbol = control.hubControl.icon(colorScheme: .dark)
        default: break
        }
        let title = button.label.isEmpty ? actionTitle : button.label
        let warning = action == .control(.microphone) ? microphone.warning?.message : nil
        return Button {
            if suppressNextTap {
                suppressNextTap = false
                return
            }
            service.activateQuickAction(action)
        } label: {
            Group {
                if action == .control(.microphone) {
                    AnimatedMicMuteSymbol(muted: microphone.isMuted, warning: microphone.warning != nil,
                                          fontSize: 17, weight: .medium)
                        .foregroundStyle(microphone.warning != nil ? Color.orange : .primary)
                } else {
                    LatticeSymbol(symbol)
                        .font(.system(size: 17, weight: .medium))
                }
            }
                .frame(width: NotchQuickAccessLayout.diameter, height: NotchQuickAccessLayout.diameter)
                .modifier(NotchQuickAccessButtonSurface(selected: selected))
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: NotchQuickAccessLayout.diameter / 2))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    suppressNextTap = true
                    if service.selected != .hub || launcher.activeUtility != nil {
                        launcher.activeUtility = nil
                        service.select(.hub)
                    }
                    withAnimation(.easeInOut(duration: 0.22)) {
                        launcher.isEditing = true
                    }
                }
        )
        .focusEffectDisabled()
        .help(warning ?? title)
        .accessibilityLabel(title)
        .accessibilityValue(warning ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("notch.quickAccess.\(button.id.uuidString)")
    }
}

/// Floating borderless overlay panel that carries a Quick Access button while
/// it is dragged in edit mode, so it stays visible anywhere on screen instead
/// of being clipped by the island window's bounds.
@MainActor
private final class NotchQuickAccessDragOverlay {
    static let shared = NotchQuickAccessDragOverlay()
    private static let panelSize: CGFloat = 88

    private var panel: NSPanel?
    private var generation = 0

    func begin(symbol: String, screenCenter: CGPoint, sourceWindow: NSWindow?) {
        generation += 1
        let panel = ensurePanel()
        if let sourceWindow {
            panel.level = NSWindow.Level(rawValue: sourceWindow.level.rawValue + 1)
        }
        let view = ZStack {
            LatticeSymbol(symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: NotchQuickAccessLayout.diameter, height: NotchQuickAccessLayout.diameter)
                .background(Color(white: 0.16, opacity: 0.94), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75))
                .scaleEffect(1.14)
                .shadow(color: .black.opacity(0.42), radius: 10, y: 4)
        }
        .frame(width: Self.panelSize, height: Self.panelSize)
        .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(x: 0, y: 0, width: Self.panelSize, height: Self.panelSize)
        panel.contentView = host
        panel.alphaValue = 1
        panel.setFrameOrigin(origin(for: screenCenter))
        panel.orderFrontRegardless()
    }

    func move(to screenCenter: CGPoint) {
        panel?.setFrameOrigin(origin(for: screenCenter))
    }

    func finish(landingAt screenCenter: CGPoint?, completion: @escaping () -> Void) {
        generation += 1
        let token = generation
        guard let panel, panel.isVisible, let screenCenter else {
            dismissImmediately()
            completion()
            return
        }
        let targetOrigin = origin(for: screenCenter)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().setFrameOrigin(targetOrigin)
        }, completionHandler: { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.panel?.orderOut(nil)
                completion()
            }
        })
    }

    func dismissImmediately() {
        generation += 1
        panel?.orderOut(nil)
    }

    private func origin(for screenCenter: CGPoint) -> CGPoint {
        CGPoint(x: screenCenter.x - Self.panelSize / 2, y: screenCenter.y - Self.panelSize / 2)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let created = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: Self.panelSize, height: Self.panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = false
        created.ignoresMouseEvents = true
        created.hidesOnDeactivate = false
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        created.level = .screenSaver
        panel = created
        return created
    }
}

/// Every floating button's surface: the island's dark tinted glass, so it
/// reads as glass over whatever lies beside the island and its white glyph
/// keeps its contrast. The add slots wear the same glass tinted blue.
private struct NotchQuickAccessButtonSurface: ViewModifier {
    var selected = false
    var tint: Color? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let circle = Circle()
        Group {
            if reduceTransparency {
                content.background(tint.map { $0.opacity(0.85) } ?? Color(white: selected ? 0.22 : 0.15), in: circle)
            } else if let tint {
                content.modifier(NotchTintedGlass(shape: circle, tint: tint, tintOpacity: 0.55))
            } else {
                content.modifier(NotchTintedGlass(shape: circle, emphasis: selected ? 1 : 0))
            }
        }
        // Glass drawn behind the window's content is not its own pixels at
        // the window server: a faint fill keeps a click anywhere in the
        // circle from passing to the app behind, not just on the glyph.
        .background(Color.black.opacity(0.02), in: circle)
        .overlay {
            if selected || contrast == .increased {
                circle.strokeBorder(Color.white.opacity(selected ? 0.5 : 0.24), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// How far a button still is from shown: smaller, blurred and faint, and
/// for one added or removed on its own, drawn toward the island's edge.
private struct NotchQuickAccessDiffusion: ViewModifier {
    let amount: CGFloat
    var offset: CGSize = .zero
    var anchor: UnitPoint = .center

    func body(content: Content) -> some View {
        let amount = min(1, max(0, amount))
        content
            .scaleEffect(1 - 0.45 * amount, anchor: anchor)
            .blur(radius: 7 * amount)
            .opacity(Double(1 - amount))
            .offset(x: offset.width * amount, y: offset.height * amount)
    }
}

extension NotchQuickAction {
    var symbol: String {
        switch self {
        case .explore: return "house"
        case .settings: return "gearshape"
        case .pin: return "pin"
        case .module(let module): return module.symbol
        case .control(let item): return item.symbol
        case .utility(let tool): return tool.symbol
        case .quickControl(let control): return control.hubControl.icon(colorScheme: .dark)
        }
    }

    func title(_ l10n: L10n) -> String {
        switch self {
        case .explore: return SettingsFollowupStrings.text(.allTools, l10n.language)
        case .settings: return l10n.s.menuSettings
        case .pin: return FeatureStrings.notch(l10n.language).pin
        case .module(let module): return module.title(l10n.language)
        case .control(let item): return item.title(l10n)
        case .utility(let tool): return tool.hubItem.title(language: l10n.language)
        case .quickControl(let control): return control.hubControl.title(l10n: l10n, colorScheme: .dark)
        }
    }
}

extension NotchQuickUtility {
    var hubItem: LatticeHubItem {
        switch self {
        case .recentCaptures: return .recentCaptures
        case .shelf: return .shelf
        case .textSnippets: return .textSnippets
        case .system: return .system
        case .deviceControls: return .deviceControls
        case .windowLayout: return .windowLayout
        case .media: return .media
        case .urlCleaner: return .urlCleaner
        case .appManager: return .appManager
        case .cleaner: return .cleaner
        case .killProcess: return .killProcess
        case .wallpaper: return .wallpaper
        case .videoDownloader: return .videoDownloader
        }
    }

    var symbol: String {
        switch self {
        case .recentCaptures: return "photo.stack"
        case .shelf: return "tray.full"
        case .textSnippets: return "text.append"
        case .system: return "cpu"
        case .deviceControls: return "slider.horizontal.3"
        case .windowLayout: return "rectangle.3.group"
        case .media: return LatticeSymbol.mediaSymbol
        case .urlCleaner: return "link"
        case .appManager: return LatticeSymbol.appManagerSymbol
        case .cleaner: return LatticeSymbol.cleanerSymbol
        case .killProcess: return "waveform.path.ecg"
        case .wallpaper: return "photo.tv"
        case .videoDownloader: return "lattice.video.downloader"
        }
    }
}

extension NotchQuickControl {
    var hubControl: HubControlAction {
        switch self {
        case .darkMode: return .darkMode
        case .keyboardLight: return .keyboardLight
        case .hiddenFiles: return .hiddenFiles
        case .desktopIcons: return .desktopIcons
        case .cameraPreview: return .cameraPreview
        case .cleaningMode: return .cleaningMode
        case .ejectDisks: return .ejectDisks
        case .emptyTrash: return .emptyTrash
        case .lockScreen: return .lockScreen
        case .displayOff: return .displayOff
        case .screenSaver: return .screenSaver
        }
    }
}

extension NotchControlItem {
    func title(_ l10n: L10n) -> String {
        switch self {
        case .volume: return FeatureStrings.notch(l10n.language).volume
        case .brightness: return FeatureStrings.notch(l10n.language).brightness
        case .keyboardLight: return FeatureStrings.brightness(l10n.language).keyboardLight
        case .keepAwake: return l10n.s.keepAwakeTitle
        case .microphone: return l10n.s.micMuteName
        case .screenshot: return FeatureStrings.recentCaptures(l10n.language).screenshot
        case .recording: return FeatureStrings.recorder(l10n.language).pageTitle
        case .speedTest: return l10n.s.speedTestRun
        case .mixer: return l10n.s.mixerSection
        case .commandBar: return FeatureStrings.commandBar(l10n.language).pageTitle
        case .scratchpad: return FeatureStrings.scratchpad(l10n.language).pageTitle
        case .music: return NotchModule.music.title(l10n.language)
        case .timer: return NotchModule.timer.title(l10n.language)
        case .calendar: return NotchModule.calendar.title(l10n.language)
        }
    }
}
