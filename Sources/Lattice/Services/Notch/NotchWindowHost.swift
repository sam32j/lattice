// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import QuartzCore

struct NotchFileDropActions {
    let canAccept: (NSPasteboard) -> Bool
    let enter: (NSPasteboard) -> Void
    let accept: (NSPasteboard) -> Bool
    let exit: () -> Void
    var update: ((CGPoint) -> Bool)? = nil
    var prepareAcceptance: (() -> Void)? = nil
}

/// `depart` keeps the leaving content on screen while the shape closes
/// around it, fading out before the next content takes its place.
/// `afterMorph` hides content while the pill morphs across the camera /
/// system island and fades it in once the silhouette arrives in place.
enum NotchContentTransition { case none, reveal, dismiss, depart, replace, page, afterMorph }

/// The window reserves the transition's bounds once. Core Animation moves
/// the silhouette independently of SwiftUI layout and the application run loop.
final class NotchWindowHost: NSObject, CAAnimationDelegate {
    let panel: NotchPanel
    private let canvas: NotchCanvas
    private let quickAccessContainer: NotchQuickAccessContainer?
    private var quickAccessConfiguration: NotchQuickAccessConfiguration?
    private var quickAccessNotchSize = CGSize.zero
    private var quickAccessAnimate = false
    private var currentGeometry: NotchGeometry
    private var appliedFrame = CGRect.zero
    private var animationGeneration = 0
    private(set) var isAnimating = false {
        didSet {
            guard isAnimating != oldValue else { return }
            OutgoingDrag.islandMoves(isAnimating)
#if LATTICE_DEVELOPMENT
            if isAnimating { NotchTrace.watchMainThread("motion") } else { NotchTrace.endWatch("motion") }
#endif
        }
    }
    private var hidesWhenSettled = false
    private var targetUsesGlass = false
    private enum GlassPreparation { case needed, waiting, done }
    private var glassPreparation = GlassPreparation.needed
    private var mouseEventsBeforeHide: Bool?
    private var frameProbe: NotchFrameProbe?
    private var missionControlTimer: Timer?
    private var concealedForMissionControl = false
    private var missionControlConcealmentHandled = false
    private var missionControlAlpha: CGFloat = 1
    private var missionControlFadeGeneration = 0
    private var missionControlShrinkGeneration = 0
    /// Where a Mission Control fade still running is headed.
    private var missionControlFadeTarget: CGFloat?
    private var missionControlMouseEvents = false
    private var desktopReadings = 0
    private var lastMissionControlCheck: TimeInterval = -.infinity
    private var lastMissionControlProbe: TimeInterval = -.infinity
    private var overviewWasVisible = false
    private static let overviewQueue = DispatchQueue(label: "io.github.sam32j.lattice.notch.overview", qos: .userInteractive)
    private var overviewRequested = false
    private var restoringFromMissionControl = false
    private var missionControlRestorationSize: CGSize?
    private var missionControlRestorationGeometry: NotchGeometry?
    private var missionControlRestorationUsesGlass = false
    var missionControlDidRestore: (() -> Void)?
    var missionControlDidConceal: (() -> Void)?
    private let overlaySpace = NotchOverlaySpace()
    private var concealedForFrameChange = false
    private var restoresKeyAfterFrameChange = false
    /// Ordered out so its frame can move to another display without the window
    /// server sliding the pixels that are on screen. A hide keeps the pending
    /// arrival until its callback can finish or a newer presentation takes over.
    private var relocationHidden = false
    private var relocationGeneration = 0
    private var restoresKeyAfterRelocation = false
    private var settledActions: [() -> Void] = []
    private(set) var targetSize: CGSize
    /// The lift reserved at the top of the panel while animating between
    /// different `surfaceLift` values, so lowering back down never clips.
    private var reservedTopLift: CGFloat = 0
    /// While hovering around a camera capsule, keep the panel's menu-bar hover
    /// envelope reserved so pointer-follow steps never stall on `setFrame`.
    private var keepHoverRoom = false
    /// Pointer-follow target queued while the initial hover-expansion spring
    /// is still running on the render server, applied seamlessly on settle.
    private var pendingHoverFollow: (size: CGSize, shift: CGFloat, lift: CGFloat)?
    /// When a hover last retargeted the expansion under way.
    /// Where the running motion's camera-lift inset began blending, when it does.
    private var motionInsetOrigin: (width: CGFloat, inset: CGFloat)?
    private(set) var resizeCount = 0
    private(set) var concealedFrameChanges = 0
    private(set) var missionControlFrameProbeCount = 0

    init(content: AnyView, geometry: NotchGeometry, size: CGSize,
         background: (NotchBackdropPresentation) -> AnyView = { _ in AnyView(Color.black) },
         quickAccess: ((NotchQuickAccessMotion, NotchBackdropPresentation, NotchQuickAccessSide) -> AnyView)? = nil) {
        targetSize = size
        currentGeometry = geometry
        reservedTopLift = geometry.surfaceLift
        panel = NotchPanel(contentRect: geometry.frame(for: size),
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        let mainCanvas = NotchCanvas(content: content, background: background, size: size)
        canvas = mainCanvas
        quickAccessContainer = quickAccess.map { NotchQuickAccessContainer(canvas: mainCanvas, content: $0) }
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.hasShadow = false
        if NotchLockScreenService.shared.isHandingOff { panel.alphaValue = 0 }
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        // Hover-opened islands deliberately leave the app underneath as key.
        // Still receive pointer movement so its stale text/resize cursor does
        // not show through the interactive Island.
        panel.acceptsMouseMovedEvents = true
        panel.nonKeyCursorSurfaceContains = { [weak self] windowPoint in
            guard let self else { return false }
            return self.contains(self.panel.convertPoint(toScreen: windowPoint))
        }
        panel.blocksFirstResponder = { [weak self] view in
            guard let stage = self?.quickAccessContainer?.quickView else { return false }
            return view.isDescendant(of: stage)
        }
        panel.level = NotchPanel.normalLevel
        // Stationary keeps the island in place when the desktop is revealed,
        // where files are dragged onto it; a transient overlay is swept away
        // with the windows. The two behaviors are mutually exclusive, and the
        // stationary one also slides with the desktop between Spaces; the
        // island's own Space, joined before it first shows, holds it in place.
        panel.collectionBehavior = NotchPanel.overlayCollectionBehavior
        panel.contentView = quickAccessContainer ?? canvas
        panel.setFrame(pixelAligned(geometry.frame(for: size)), display: false)
        canvas.islandMinX = { [weak self] size in self?.islandMinX(size) }
        canvas.islandMinY = { [weak self] in self?.islandMinY() ?? 0 }
        canvas.panelTopLift = { [weak self] in self?.panelTopLift() }
        // The floating buttons ride the island's edges frame by frame, from
        // the same timeline its silhouette is drawn from.
        canvas.stageCentreX = { [weak self] in
            guard let self else { return nil }
            return self.currentGeometry.screen.midX - self.panel.frame.minX - self.canvas.convert(CGPoint.zero, to: nil).x
        }
        canvas.coveredCamera = { [weak self] in
            guard let self, self.currentGeometry.systemPillGap > 0, let camera = self.currentGeometry.physicalCamera else { return nil }
            let left = self.panel.frame.minX + self.canvas.convert(CGPoint.zero, to: nil).x
            return CGRect(x: camera.minX - left, y: self.panel.frame.maxY - camera.maxY,
                          width: camera.width, height: camera.height).insetBy(dx: 2, dy: 2)
        }
        canvas.cutoutWidth = { [weak self] in self?.currentGeometry.floats == true ? 0 : (self?.currentGeometry.cameraWidth ?? 0) }
        canvas.setFloatingGap(geometry.silhouetteGap, roundEnds: geometry.roundsEnds,
                              lift: (geometry.cameraLift, geometry.cameraWidth), openTop: geometry.openTopRadius)
        canvas.layoutSubtreeIfNeeded()
        appliedFrame = panel.frame
        overlaySpace?.add(panel)
        panel.visibilityDidChange = { [weak self] in
            self?.syncMissionControlMonitoring()
            self?.prepareGlass()
        }
    }

    /// Whether leaving content is fading out with the shape rather than hidden at once.
    var departsContent: Bool { canvas.departsContent }

    /// The view has swapped out the departed content; the next one fades in.
    func finishDeparture() { canvas.finishDeparture() }

    /// Temporary order-outs still belong to the current presentation.
    private var isPresented: Bool { panel.isVisible || concealedForFrameChange || relocationHidden }
    var isConcealedForMissionControl: Bool {
        // Media-key taps can ask from a worker thread. Never touch AppKit or
        // run the frame probe there; a panel being hidden cannot show feedback.
        guard Thread.isMainThread else { return concealedForMissionControl || hidesWhenSettled }
        // A hidden panel needs on-demand checks to detect Mission Control;
        // once concealed, its timer keeps watching for the desktop to return.
        if !panel.isVisible && !concealedForFrameChange { refreshMissionControlState() }
        return concealedForMissionControl
    }

    func blocksHoverReveal() -> Bool {
        // Check again at the hover deadline: Mission Control can start while
        // the pointer is waiting over the island's activation area.
        refreshMissionControlState(now: true)
        return concealedForMissionControl
    }

    func setMouseEventsIgnored(_ ignored: Bool) {
        // Capture controls can change their click-through policy while the
        // island is concealed or on its way out. Keep that policy for restore.
        if concealedForMissionControl { missionControlMouseEvents = ignored }
        if mouseEventsBeforeHide != nil { mouseEventsBeforeHide = ignored }
        let effective = ignored || concealedForMissionControl || hidesWhenSettled
        if panel.ignoresMouseEvents != effective { panel.ignoresMouseEvents = effective }
    }

    /// Fades the island out for the rest of a drag, with what is beneath it in
    /// reach, and back in. Core Animation runs both without the main thread,
    /// which the dragged picture needs to itself.
    func setSteppedAside(_ aside: Bool) {
        guard steppedAside != aside, let layer = panel.contentView?.layer else { return }
        steppedAside = aside
#if LATTICE_DEVELOPMENT
        NotchTrace.log("stepped aside=\(aside)")
#endif
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
        fade.toValue = aside ? 0 : 1
        fade.duration = aside ? 0.16 : 0.22
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        // Gone, it is left out of the picture altogether: the window server
        // goes on drawing the glass of a window that only looks clear.
        if !aside, asideHidesWindow {
            asideHidesWindow = false
            // Mission Control brings back what it hides itself.
            if !concealedForMissionControl { panel.alphaValue = 1 }
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.steppedAside, self.panel.alphaValue == 1, !self.concealedForMissionControl else { return }
            self.asideHidesWindow = true
            self.panel.alphaValue = 0
        }
        CATransaction.setDisableActions(true)
        layer.opacity = aside ? 0 : 1
        layer.add(fade, forKey: "notch.aside")
        CATransaction.commit()
        setMouseEventsIgnored(aside)
    }
    private var steppedAside = false
    private var asideHidesWindow = false

    /// Whether the window holds extra room below the island for a pull.
    private var pullReserved = false
    /// The deepest a pull may draw the island below its resting bottom, and
    /// how much wider; the window reserves this room while a pull lasts.
    static let pullRoom = CGSize(width: 72, height: 72)

    /// Draws the island pulled by the fingers: `height` points taller (or
    /// shorter, when negative), `widthScale` wider, its content stretched by
    /// `stretch` and blurred by `blur`, all of it `drop` points further
    /// down, as a bubble beside the system's island goes. A pull that `begins` while a resize
    /// moves (the hover the pointer set off on its way in) lands that resize
    /// at once and draws from its end; later steps wait out a resize, such as
    /// the open or close the pull itself committed.
    func setPull(height: CGFloat, widthScale: CGFloat, stretch: CGFloat, blur: CGFloat, begins: Bool = false,
                 drop: CGFloat = 0) {
        // Mission Control hides and restores the island with its own frames;
        // a pull would fight them.
        guard isPresented, !hidesWhenSettled, targetSize.width > 0, panel.isVisible,
              !concealedForMissionControl, !restoringFromMissionControl, !concealedForFrameChange else { return }
        // Only the hover's small nudge lands at once. Landing an open or a
        // close still under way jumped it to its end: a swipe back up just
        // after opening showed the island fully open, sharp and in glass for
        // a few frames before it closed. The pull waits it out instead, and
        // a commit carries the running motion on.
        if isAnimating, begins, (canvas.motionTravel ?? 0) <= Self.pullLandingTravel {
            animationGeneration += 1
            settle()
        }
        guard !isAnimating else { return }
        pendingHoverFollow = nil
        let floor = currentGeometry.stripHeight
        let size = CGSize(width: (targetSize.width * widthScale).rounded(),
                          height: max(min(floor, targetSize.height), (targetSize.height + height).rounded()))
        if !pullReserved, size.height > targetSize.height || size.width > targetSize.width {
            pullReserved = true
            let gutter: CGFloat = quickAccessConfiguration == nil ? 0 : NotchQuickAccessLayout.gutter
            let bottom = quickAccessBottomInset(for: targetSize, geometry: currentGeometry)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            canvas.stopHoverFollow()
            setFrame(mainSize: CGSize(width: targetSize.width + Self.pullRoom.width,
                                      height: targetSize.height + Self.pullRoom.height),
                     gutter: gutter, bottom: bottom)
            CATransaction.commit()
        } else if canvas.hasActiveHoverFollow {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            canvas.stopHoverFollow()
            canvas.updateGeometry()
            CATransaction.commit()
        }
        canvas.setPull(size: size, stretch: stretch, blur: blur,
                       drop: drop)
        // The buttons beside the island ride its edges instead of being
        // covered as it stretches toward them.
        // Pushed in as well as pulled out, so a swipe that closes it takes
        // the bottom row up with its edge.
        quickAccessContainer?.pull(to: size, placedFor: targetSize)
    }

    /// Lets go of a pull that did not open or close the island: it springs
    /// back, then the window gives up the room it held.
    func releasePull() {
        guard canvas.pulledSize != nil || pullReserved else { return }
        pendingHoverFollow = nil
        // The pull already stopped any follow. Stopping it again resets the
        // content's transform, and the spring back then read the content as
        // already at rest: it stood whole at once while the outline sprang.
        if canvas.hasActiveHoverFollow { canvas.stopHoverFollow() }
        quickAccessContainer?.releasePull(stretched: (canvas.pulledSize?.height ?? 0) > targetSize.height && canvas.pulledDrop == 0)
        canvas.releasePull { [weak self] in
            guard let self, self.pullReserved, !self.isAnimating, self.canvas.pulledSize == nil,
                  !self.concealedForMissionControl, !self.restoringFromMissionControl else { return }
            self.pullReserved = false
            let gutter: CGFloat = self.quickAccessConfiguration == nil ? 0 : NotchQuickAccessLayout.gutter
            let bottom = self.quickAccessBottomInset(for: self.targetSize, geometry: self.currentGeometry)
            let restoreSize: CGSize
            if self.keepHoverRoom, gutter == 0, bottom == 0 {
                let hoverTopLift = max(self.currentGeometry.surfaceLift,
                                       max(0, self.currentGeometry.floatingDrop - NotchHoverEmphasis.liftTopMargin))
                self.reservedTopLift = hoverTopLift
                let hoverMaxHeight = (self.currentGeometry.menuBarHeight - (self.currentGeometry.floatingDrop - hoverTopLift)).rounded(.up)
                restoreSize = NotchMotion.reservation(
                    CGSize(width: (self.targetSize.width + 44).rounded(.up), height: hoverMaxHeight),
                    centring: self.targetSize)
            } else {
                let topMargin = max(0, self.reservedTopLift - self.currentGeometry.surfaceLift)
                restoreSize = CGSize(width: self.targetSize.width, height: self.targetSize.height + topMargin)
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.setFrame(mainSize: restoreSize, gutter: gutter, bottom: bottom)
            CATransaction.commit()
        }
    }

    func setOutline(enabled: Bool, color: NSColor) {
        canvas.setOutline(enabled: enabled, color: color)
    }

    /// The companion stands in the window's own layer while it steps into a
    /// notice or back out, sliding from `from` to `to`, its centre's offset
    /// from the camera's, with its centre `baseline` below the top.
    /// `scale` grows or shrinks it on the way, as into or out of a notice,
    /// where it is drawn smaller. `trailsGrowth` starts it slowly, for a way
    /// out toward an edge the island is still growing to.
    /// `hop` lifts it in an arc on the way, as it hops back home.
    func bridgeMascot(look: NotchMascotLook, size: CGFloat, mood: NotchMascotMood, from: CGFloat, to: CGFloat,
                      baseline: CGFloat, duration: CFTimeInterval, scale: (from: CGFloat, to: CGFloat) = (1, 1),
                      trailsGrowth: Bool = false, hop: CGFloat = 0) {
        canvas.showMascotBridge(look: look, size: size, mood: mood, from: from, to: to, baseline: baseline,
                                duration: duration, scale: scale, trailsGrowth: trailsGrowth, hop: hop)
    }

    func endMascotBridge(fading: Bool = false) { canvas.hideMascotBridge(fading: fading) }

    func reactMascotBridge(_ event: NotchMascotReactionEvent, lift: CGFloat) {
        canvas.reactMascotBridge(event, lift: lift)
    }

    private func recordMissionControlRequest(size: CGSize?, geometry: NotchGeometry? = nil, usesGlass: Bool) {
        guard concealedForMissionControl else { return }
        missionControlRestorationSize = size.flatMap { $0.width > 0 && $0.height > 0 ? $0 : nil }
        // Kept for the restore only: the island on screen is still being
        // taken in where it was, and a notice dismissed as Mission Control
        // opens would otherwise move it sideways mid-shrink.
        if let geometry { missionControlRestorationGeometry = geometry }
        missionControlRestorationUsesGlass = missionControlRestorationSize != nil && usesGlass
        if staysInOverview { followSystemIslandInOverview() }
    }

    /// A newer move takes over a pending arrival. An attached dialog outranks
    /// a smooth move: ordering its panel out would cancel that dialog.
    func canRelocateOnScreen() -> Bool { isPresented && panel.attachedSheet == nil }

    /// Orders the panel out and commits that, so the frame that follows is
    /// applied offscreen. A frame change on a window that stays up is animated
    /// by the window server, and the island stretches from one display to the
    /// other. Returns whether it was on screen and still needs to come back.
    func orderOutForRelocation() -> Bool {
        guard canRelocateOnScreen() else { return false }
        relocationGeneration += 1
        guard !relocationHidden else { return true }
        relocationHidden = true
        restoresKeyAfterRelocation = panel.isKeyWindow || restoresKeyAfterFrameChange
        // A frame-change defer must not reveal this panel before it arrives.
        concealedForFrameChange = false
        restoresKeyAfterFrameChange = false
        // Before the order-out tells the bars the window is gone. Otherwise
        // they fall to dots and the wave pops back on when the window returns.
        panel.holdsWave = true
        panel.orderOut(nil)
        CATransaction.flush()
        return true
    }

    /// Brings back a window ordered out for a display change, once its content
    /// has been drawn for the display it is moving to.
    func orderFrontForRelocation() {
        guard relocationHidden else { return }
        guard !hidesWhenSettled else { cancelRelocation(); return }
        let generation = relocationGeneration
        // Lay the bars out while still away, then show them. Updating the wave
        // after the window is up leaves one frame of the pose it arrived with.
        panel.contentView?.layoutSubtreeIfNeeded()
        // Layout can synchronously hide, close or move the island again.
        guard relocationHidden, generation == relocationGeneration else { return }
        guard !hidesWhenSettled else { cancelRelocation(); return }
        let restoreKey = restoresKeyAfterRelocation
        relocationHidden = false
        restoresKeyAfterRelocation = false
        panel.orderFrontRegardless()
        CATransaction.flush()
        guard generation == relocationGeneration else { return }
        if restoreKey, panel.isVisible, !hidesWhenSettled { panel.makeKey() }
        panel.contentView?.releaseEqualizerPose()
        panel.holdsWave = false
    }

    /// Cancelling an arrival releases its temporary pose without showing it.
    /// Full screen is about to replace the content: it leaves as a still the
    /// closing island draws in.
    /// The largest resize a fresh pull may land at once: the hover's nudge.
    static let pullLandingTravel: CGFloat = 40

    /// The open island's page leaves as SwiftUI swaps it for the closed
    /// content, in a single frame, leaving an empty shell to shrink. A still
    /// of it fades and blurs out over the first part of the close instead,
    /// starting from how it is drawn now, even mid-arrival.
    func holdCollapsingContent() {
        canvas.clearPageTransitionSnapshot()
        guard panel.isVisible, panel.alphaValue > 0, !concealedForMissionControl, !relocationHidden,
              !hidesWhenSettled, !steppedAside, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
#if LATTICE_DEVELOPMENT
        let began = CACurrentMediaTime()
#endif
        canvas.departWithSnapshot(duration: 0.26, shrinks: true)
#if LATTICE_DEVELOPMENT
        NotchTrace.log("collapse snapshot \(Int((CACurrentMediaTime() - began) * 1000))ms")
#endif
    }

    /// Freezes what can be pictured of the current page, its text and header
    /// but no Liquid Glass, over the hosting view before SwiftUI replaces it
    /// with another module or a tool's subpage. The Hub's own pages fade live
    /// instead (`HubPageCrossfade`).
    func holdPageTransitionSnapshot() {
        guard panel.isVisible, panel.alphaValue > 0, !concealedForMissionControl, !relocationHidden,
              !hidesWhenSettled, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        canvas.holdPageTransitionSnapshot()
    }

    func holdDepartingContent() {
        guard panel.isVisible, panel.alphaValue > 0, !concealedForMissionControl, !relocationHidden,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        canvas.departWithSnapshot(duration: 0.6)
    }

    func cancelRelocation() {
        relocationGeneration += 1
        relocationHidden = false
        restoresKeyAfterRelocation = false
        panel.contentView?.releaseEqualizerPose()
        panel.holdsWave = false
    }

    /// The music wave on a copy that is about to be uncovered. Covered, its
    /// bars had stopped; drawing them now means the display shows the wave
    /// it already had, not dots that then jump.
    func holdWave() {
        panel.holdsWave = true
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.contentView?.refreshEqualizerMotion()
    }

    func releaseWave() { panel.holdsWave = false }

    /// Keeps a copy's bars from falling to dots while it is ordered out.
    /// Unlike `holdWave`, it does not lay the view out again: the screen the
    /// pointer is entering is already showing its wave, and a fresh layout
    /// there flickers those bars.
    func keepWave() { panel.holdsWave = true }

    /// Copies the bars already on `other` onto this window, so covering that
    /// wave does not change it for a frame.
    func matchWave(from other: NSView?) {
        guard let other, let content = panel.contentView else { return }
        let pose = other.collectEqualizerHeights()
        guard !pose.isEmpty else { return }
        content.layoutSubtreeIfNeeded()
        content.adoptEqualizerHeights(pose)
    }

    func hide(animated: Bool, transitionContent: NotchContentTransition = .depart) {
        recordMissionControlRequest(size: nil, geometry: currentGeometry, usesGlass: false)
        guard isPresented else { return }
        let animate = animated && !relocationHidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !hidesWhenSettled || !animate else { return }
        // Use the ordinary hide lifecycle even while out for a move. It saves
        // the mouse policy and settles content and controls before a later reveal.
        if relocationHidden {
            restoresKeyAfterRelocation = false
            panel.contentView?.releaseEqualizerPose()
        }
        // Beside the system's island, it merges into it.
        let target = currentGeometry.besideSystemIsland.map {
            currentGeometry.merged(into: $0, under: cameraGeometry?.physicalCamera)
        }
        present(size: target?.mergedSize ?? currentGeometry.hiddenSize,
                geometry: target ?? currentGeometry,
                animated: animate, transitionContent: .depart,
                hideWhenSettled: true, steady: target != nil, joinsSystemIsland: target != nil)
    }

    /// The content is laid out anew where it stays: only the island's
    /// outline moves about it, as a strip beside the system's island naming
    /// its song grows its words out to the left while its cover keeps still.
    private var contentHoldsPlace = false

    func present(size: CGSize, geometry: NotchGeometry, animated: Bool, transitionContent: NotchContentTransition = .none,
                 quickAccess: NotchQuickAccessConfiguration? = nil, revealFromHidden: Bool = false,
                 hideWhenSettled: Bool = false, usesGlass: Bool = false, steady: Bool = false,
                 preserveMissionControlRestoration: Bool = false, keepHoverRoom: Bool = false,
                 joinsSystemIsland: Bool = false, contentHoldsPlace: Bool = false) {
        self.contentHoldsPlace = contentHoldsPlace
        if !preserveMissionControlRestoration {
            recordMissionControlRequest(size: hideWhenSettled ? nil : size, geometry: geometry, usesGlass: usesGlass)
        }
        guard !concealedForMissionControl || restoringFromMissionControl || preserveMissionControlRestoration else { return }
        // Choosing the capsule or the notch redraws the island at once, even
        // at a size it already has.
        self.keepHoverRoom = keepHoverRoom && !hideWhenSettled
        pendingHoverFollow = nil
        canvas.setFloatingGap(geometry.silhouetteGap, roundEnds: geometry.roundsEnds,
                              lift: (geometry.cameraLift, geometry.cameraWidth), openTop: geometry.openTopRadius)
        hidesWhenSettled = hideWhenSettled
        if relocationHidden { panel.holdsWave = !hideWhenSettled }
        if hideWhenSettled {
            if mouseEventsBeforeHide == nil {
                mouseEventsBeforeHide = concealedForMissionControl ? missionControlMouseEvents : panel.ignoresMouseEvents
            }
            // The departing surface must already release the menu bar below it.
            panel.ignoresMouseEvents = true
        } else if let previous = mouseEventsBeforeHide {
            panel.ignoresMouseEvents = previous
            mouseEventsBeforeHide = nil
        }
        if concealedForMissionControl { panel.ignoresMouseEvents = true }
        canvas.updateContrast()
        let revealing = (revealFromHidden && !isPresented) || (restoringFromMissionControl && revealFromHidden)
        if isPresented || revealing {
            // Settle the probe on screen ahead of its first reading: a window
            // ordered in and sized in one flush has no previous bounds to animate from.
            let probe = frameProbe ?? NotchFrameProbe(collectionBehavior: panel.collectionBehavior)
            frameProbe = probe
            probe.attach(level: panel.level, screen: geometry.screen)
        }
        // Out of sight it takes its new shape at once.
        let canAnimate = animated && !relocationHidden && !steppedAside && panel.alphaValue > 0 && (isPresented || revealing)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
#if LATTICE_DEVELOPMENT
        NotchTrace.log("present \(size) from \(canvas.visibleSize ?? targetSize) animated=\(animated) can=\(canAnimate) reveal=\(revealing) steady=\(steady) holds=\(contentHoldsPlace) shift=\(currentGeometry.surfaceShift)->\(geometry.surfaceShift) room=\(keepHoverRoom) hide=\(hideWhenSettled) mc=\(concealedForMissionControl) restoring=\(restoringFromMissionControl) alpha=\(panel.alphaValue) visible=\(panel.isVisible) relocating=\(relocationHidden) anim=\(isAnimating)")
#endif
        let previousGutter = quickAccessConfiguration == nil ? 0 : NotchQuickAccessLayout.gutter
        let previousBottom = quickAccessBottomInset(for: targetSize, geometry: currentGeometry)
        let previousFrame = currentGeometry.frame(for: CGSize(width: targetSize.width + previousGutter * 2, height: targetSize.height + previousBottom))
        let withdrawing = !revealing && quickAccessConfiguration != nil && quickAccess == nil
        if revealing { quickAccessContainer?.motion.setVisible(false, animated: false) }
        quickAccessConfiguration = quickAccessContainer == nil ? nil : quickAccess
        quickAccessAnimate = canAnimate
        if quickAccessConfiguration != nil { quickAccessNotchSize = size }
        if withdrawing { quickAccessContainer?.motion.setVisible(false, animated: canAnimate) }
        let gutter = quickAccessConfiguration == nil ? 0 : NotchQuickAccessLayout.gutter
        let bottom = quickAccessBottomInset(for: size, geometry: geometry)
        let frame = geometry.frame(for: CGSize(width: size.width + gutter * 2, height: size.height + bottom))
        let changesFrame = revealing || relocationHidden || (hideWhenSettled && !canAnimate) || size != targetSize
            || frame != previousFrame || (!isAnimating && panel.frame != appliedFrame)
        targetUsesGlass = usesGlass
        if canvas.backdropPresentation.stripHeight != geometry.stripHeight {
            canvas.backdropPresentation.stripHeight = geometry.stripHeight
        }
        if canAnimate && changesFrame && (usesGlass || canvas.usesGlass) {
            // Glass closing into a black strip shuts as its page leaves, so the
            // empty shell never shows the windows beneath it; opening out of one
            // lets the glass in from the start, so no large black shape shows.
            let start = revealing
                ? (geometry.isNotched ? geometry.cameraHeight : 0)
                : canvas.visibleSize?.height ?? targetSize.height
            canvas.backdropPresentation.planFade(from: start, to: size.height, endsInGlass: usesGlass)
            canvas.updateCanvasBlack()
        }
        // A shape still moving keeps its glass until it settles, even when an
        // unanimated refresh lands meanwhile: a click in Settings closes the
        // island and the option it changes syncs preferences mid-close.
        canvas.setUsesGlass(usesGlass || (((canAnimate && changesFrame) || isAnimating) && canvas.usesGlass))
        guard changesFrame || transitionContent != .none else {
            currentGeometry = geometry
            configureQuickAccess()
            if !isAnimating { quickAccessContainer?.motion.setVisible(quickAccessConfiguration != nil, animated: canAnimate) }
            return
        }
        // A pull hands over only once a real resize or content transition takes
        // over, so an unchanged-size refresh (e.g. a timer tick) never cancels it.
        if canvas.pulledSize != nil || pullReserved {
            pullReserved = false
            canvas.endPull(handoff: true)
        }
        // The resize that takes over carries the buttons to their new places.
        // When closing (`quickAccess == nil`), let the withdrawing toolbar fade
        // from its pulled position instead of springing back down first.
        // The motion starts from the island as the fingers left it, so the
        // layers it carries take the pull over in the same frame.
        quickAccessContainer?.endPull()
        if canAnimate { canvas.transitionContent(revealing ? .reveal : transitionContent) }
        else if animated && changesFrame && (revealing || transitionContent == .reveal || transitionContent == .page) {
            // Reduce Motion, or a panel that was ordered out, puts the island
            // at its new size at once. Shown at once, the page reached the
            // screen in the resting shape, flushed ahead of the resize, or
            // ahead of the surface drawn beneath it. A fade is not motion.
            canvas.transitionContent(transitionContent == .page ? .page : .reveal, shapeSnaps: true)
        } else if transitionContent != .none || (!isAnimating && !canvas.isCrossfading) {
            canvas.restoreContent()
        }
        guard changesFrame else {
            configureQuickAccess()
            if transitionContent == .page {
                canvas.layoutSubtreeIfNeeded()
                CATransaction.flush()
            }
            return
        }
        // An ordered-out panel still has its last expanded shape. Start the
        // reveal at the screen edge, even when reopening at that same size.
        // A side island comes out from under the system's, as it merges into it.
        let besideReveal = revealing && geometry.besideSystemIsland != nil
        let revealOrigin = geometry.besideSystemIsland.map { geometry.merged(into: $0) } ?? geometry
        let previousSize = revealing
            ? (besideReveal ? revealOrigin.mergedSize : revealOrigin.hiddenSize)
            : canvas.bounds.size
        let previousPath = revealing
            ? NotchShape(attached: true,
                         radius: revealOrigin.isNotched || besideReveal ? NotchLayout.surfaceRadius(height: previousSize.height) : 0,
                         floatingGap: revealOrigin.silhouetteGap,
                         cutoutWidth: revealOrigin.floats ? 0 : revealOrigin.cameraWidth, roundEnds: revealOrigin.roundsEnds,
                         cameraLift: revealOrigin.cameraLift, liftCameraWidth: revealOrigin.cameraWidth,
                         openTopRadius: revealOrigin.openTopRadius)
                .path(in: CGRect(origin: .zero, size: previousSize)).cgPath
            : canvas.visiblePath
        let sameScreen = geometry.screen == currentGeometry.screen
        // Where the island's centre is now, relative to the camera's; pixel
        // rounding of a centred island is not a shift.
        let previousShift = currentGeometry.surfaceShift
        let following = canvas.hasActiveHoverFollow
        let drawnShift = canvas.visibleShift.map { !following && abs($0 - previousShift) < 1 ? previousShift : $0 } ?? previousShift
        let startShift = revealing ? 0 : drawnShift
        let previousLift = currentGeometry.surfaceLift
        let previousDrop = revealing ? revealOrigin.floatingDrop : currentGeometry.floatingDrop
        // The shape on screen keeps its own top inset until the motion moves
        // it: a bare island around the camera is drawn from the camera's top,
        // three points below its surface, and a capsule beside the system's
        // island from its own.
        let previousGeometry = revealing ? revealOrigin : currentGeometry
        let previousSystemIsland = revealing ? nil : currentGeometry.besideSystemIsland
        let previousBeside = previousSystemIsland != nil
        // The same two as the neck meets them, round corner and all.
        let previousOpenHeight = laidOutOpenHeight
        laidOutOpenHeight = geometry.besideSystemIsland == nil ? nil : systemIslandOpenHeight
        let previousPill = previousSystemIsland.map { NotchLiquid.islandBody($0, openHeight: previousOpenHeight) }
        let nextPill = geometry.besideSystemIsland.map { NotchLiquid.islandBody($0, openHeight: systemIslandOpenHeight) }
        let drawnLift = canvas.visibleLift(roundEnds: previousGeometry.roundsEnds,
                                           cameraLift: (previousGeometry.cameraLift, previousGeometry.cameraWidth))
            .map { !following && abs($0 - previousLift) < 1 ? previousLift : $0 } ?? previousLift
        let startLift = revealing ? 0 : drawnLift
        let drawnSize = canvas.visibleSize
        // Where the closed content sits below the island's top edge now, to
        // carry it from there to where the new size centres it. When an active
        // content motion is interrupted, include its rendered centring offset
        // (stripping out the silhouette's own vertical lift displacement).
        let motionCentring = !revealing && !following && canvas.hasActiveContentMotion
            ? canvas.presentedContentMotionLift - (previousLift - startLift)
            : 0
        let previousCentring = canvas.hostCentring + canvas.followCentringOffset + motionCentring
        canvas.stopHoverFollow()
        animationGeneration += 1
        let generation = animationGeneration
        canvas.prepareCorners(from: revealing ? previousSize.height : (drawnSize ?? targetSize).height, to: size.height,
                              interrupting: isAnimating && !revealing)
        targetSize = size
        currentGeometry = geometry
        canvas.updateCameraPatch()
        resizeCount += 1
        guard canAnimate, sameScreen || revealing, let previousPath else {
            settle()
            return
        }

        let drawn = revealing ? previousSize : (drawnSize ?? canvas.surfaceSize(of: previousPath))

        // Only a width/horizontal-shift change eases steadily (allowing the 1pt
        // height delta between a side capsule and a camera-capsule strip);
        // anything that opens or closes keeps the island's usual springs.
        let restoresBeside = (restoringFromMissionControl || mergedInOverview) && !joinsSystemIsland
            && geometry.besideSystemIsland != nil
        // The system's island widens in steps as its activity returns: moved
        // along with it on the way out, this one is still parting from it.
        let stillEmerging = emergesBeside && isAnimating && !joinsSystemIsland && geometry.besideSystemIsland != nil
        let mergesBeside = joinsSystemIsland || besideReveal || restoresBeside || stillEmerging
        let heightChange = abs(drawn.height - size.height)
        let steady = (steady || mergesBeside)
            && (heightChange <= 2 || concealedForMissionControl || (mergesBeside && heightChange <= geometry.stripHeight))
        // Stepping out beside the system's island, back, or after it as it
        // changes width keeps the system's own pace.
        let beside = steady && (mergesBeside || previousSystemIsland != geometry.besideSystemIsland)
        // Each frame's centre, from the new one, even when only the shift changes.
        let startOffset = startShift - geometry.surfaceShift
        let startVerticalOffset = revealing && !besideReveal ? 0 : (geometry.surfaceLift - startLift) + (previousDrop - geometry.floatingDrop)
        // Where the content is drawn now. It rides the island's motion only
        // when it was given that motion; content that held its place in a
        // resize still under way stands where it is, and a second resize to
        // the same island, as a refresh that follows a song's notice brings,
        // must not carry it back to the island's drawn centre first.
        let drawnContent = following ? nil : canvas.visibleContentOffset
        let previousContentShift = previousBeside ? drawnContent.map { previousShift + $0 } ?? startShift : 0
        let targetContentShift = geometry.besideAnchor != nil ? geometry.surfaceShift : 0
        let contentStartOffset: CGFloat
        if revealing && !besideReveal {
            contentStartOffset = 0
        } else if contentHoldsPlace {
            if let oldAnchor = previousGeometry.besideAnchor, let newAnchor = geometry.besideAnchor,
               abs(oldAnchor - newAnchor) >= 0.5 {
                contentStartOffset = (oldAnchor + (drawnContent ?? 0)) - newAnchor
            } else {
                contentStartOffset = 0
            }
        } else {
            contentStartOffset = previousContentShift - targetContentShift
        }
        // A resize under way whose target moves on the way it was going
        // carries on at its speed. Started again from where it was drawn, it
        // stalled; and asked for while SwiftUI drew new content, it reached the
        // screen only with that content and began from where it had been.
        let carried = isAnimating && !revealing && !steady && !withdrawing && startOffset == 0 && startVerticalOffset == 0
            ? canvas.carriedMotion(to: size, at: CACurrentMediaTime()) : nil
        let start = carried?.start ?? drawn
        // Interrupting another such motion, it takes over its speed, and the body
        // beside it from where that is drawn.
        let turned = beside && isAnimating && !revealing ? besideMotion : nil
        let turnTime = CACurrentMediaTime()
        let momentum = turned?.velocity(at: turnTime) ?? NotchBesideMotion.Frame()
        let rawMotion = carried?.frames() ?? NotchMotion.frames(
            from: start, to: size, steady: steady, offset: startOffset, verticalOffset: startVerticalOffset, beside: beside,
            lasting: momentum == NotchBesideMotion.Frame() ? 0 : NotchBesideMotion.momentumTime)
        // Opening over the camera from beside the system's island, it heads
        // down and inward first.
        let holdsOuterEdge = previousBeside && !revealing && !steady && geometry.besideSystemIsland == nil
            && size.height > geometry.stripHeight + 1 + NotchHoverEmphasis.sideGrowth
        var offsets = rawMotion.keyTimes.map {
            $0 == 1 ? 0 : NotchMotion.offset(at: rawMotion.duration * $0, from: start, to: size, start: startOffset, steady: steady,
                                              beside: beside, holdsOuterEdge: holdsOuterEdge)
        }
        var verticalOffsets = rawMotion.keyTimes.map {
            $0 == 1 ? 0 : NotchMotion.verticalOffset(at: rawMotion.duration * $0, from: start, to: size,
                                                     start: startVerticalOffset, steady: steady, beside: beside)
        }
        var motionSizes = rawMotion.sizes
        for index in motionSizes.indices.dropLast() where momentum != NotchBesideMotion.Frame() {
            let time = rawMotion.duration * rawMotion.keyTimes[index]
            offsets[index] += NotchBesideMotion.momentum(momentum.centre, after: time)
            verticalOffsets[index] += NotchBesideMotion.momentum(momentum.top, after: time)
            motionSizes[index].width = max(1, motionSizes[index].width + NotchBesideMotion.momentum(momentum.width, after: time))
            motionSizes[index].height = max(1, motionSizes[index].height + NotchBesideMotion.momentum(momentum.height, after: time))
        }
        // A closed island around a camera capsule must never overshoot below
        // the menu bar's bottom edge, even mid-spring on hover entry or exit.
        // Never clamp when opening or closing a taller open or pulled surface.
        let baseMaxHeight = geometry.menuBarHeight - geometry.floatingDrop + geometry.surfaceLift
        if geometry.cameraCapsule, !geometry.floats,
           start.height <= baseMaxHeight + 1, size.height <= baseMaxHeight + 1 {
            for index in motionSizes.indices {
                let maxHeight = max(0, baseMaxHeight - verticalOffsets[index])
                motionSizes[index].height = min(motionSizes[index].height, maxHeight)
            }
        }
        // Stepping beside the system's island and back, the solid island
        // moves as something liquid, one surface with the body it leaves or
        // joins while the two are near. It stretches with its speed too,
        // except in and out of the system's island, whose own bubble stays round.
        let leavesCamera = !previousBeside && geometry.besideSystemIsland != nil
        let joinsCamera = previousBeside && geometry.besideSystemIsland == nil
        let leavesBody = leavesCamera || besideReveal || restoresBeside || stillEmerging
        emergesBeside = leavesBody
        let liquid = steady && (!revealing || besideReveal) && carried == nil && !usesGlass && canvas.allowsLiquid
            && (previousBeside || geometry.besideSystemIsland != nil)
        var neckBody: CGRect?
        var neckBodies: [CGRect] = []
        var bodyStart: (frame: CGRect, time: TimeInterval)?
        if liquid {
            let stretch = NotchLiquid.stretch(centres: offsets, keyTimes: rawMotion.keyTimes, duration: rawMotion.duration)
            for index in motionSizes.indices where stretch[index] > 0 && !leavesBody && !joinsSystemIsland {
                let squash = stretch[index] * NotchLiquid.squashShare
                motionSizes[index].width += stretch[index]
                motionSizes[index].height -= squash
                verticalOffsets[index] += squash / 2
                // It stretches away from the system's island, never into it.
                if !leavesCamera, !joinsCamera { offsets[index] += (geometry.surfaceShift < 0 ? -1 : 1) * stretch[index] / 2 }
            }
            // Back over the camera, the system's island goes there too, in
            // from the frame it had.
            neckBody = leavesBody || joinsSystemIsland ? nextPill
                : joinsCamera ? geometry.physicalCamera : nil
            if let target = neckBody {
                // The system's island is itself on its way to the frame it
                // tells: the surface goes by where that one is drawn, which
                // is a little ahead as this one only follows.
                let joins = joinsSystemIsland || joinsCamera
                let lead = joins ? NotchLiquid.joinLead : NotchLiquid.leaveLead
                // Widening, it goes on with the motion it began, toward the
                // frame it tells next.
                var start = (frame: turned?.body(at: turnTime) ?? previousPill ?? target, time: turnTime - lead)
                // Its end is told of a little late: it is that far along.
                // Placed a touch behind it, the neck still shows; ahead of
                // it, the neck would hide inside the pill.
                if joinsCamera, !joinsSystemIsland, turned?.body(at: turnTime) == nil, let systemIslandEnded {
                    start.time = systemIslandEnded + NotchLiquid.drawInLag
                }
                if stillEmerging, let began = turned?.bodyStart, turnTime - began.time < NotchLiquid.systemSteps { start = began }
                bodyStart = start
                let from = start.frame, under = turnTime - start.time
                let target = joinsCamera && !joinsSystemIsland && systemIslandStandsEmpty ? from : target
                neckBodies = rawMotion.keyTimes.map { time in
                    NotchLiquid.body(from: from, to: target, after: time * rawMotion.duration + under)
                }
            }
        }
        // Opening from beside the system's island or closing back there, a
        // still small island draws to that one's pill and parts from it too.
        // Sent elsewhere on the way, or the pill changing meanwhile, it stays
        // with the pill as that is drawn, down to the bare camera as it ends.
        let drawnPill = isAnimating && !revealing ? pillMotion?.body(at: turnTime) : nil
        var opensByPill = false
        if neckBody == nil, !steady, !revealing, drawnPill != nil || (carried == nil && (leavesCamera || joinsCamera)), canvas.allowsNeck,
           // Opening over the system's open island, that one is closing.
           !(joinsCamera && previousOpenHeight != nil && systemIslandEnded == nil),
           let pill = drawnPill ?? previousPill ?? nextPill {
            opensByPill = true
            let ended = geometry.besideSystemIsland == nil ? systemIslandEnded : nil
            let target = nextPill
                ?? (ended != nil && !systemIslandStandsEmpty ? geometry.physicalCamera : previousPill) ?? pill
            neckBody = target
            let under = max(0, turnTime - (drawnPill == nil ? ended.map { $0 + NotchLiquid.drawInLag } ?? turnTime : turnTime))
            neckBodies = rawMotion.keyTimes.map {
                NotchLiquid.body(from: pill, to: target, after: $0 * rawMotion.duration + under)
            }
        }
        // Bare, the island goes as the system's second bubble does: small
        // under that one's end, and growing as it gets away.
        let bubble = previousBeside && (joinsCamera || joinsSystemIsland) ? start : size
        let overCamera = leavesCamera && !besideReveal ? start : joinsCamera ? size : nil
        if neckBody != nil, !opensByPill, overCamera.map({ $0.width <= (geometry.physicalCamera ?? previousGeometry.physicalCamera ?? .zero).width + 30 }) ?? true {
            let side = previousBeside && !leavesCamera ? previousGeometry : geometry
            let merged = side.mergedSize, rest = bubble.width / 2 - NotchLayout.shoulder(height: bubble.height) + NotchLiquid.neckReach
            let camera = geometry.screen.midX
            // Interrupted off that course, it comes back to it smoothly.
            var stray: CGSize?
            for index in motionSizes.indices.dropLast() {
                let centre = camera + geometry.surfaceShift + offsets[index]
                let distance = neckBodies[index].minX - centre
                let growth = NotchLiquid.bubbleGrowth(distance: distance, rest: rest)
                var sized = CGSize(width: merged.width + (bubble.width - merged.width) * growth,
                                   height: merged.height + (bubble.height - merged.height) * growth)
                if let overCamera {
                    // Behind the camera it is the bare island again.
                    let near = min(1, max(0, 1 - abs(centre - camera) / 20)), eased = near * near * (3 - 2 * near)
                    sized.width += (overCamera.width - sized.width) * eased
                    sized.height += (overCamera.height - sized.height) * eased
                }
                // Past its place it keeps the swing the motion gives it.
                guard distance < rest else { continue }
                let left = CGFloat(exp(-rawMotion.duration * rawMotion.keyTimes[index] / 0.04))
                let off = stray ?? CGSize(width: motionSizes[index].width - sized.width, height: motionSizes[index].height - sized.height)
                if stray == nil { stray = index == 0 ? off : .zero }
                sized.width += (stray?.width ?? 0) * left
                sized.height += (stray?.height ?? 0) * left
                verticalOffsets[index] += (motionSizes[index].height - sized.height) / 2
                motionSizes[index] = sized
            }
        }
        let motion = (sizes: motionSizes, keyTimes: rawMotion.keyTimes, duration: rawMotion.duration)
        var topLift = max(startLift, geometry.surfaceLift, geometry.surfaceLift - startVerticalOffset)
        if self.keepHoverRoom || (geometry.cameraCapsule && !geometry.floats && size.height > geometry.stripHeight + 1) {
            topLift = max(topLift, max(0, geometry.floatingDrop - NotchHoverEmphasis.liftTopMargin))
        }
        reservedTopLift = topLift
        let topMargin = max(0, topLift - geometry.surfaceLift)
        // Room for the swing past a larger target, and for everything already reserved.
        var envelope = NotchMotion.envelope(from: start, to: size)
        let reach = zip(motion.sizes, offsets).map { $0.width + 2 * abs($1) }.max() ?? 0
        envelope.width = max(envelope.width, reach.rounded(.up))
        let tallest = zip(motion.sizes, verticalOffsets).map { max(0, topMargin + $1) + $0.height }.max() ?? 0
        envelope.height = max(envelope.height, tallest.rounded(.up))
        if self.keepHoverRoom {
            // Reserve the full hover-follow envelope once (wide enough for a
            // full end-to-end lean swing) so subsequent pointer moves animate
            // purely on Core Animation without synchronous setFrame.
            envelope.width = max(envelope.width, (size.width + 44).rounded(.up))
            envelope.height = max(envelope.height, (geometry.menuBarHeight - (geometry.floatingDrop - topLift)).rounded(.up))
        }
        if !revealing {
            envelope = CGSize(width: max(envelope.width, canvas.bounds.width), height: max(envelope.height, canvas.bounds.height))
        }
        envelope = NotchMotion.reservation(envelope, centring: size)
        let reservedGutter = max(quickAccessContainer?.gutter ?? 0, gutter)
        let reservedBottom = max(quickAccessContainer?.bottomInset ?? 0, bottom)
        let reserved = reservedFrame(mainSize: envelope, gutter: reservedGutter, bottom: reservedBottom)
        // Whenever the existing window already covers every frame of the
        // motion (for example closing an open island, or following the pointer
        // across the menu bar), skip the synchronous WindowServer setFrame.
        let motionBounds: CGRect = {
            let centreX = geometry.screen.midX + geometry.surfaceShift
            let minX = zip(motion.sizes, offsets).map { centreX + $1 - $0.width / 2 }.min() ?? reserved.minX
            let maxX = zip(motion.sizes, offsets).map { centreX + $1 + $0.width / 2 }.max() ?? reserved.maxX
            let targetTopY = geometry.screen.maxY - geometry.floatingDrop + geometry.surfaceLift
            let maxY = verticalOffsets.map { targetTopY - $0 }.max() ?? reserved.maxY
            let minY = (zip(motion.sizes, verticalOffsets).map { targetTopY - $1 - $0.height }.min() ?? reserved.minY) - reservedBottom
            return CGRect(x: minX - reservedGutter, y: minY,
                          width: max(0, maxX - minX) + reservedGutter * 2, height: max(0, maxY - minY))
        }()
        let guttersMatch = quickAccessContainer == nil
            || (quickAccessContainer?.gutter == reservedGutter && quickAccessContainer?.bottomInset == reservedBottom)
        let keepsRoom = panel.isVisible && (!revealing || besideReveal) && !relocationHidden && (!restoringFromMissionControl || restoresBeside)
            && guttersMatch && panel.frame.insetBy(dx: -0.5, dy: -0.5).contains(motionBounds)
            && panel.frame.maxY >= motionBounds.maxY - 0.25
        // The probe flushes the layer tree; the departing animation stays
        // installed until then, so no frame shows its bare model path.
        let concealed = !keepsRoom && concealForFrameChange(to: reserved, generation: generation)
#if LATTICE_DEVELOPMENT
        NotchTrace.log("  frame keepsRoom=\(keepsRoom) concealed=\(concealed) panel=\(panel.frame) reserved=\(reserved) carried=\(carried != nil) duration=\(motion.duration)")
#endif
        defer { if concealed { reinstateAfterFrameChange() } }
        guard generation == animationGeneration else { return }
        isAnimating = false
        // The window is drawn as its frame changes, before the motion is
        // installed. Until then the silhouette and its material keep the
        // shape on screen instead of showing the target for a frame.
        canvas.motionStart = start
        canvas.motionStartOffset = startOffset
        canvas.motionStartVerticalOffset = startVerticalOffset
        defer { canvas.motionStart = nil; canvas.motionStartOffset = 0; canvas.motionStartVerticalOffset = 0 }
        // Asked before the motion it belongs to is taken off.
        let glassTrails = carried != nil && canvas.showsMovingGlass
        canvas.stopMotion()
        quickAccessContainer?.stopFollowing()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvas.setContentSize(size)
#if LATTICE_DEVELOPMENT
        let stageBegan = CACurrentMediaTime()
#endif
        if !keepsRoom { setFrame(mainSize: envelope, gutter: reservedGutter, bottom: reservedBottom) }
#if LATTICE_DEVELOPMENT
        let framed = CACurrentMediaTime()
#endif
        // Updating the hosting view can synchronously report a newer content
        // size. Only the latest request may install an animation or settle it.
        guard generation == animationGeneration else {
            CATransaction.commit()
            if hidesWhenSettled { settle() }
            return
        }
        configureQuickAccess()
        // The buttons' new places reach the screen in the same commit as the
        // motion that carries them there, never a frame apart.
        quickAccessContainer?.layoutContentNow()
        canvas.layoutSubtreeIfNeeded()
#if LATTICE_DEVELOPMENT
        let laidOut = CACurrentMediaTime()
#endif
        guard generation == animationGeneration else {
            CATransaction.commit()
            if hidesWhenSettled { settle() }
            return
        }
        // Each frame is the island's own silhouette at that size, so its
        // corners and shoulders stay true while the sides swing apart.
        // Interpolate any camera-lift top inset evenly across the full width
        // travel so the pill never pops vertically first on expand or drops
        // vertically at the very end of collapse.
        let startTopInset = previousGeometry.roundsEnds
            ? NotchLayout.cameraLiftInset(width: start.width, cameraWidth: previousGeometry.cameraWidth,
                                          lift: previousGeometry.cameraLift)
            : 0
        let endTopInset = geometry.roundsEnds
            ? NotchLayout.cameraLiftInset(width: size.width, cameraWidth: geometry.cameraWidth, lift: geometry.cameraLift)
            : 0
        let interpolatesTopInset = abs(startTopInset - endTopInset) > 0.01
        if carried == nil { motionInsetOrigin = (start.width, startTopInset) }
        let widthSpan = size.width - start.width
        let topInsets: [CGFloat?] = (0..<motion.sizes.count).map { index in
            guard interpolatesTopInset else { return nil }
            // Follow the width spring's normalized progress directly from
            // t = 0 -> 1 (clamped so it never overshoots) so the 3pt lift
            // blends seamlessly into one unified organic expansion/collapse
            // with no visible two-stage step.
            let progress: CGFloat = abs(widthSpan) >= 0.5
                ? min(1, max(0, (rawMotion.sizes[index].width - start.width) / widthSpan))
                : CGFloat(motion.keyTimes[index])
            return startTopInset + (endTopInset - startTopInset) * progress
        }
        let paths: [CGPath] = (0..<motion.sizes.count).map { index in
            canvas.silhouettePath(for: motion.sizes[index], offset: offsets[index],
                                  verticalOffset: verticalOffsets[index],
                                  topInsetOverride: topInsets[index])
        }
        let neckAnimation: CAKeyframeAnimation? = neckBody.map { body in
            // Rooted a hair inside that island's edge, all around: the end
            // drawn here stays out of sight, its told frame being a little
            // taller than what it draws.
            let aside = previousBeside || abs(startShift) > 1 ? startShift : geometry.surfaceShift
            let inward: CGFloat = aside + geometry.screen.midX < body.midX ? 1 : -1
            let necks: [CGPath] = (0..<motion.sizes.count).map { index in
                let surface = canvas.silhouetteFrame(for: motion.sizes[index], offset: offsets[index],
                                                     verticalOffset: verticalOffsets[index])
                var frame = NotchLayout.capsuleBody(in: surface, gap: 0)
                let inset = topInsets[index] ?? (geometry.roundsEnds
                    ? NotchLayout.cameraLiftInset(width: surface.width, cameraWidth: geometry.cameraWidth, lift: geometry.cameraLift)
                    : 0)
                frame.origin.y += inset
                frame.size.height -= inset
                return NotchLiquid.neck(from: frame, to: maskRect(fromScreen: neckBodies[index].offsetBy(dx: inward, dy: 0).insetBy(dx: 0, dy: 1)),
                                        reach: opensByPill ? NotchLiquid.neckReach(height: frame.height) : NotchLiquid.neckReach)
            }
            let animation = CAKeyframeAnimation(keyPath: "path")
            animation.values = necks
            animation.keyTimes = motion.keyTimes.map { NSNumber(value: $0) }
            animation.calculationMode = .linear
            animation.duration = motion.duration
            animation.fillMode = .backwards
            if let carried { animation.beginTime = carried.begin }
            return animation
        }
        // Placed for the new size, each side of buttons is carried from where
        // the island is drawn now along the same frames, on the render server.
        if let container = quickAccessContainer, !container.quickView.isHidden, quickAccessNotchSize != .zero {
            container.follow(sizes: motion.sizes, offsets: offsets, placedFor: quickAccessNotchSize,
                             keyTimes: motion.keyTimes, duration: motion.duration, begin: carried?.begin)
        }
        // The floating controls emerge from the island's edges as it grows,
        // well before it arrives, and ride those edges the rest of the way.
        if quickAccessConfiguration != nil {
            quickAccessContainer?.motion.setVisible(true, animated: canAnimate,
                                                    delay: NotchMotion.arrivalTime(from: start, to: size)
                                                        * NotchQuickAccessLayout.revealLead)
        }
        let animation = CAKeyframeAnimation(keyPath: "path")
        animation.values = paths
        animation.keyTimes = motion.keyTimes.map { NSNumber(value: $0) }
        animation.calculationMode = .linear
        animation.duration = motion.duration
        // A frame drawn just before it begins shows its first shape, not the
        // one it ends on.
        animation.fillMode = .backwards
        if let carried {
            // Timed from the moment it was taken, however long content drawn
            // in the same pass keeps it off the screen.
            animation.beginTime = carried.begin
        }
        animation.delegate = self
        animation.setValue(generation, forKey: "notchGeneration")
        // Hovered, the closed content stays centred top to bottom in the
        // island as it grows, on the island's own frames.
        let centringStart = previousCentring - canvas.contentCentring(for: size.height)
        let heightSpan = size.height - start.height
        let centrings: [CGFloat] = zip(motion.sizes, motion.keyTimes).map { frame, time in
            guard abs(centringStart) >= 0.25, time < 1 else { return 0 }
            let remaining = abs(heightSpan) >= 0.5 ? (size.height - frame.height) / heightSpan : CGFloat(1 - time)
            return centringStart * remaining
        }
        let contentTranslation: CAKeyframeAnimation? = {
            guard abs(contentStartOffset) >= 0.5 || abs(startVerticalOffset) >= 0.5 || abs(centringStart) >= 0.25 else { return nil }
            let contentOffsets: [CGFloat]
            if abs(contentStartOffset - startOffset) < 0.5 {
                contentOffsets = offsets
            } else if abs(contentStartOffset) < 0.5 {
                contentOffsets = Array(repeating: 0, count: motion.keyTimes.count)
            } else {
                contentOffsets = motion.keyTimes.map {
                    $0 == 1 ? 0 : NotchMotion.offset(at: motion.duration * $0, from: start, to: size,
                                                     start: contentStartOffset, steady: steady, beside: beside)
                }
            }
            let translation = CAKeyframeAnimation(keyPath: "transform.translation")
            translation.values = contentOffsets.indices.map {
                NSValue(size: CGSize(width: contentOffsets[$0], height: verticalOffsets[$0] + centrings[$0]))
            }
            translation.keyTimes = motion.keyTimes.map { NSNumber(value: $0) }
            translation.calculationMode = .linear
            translation.duration = motion.duration
            translation.fillMode = .backwards
            if let carried { translation.beginTime = carried.begin }
            return translation
        }()
        isAnimating = true
        let besideRun = NotchBesideMotion(
            frames: motion.sizes.indices.map {
                NotchBesideMotion.Frame(centre: geometry.surfaceShift + offsets[$0],
                                        top: geometry.floatingDrop - geometry.surfaceLift + verticalOffsets[$0],
                                        width: motion.sizes[$0].width, height: motion.sizes[$0].height)
            },
            bodies: neckBodies, bodyStart: bodyStart, keyTimes: motion.keyTimes, duration: motion.duration,
            begin: carried?.begin ?? CACurrentMediaTime())
        besideMotion = beside ? besideRun : nil
        pillMotion = opensByPill ? besideRun : nil
        canvas.animate(animation, from: paths.first, contentTranslation: contentTranslation, neckAnimation: neckAnimation,
                       motion: carried ?? NotchMotionTimeline(
            from: start, to: size, begin: animation.beginTime > 0 ? animation.beginTime : CACurrentMediaTime(),
            steady: steady, beside: beside, offset: startOffset, verticalOffset: startVerticalOffset,
            holdsOuterEdge: holdsOuterEdge), glassTrails: glassTrails)
        CATransaction.commit()
        // The window already has its new frame; its layers go out at once,
        // not at the end of this turn of the run loop, so the screen never
        // shows the new frame with the layers laid out for the old one.
        CATransaction.flush()
#if LATTICE_DEVELOPMENT
        let ms = { (a: CFTimeInterval, b: CFTimeInterval) in Int((b - a) * 1000) }
        let done = CACurrentMediaTime()
        NotchTrace.log("  installed motion setFrame=\(ms(stageBegan, framed))ms layout=\(ms(framed, laidOut))ms install+flush=\(ms(laidOut, done))ms")
#endif
    }

    func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {
        // AppKit may cancel a layer animation when the panel resigns key.
        // Internal reversals have already changed the generation; a cancelled
        // current animation must still release its reserved window bounds.
        guard anim.value(forKey: "notchGeneration") as? Int == animationGeneration else { return }
        settle()
    }

    private func settle() {
        let generation = animationGeneration
#if LATTICE_DEVELOPMENT
        NotchTrace.log("settle target=\(targetSize) hide=\(hidesWhenSettled) mc=\(concealedForMissionControl)")
#endif
        if hidesWhenSettled {
            hidesWhenSettled = false
            // A settled hide outranks a pending arrival from a display move.
            if relocationHidden { cancelRelocation() }
            panel.orderOut(nil)
            concealedForFrameChange = false
            restoresKeyAfterFrameChange = false
            isAnimating = false
            canvas.stopMotion()
            quickAccessContainer?.stopFollowing()
            targetSize = .zero
            runSettledActions()
            return
        }
        if concealedForMissionControl, !restoringFromMissionControl, panel.isVisible {
            // Mission Control is taking the island into the screen edge, and
            // it fades from here. A frame change now would either be smeared
            // by the window server or need the panel ordered out for a frame,
            // a blink at its corners just before the fade. The window keeps
            // the room it reserved; the restore presents the island afresh.
            isAnimating = false
            canvas.stopMotion()
            quickAccessContainer?.stopFollowing()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            canvas.setContentSize(targetSize)
            CATransaction.commit()
            runSettledActions()
            return
        }
        let gutter: CGFloat = quickAccessConfiguration == nil ? 0 : NotchQuickAccessLayout.gutter
        let bottom = quickAccessBottomInset(for: targetSize, geometry: currentGeometry)
        let reservesCapsuleTopLift = currentGeometry.cameraCapsule && !currentGeometry.floats
            && (keepHoverRoom || targetSize.height > currentGeometry.stripHeight + 1)
        let hoverTopLift = reservesCapsuleTopLift
            ? max(currentGeometry.surfaceLift, max(0, currentGeometry.floatingDrop - NotchHoverEmphasis.liftTopMargin))
            : currentGeometry.surfaceLift
        let hoverMaxHeight = (currentGeometry.menuBarHeight - (currentGeometry.floatingDrop - hoverTopLift)).rounded(.up)
        let keepsHoverFrame = keepHoverRoom && panel.isVisible && gutter == 0 && bottom == 0
            && panel.frame.height <= hoverMaxHeight + 2
            && panel.frame.maxY >= currentGeometry.screen.maxY - currentGeometry.floatingDrop + hoverTopLift - 0.25
            && panel.frame.insetBy(dx: -1, dy: -1).contains(pixelAligned(currentGeometry.frame(for: targetSize)))
        let settleSize: CGSize
        if !keepsHoverFrame {
            reservedTopLift = hoverTopLift
            if keepHoverRoom {
                settleSize = NotchMotion.reservation(CGSize(width: (targetSize.width + 44).rounded(.up), height: hoverMaxHeight),
                                                     centring: targetSize)
            } else {
                let topMargin = max(0, hoverTopLift - currentGeometry.surfaceLift)
                settleSize = CGSize(width: targetSize.width, height: targetSize.height + topMargin)
            }
        } else {
            settleSize = targetSize
        }
        let concealed = !keepsHoverFrame && concealForFrameChange(to: reservedFrame(mainSize: settleSize, gutter: gutter, bottom: bottom), generation: generation)
        defer { if concealed { reinstateAfterFrameChange() } }
        guard generation == animationGeneration else { return }
        let overlay = canvas.hoverOverlayState
        isAnimating = false
        // One transaction from the motion's end to the follow taking over:
        // committed apart, the pointer's offset left the island for a frame
        // and it showed where the hover began, a jerk of the shift and lift.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvas.stopHoverFollow()
        canvas.stopMotion()
        quickAccessContainer?.stopFollowing()
        canvas.setUsesGlass(targetUsesGlass)
        // Settled glass is fully open, whatever a cut-short transition planned.
        if targetUsesGlass { canvas.backdropPresentation.openFully() }
        canvas.updateCanvasBlack()
        canvas.setContentSize(targetSize)
        if !keepsHoverFrame {
            setFrame(mainSize: settleSize, gutter: gutter, bottom: bottom)
        } else {
            canvas.updateGeometry()
        }
        guard generation == animationGeneration else {
            CATransaction.commit()
            if hidesWhenSettled { settle() }
            return
        }
        configureQuickAccess()
        canvas.layoutSubtreeIfNeeded()
        guard generation == animationGeneration else {
            CATransaction.commit()
            if hidesWhenSettled { settle() }
            return
        }
        if let pending = pendingHoverFollow, keepsHoverFrame {
            pendingHoverFollow = nil
            let startSize = targetSize
            let baseLift = currentGeometry.surfaceLift
            let startShift = currentGeometry.surfaceShift + (overlay?.dx ?? 0)
            let startLift = currentGeometry.surfaceLift - (overlay?.dy ?? 0)
            var nextGeometry = currentGeometry
            nextGeometry.surfaceShift = pending.shift
            nextGeometry.surfaceLift = pending.lift
            targetSize = pending.size
            currentGeometry = nextGeometry
            let maxBottomOffset = currentGeometry.menuBarHeight - currentGeometry.floatingDrop
            canvas.setHoverFollowTarget(size: pending.size, shift: pending.shift, lift: pending.lift,
                                        from: (startSize, startShift, startLift),
                                        initialVelocity: (0, 0, overlay?.vx ?? 0, -(overlay?.vy ?? 0)),
                                        baseLift: baseLift,
                                        maxBottomOffset: maxBottomOffset)
            canvas.renderCurrentHoverFollow()
        }
        CATransaction.commit()
        CATransaction.flush()
        quickAccessContainer?.motion.setVisible(quickAccessConfiguration != nil, animated: quickAccessAnimate)
        pendingHoverFollow = nil
        prepareGlass()
        runSettledActions()
    }

    /// Draws the glass once out of sight, beneath full black, while the island
    /// rests. An opening that has to wait for the first glass reaches its full
    /// size in solid black and only then clears.
    private func prepareGlass() {
        guard glassPreparation == .needed else { return }
        guard !targetUsesGlass else { glassPreparation = .done; return }
        glassPreparation = .waiting
        // Launch has work of its own; an opening before then draws the glass itself.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            // Not drawn while hidden or on the move: the next settle asks again.
            guard self.panel.isVisible, self.panel.alphaValue > 0, !self.isAnimating, !self.canvas.usesGlass else {
                self.glassPreparation = .needed
                return
            }
            self.glassPreparation = .done
            self.canvas.backdropPresentation.preparesGlass = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.canvas.backdropPresentation.preparesGlass = false
            }
        }
    }

    /// Room either side of a closed island beside the system's, for its
    /// swing and for the steps the system's island widens in.
    private static let besideMargin: CGFloat = 16

    private func reservedFrame(mainSize: CGSize, gutter: CGFloat, bottom: CGFloat) -> CGRect {
        var frameGeometry = currentGeometry
        frameGeometry.surfaceLift = reservedTopLift
        var frame = pixelAligned(frameGeometry.frame(for: CGSize(width: mainSize.width + gutter * 2, height: mainSize.height + bottom)))
        // Closed beside the system's island, the window reaches to the camera
        // already: Mission Control animates any change of its frame, which
        // cut the neck off and dropped the island for a frame as it merged.
        // Also cover the closed music strip's full title width and hover growth
        // so track changes and hover never trigger synchronous setFrame calls
        // that can desync WindowServer and Core Animation by a frame.
        if currentGeometry.besideSystemIsland != nil,
           targetSize.height <= currentGeometry.stripHeight + 1 + NotchHoverEmphasis.sideGrowth,
           gutter == 0, bottom == 0 {
            if let anchor = currentGeometry.besideAnchor {
                let maxWidth = min(NotchCapsuleLayout.availableWidth(currentGeometry),
                                   NotchCapsuleLayout.Maximum.music + NotchCapsuleLayout.side(currentGeometry) * 2)
                    + NotchHoverEmphasis.sideGrowth
                let closedMinX = max(currentGeometry.screen.minX + 8, anchor - maxWidth)
                let hoverTop = currentGeometry.screen.maxY - currentGeometry.floatingDrop + NotchHoverEmphasis.sideGrowth / 2
                let hoverHeight = currentGeometry.stripHeight + NotchHoverEmphasis.sideGrowth
                let closedSpan = pixelAligned(CGRect(x: closedMinX, y: hoverTop - hoverHeight,
                                                     width: max(0, anchor + NotchHoverEmphasis.sideGrowth / 2 - closedMinX),
                                                     height: hoverHeight))
                frame = frame.union(closedSpan)
            }
            if let cameraGeometry, cameraGeometry.screen == currentGeometry.screen {
                frame = frame.union(cameraGeometry.frame(for: cameraGeometry.hiddenSize))
            }
            frame = frame.insetBy(dx: -Self.besideMargin, dy: 0)
            // Keep the existing frame while it still covers the closed span,
            // avoiding redundant WindowServer setFrame moves.
            let kept = panel.frame
            if panel.isVisible, kept.contains(frame),
               staysInOverview || kept.width - frame.width <= Self.besideMargin * 4,
               kept.height - frame.height <= 4 {
                return kept
            }
        }
        // AppKit puts a window on whole points: a capsule on a half point, as
        // the system's island is, gets a window reaching past it instead, and
        // is drawn where it belongs inside.
        let minY = frame.minY.rounded(.down)
        return CGRect(x: frame.minX, y: minY, width: frame.width, height: frame.maxY.rounded(.up) - minY)
    }

    /// Frames snap to the display's pixels here, not later inside AppKit, so
    /// the island's place within any reserved area can be snapped the same way.
    /// The pixels are those of the island's display, which the window may not
    /// have reached yet when it moves to another one.
    private func pixelAligned(_ rect: CGRect) -> CGRect {
        let scale = NSScreen.screens.first { $0.frame == currentGeometry.screen }?.backingScaleFactor
            ?? panel.backingScaleFactor
        func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        let minX = snap(rect.minX), minY = snap(rect.minY)
        return CGRect(x: minX, y: minY, width: snap(rect.maxX) - minX, height: snap(rect.maxY) - minY)
    }

    /// Where the island of `size` starts inside the canvas: on the pixel it
    /// occupies at rest, whatever area is reserved around it. Centred by
    /// arithmetic, half a point of odd margin moved it a pixel on a
    /// standard-resolution display as a transition began or settled.
    private func islandMinX(_ size: CGSize) -> CGFloat {
        pixelAligned(currentGeometry.frame(for: size)).minX - panel.frame.minX - canvas.convert(CGPoint.zero, to: nil).x
    }

    private func islandMinY() -> CGFloat {
        let targetMaxY = pixelAligned(currentGeometry.frame(for: targetSize)).maxY
        return max(0, panel.frame.maxY - targetMaxY)
    }

    /// A rect on screen in the island mask's own coordinates, top down.
    private func maskRect(fromScreen rect: CGRect) -> CGRect {
        let left = panel.frame.minX + canvas.convert(CGPoint.zero, to: nil).x + canvas.silhouetteMinX
        return CGRect(x: rect.minX - left, y: panel.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    private func panelTopLift() -> CGFloat {
        panel.frame.maxY - (currentGeometry.screen.maxY - currentGeometry.floatingDrop)
    }

    /// Short pages may end above the last side button. Keep its circle and
    /// hover margin inside the window without enlarging the island's surface.
    private func quickAccessBottomInset(for size: CGSize, geometry: NotchGeometry) -> CGFloat {
        guard let configuration = quickAccessConfiguration else { return 0 }
        let sideCount = max(configuration.buttons.filter { $0.side == .left }.count,
                            configuration.buttons.filter { $0.side == .right }.count)
        let sideBottom = sideCount > 0
            ? geometry.quickAccessCenterY + CGFloat(sideCount - 1) * NotchQuickAccessLayout.rowSpacing
                + NotchQuickAccessLayout.diameter / 2 + NotchQuickAccessLayout.hoverMargin
            : 0
        return max(configuration.hasBottom ? NotchQuickAccessLayout.gutter : 0, sideBottom - size.height)
    }

    /// Mission Control switches the window server into a mode where every
    /// change to an on-screen window's frame is animated by the server itself,
    /// over about half a second, stretching the window's current pixels across
    /// its previous bounds. The island only changes its frame at the ends of a
    /// resize, so the settled island would smear over the reserved area. A
    /// frame changed while the panel is ordered out is applied as is; the
    /// panel returns a few milliseconds later, at the new bounds. Returns
    /// whether this call concealed the panel; only that call reinstates it.
    private func concealForFrameChange(to frame: CGRect, generation: Int) -> Bool {
        // In a Space of its own the panel belongs to no desktop Mission
        // Control draws, and its frame is applied at once. The probe, an
        // ordinary window, would still report the desktops' animation.
        guard overlaySpace == nil else { return false }
        // Ordering out ends an attached sheet; that dialog outranks a smooth resize.
        guard !concealedForFrameChange, panel.isVisible, panel.attachedSheet == nil,
              !NotchFrameProbe.matches(frame, panel.frame), let frameProbe else { return false }
        // Reading the probe resizes a window of its own and flushes the layer
        // tree mid-change; on the desktop, now and then, the island left the
        // screen for that frame as it opened or settled. Only an overview on
        // screen is reason to ask.
        guard concealedForMissionControl || NotchFrameProbe.overviewIsVisible(on: currentGeometry.screen) else { return false }
        // Flushing the probe can report a newer content size synchronously.
        guard frameProbe.serverAnimatesFrames(level: panel.level, screen: currentGeometry.screen),
              generation == animationGeneration, panel.isVisible else { return false }
        concealedForFrameChange = true
        concealedFrameChanges += 1
#if LATTICE_DEVELOPMENT
        NotchTrace.log("  CONCEAL for frame change \(panel.frame) -> \(frame)")
#endif
        restoresKeyAfterFrameChange = panel.isKeyWindow
        panel.orderOut(nil)
        CATransaction.flush()
        return true
    }

    private func reinstateAfterFrameChange() {
        guard concealedForFrameChange else { return }
        concealedForFrameChange = false
        guard !relocationHidden, !hidesWhenSettled else { restoresKeyAfterFrameChange = false; return }
        panel.orderFrontRegardless()
        CATransaction.flush()
        if restoresKeyAfterFrameChange { panel.makeKey() }
        restoresKeyAfterFrameChange = false
    }

    private func setFrame(mainSize: CGSize, gutter: CGFloat, bottom: CGFloat) {
        quickAccessContainer?.gutter = gutter
        quickAccessContainer?.bottomInset = bottom
        let target = reservedFrame(mainSize: mainSize, gutter: gutter, bottom: bottom)
        if panel.frame != target {
            panel.setFrame(target, display: false)
        }
        // A media measurement can arrive during AppKit layout. A nested
        // layoutSubtreeIfNeeded is then deferred, so reserve the actual canvas
        // and hosting view now, before the animated mask can expose new pixels.
        quickAccessContainer?.updateFrames()
        canvas.updateGeometry()
        panel.contentView?.layoutSubtreeIfNeeded()
        // AppKit aligns the backing window to pixels; its accepted frame is
        // the baseline for detecting a later move by the window server.
        appliedFrame = panel.frame
    }

    private func configureQuickAccess() {
        guard let container = quickAccessContainer else { return }
        container.quickView.isHidden = quickAccessConfiguration == nil && container.gutter == 0 && container.bottomInset == 0
        guard let configuration = quickAccessConfiguration else {
            container.setHoverRects([])
            return
        }
        // The silhouette's shoulders sit outside its vertical body.
        let shoulder = NotchLayout.shoulder(height: targetSize.height)
        // Placed on the controls' own stage, so a resized window leaves them be.
        let topY = islandMinY()
        let islandX = canvas.convert(CGPoint(x: islandMinX(quickAccessNotchSize), y: 0), to: container.quickView).x
        let body = CGRect(x: islandX + shoulder, y: topY,
                          width: quickAccessNotchSize.width - shoulder * 2, height: quickAccessNotchSize.height)
        // Each side's layer sits on the island's edge for this size, with
        // room on its stage for every button beside it.
        // Each layer is the stage's size with that edge across its middle,
        // so a button carried in edit mode stays drawn over most of the screen.
        let stage = container.quickView.bounds.size
        let origins: [NotchQuickAccessSide: CGPoint] = [
            .left: CGPoint(x: (body.minX - stage.width / 2).rounded(), y: 0),
            .right: CGPoint(x: (body.maxX - stage.width / 2).rounded(), y: 0),
            .bottom: CGPoint(x: 0, y: (body.maxY - stage.height / 2).rounded()),
        ]
        container.motion.stageToScreen = { [weak self, weak container] stagePoint in
            guard let self, let container else { return nil }
            let windowPoint = container.quickView.convert(stagePoint, to: nil)
            return self.panel.convertPoint(toScreen: windowPoint)
        }
        container.motion.sourceWindow = panel
        container.setOrigins(origins)
        container.motion.configure(configuration, body: body,
                                   headerTop: currentGeometry.quickAccessCenterY + topY,
                                   origins: origins, layerSize: stage,
                                   animated: quickAccessAnimate)
        container.setHoverRects(container.motion.hoverRects.map {
            container.convert($0, from: container.quickView).intersection(container.bounds)
        })
    }

    /// Smoothly tracks continuous pointer movement around a hovered camera
    /// capsule at display refresh rate without triggering SwiftUI layout or
    /// synchronous WindowServer `setFrame`. Returns false if a full `present`
    /// is needed (for example if the panel has not yet reserved hover room).
    @discardableResult
    func updateHoverFollow(size: CGSize, shift: CGFloat, lift: CGFloat) -> Bool {
        guard keepHoverRoom, isPresented, panel.isVisible, !concealedForMissionControl,
              !relocationHidden, quickAccessConfiguration == nil, !canvas.usesGlass,
              !pullReserved, canvas.pulledSize == nil,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return false }
        var nextGeometry = currentGeometry
        nextGeometry.surfaceShift = shift
        nextGeometry.surfaceLift = lift
        let targetFrame = pixelAligned(nextGeometry.frame(for: size))
        guard panel.frame.insetBy(dx: -0.5, dy: -0.5).contains(targetFrame),
              panel.frame.maxY >= targetFrame.maxY - 0.25 else { return false }
        // Hand off directly into the unified 120Hz follow spring in a single
        // transaction so all four axes (width, height, shift, lift) share one
        // critically-damped physics clock instead of fighting between a bouncy
        // keyframe animation on size and a separate overlay spring on offset.
        if isAnimating {
            let previousLift = currentGeometry.surfaceLift
            let startSize = canvas.visibleSize ?? targetSize
            let startShift = canvas.visibleShift ?? currentGeometry.surfaceShift
            let startLift = canvas.visibleLift ?? previousLift
            let overlay = canvas.hoverOverlayState
            // The follow carries on at the speed the island is growing and
            // moving: started from rest, its edges stalled mid-growth at the
            // pointer's first move and then set off again.
            let motion = canvas.motionVelocity(at: CACurrentMediaTime())
            animationGeneration += 1
            isAnimating = false
            pendingHoverFollow = nil
            targetSize = size
            currentGeometry = nextGeometry
            let maxBottomOffset = currentGeometry.menuBarHeight - currentGeometry.floatingDrop
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            canvas.stopMotion()
            canvas.setHoverFollowTarget(size: size, shift: shift, lift: lift,
                                        from: (startSize, startShift, startLift),
                                        initialVelocity: (motion.width, motion.height,
                                                          motion.shift + (overlay?.vx ?? 0),
                                                          motion.lift - (overlay?.vy ?? 0)),
                                        baseLift: previousLift,
                                        maxBottomOffset: maxBottomOffset)
            canvas.renderCurrentHoverFollow()
            CATransaction.commit()
            return true
        }
        let previousLift = currentGeometry.surfaceLift
        let startSize = canvas.visibleSize ?? targetSize
        let startShift = canvas.visibleShift ?? currentGeometry.surfaceShift
        let startLift = canvas.visibleLift ?? previousLift
        targetSize = size
        currentGeometry = nextGeometry
        let maxBottomOffset = currentGeometry.menuBarHeight - currentGeometry.floatingDrop
        canvas.setHoverFollowTarget(size: size, shift: shift, lift: lift,
                                    from: (startSize, startShift, startLift),
                                    baseLift: previousLift,
                                    maxBottomOffset: maxBottomOffset)
        canvas.advanceHoverFollow(at: CACurrentMediaTime())
        return true
    }

    /// Hovered around a camera capsule, the closed content's own height, to
    /// centre it in the taller island; nil keeps it at the top edge.
    func setContentRestingHeight(_ height: CGFloat?) {
        canvas.contentRestingHeight = height
    }

    func setHoverHandler(_ handler: @escaping (Bool) -> Void) {
        canvas.hoverChanged = handler
        quickAccessContainer?.hoverChanged = handler
    }

    func containsHover(_ screenPoint: CGPoint) -> Bool {
        guard isPresented, !concealedForMissionControl else { return false }
        // Hover follows the destination bounds, not a transient mask edge.
        // A resize must never turn a stationary pointer into an exit.
        if currentGeometry.contains(screenPoint, in: targetSize) { return true }
        guard let container = quickAccessContainer else { return false }
        let point = container.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
        return container.hoverRects.contains { $0.contains(point) }
    }

    /// The island is on its way to a new size.
    var isResizing: Bool { isAnimating }

    /// The page of an island that opens is still to be built.
    var awaitsPage: Bool {
        get { canvas.awaitsPage }
        set { canvas.awaitsPage = newValue }
    }

    func whenSettled(_ action: @escaping () -> Void) {
        settledActions.append(action)
        if !isAnimating { runSettledActions() }
    }

    private func runSettledActions() {
        let actions = settledActions
        settledActions.removeAll()
        for action in actions { DispatchQueue.main.async(execute: action) }
    }

    /// The stationary island must stay on Show Desktop for file drops, but it
    /// covers desktop names in Mission Control. A full-screen overview window
    /// is the cheap hint, and the frame probe, which waits on the window
    /// server, runs only while one is up or the island is concealed.
    private func syncMissionControlMonitoring() {
        updateMissionControlTimer()
        if panel.isVisible { refreshMissionControlState(now: true) }
    }

    /// Mission Control's zoom lasts about a third of a second; found a
    /// quarter of a second into it, plus the timer's slack, the island began
    /// to draw in at a different point of that zoom each time. The window
    /// list read without desktop elements costs about 0.3 ms.
    private var missionControlCheckInterval: TimeInterval {
        overviewWasVisible || concealedForMissionControl ? 0.08 : 0.1
    }

    private func updateMissionControlTimer() {
        guard panel.isVisible || concealedForMissionControl else {
            missionControlTimer?.invalidate()
            missionControlTimer = nil
            return
        }
        let interval = missionControlCheckInterval
        if missionControlTimer?.timeInterval != interval {
            missionControlTimer?.invalidate()
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                if !OutgoingDrag.isActive { self?.pollMissionControlState() }
            }
            timer.tolerance = interval / 8
            missionControlTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    /// The timer's own look at the window list, away from the main thread: a
    /// window server busy with an opening island or Mission Control's zoom can
    /// take several frames to hand it over, and the island stood still for it.
    private func pollMissionControlState() {
        guard !overviewRequested,
              ProcessInfo.processInfo.systemUptime - lastMissionControlCheck >= missionControlCheckInterval else { return }
        overviewRequested = true
        let screen = currentGeometry.screen, check = lastMissionControlCheck
        Self.overviewQueue.async { [weak self] in
            let overview = NotchFrameProbe.overviewIsVisible(on: screen)
            DispatchQueue.main.async { self?.overviewWasRead(overview, since: check) }
        }
    }

    private func overviewWasRead(_ overview: Bool, since check: TimeInterval) {
        overviewRequested = false
        // An answer needed at once meanwhile is newer than this one.
        guard check == lastMissionControlCheck, missionControlTimer != nil else { return }
        noteOverview(overview)
    }

    private func refreshMissionControlState(now immediate: Bool = false) {
        guard immediate || ProcessInfo.processInfo.systemUptime - lastMissionControlCheck >= missionControlCheckInterval
        else { return }
        noteOverview(NotchFrameProbe.overviewIsVisible(on: currentGeometry.screen), now: immediate)
    }

    private func noteOverview(_ overview: Bool, now immediate: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        lastMissionControlCheck = now
        // Most of the time no overview is up. Poll less often then, but keep
        // the original restore cadence and immediate checks before revealing.
        defer { updateMissionControlTimer() }
        let appeared = overview && !overviewWasVisible
        overviewWasVisible = overview
        // The window list costs a fraction of a millisecond; a probe reading
        // waits up to a frame for the window server. Without an overview the
        // desktop needs no reading at all. While one stays up the reading is
        // repeated slowly, and once it closes the desktop is confirmed promptly.
        guard overview || concealedForMissionControl else { return }
        // Already taken in and the overview still up: nothing to learn. The
        // probe blocks this thread up to a frame and flushes the layer tree,
        // which stuttered the shrink still running beneath Mission Control.
        if concealedForMissionControl && overview {
            desktopReadings = 0
            return
        }
        let interval = concealedForMissionControl && !overview ? 0.08 : 0.5
        guard immediate || appeared || now - lastMissionControlProbe >= interval else { return }
        lastMissionControlProbe = now
        sampleMissionControl()
    }

    /// How long a side island waits for the system's to return.
    private static let systemIslandReturn: TimeInterval = 0.5
    /// A closed side island keeps its place in Mission Control, as the
    /// system's island does, and goes by that island alone: it moves with it,
    /// merges into the camera once it is gone and comes out again as it
    /// returns. Timed from Mission Control itself, whose zoom a trackpad can
    /// hold, reverse and let go of at any point, it was always out of step.
    private var staysInOverview = false {
        didSet { if staysInOverview != oldValue { followsSystemIslandClosely?(staysInOverview) } }
    }
    /// Asks for the system's island to be read often, or no longer.
    var followsSystemIslandClosely: ((Bool) -> Void)?
    /// The staying island has merged away, as the system's is gone.
    private var mergedInOverview = false
    private var overviewGoneSince: TimeInterval?
    /// The motion under way brings the island out from the system's.
    private var emergesBeside = false
    /// The latest motion in or out beside the system's island.
    private var besideMotion: NotchBesideMotion?
    /// The same for an island opening from beside the system's, or closing
    /// back there: where that one's pill is drawn meanwhile.
    private var pillMotion: NotchBesideMotion?
    /// When the system's island began to draw in, while it shows none.
    var systemIslandEnded: TimeInterval?
    /// Told of no more, its pill still stands where it was: long enough to
    /// merge into it there.
    var systemIslandStandsEmpty = false
    /// How tall the system's island stands while it is open, and how tall it
    /// did when this one was last laid out beside it.
    var systemIslandOpenHeight: CGFloat?
    private var laidOutOpenHeight: CGFloat?
    /// The island had begun to leave when Mission Control closed. Until then
    /// it is still whole on screen, and its content has nothing to return from.
    private var missionControlShrank = false

    private func followSystemIslandInOverview() {
        guard let size = missionControlRestorationSize, let geometry = missionControlRestorationGeometry,
              geometry.besideSystemIsland != nil else {
            mergeInOverview()
            return
        }
        // Anything opened meanwhile waits for Mission Control to close.
        guard size.height <= geometry.stripHeight + 1 + NotchHoverEmphasis.sideGrowth else { return }
        let emerges = mergedInOverview
        present(size: size, geometry: geometry, animated: true, transitionContent: emerges ? .reveal : .none,
                usesGlass: missionControlRestorationUsesGlass, steady: true, preserveMissionControlRestoration: true)
        mergedInOverview = false
        missionControlShrank = false
    }

    private func mergeInOverview() {
        // The system's island still up, only this one has nothing to show.
        guard !mergedInOverview,
              let system = missionControlRestorationGeometry?.besideSystemIsland ?? cameraGeometry?.physicalCamera
                ?? currentGeometry.besideSystemIsland else { return }
        let merged = currentGeometry.merged(into: system, under: cameraGeometry?.physicalCamera)
        mergedInOverview = true
        missionControlShrank = true
        // Under the camera it is out of sight, and stays on screen there.
        present(size: merged.mergedSize, geometry: merged, animated: true, transitionContent: .depart,
                steady: true, preserveMissionControlRestoration: true, joinsSystemIsland: true)
    }

    private func sampleMissionControl() {
        missionControlFrameProbeCount += 1
        let overview = NotchFrameProbe.overviewIsVisible(on: currentGeometry.screen)
        // The overview on screen is answer enough. The frame probe waits on
        // the window server for up to a frame, which only delayed the island
        // drawing in while Mission Control's zoom was already under way.
        if overview && !concealedForMissionControl {
#if LATTICE_DEVELOPMENT
            NotchTrace.log("sample overview=true, conceal at once")
#endif
            desktopReadings = 0
            concealForMissionControl()
            return
        }
        let probe = frameProbe ?? NotchFrameProbe(collectionBehavior: panel.collectionBehavior)
        frameProbe = probe
#if LATTICE_DEVELOPMENT
        let probeStart = CACurrentMediaTime()
#endif
        let animates = probe.serverAnimatesFrames(level: panel.level, screen: currentGeometry.screen)
#if LATTICE_DEVELOPMENT
        NotchTrace.log("sample overview=\(overview) animates=\(animates) mc=\(concealedForMissionControl) probe=\(Int((CACurrentMediaTime() - probeStart) * 1000))ms readings=\(desktopReadings)")
#endif
        if animates || (overview && !concealedForMissionControl) {
            desktopReadings = 0
            guard !concealedForMissionControl else { panel.ignoresMouseEvents = true; return }
            concealForMissionControl()
        } else if concealedForMissionControl {
            if overview {
                // While the overview stays visible, the user is still in Mission Control.
                // Reset desktop readings and never restore until the overview is dismissed.
                desktopReadings = 0
                return
            }
            desktopReadings += 1
            guard desktopReadings >= 3 else { return }
            // An activity that ended with its desktop out of sight, as a
            // camera preview's does, starts again now. Shown before that, the
            // island would grow around the camera only to step aside at once.
            if staysInOverview, mergedInOverview, missionControlRestorationSize != nil {
                let now = ProcessInfo.processInfo.systemUptime
                let since = overviewGoneSince ?? now
                overviewGoneSince = since
                guard now - since >= Self.systemIslandReturn else { return }
            }
            restoreFromMissionControl()
        }
    }

    private func concealForMissionControl() {
        concealedForMissionControl = true
        mergedInOverview = false
        overviewGoneSince = nil
        missionControlConcealmentHandled = false
        missionControlShrank = false
        recordMissionControlRequest(size: hidesWhenSettled ? nil : targetSize, geometry: currentGeometry, usesGlass: targetUsesGlass)
        // Reopened during the fade back in, the panel is still on its way
        // to the alpha kept from the first entry.
        if !restoringFromMissionControl {
            missionControlAlpha = missionControlFadeTarget.flatMap { $0 > 0 ? $0 : nil } ?? panel.alphaValue
        }
        missionControlMouseEvents = mouseEventsBeforeHide ?? panel.ignoresMouseEvents
        panel.ignoresMouseEvents = true
        if panel.isVisible, !hidesWhenSettled, !relocationHidden, currentGeometry.besideSystemIsland != nil,
           targetSize.height <= currentGeometry.stripHeight + 1 + NotchHoverEmphasis.sideGrowth {
            staysInOverview = true
            completeMissionControlConcealment()
        } else if panel.isVisible {
            // Mission Control's zoom holds the island's last frame on screen
            // until it ends; motion begun meanwhile showed only as a jump to
            // wherever it had got to. Keep any active indicator intact until
            // the island has shrunk out of sight so it never flashes through
            // the closed island state before hiding.
            missionControlShrinkGeneration += 1
            let shrink = missionControlShrinkGeneration
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.missionControlZoomHold) { [weak self] in
                guard let self, self.concealedForMissionControl, self.panel.isVisible,
                      shrink == self.missionControlShrinkGeneration else { return }
                self.shrinkForMissionControl()
            }
        } else {
            completeMissionControlConcealment()
            panel.alphaValue = 0
            syncMissionControlMonitoring()
        }
    }

    /// How long Mission Control's opening zoom keeps the island's window
    /// from updating on screen, measured from when the overview is found.
    static let missionControlZoomHold: TimeInterval = 0.42

    private func restoreFromMissionControl() {
        // Run deferred notice/panel cleanup while still concealed so any
        // resulting refresh updates restoration size/geometry silently instead
        // of flashing an intermediate presentation before restore runs.
        completeMissionControlConcealment()
        concealedForMissionControl = false
        staysInOverview = false
        // A shrink still waiting for the zoom to end has nothing to do now.
        missionControlShrinkGeneration += 1
        desktopReadings = 0
        panel.ignoresMouseEvents = hidesWhenSettled ? true : missionControlMouseEvents
        let restoreSize = missionControlRestorationSize
        let restoreGeometry = missionControlRestorationGeometry ?? currentGeometry
        let usesGlass = missionControlRestorationUsesGlass
        missionControlRestorationSize = nil
        missionControlRestorationGeometry = nil
        missionControlRestorationUsesGlass = false
        let alpha = missionControlAlpha > 0 ? missionControlAlpha : 1.0
        if let restoreSize {
            restoringFromMissionControl = true
            // Mission Control closed again before the island had gone: it
            // grows back from the shape and opacity still on screen, instead
            // of starting over from the notch while the fade carries on.
            let resumes = panel.isVisible && panel.alphaValue > 0.02
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
#if LATTICE_DEVELOPMENT
            NotchTrace.log("restoreMC size=\(restoreSize) resumes=\(resumes) alpha=\(panel.alphaValue) visible=\(panel.isVisible)")
#endif
            if resumes { fadeMissionControl(to: alpha) } else { setMissionControlAlpha(alpha) }
            present(size: restoreSize, geometry: restoreGeometry,
                    animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                    transitionContent: resumes && !missionControlShrank && restoreSize == targetSize ? .none : .reveal,
                    revealFromHidden: !resumes, usesGlass: usesGlass)
            if !panel.isVisible { panel.orderFrontRegardless() }
            restoringFromMissionControl = false
            mergedInOverview = false
        } else {
            // An external hide cancels restoration even if the entry animation
            // is still drawing a nonzero camera cutout.
            hide(animated: false)
            setMissionControlAlpha(alpha)
            syncMissionControlMonitoring()
        }
        missionControlDidRestore?()
    }

    private func completeMissionControlConcealment() {
        guard !missionControlConcealmentHandled else { return }
        missionControlConcealmentHandled = true
        missionControlDidConceal?()
    }

    /// The island's geometry around the camera while it stands beside the
    /// system's island: where it merges to once that one is gone.
    var cameraGeometry: NotchGeometry?

    /// Mission Control opening takes the island back into the screen edge,
    /// the way it grows out of it when Mission Control closes, then fades
    /// what is left so nothing stays where the overview draws. A side island
    /// merges into the system's, or into the camera where that one has gone.
    /// A hidden or resting island, or Reduce Motion, just fades.
    private func shrinkForMissionControl() {
        missionControlShrank = true
        let isBeside = currentGeometry.besideSystemIsland != nil
        // The system's island stays up in Mission Control, narrower or wider
        // than it was: the geometry asked for since entry has it as it is now.
        // Gone already, as a camera preview's, it leaves the camera to merge
        // into just the same.
        let system = isBeside ? (missionControlRestorationGeometry ?? currentGeometry).besideSystemIsland
            ?? cameraGeometry?.physicalCamera : nil
        // Into the camera itself: a notice reaching toward its wider side has
        // its centre beside the camera's. The restoration keeps the geometry
        // recorded on entry; this shrink must not replace it.
        var centred = system.map { currentGeometry.merged(into: $0, under: cameraGeometry?.physicalCamera) }
            ?? (isBeside ? cameraGeometry : nil) ?? currentGeometry
        centred.surfaceShift = 0
        let hidden = system == nil ? centred.hiddenSize : centred.mergedSize
        let drawn = canvas.visibleSize ?? targetSize
#if LATTICE_DEVELOPMENT
        NotchTrace.log("shrinkMC drawn=\(drawn) hidden=\(hidden) anim=\(isAnimating) alpha=\(panel.alphaValue) hideSettled=\(hidesWhenSettled)")
#endif
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !hidesWhenSettled,
              !relocationHidden, isBeside || drawn != hidden else {
            fadeMissionControl(to: 0) { [weak self] in
                self?.completeMissionControlConcealment()
            }
            return
        }
        // Steps left from an earlier visit, cut short by a restore, stay out
        // of this one.
        missionControlShrinkGeneration += 1
        let shrink = missionControlShrinkGeneration
        // First into the cutout's own outline: the camera's height and
        // corners held while only the width draws in, so nothing of ours
        // moves against the notch's edge. Once it lines up with the notch
        // it is out of sight; only then does it tuck a little further in, so
        // no hairline of its outline shows as it fades.
        present(size: hidden, geometry: centred, animated: true, transitionContent: .depart,
                steady: true, preserveMissionControlRestoration: true, joinsSystemIsland: system != nil)
        whenSettled { [weak self] in
            guard let self, self.concealedForMissionControl, self.panel.alphaValue > 0,
                  shrink == self.missionControlShrinkGeneration else { return }
            self.completeMissionControlConcealment()
            guard !self.currentGeometry.floats else { self.fadeMissionControl(to: 0); return }
            let cutout = self.currentGeometry.bareCutout
            let tucked = CGSize(width: max(0, cutout.width - 8), height: max(0, cutout.height - 4))
            // Lined up with the notch, it is out of sight: the tuck and the
            // fade run together, so the island is gone soon after Mission
            // Control has settled, not a second later.
            self.present(size: tucked, geometry: centred, animated: true, transitionContent: .none,
                         steady: true, preserveMissionControlRestoration: true)
            self.fadeMissionControl(to: 0)
        }
    }

    /// The alpha at once, taking over from any fade still running, which
    /// would otherwise carry on over it.
    private func setMissionControlAlpha(_ alpha: CGFloat) {
        missionControlFadeGeneration += 1
        missionControlFadeTarget = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            panel.animator().alphaValue = alpha
        }
        panel.alphaValue = alpha
    }

    private func fadeMissionControl(to alpha: CGFloat, completion: (() -> Void)? = nil) {
#if LATTICE_DEVELOPMENT
        NotchTrace.log("fadeMC to=\(alpha) from=\(panel.alphaValue)")
#endif
        missionControlFadeGeneration += 1
        let generation = missionControlFadeGeneration
        missionControlFadeTarget = alpha
        NSAnimationContext.runAnimationGroup({ context in
            // Tucked inside the notch by now, the island can fade at leisure.
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : (alpha == 0 ? 0.25 : 0.12)
            panel.animator().alphaValue = alpha
        }, completionHandler: { [weak self] in
            guard let self else { completion?(); return }
            // A newer fade or restore owns the panel now.
            guard generation == self.missionControlFadeGeneration else { return }
            self.missionControlFadeTarget = nil
            if alpha == 0 && self.concealedForMissionControl {
                self.panel.orderOut(nil)
            }
            completion?()
        })
    }

    var visibleFrame: CGRect {
        var frame = currentGeometry.frame(for: canvas.visibleSize ?? targetSize)
        // A moving island's centre may still be on its way to the new one;
        // pixel rounding of one at rest is not a shift.
        if let shift = canvas.visibleShift, abs(shift - currentGeometry.surfaceShift) >= 1 {
            frame.origin.x += shift - currentGeometry.surfaceShift
        }
        if let lift = canvas.visibleLift, abs(lift - currentGeometry.surfaceLift) >= 1 {
            frame.origin.y += lift - currentGeometry.surfaceLift
        }
        return frame
    }

    /// The island's own surface, without the floating controls beside it.
    func containsSurface(_ screenPoint: CGPoint) -> Bool {
        guard isPresented, !concealedForMissionControl else { return false }
        return canvas.containsVisiblePoint(canvas.convert(panel.convertPoint(fromScreen: screenPoint), from: nil))
    }

    /// Whether the silhouette the island is settling into contains a screen
    /// point. The hover pulse resizes the island under a pointer that has not
    /// moved; the shape still in motion would reject a click it is growing to cover.
    func containsDestination(_ screenPoint: CGPoint) -> Bool {
        guard isPresented, !concealedForMissionControl else { return false }
        return canvas.containsDestinationPoint(canvas.convert(panel.convertPoint(fromScreen: screenPoint), from: nil))
    }

    func contains(_ screenPoint: CGPoint) -> Bool {
        if containsSurface(screenPoint) { return true }
        guard isPresented, !concealedForMissionControl, let container = quickAccessContainer else { return false }
        return container.containsButton(at: container.quickView.convert(panel.convertPoint(fromScreen: screenPoint), from: nil))
    }

    func setFileDropActions(_ actions: NotchFileDropActions?) { canvas.setFileDropActions(actions) }

    func setActivationArea(_ rect: CGRect, title: String, willPress: @escaping () -> Void, activate: @escaping () -> Void) {
        canvas.setActivationArea(rect, title: title, willPress: willPress, activate: activate)
    }

    /// The island's own button under a screen point, where a click opens it.
    func activationButton(at screenPoint: CGPoint) -> NotchActivationButton? {
        guard isPresented, !concealedForMissionControl else { return nil }
        return panel.contentView?.hitTest(panel.convertPoint(fromScreen: screenPoint)) as? NotchActivationButton
    }

#if LATTICE_DEVELOPMENT
    func probeOnNextLayout(_ action: @escaping () -> Void) {
        quickAccessContainer?.nextProbeLayout = action
        quickAccessContainer?.needsLayout = true
    }

    func probePresentDuringLayout(size: CGSize, geometry: NotchGeometry) -> Bool {
        guard let container = quickAccessContainer else { return false }
        var backingReady = false
        container.nextProbeLayout = { [weak self] in
            guard let self else { return }
            self.present(size: size, geometry: geometry, animated: true, quickAccess: .initial)
            backingReady = self.contentCanvasSize.height + 0.5 >= size.height
        }
        container.needsLayout = true
        container.layoutSubtreeIfNeeded()
        return backingReady
    }

    var contentProbeOpacity: Float { canvas.contentProbeOpacity }
    var contentProbeAnimating: Bool { canvas.contentProbeAnimating }
    var contentProbeAlpha: CGFloat { canvas.contentProbeAlpha }
    var contentProbeReplacing: Bool { canvas.contentProbeReplacing }
    var contentProbeBlurred: Bool { canvas.contentProbeBlurred }
    var contentProbeGrowing: Bool { canvas.contentProbeGrowing }
    var contentProbeGrowthDrift: CGFloat { canvas.contentProbeGrowthDrift }
    var backdropProbeFrame: CGRect { canvas.backdropProbeFrame }
    var backdropProbeIndependent: Bool { canvas.backdropProbeIndependent }
    var backdropProbeFollowsSilhouette: Bool { canvas.backdropProbeFollowsSilhouette }
    var silhouetteProbePath: CGPath? { canvas.visiblePath }
    var silhouetteProbeFloatingGap: CGFloat? { canvas.floatingGap }
    var outlineProbeAllRound: Bool { canvas.outlineProbeAllRound }
    /// The size the running resize started from.
    var motionProbeStart: CGSize? { canvas.motionProbeStart }
    var backdropProbeContour: Path { canvas.backdropPresentation.contour }
    var backdropProbeUsesGlass: Bool { canvas.usesGlass }
    var backdropProbeOpenness: Double { canvas.backdropPresentation.openness }
    var outlineProbeOpacity: Float { canvas.outlineProbeOpacity }
    var outlineProbeWidth: CGFloat { canvas.outlineProbeWidth }
    var outlineProbeTopOpen: Bool { canvas.outlineProbeTopOpen }
    /// Nil where this macOS has no overlay Spaces to offer.
    var overlayProbeHolds: Bool? { overlaySpace.map { $0.probeHolds(panel) } }
    var backdropProbeScheduled: Bool { canvas.backdropDisplayLink != nil }
    var backdropProbeTicks: Int { canvas.backdropTicks }
    func synchronizeBackdropProbe() { canvas.synchronizeBackdrop() }

    var quickAccessProbeTrackingAreas: Int { quickAccessContainer?.trackingAreas.count ?? 0 }
    var quickAccessProbeInteractive: Bool { quickAccessContainer?.motion.interactive == true }
    var quickAccessProbeCenters: [CGPoint] {
        guard let container = quickAccessContainer else { return [] }
        let motion = container.motion
        return motion.placements.map { placement in
            panel.convertPoint(toScreen: container.quickView.convert(placement.center(progress: 1), to: nil))
        }
    }

    /// The floating layer's opacity at a screen point, drawn offscreen.
    func quickAccessProbeOpacity(at screenPoint: CGPoint) -> CGFloat? {
        guard let view = quickAccessContainer?.quickView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let point = view.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
        let scale = CGFloat(bitmap.pixelsWide) / max(1, view.bounds.width)
        // Bitmap rows run from the top.
        let row = view.isFlipped ? point.y : view.bounds.height - point.y
        return bitmap.colorAt(x: Int(point.x * scale), y: Int(row * scale))?.alphaComponent
    }

    func beginProbeDrop(_ pasteboard: NSPasteboard, localSource: Bool = false) -> NSDragOperation {
        canvas.beginDrop(pasteboard, localSource: localSource)
    }
    func finishProbeDrop(_ pasteboard: NSPasteboard) -> Bool { canvas.finishDrop(pasteboard) }
#endif

    /// The area reserved for the island inside the window.
    var contentCanvasSize: CGSize { canvas.bounds.size }
    /// The fixed stage the island's content is laid out on.
    var contentStageSize: CGSize { canvas.hostedSize }

    var contentTopOnScreen: CGFloat {
        panel.convertPoint(toScreen: canvas.contentTopInWindow).y
    }

    func close() {
        missionControlTimer?.invalidate()
        missionControlTimer = nil
        panel.visibilityDidChange = nil
        cancelRelocation()
        animationGeneration += 1
        isAnimating = false
        concealedForFrameChange = false
        canvas.stopMotion()
        // A hover follow's display link fires until it is invalidated.
        canvas.stopHoverFollow()
        pendingHoverFollow = nil
        quickAccessContainer?.stopFollowing()
        quickAccessContainer?.motion.setVisible(false, animated: false)
        quickAccessContainer?.setHoverRects([])
        panel.orderOut(nil)
        panel.contentView = nil
        overlaySpace?.close()
        frameProbe?.close()
        frameProbe = nil
        runSettledActions()
    }
}

/// SwiftUI lays out and draws a hosting view a frame after it is resized, so
/// a view sized with the island's reserved area showed its content, its
/// material and its floating controls a frame out of place whenever the
/// window grew or shrank around a transition. Each hosting view instead
/// keeps one stage, as large as the largest display and centred on the
/// island, which no resize of the window changes.
enum NotchStage {
    static func size(including size: CGSize) -> CGSize {
        let largest = NSScreen.screens.reduce(CGSize.zero) {
            CGSize(width: max($0.width, $1.frame.width), height: max($0.height, $1.frame.height))
        }
        return CGSize(width: max(size.width, largest.width), height: max(size.height, largest.height))
    }

    /// A stage of `stage` size centred on the top of `bounds`.
    static func frame(_ stage: CGSize, in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.midX - stage.width / 2, y: bounds.minY, width: stage.width, height: stage.height)
    }
}

/// Nothing announces the window server's animated mode. An invisible two-point
/// window resized right before the island's own frame change tells whether the
/// server applies frames immediately: outside Mission Control the new size
/// reads back at once, inside it the previous size is still reported while the
/// server animates. Only a size change is applied synchronously, once the
/// layer tree is flushed; a move is deferred and would read back stale anywhere.
final class NotchFrameProbe {
    private let window: NotchPanel
    private var grown = false

    init(collectionBehavior: NSWindow.CollectionBehavior) {
        window = NotchPanel(contentRect: CGRect(x: 0, y: 0, width: 2, height: 2),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = collectionBehavior
        let content = NSView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        content.wantsLayer = true
        window.contentView = content
    }

    /// AppKit aligns window bounds to pixels; sub-point differences are no change.
    static func matches(_ frame: CGRect, _ other: CGRect) -> Bool {
        abs(frame.minX - other.minX) <= 0.5 && abs(frame.minY - other.minY) <= 0.5
            && abs(frame.width - other.width) <= 0.5 && abs(frame.height - other.height) <= 0.5
    }

    /// On macOS 27 Mission Control and App Exposé cover the display with a
    /// WindowManager's full-screen layer-19 overview and the older Dock
    /// layer-18 heuristic trigger concealment, alongside the frame probe.
    /// The WindowManager size check excludes Stage Manager's strip and its
    /// layer-18 Show Desktop window. Dock-owned layer-18 windows retain the
    /// existing heuristic; their Show Desktop behavior needs OS verification.
    static func overviewIsVisible(on screen: CGRect) -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        return windows.contains { window in
            let owner = window[kCGWindowOwnerName as String] as? String
            let layer = window[kCGWindowLayer as String] as? Int
            let name = window[kCGWindowName as String] as? String
            if name == "ExposeShieldWindow" || name == "Spaces Bar" { return true }
            if owner == "Dock" { return layer == 18 }
            guard owner == "WindowManager", layer == 19,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (bounds["Width"] ?? 0) >= screen.width - 1 && (bounds["Height"] ?? 0) >= screen.height - 1
        }
    }

    /// Keeps the probe on the island's display, below its menu bar so the
    /// space measurements never count it, at the island's own level.
    func attach(level: NSWindow.Level, screen: CGRect) {
        if window.level != level { window.level = level }
        let side: CGFloat = grown ? 40 : 2
        let frame = CGRect(x: screen.minX, y: screen.minY, width: side, height: side)
        if !Self.matches(frame, window.frame) { window.setFrame(frame, display: false) }
        if !window.isVisible { window.orderFrontRegardless() }
    }

    /// Whether a frame set on an on-screen window right now would be animated.
    /// Unknown geometry reads as immediate, keeping the ordinary resize, and so
    /// does a flush that could not commit: inside an AppKit layout pass or an
    /// explicit transaction the layer tree stays pending, the server still
    /// shows the old size, and that lag would pass for Mission Control on the
    /// desktop. The probe's presentation layer trails its model exactly then.
    /// The reading waits for the server to apply the flushed commit, up to a
    /// frame (5 ms median, 15 ms at the 90th percentile in the presentation
    /// checks); a direct window-server query waits just the same.
    func serverAnimatesFrames(level: NSWindow.Level, screen: CGRect) -> Bool {
        if !window.isVisible {
            // A panel created directly in hidden-until-hover mode has not
            // primed this probe. Give the server a settled initial frame.
            attach(level: level, screen: screen)
            window.contentView?.layoutSubtreeIfNeeded()
            CATransaction.flush()
        }
        grown.toggle()
        attach(level: level, screen: screen)
        window.contentView?.layoutSubtreeIfNeeded()
        CATransaction.flush()
        guard let layer = window.contentView?.layer, let committed = layer.presentation()?.bounds.size,
              abs(committed.width - layer.bounds.width) <= 0.5, abs(committed.height - layer.bounds.height) <= 0.5,
              window.windowNumber > 0,
              let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(window.windowNumber))
                            as? [[String: Any]])?.first,
              let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
              let width = bounds["Width"], let height = bounds["Height"] else { return false }
        return abs(width - window.frame.width) > 0.5 || abs(height - window.frame.height) > 0.5
    }

    func close() { window.orderOut(nil) }
}

final class NotchPanel: NSPanel, NotchWaveHold {
    static let overlayCollectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle
    ]
    // Status items own the screen edge at their level, even when our view's
    // hit test includes it. Keep the island above them, below native menus.
    // Full-screen launchers (Liftoff) sit one above the status bar, so take
    // the next level: otherwise opening one covers the island outright.
    static let normalLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
    static let fullscreenLevel = NSWindow.Level.floating
    var acceptsKeyFocus = false
    /// Whether scrolling or touching the island may make it key. The closed
    /// island never takes the keyboard: once key, the app being typed in lost
    /// its text focus, and closing the island did not give it back.
    var takesKeyForInput: () -> Bool = { true }
    /// The native confirmation owns key focus until it closes. Several Island
    /// input paths (including scroll/touch and frame restoration) call makeKey()
    /// independently of the event monitors, so enforce this at the window.
    var blocksKeyDuringConfirmation = false
    /// The native window's silhouette is smaller than its reserved frame.
    /// Only override a stale background-app cursor on the visible surface.
    var nonKeyCursorSurfaceContains: ((CGPoint) -> Bool)?
    var blocksFirstResponder: ((NSView) -> Bool)?
    var handleScroll: ((NSEvent) -> Bool)?
    /// A right-click the island answers itself, such as the closed island's activity menu.
    var handleSecondaryClick: ((NSEvent) -> Bool)?
    var handleIndirectTouches: ((NSEvent, NSView) -> Bool)?
    /// A finger on a touchscreen, which the island answers itself while it
    /// is closed. True claims the stroke.
    var handleDirectTouches: ((NSEvent) -> Bool)?
    /// Whether a click a touchscreen made lands where the island answers
    /// fingers itself.
    var ownsTouchClick: ((NSEvent) -> Bool)?
    /// Until when the clicks a claimed stroke may also produce are dropped,
    /// so a tap that opened the island does not close it again.
    private var touchClicksDroppedUntil: TimeInterval = 0
    /// Clicks a touchscreen makes are marked as such; once its fingers have
    /// reached the island themselves, those are always theirs to answer.
    private var receivesDirectTouches = false
    var visibilityDidChange: (() -> Void)?
    /// Set while the panel is offscreen only to change displays. The music
    /// wave keeps its pose instead of falling to dots and starting again.
    var holdsWave = false {
        didSet {
            guard holdsWave != oldValue else { return }
            // Stop a hidden copy now. A newly ordered-in panel may not have
            // its visible occlusion state yet; its normal notification resumes
            // that policy without briefly turning the arriving wave into dots.
            guard holdsWave || !isVisible else { return }
            NotificationCenter.default.post(name: NotchEqualizerView.holdWaveNotification, object: self)
        }
    }
    /// Never let floating Quick Access buttons become first responder, so macOS
    /// Keyboard Navigation never draws a focus ring around them.
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        if let view = responder as? NSView, blocksFirstResponder?(view) == true {
            return false
        }
        return super.makeFirstResponder(responder)
    }

    override var canBecomeKey: Bool { acceptsKeyFocus && !blocksKeyDuringConfirmation }
    override var canBecomeMain: Bool { false }
    // Liquid Glass swaps to a flat, blurred stand-in in a window that looks
    // inactive, and a non-activating panel only looks active while it holds
    // key focus: an island opened by hover stayed dull until clicked. Like
    // the menu bar it hangs from, the island always looks active, without
    // taking the keyboard from the app in front. AppKit's own glass windows
    // answer this private question the same way.
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    // AppKit describes a non-activating panel as a system dialog, which tiling
    // window managers then track and list on whichever space is current; the
    // borderless overlays they leave alone are undescribed windows.
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { .unknown }

    // Ordering out a window detaches its sheet without ever running the
    // sheet's completion, which would leave a dialog opened inside the island
    // waiting forever after a lock, sleep or teardown. End it first.
    override func orderOut(_ sender: Any?) {
        if let sheet = attachedSheet { endSheet(sheet, returnCode: .cancel) }
        super.orderOut(sender)
        visibilityDidChange?()
    }

    override func orderFrontRegardless() {
        super.orderFrontRegardless()
        visibilityDidChange?()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .mouseMoved,
           !isKeyWindow, !ignoresMouseEvents, NSEvent.pressedMouseButtons == 0,
           nonKeyCursorSurfaceContains?(event.locationInWindow) == true {
            // Cursor rectangles ordinarily come from the key window. A
            // nonactivating Island opened by hover isn't key, even when it is
            // the uppermost interactive window. Reassert an arrow here rather
            // than inheriting the I-beam from a text field beneath it.
            NSCursor.arrow.set()
        }
        if event.type == .directTouch {
            receivesDirectTouches = true
            if handleDirectTouches?(event) == true {
                touchClicksDroppedUntil = ProcessInfo.processInfo.systemUptime + 0.5
                return
            }
        }
        // Only the clicks a touch generates are dropped: a mouse clicked
        // just after a tap still reaches the page.
        if [.leftMouseDown, .leftMouseUp, .leftMouseDragged].contains(event.type), event.subtype == .touch,
           ProcessInfo.processInfo.systemUptime < touchClicksDroppedUntil
            || (receivesDirectTouches && ownsTouchClick?(event) == true) {
            return
        }
        if event.type == .rightMouseDown, handleSecondaryClick?(event) == true { return }
        if event.type == .scrollWheel {
            if takesKeyForInput() {
                acceptsKeyFocus = true
                if !isKeyWindow { makeKey() }
            }
            if handleScroll?(event) == true || HorizontalWheelScrolling.handle(event) { return }
        }
        super.sendEvent(event)
    }
}

/// The notch keeps its existing masked canvas. A separate, transparent sibling
/// holds the drops, so both surfaces share one window, focus and capture policy.
private final class NotchQuickAccessContainer: NSView {
    let canvas: NotchCanvas
    let motion: NotchQuickAccessMotion
    /// The buttons' stage, one hosting layer per side above it.
    let quickView: NSView
    private var sideViews: [NotchQuickAccessSide: NSHostingView<AnyView>] = [:]
    private(set) var hoverRects: [CGRect] = []
    private var hoverTrackingAreas: [NSTrackingArea] = []
    var hoverChanged: ((Bool) -> Void)?
    var gutter: CGFloat = 0 { didSet { needsLayout = true } }
    var bottomInset: CGFloat = 0 { didSet { needsLayout = true } }
    private var stage = CGSize.zero
#if LATTICE_DEVELOPMENT
    var nextProbeLayout: (() -> Void)?
#endif
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var focusRingType: NSFocusRingType { get { .none } set {} }
    override func drawFocusRingMask() {}

    init(canvas: NotchCanvas, content: (NotchQuickAccessMotion, NotchBackdropPresentation, NotchQuickAccessSide) -> AnyView) {
        self.canvas = canvas
        let motion = NotchQuickAccessMotion()
        self.motion = motion
        let stage = NotchQuickAccessStage(motion: motion)
        quickView = stage
        quickView.wantsLayer = true
        quickView.autoresizesSubviews = true
        quickView.isHidden = true
        quickView.focusRingType = .none
        for side in NotchQuickAccessSide.allCases {
            let view = NotchHostingView(rootView: content(motion, canvas.backdropPresentation, side))
            view.allowsFirstResponder = false
            view.sizingOptions = []
            view.wantsLayer = true
            view.autoresizingMask = [.width, .height]
            view.focusRingType = .none
            stage.addSubview(view)
            sideViews[side] = view
        }
        stage.sideViews = sideViews
        super.init(frame: canvas.frame)
        allowedTouchTypes = [.indirect]
        wantsRestingTouches = true
        wantsLayer = true
        autoresizesSubviews = false
        // Above the island: the buttons start clear of its edge, and one
        // carried across it in edit mode stays in sight.
        addSubview(canvas)
        addSubview(quickView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func touchesBegan(with event: NSEvent) {
        if let panel = window as? NotchPanel, panel.takesKeyForInput(), !panel.isKeyWindow { panel.makeKey() }
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesBegan(with: event) }
    }
    override func touchesMoved(with event: NSEvent) {
        if let panel = window as? NotchPanel, panel.takesKeyForInput(), !panel.isKeyWindow { panel.makeKey() }
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesMoved(with: event) }
    }
    override func touchesEnded(with event: NSEvent) {
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesEnded(with: event) }
    }
    override func touchesCancelled(with event: NSEvent) {
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesCancelled(with: event) }
    }

    override func layout() {
        super.layout()
        updateFrames()
#if LATTICE_DEVELOPMENT
        let probe = nextProbeLayout
        nextProbeLayout = nil
        probe?()
#endif
    }

    func updateFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let frame = CGRect(x: gutter, y: 0, width: max(0, bounds.width - gutter * 2), height: max(0, bounds.height - bottomInset))
        if canvas.frame != frame { canvas.frame = frame }
        stage = NotchStage.size(including: CGSize(width: max(stage.width, bounds.width), height: max(stage.height, bounds.height)))
        let stageFrame = NotchStage.frame(stage, in: bounds)
        if quickView.frame != stageFrame { quickView.frame = stageFrame }
        CATransaction.commit()
    }

    private static let followKey = "notchFollow"

    /// Carries each side's layer along the island's own frames: the sides
    /// with its edges and centre, the bottom with its height. The buttons are
    /// placed for the size it arrives at, so every frame ends on identity.
    func follow(sizes: [CGSize], offsets: [CGFloat], placedFor placed: CGSize,
                keyTimes: [Double], duration: CFTimeInterval, begin: CFTimeInterval?) {
        for (side, view) in sideViews {
            let values = zip(sizes, offsets).map { size, offset in
                NSValue(size: shift(for: side, size: size, offset: offset, placed: placed))
            }
            let animation = CAKeyframeAnimation(keyPath: "transform.translation")
            animation.values = values
            animation.keyTimes = keyTimes.map { NSNumber(value: $0) }
            animation.calculationMode = .linear
            animation.duration = duration
            if let begin {
                animation.beginTime = begin
                animation.fillMode = .backwards
            }
            view.layer?.add(animation, forKey: Self.followKey)
        }
    }

    private static let pullKey = "notchPull"
    private var pulledTo: CGSize?

    /// Each side's shift beside an island drawn at `size`, `offset` right of
    /// its centre, from where it sits beside one at `placed`: the sides with
    /// its straight flank inside the shoulders, the bottom with its height.
    private func shift(for side: NotchQuickAccessSide, size: CGSize, offset: CGFloat = 0, placed: CGSize) -> CGSize {
        // Down the stage is up unless the layer tree above it is flipped,
        // as AppKit flips it for a flipped view anywhere up the hierarchy.
        let down: CGFloat = quickView.layer?.contentsAreFlipped() == true ? 1 : -1
        let flank = { (size: CGSize) in size.width / 2 - NotchLayout.shoulder(height: size.height) }
        let width = flank(size) - flank(placed), height = size.height - placed.height
        return switch side {
        case .left: CGSize(width: offset - width, height: 0)
        case .right: CGSize(width: offset + width, height: 0)
        case .bottom: CGSize(width: offset, height: height * down)
        }
    }

    private func presentedShift(of view: NSView) -> CGSize {
        let value = (view.layer?.presentation() ?? view.layer)?.value(forKeyPath: "transform.translation") as? NSValue
        return value?.sizeValue ?? .zero
    }

    /// Rides the island's edges as the fingers pull it, easing a jump the
    /// way the island eases its own.
    func pull(to size: CGSize, placedFor placed: CGSize) {
        let eases = pulledTo.map { abs($0.height - size.height) > 8 || abs($0.width - size.width) > 8 }
            ?? (abs(placed.height - size.height) > 8 || abs(placed.width - size.width) > 8)
        pulledTo = size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (side, view) in sideViews {
            guard let layer = view.layer else { continue }
            let from = presentedShift(of: view)
            let to = shift(for: side, size: size, placed: placed)
            layer.removeAnimation(forKey: Self.pullKey)
            layer.setValue(NSValue(size: to), forKeyPath: "transform.translation")
            if eases {
                let ease = CABasicAnimation(keyPath: "transform.translation")
                ease.fromValue = NSValue(size: from)
                ease.toValue = NSValue(size: to)
                ease.duration = 0.12
                ease.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(ease, forKey: Self.pullKey)
            }
        }
        CATransaction.commit()
    }

    /// Springs back with the island when a pull lets go without a resize.
    func releasePull(stretched: Bool) {
        guard pulledTo != nil else { return }
        pulledTo = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for view in sideViews.values {
            guard let layer = view.layer else { continue }
            let from = presentedShift(of: view)
            let spring = CASpringAnimation(keyPath: "transform.translation")
            spring.fromValue = NSValue(size: from)
            spring.toValue = NSValue(size: .zero)
            spring.mass = 1
            spring.stiffness = 260
            spring.damping = stretched ? 17 : 30
            spring.duration = min(0.9, spring.settlingDuration)
            layer.removeAnimation(forKey: Self.pullKey)
            layer.setValue(NSValue(size: .zero), forKeyPath: "transform.translation")
            layer.add(spring, forKey: Self.pullKey)
        }
        CATransaction.commit()
    }

    /// A resize takes the pull over from where the island was drawn.
    func endPull() {
        pulledTo = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for view in sideViews.values {
            view.layer?.removeAnimation(forKey: Self.pullKey)
            view.layer?.setValue(NSValue(size: .zero), forKeyPath: "transform.translation")
        }
        CATransaction.commit()
    }

    /// Whether a shown button is under `point` on the stage, where it is
    /// drawn now.
    func containsButton(at point: CGPoint) -> Bool {
        (quickView as? NotchQuickAccessStage)?.button(at: point) != nil
    }

    /// Places each side's layer at its origin on the stage.
    func setOrigins(_ origins: [NotchQuickAccessSide: CGPoint]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (side, view) in sideViews {
            let frame = quickView.bounds.offsetBy(dx: origins[side]?.x ?? 0, dy: origins[side]?.y ?? 0)
            if view.frame != frame { view.frame = frame }
        }
        CATransaction.commit()
    }

    func layoutContentNow() {
        guard !quickView.isHidden else { return }
        for view in sideViews.values {
            view.needsLayout = true
            view.layoutSubtreeIfNeeded()
        }
    }

    func stopFollowing() {
        sideViews.values.forEach { $0.layer?.removeAnimation(forKey: Self.followKey) }
    }

    func setHoverRects(_ rects: [CGRect]) {
        guard rects != hoverRects else { return }
        hoverTrackingAreas.forEach(removeTrackingArea)
        hoverRects = rects
        hoverTrackingAreas = rects.filter { !$0.isEmpty && !$0.isNull }.map { rect in
            NSTrackingArea(rect: rect, options: [.mouseEnteredAndExited, .activeAlways, .enabledDuringMouseDrag], owner: self, userInfo: nil)
        }
        hoverTrackingAreas.forEach(addTrackingArea)
    }

    override func mouseEntered(with event: NSEvent) {
        if hoverTrackingAreas.contains(where: { event.trackingArea === $0 }) { hoverChanged?(true) }
        else { super.mouseEntered(with: event) }
    }

    override func mouseExited(with event: NSEvent) {
        if hoverTrackingAreas.contains(where: { event.trackingArea === $0 }) { hoverChanged?(false) }
        else { super.mouseExited(with: event) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard canvas.containsVisiblePoint(canvas.convert(local, from: self))
                || containsButton(at: quickView.convert(local, from: self)) else { return nil }
        return super.hitTest(point)
    }
}

/// Routes a click to the layer of the side whose button is under it.
private final class NotchQuickAccessStage: NSView {
    let motion: NotchQuickAccessMotion
    var sideViews: [NotchQuickAccessSide: NSHostingView<AnyView>] = [:]
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var focusRingType: NSFocusRingType { get { .none } set {} }
    override func drawFocusRingMask() {}

    init(motion: NotchQuickAccessMotion) {
        self.motion = motion
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard let (view, shift) = button(at: local) else { return nil }
        // AppKit tests a view where it lies, not where its layer is drawn.
        return view.hitTest(CGPoint(x: local.x - shift.width, y: local.y - shift.height))
    }

    /// The layer of the side whose button is drawn under `point`, and how
    /// far that layer is drawn from its place, on the stage.
    func button(at point: CGPoint) -> (NSHostingView<AnyView>, CGSize)? {
        let shifts = sideViews.mapValues(drawnShift)
        guard let side = motion.placement(at: point, shifts: shifts)?.side, let view = sideViews[side] else { return nil }
        return (view, shifts[side] ?? .zero)
    }

    /// A side layer's translation as shown, on the stage. Down the stage is
    /// up unless the layer tree above it is flipped.
    private func drawnShift(of view: NSView) -> CGSize {
        let layer = view.layer?.presentation() ?? view.layer
        let shift = (layer?.value(forKeyPath: "transform.translation") as? NSValue)?.sizeValue ?? .zero
        let down: CGFloat = self.layer?.contentsAreFlipped() == true ? 1 : -1
        return CGSize(width: shift.width, height: shift.height * down)
    }
}

/// CADisplayLink retains its target; the weak forwarding object lets an ordered
/// out or destroyed canvas release its scheduler even mid-animation.
private final class NotchBackdropTick: NSObject {
    weak var canvas: NotchCanvas?
    init(canvas: NotchCanvas) { self.canvas = canvas }
    /// SwiftUI's drawing of what is set now reaches the screen the frame after
    /// the one being prepared, so the material aims one frame further.
    @objc func fire(_ sender: CADisplayLink) {
        canvas?.advanceBackdrop(to: sender.targetTimestamp + (sender.targetTimestamp - sender.timestamp))
    }
}

private final class NotchHoverFollowTick: NSObject {
    weak var canvas: NotchCanvas?
    init(canvas: NotchCanvas) { self.canvas = canvas }
    @objc func fire(_ sender: CADisplayLink) {
        canvas?.advanceHoverFollow(at: sender.targetTimestamp)
    }
}

private final class NotchCanvas: NSView {
    private let host: NotchHostingView
    private let backdrop: NotchHostingView
    let backdropPresentation = NotchBackdropPresentation()
    /// The backdrop keeps one width, centred on the island, so resizing the
    /// reserved area never moves what SwiftUI drew. Sized with the canvas,
    /// the material stayed a frame at its old place when the window grew to
    /// open, cutting the island in half.
    private var stage = CGSize.zero
    private(set) var backdropDisplayLink: CADisplayLink?
    private lazy var backdropTick = NotchBackdropTick(canvas: self)
    private var followDisplayLink: CADisplayLink?
    private lazy var followTick = NotchHoverFollowTick(canvas: self)
    private var followTarget: (size: CGSize, shift: CGFloat, lift: CGFloat)?
    private var followCurrent: (size: CGSize, shift: CGFloat, lift: CGFloat)?
    private var followVelocity: (width: CGFloat, height: CGFloat, shift: CGFloat, lift: CGFloat) = (0, 0, 0, 0)
    /// Where the content's top sits on screen, less its centring and the
    /// follow's lift, held from the follow's start: a layout meanwhile
    /// moves the content's frame, and the follow keeps the content in place.
    private var followHostBaseLift: CGFloat?
    private var overlayTarget: (dx: CGFloat, dy: CGFloat)?
    private var overlayCurrent: (dx: CGFloat, dy: CGFloat) = (0, 0)
    private var overlayVelocity: (vx: CGFloat, vy: CGFloat) = (0, 0)
    var hoverOverlayState: (dx: CGFloat, dy: CGFloat, vx: CGFloat, vy: CGFloat)? {
        overlayTarget != nil || overlayCurrent != (0, 0)
            ? (overlayCurrent.dx, overlayCurrent.dy, overlayVelocity.vx, overlayVelocity.vy)
            : nil
    }
    private var followMaxBottomOffset: CGFloat = 0
    private var followLastTimestamp: CFTimeInterval = 0
    private(set) var backdropTicks = 0
    private let activationButton = NotchActivationButton()
    private var activationRect = CGRect.zero
    private var hoverTrackingArea: NSTrackingArea?
    var hoverChanged: ((Bool) -> Void)?
    private let silhouette = CAShapeLayer()
    /// The liquid neck between the island and the body it leaves or joins,
    /// part of the mask, beside the outline rather than in it: the outline's
    /// own bounds tell the island's size, place and lift as it is drawn.
    private let neck = CAShapeLayer()
    /// The same neck painted: an island opening into glass draws its own
    /// black only within its outline.
    private let neckFill = CAShapeLayer()
    private let edge = CAShapeLayer()
    /// While one glass page grows or shrinks into another, everything on the
    /// island is cut to the shape its glass is drawn in.
    /// The outline's own animation goes on unseen meanwhile.
    private let glassClip = CAShapeLayer()
    private let edgeMask = CALayer()
    /// Nil hangs the island from the top edge; a capsule floats this far inside it.
    private(set) var floatingGap: CGFloat?
    /// Around a camera capsule the capsule ends in true half circles.
    private(set) var roundEnds = false
    /// Around a camera capsule: how far a widened island reaches above it,
    /// and the camera's width.
    private var cameraLift: (lift: CGFloat, cameraWidth: CGFloat) = (0, 0)
    private var openTopRadius: CGFloat = 24
    /// How tall the island is open, at the open end of its latest resize.
    private var openHeight: CGFloat = 0
    /// Told before each resize from `start`. One that interrupts another
    /// keeps that one's, so the corners go on from where they are drawn.
    func prepareCorners(from start: CGFloat, to end: CGFloat, interrupting: Bool) {
        openHeight = [interrupting ? openHeight : start, end].filter { $0 > openTopRadius * 2 }.min() ?? 0
    }
    /// The camera's housing, in this view, while the system's island sits
    /// over the open one. macOS outlines its own the stronger the darker it
    /// is under it, and even a dark grey there calms that line. Behind the
    /// housing nothing of it can ever be seen.
    var coveredCamera: (() -> CGRect?)?
    private let cameraPatch = CALayer()
    func updateCameraPatch() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let camera = coveredCamera?()
        cameraPatch.isHidden = camera == nil
        if let camera {
            cameraPatch.frame = camera
            cameraPatch.cornerRadius = camera.height / 2
        }
        CATransaction.commit()
    }
    /// The size the silhouette's model path was drawn for.
    private var silhouetteSize = CGSize.zero
    private var outlineEnabled = false
    private var outlineColor = NSColor.white
    private let contentVisibility = CALayer()
    /// The companion beside the camera while it steps into a notice or back
    /// out, kept out of the content, which fades, blurs and grows as it
    /// arrives, so it stays sharp in its place throughout.
    private let mascotBridge = NotchMascotHostView(frame: .zero)
    /// Where it stands: its centre's offset from the display's centre, its
    /// centre's height from the top, and its size.
    private var mascotBridgeSpot: (offset: CGFloat, baseline: CGFloat, size: CGFloat)?
    private var dropActions: NotchFileDropActions?
    private var acceptingDrag = false
    private var contentSize: CGSize
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var focusRingType: NSFocusRingType { get { .none } set {} }
    override func drawFocusRingMask() {}

    init(content: AnyView, background: (NotchBackdropPresentation) -> AnyView, size: CGSize) {
        contentSize = size
        backdrop = NotchHostingView(rootView: background(backdropPresentation))
        backdrop.sizingOptions = []
        backdrop.wantsLayer = true
        backdrop.autoresizingMask = []
        backdrop.focusRingType = .none
        host = NotchHostingView(rootView: content)
        host.allowedTouchTypes = [.indirect]
        host.wantsRestingTouches = true
        host.sizingOptions = []
        host.wantsLayer = true
        host.autoresizingMask = []
        host.focusRingType = .none
        super.init(frame: CGRect(origin: .zero, size: size))
        autoresizesSubviews = false
        wantsLayer = true
        focusRingType = .none
        // The backdrop stays independent of the content fade and follows the
        // animated silhouette, keeping its glass lip visible while closing.
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        let outline = CALayer()
        glassClip.isHidden = true
        outline.addSublayer(silhouette)
        outline.addSublayer(glassClip)
        layer?.mask = outline
        neck.fillColor = NSColor.black.cgColor
        neck.actions = ["path": NSNull(), "bounds": NSNull(), "position": NSNull()]
        neckFill.fillColor = neck.fillColor
        neckFill.actions = neck.actions
        neckFill.zPosition = -1
        silhouette.actions = ["transform": NSNull()]
        edge.actions = ["transform": NSNull()]
        silhouette.addSublayer(neck)
        addSubview(backdrop)
        layer?.addSublayer(neckFill)
        addSubview(host)
        mascotBridge.isHidden = true
        addSubview(mascotBridge)
        activationButton.isTransparent = true
        activationButton.isHidden = true
        activationButton.target = activationButton
        activationButton.action = #selector(NotchActivationButton.invoke)
        activationButton.setAccessibilityIdentifier("notch.activation")
        addSubview(activationButton)
        edge.fillColor = nil
        updateContrast()
        edge.zPosition = 2
        // The island hangs from the top of the screen, so its outline leaves
        // that side open instead of drawing a line along the screen's edge.
        edgeMask.backgroundColor = NSColor.black.cgColor
        edgeMask.frame = CGRect(x: -10_000, y: Self.outlineTopGap, width: 20_000, height: 20_000)
        edge.mask = edgeMask
        layer?.addSublayer(edge)
        cameraPatch.isHidden = true
        cameraPatch.zPosition = 1
        cameraPatch.backgroundColor = NSColor(srgbRed: 0.35, green: 0.35, blue: 0.35, alpha: 1).cgColor
        layer?.addSublayer(cameraPatch)
        contentVisibility.name = "notch.contentVisibility"
        contentVisibility.backgroundColor = NSColor.black.cgColor
        contentVisibility.opacity = 1
        host.layer?.mask = contentVisibility
        setContentSize(size)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func setContentSize(_ size: CGSize) {
        contentSize = size
        needsLayout = true
    }

    func setActivationArea(_ rect: CGRect, title: String, willPress: @escaping () -> Void, activate: @escaping () -> Void) {
        activationRect = rect
        activationButton.isHidden = rect.isEmpty
        activationButton.setAccessibilityLabel(title)
        activationButton.willPress = willPress
        activationButton.activate = activate
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    func updateContrast() {
        let increasedContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let color = (increasedContrast ? NSColor.white : outlineColor).withAlphaComponent(
            outlineEnabled ? (increasedContrast ? 0.85 : 0.65) : (increasedContrast ? 0.45 : 0)).cgColor
        let lineWidth: CGFloat = outlineEnabled ? NotchLayout.outlineWidth : 0.5
        let opacity: Float = outlineEnabled || contentSize.height > 64 ? 1 : 0
        guard edge.strokeColor != color || edge.lineWidth != lineWidth || edge.opacity != opacity else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edge.strokeColor = color
        edge.lineWidth = lineWidth
        edge.opacity = opacity
        CATransaction.commit()
    }

    func setOutline(enabled: Bool, color: NSColor) {
        guard outlineEnabled != enabled || outlineColor != color else { return }
        outlineEnabled = enabled
        outlineColor = color
        updateContrast()
    }

    /// Switching between the capsule and the hanging outline redraws the
    /// resting island at once. A capsule's outline goes all the way round:
    /// it floats clear of the screen's edge.
    func setFloatingGap(_ gap: CGFloat?, roundEnds: Bool = false, lift: (CGFloat, CGFloat) = (0, 0), openTop: CGFloat = 24) {
        guard floatingGap != gap || self.roundEnds != roundEnds || openTopRadius != openTop
                || cameraLift.lift != lift.0 || cameraLift.cameraWidth != lift.1 else { return }
        openTopRadius = openTop
        // Stepping beside the system's island keeps the same round capsule,
        // so the island moves there without being redrawn at once.
        let sameOutline = floatingGap == gap && self.roundEnds == roundEnds
        floatingGap = gap
        self.roundEnds = roundEnds
        cameraLift = (lift.0, lift.1)
        if sameOutline { return }
        stopMotion()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edgeMask.frame.origin.y = (gap == nil && !roundEnds) ? Self.outlineTopGap : -10_000
        CATransaction.commit()
        backdropPresentation.floatingGap = gap ?? 0
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    /// The inner half of the widest outline stroke, left undrawn at the top.
    static let outlineTopGap: CGFloat = 1

    var outlineProbeOpacity: Float { edge.opacity }
    var outlineProbeWidth: CGFloat { edge.lineWidth }
    var outlineProbeTopOpen: Bool {
        guard let mask = edge.mask else { return false }
        return mask.frame.minY >= edge.lineWidth / 2 && mask.frame.minY <= Self.outlineTopGap
    }
    /// Nothing of the outline is masked, as around a floating capsule.
    var outlineProbeAllRound: Bool {
        guard let mask = edge.mask else { return true }
        return mask.frame.minY < -edge.lineWidth
    }

    func setFileDropActions(_ actions: NotchFileDropActions?) {
        let wasEnabled = dropActions != nil
        dropActions = actions
        guard wasEnabled != (actions != nil) else { return }
        unregisterDraggedTypes()
        if actions != nil { registerForDraggedTypes(ShelfService.tileDropTypes) }
        else { acceptingDrag = false }
    }

    func beginDrop(_ pasteboard: NSPasteboard, localSource: Bool) -> NSDragOperation {
        // In-app tile drags keep their own reorder/merge destinations. This
        // stable native view receives external drops while its content expands.
        acceptingDrag = !localSource && dropActions?.canAccept(pasteboard) == true
        if acceptingDrag { dropActions?.enter(pasteboard) }
        return acceptingDrag ? .copy : []
    }

    func finishDrop(_ pasteboard: NSPasteboard, at point: CGPoint? = nil) -> Bool {
        guard acceptingDrag else { return false }
        defer { acceptingDrag = false; dropActions?.exit() }
        dropActions?.prepareAcceptance?()
        if let point, dropActions?.update?(point) == false { return false }
        return dropActions?.accept(pasteboard) == true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        // This canvas only receives EXTERNAL file drops. An image being
        // dragged out of our own preview must not enter the drop pipeline on
        // every mouse move while its pointer is still over the Island.
        if sender.draggingSource != nil {
            if acceptingDrag { acceptingDrag = false; dropActions?.exit() }
            return []
        }
        guard containsVisiblePoint(convert(sender.draggingLocation, from: nil)) else {
            if acceptingDrag { acceptingDrag = false; dropActions?.exit() }
            return []
        }
        let operation = acceptingDrag ? .copy : beginDrop(sender.draggingPasteboard, localSource: sender.draggingSource != nil)
        if acceptingDrag, dropActions?.update?(convert(sender.draggingLocation, from: nil)) == false { return [] }
        return operation
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        // One of the island's own files passing over was never taken in, and
        // ending it anyway laid the whole island out as the file left.
        guard acceptingDrag else { return }
        acceptingDrag = false
        dropActions?.exit()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard containsVisiblePoint(convert(sender.draggingLocation, from: nil)) else {
            acceptingDrag = false
            dropActions?.exit()
            return false
        }
        return finishDrop(sender.draggingPasteboard, at: convert(sender.draggingLocation, from: nil))
    }

#if LATTICE_DEVELOPMENT
    var contentProbeOpacity: Float { contentVisibility.presentation()?.opacity ?? contentVisibility.opacity }
    var contentProbeAnimating: Bool { contentVisibility.animation(forKey: "notch.opacity") != nil }
    var contentProbeAlpha: CGFloat { host.alphaValue }
    var contentProbeReplacing: Bool { host.layer?.animation(forKey: kCATransition) != nil }
    var contentProbeBlurred: Bool { host.layer?.filters?.isEmpty == false }
    var contentProbeGrowing: Bool { host.layer?.animation(forKey: Self.arrivalScaleKey) != nil }
    /// How far growing content's top centre has left the island's.
    var contentProbeGrowthDrift: CGFloat {
        guard let layer = host.layer, let transform = layer.presentation()?.transform else { return 0 }
        let anchor = CGPoint(x: layer.anchorPoint.x * layer.bounds.width, y: layer.anchorPoint.y * layer.bounds.height)
        let top = CGPoint(x: layer.bounds.midX, y: layer.contentsAreFlipped() ? layer.bounds.minY : layer.bounds.maxY)
        let x = (top.x - anchor.x) * transform.m11 + (top.y - anchor.y) * transform.m21 + transform.m41 + anchor.x
        let y = (top.x - anchor.x) * transform.m12 + (top.y - anchor.y) * transform.m22 + transform.m42 + anchor.y
        return hypot(x - top.x, y - top.y)
    }
    var backdropProbeFrame: CGRect { backdropPresentation.contour.boundingRect }
    var backdropProbeFollowsSilhouette: Bool {
        visiblePath.map { backdropPresentation.contour == backdropContour($0) } ?? false
    }
    var backdropProbeIndependent: Bool {
        host.layer?.mask === contentVisibility && backdrop.layer?.mask == nil
            && (backdrop.layer?.presentation()?.opacity ?? backdrop.layer?.opacity) == 1
    }
#endif

    var hostedSize: CGSize { host.frame.size }
    var contentTopInWindow: CGPoint { host.convert(.zero, to: nil) }

    private static let motionKey = "notch.resize"
    private static let pullKey = "notch.pull"
    private static let handoffKey = "notch.pull.handoff"
    private static let pullBlurName = "notchPull"
    private static let departureKey = "notchDeparture"
    var departsContent: Bool {
        contentVisibility.animation(forKey: "notch.opacity")?.value(forKey: Self.departureKey) as? Bool == true
    }
    var isCrossfading: Bool {
        host.layer?.animation(forKey: kCATransition) != nil || pageSnapshot != nil
    }
    /// A resting silhouette shows its model path. Until that path is
    /// committed, the presentation layer still describes the previous one,
    /// and a resize starting there would replay a size already left.
    /// The outline on screen now, in the mask's coordinates: the glass's own
    /// while the island is cut to that, which may trail the motion.
    private var shownPath: CGPath? {
        glassClip.isHidden ? silhouette.presentation()?.path ?? silhouette.path : glassClip.path
    }

    var visiblePath: CGPath? {
        guard silhouette.animation(forKey: Self.motionKey) != nil || silhouette.animation(forKey: Self.pullKey) != nil
        else { return silhouette.path.map(inCanvas) }
        return shownPath.map(inCanvas)
    }

    /// A mask path in the canvas's coordinates.
    private func inCanvas(_ path: CGPath) -> CGPath {
        var offset = CGAffineTransform(translationX: silhouette.frame.minX, y: 0)
        return path.copy(using: &offset) ?? path
    }

    /// The island's size as drawn, from the top edge: a floating capsule
    /// still counts the menu bar around it, as its window and hover do.
    func surfaceSize(of path: CGPath) -> CGSize {
        let box = path.boundingBoxOfPath
        guard !box.isNull else { return .zero }
        if roundEnds {
            let approxWidth = box.width + NotchLayout.shoulder(height: box.height) * 2
            let inset = NotchLayout.cameraLiftInset(width: approxWidth, cameraWidth: cameraLift.cameraWidth, lift: cameraLift.lift)
            let height = max(0, box.height + inset)
            return CGSize(width: box.width + NotchLayout.shoulder(height: height) * 2, height: height)
        }
        if let floatingGap { return NotchLayout.capsuleSurface(ofBody: box, gap: floatingGap) }
        return CGSize(width: box.width, height: max(0, box.maxY))
    }

    /// At rest, exactly the size the silhouette was drawn for.
    var visibleSize: CGSize? {
        if let current = followCurrent { return current.size }
        guard let path = visiblePath else { return nil }
        guard silhouette.animation(forKey: Self.motionKey) != nil || silhouette.animation(forKey: Self.pullKey) != nil
        else { return silhouetteSize }
        return surfaceSize(of: path)
    }

    func containsVisiblePoint(_ point: CGPoint) -> Bool {
        contains(point, in: visiblePath)
    }

    /// The model path already describes the size a resize is heading to.
    func containsDestinationPoint(_ point: CGPoint) -> Bool {
        contains(point, in: silhouette.path.map(inCanvas))
    }

    private func contains(_ point: CGPoint, in path: CGPath?) -> Bool {
        guard let path else { return false }
        if path.contains(point) { return true }
        // The menu bar / screen edge above the island (both for attached notch
        // and floating capsule) belongs to the island so clicks and gestures at the very
        // top edge register reliably.
        let box = path.boundingBoxOfPath
        guard !box.isNull, box.width > 0,
              point.x >= box.minX - 4, point.x <= box.maxX + 4 else { return false }
        let topLimit = max(0, box.minY) + 6
        return point.y >= -15 && point.y <= topLimit
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard containsVisiblePoint(convert(point, from: superview)) else { return nil }
        return super.hitTest(point)
    }

    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea === hoverTrackingArea { hoverChanged?(true) }
        else { super.mouseEntered(with: event) }
    }

    override func mouseExited(with event: NSEvent) {
        if event.trackingArea === hoverTrackingArea { hoverChanged?(false) }
        else { super.mouseExited(with: event) }
    }

    /// Where the island of a size starts in this canvas, from the window host.
    var islandMinX: ((CGSize) -> CGFloat?)?
    var islandMinY: (() -> CGFloat)?
    var panelTopLift: (() -> CGFloat?)?
    /// Each frame of a running resize, as drawn: its size and centre offset.
    /// The display's centre in this canvas: the stages hang from this fixed
    /// point, so no size of the island or of its window moves them.
    var stageCentreX: (() -> CGFloat?)?
    var cutoutWidth: (() -> CGFloat)?

    private func islandX(_ size: CGSize) -> CGFloat {
        islandMinX?(size) ?? (bounds.width - size.width) / 2
    }

    /// The island's silhouette at `size`, at its place in the reserved area,
    /// in the mask layer's own coordinates. A moving island whose centre is
    /// still on its way to the camera's, or away from it, is `offset` from there.
    func silhouettePath(for size: CGSize, offset: CGFloat = 0, verticalOffset: CGFloat = 0,
                        topInsetOverride: CGFloat? = nil) -> CGPath {
        let topY = (islandMinY?() ?? 0) + verticalOffset
        var translation = CGAffineTransform(translationX: islandX(size) + offset - silhouette.frame.minX, y: topY)
        let cutout = floatingGap != nil ? 0 : (cutoutWidth?() ?? 0)
        let path = NotchShape(attached: true, radius: NotchLayout.surfaceRadius(height: size.height),
                              floatingGap: floatingGap,
                              cutoutWidth: cutout, roundEnds: roundEnds,
                              cameraLift: cameraLift.lift, liftCameraWidth: cameraLift.cameraWidth,
                              topInsetOverride: topInsetOverride,
                              openTopRadius: openTopRadius, openHeight: openHeight)
            .path(in: CGRect(origin: .zero, size: size)).cgPath
        return path.copy(using: &translation) ?? path
    }

    /// Hovered around a camera capsule, the closed content's own height: it
    /// sits centred top to bottom in the taller island rather than hanging
    /// from its top edge. Nil keeps it at the top.
    var contentRestingHeight: CGFloat?
    /// How far below the island's top edge the content is laid out, and how
    /// much further a pointer follow carries it.
    private(set) var hostCentring: CGFloat = 0
    var hasActiveContentMotion: Bool {
        host.layer?.animation(forKey: Self.motionKey) != nil
    }

    /// How far the running motion has the content from its frame, on screen
    /// now, apart from what the layer itself is given.
    var presentedContentMotionLift: CGFloat {
        guard let layer = host.layer, layer.animation(forKey: Self.motionKey) != nil else { return 0 }
        return (layer.presentation()?.transform.m42 ?? layer.transform.m42) - layer.transform.m42
    }
    private(set) var followCentringOffset: CGFloat = 0

    func contentCentring(for height: CGFloat) -> CGFloat {
        guard let resting = contentRestingHeight, resting > 0, height.isFinite else { return 0 }
        return max(0, height - resting) / 2
    }

    /// The resize the silhouette is running, to draw the material for the
    /// frame about to be shown rather than the one already on screen.
    private var motionTimeline: NotchMotionTimeline?
    /// How fast the running resize moves the island now, per second: its
    /// width, height, centre and lift. Zero at rest.
    func motionVelocity(at time: CFTimeInterval) -> (width: CGFloat, height: CGFloat, shift: CGFloat, lift: CGFloat) {
        guard let motion = motionTimeline else { return (0, 0, 0, 0) }
        let step: CFTimeInterval = 1.0 / 240
        let before = motion.size(at: time - step), after = motion.size(at: time + step)
        let span = CGFloat(step * 2)
        return ((after.width - before.width) / span,
                (after.height - before.height) / span,
                (motion.offset(at: time + step) - motion.offset(at: time - step)) / span,
                -(motion.verticalOffset(at: time + step) - motion.verticalOffset(at: time - step)) / span)
    }
    var motionProbeStart: CGSize? { motionTimeline?.start }
    /// How far the running resize travels from where it began, nil at rest.
    var motionTravel: CGFloat? {
        motionTimeline.map { max(abs(contentSize.width - $0.start.width), abs(contentSize.height - $0.start.height)) }
    }

    /// The running resize headed for `size` from `time` on, as Core Animation
    /// times it, or nil when it has not reached the screen or cannot carry on.
    func carriedMotion(to size: CGSize, at time: CFTimeInterval, turning: Bool = false) -> NotchMotionTimeline? {
        // The motion is stamped with the moment it reached the screen.
        guard let timeline = motionTimeline, let began = silhouette.animation(forKey: Self.motionKey)?.beginTime,
              began > 0, began <= time else { return nil }
        return timeline.rebased(to: began).continued(to: size, at: time, turning: turning)
    }

    var showsMovingGlass: Bool { !glassClip.isHidden }

    /// - Parameter glassTrails: glass still making up for a stall goes on from
    ///   where it is drawn when the same motion only heads further on.
    func animate(_ animation: CAAnimation, from: CGPath?, contentTranslation: CAAnimation? = nil,
                 neckAnimation: CAAnimation? = nil,
                 motion: NotchMotionTimeline? = nil, glassTrails: Bool = false) {
        // Only a pull left on the island is dropped: dropping one that is not
        // there reset the content's transform, and the pointer's lift it
        // carried while a hover grew blinked out for a frame at every move.
        if pulledSize != nil || pullRelease != nil || silhouette.animation(forKey: Self.pullKey) != nil
            || host.layer?.animation(forKey: Self.pullKey) != nil || host.layer?.animation(forKey: Self.handoffKey) != nil {
            endPull()
        }
        motionStart = nil
        motionStartOffset = 0
        motionTimeline = motion
        silhouette.path = silhouettePath(for: contentSize)
        silhouetteSize = contentSize
        edge.path = silhouette.path
        silhouette.add(animation, forKey: Self.motionKey)
        neck.removeAnimation(forKey: Self.motionKey)
        neck.path = nil
        neckFill.removeAnimation(forKey: Self.motionKey)
        if let neckAnimation {
            neck.add(neckAnimation, forKey: Self.motionKey)
            neckFill.add(neckAnimation, forKey: Self.motionKey)
        }
        host.layer?.removeAnimation(forKey: Self.motionKey)
        if let contentTranslation {
            // Added to what the layer is given meanwhile: the pointer's lift
            // rides the same translation while a hover grows, and replaced by
            // the motion's, it waited the motion out and the content jumped
            // up by it as the motion ended.
            (contentTranslation as? CAPropertyAnimation)?.isAdditive = true
            host.layer?.add(contentTranslation, forKey: Self.motionKey)
        }
        releaseGlassClip()
        if let motion {
            // Drawn ahead now, in the commit that starts the motion, before
            // whatever the new content keeps the main thread busy with.
            motionLength = animation.duration
            if !glassTrails {
                glassMoment = motion.begin
                glassDrawn = motion.begin
                glassTookOver = false
            }
            setBackdrop(of: motion, at: motion.begin)
            backdrop.needsLayout = true
            backdrop.layoutSubtreeIfNeeded()
        } else if let from {
            setBackdropContour(inCanvas(from))
        }
        // Only the material follows the display link; content layout and the
        // native window remain fixed for the duration of the animation.
        backdropDisplayLink?.invalidate()
        let link = displayLink(target: backdropTick, selector: #selector(NotchBackdropTick.fire(_:)))
        backdropDisplayLink = link
        link.add(to: .main, forMode: .common)
        if glassClip.isHidden, let borderAnimation = animation.copy() as? CAAnimation {
            borderAnimation.delegate = nil
            edge.add(borderAnimation, forKey: Self.motionKey)
        }
    }
    func stopMotion() {
        motionTimeline = nil
        clearsLate = false
        glassLead = 0
        releaseGlassClip()
        silhouette.removeAnimation(forKey: Self.motionKey)
        clearNeck()
        edge.removeAnimation(forKey: Self.motionKey)
        host.layer?.removeAnimation(forKey: Self.motionKey)
        backdropDisplayLink?.invalidate()
        backdropDisplayLink = nil
    }

    func clearNeck() {
        neck.removeAnimation(forKey: Self.motionKey)
        neck.path = nil
        neckFill.removeAnimation(forKey: Self.motionKey)
    }

    /// Only a solid island turns liquid: glass, or an outline, would show
    /// the neck as a seam of its own.
    var allowsLiquid: Bool { !outlineEnabled && !usesGlass }
    /// Opening into glass, an island is still black while it is small.
    var allowsNeck: Bool { !outlineEnabled }

    /// The rect the silhouette fills at `size`, as `silhouettePath` places
    /// it, in the mask layer's own coordinates.
    func silhouetteFrame(for size: CGSize, offset: CGFloat = 0, verticalOffset: CGFloat = 0) -> CGRect {
        CGRect(x: islandX(size) + offset - silhouette.frame.minX, y: (islandMinY?() ?? 0) + verticalOffset,
               width: size.width, height: size.height)
    }

    /// The mask layer's left edge in the canvas.
    var silhouetteMinX: CGFloat { silhouette.frame.minX }

    /// Continuous sub-pixel silhouette path used during 120Hz pointer follow,
    /// avoiding `pixelAligned` target snapping that would create a 0.5pt sawtooth.
    private func continuousSilhouettePath(for size: CGSize, shift: CGFloat, lift: CGFloat) -> CGPath {
        let x: CGFloat
        if let centre = stageCentreX?() {
            x = centre + shift - size.width / 2 - silhouette.frame.minX
        } else {
            x = islandX(size) - silhouette.frame.minX
        }
        let y = max(0, (panelTopLift?() ?? 0) - lift)
        var translation = CGAffineTransform(translationX: x, y: y)
        let cutout = floatingGap != nil ? 0 : (cutoutWidth?() ?? 0)
        let path = NotchShape(attached: true, radius: NotchLayout.surfaceRadius(height: size.height),
                              floatingGap: floatingGap,
                              cutoutWidth: cutout, roundEnds: roundEnds,
                              cameraLift: cameraLift.lift, liftCameraWidth: cameraLift.cameraWidth,
                              openTopRadius: openTopRadius, openHeight: openHeight)
            .path(in: CGRect(origin: .zero, size: size)).cgPath
        return path.copy(using: &translation) ?? path
    }

    func setHoverOverlayTarget(dx: CGFloat, dy: CGFloat) {
        overlayTarget = (dx, dy)
        if followDisplayLink == nil {
            followLastTimestamp = CACurrentMediaTime()
            let link = displayLink(target: followTick, selector: #selector(NotchHoverFollowTick.fire(_:)))
            followDisplayLink = link
            link.add(to: .main, forMode: .common)
        }
    }

    /// Smoothly chases a hovered camera capsule's target `(size, shift, lift)`
    /// on the display's refresh cadence without triggering SwiftUI layout.
    func setHoverFollowTarget(size: CGSize, shift: CGFloat, lift: CGFloat,
                              from start: (size: CGSize, shift: CGFloat, lift: CGFloat),
                              initialVelocity: (width: CGFloat, height: CGFloat, shift: CGFloat, lift: CGFloat) = (0, 0, 0, 0),
                              baseLift: CGFloat, maxBottomOffset: CGFloat) {
        clearNeck()
        overlayTarget = nil
        overlayCurrent = (0, 0)
        overlayVelocity = (0, 0)
        if !CATransform3DIsIdentity(silhouette.transform) { silhouette.transform = CATransform3DIdentity }
        if !CATransform3DIsIdentity(edge.transform) { edge.transform = CATransform3DIdentity }
        if let layer = host.layer, !CATransform3DIsIdentity(layer.sublayerTransform) {
            layer.sublayerTransform = CATransform3DIdentity
        }
        if followCurrent == nil {
            followCurrent = start
            followVelocity = initialVelocity
            followHostBaseLift = host.frame.minY - hostCentring + baseLift
        }
        followTarget = (size, shift, lift)
        followMaxBottomOffset = maxBottomOffset
        contentSize = size
        if followDisplayLink == nil {
            followLastTimestamp = CACurrentMediaTime()
            let link = displayLink(target: followTick, selector: #selector(NotchHoverFollowTick.fire(_:)))
            followDisplayLink = link
            link.add(to: .main, forMode: .common)
        }
    }

    func renderCurrentHoverFollow() {
        guard let current = followCurrent else { return }
        silhouetteSize = current.size
        silhouette.path = continuousSilhouettePath(for: current.size, shift: current.shift, lift: current.lift)
        edge.path = silhouette.path
        applyFollowContentTransform()
        // The glass and black behind the content follow along, as far as
        // where the island is headed: left where the hover settled, the end
        // the pointer stretched past them showed as an empty rim.
        if let path = silhouette.path {
            let contour = CGMutablePath()
            contour.addPath(inCanvas(path))
            if let target = followTarget {
                contour.addPath(inCanvas(continuousSilhouettePath(for: target.size, shift: target.shift, lift: target.lift)))
            }
            setBackdropContour(contour)
        }
    }

    /// The content's place in a follow, from the frame it has now.
    private func applyFollowContentTransform() {
        guard let anchor = followHostBaseLift, let current = followCurrent, let layer = host.layer else { return }
        followCentringOffset = contentCentring(for: current.size.height) - hostCentring
        let y = anchor + contentCentring(for: current.size.height) - current.lift - host.frame.minY
        layer.transform = CATransform3DMakeTranslation(0, y, 0)
    }

    var hasActiveHoverFollow: Bool {
        followCurrent != nil || followHostBaseLift != nil || overlayTarget != nil || overlayCurrent != (0, 0)
    }

    func stopHoverFollow() {
        followCentringOffset = 0
        followDisplayLink?.invalidate()
        followDisplayLink = nil
        followTarget = nil
        followCurrent = nil
        followVelocity = (0, 0, 0, 0)
        followHostBaseLift = nil
        overlayTarget = nil
        overlayCurrent = (0, 0)
        overlayVelocity = (0, 0)
        // Left to whatever transaction the caller is in, never a commit of
        // its own: committed alone, the island lost the pointer's offset a
        // frame before the motion or follow that replaces it reached the
        // screen. The layers take a transform without an implicit animation.
        if !CATransform3DIsIdentity(silhouette.transform) { silhouette.transform = CATransform3DIdentity }
        if !CATransform3DIsIdentity(edge.transform) { edge.transform = CATransform3DIdentity }
        if let layer = host.layer {
            if !CATransform3DIsIdentity(layer.transform) { layer.transform = CATransform3DIdentity }
            if !CATransform3DIsIdentity(layer.sublayerTransform) { layer.sublayerTransform = CATransform3DIdentity }
        }
    }

    /// Steps the follow to `timestamp` by the time actually passed. The
    /// pointer's moves step it too: a display link just made can take a
    /// tenth of a second to deliver its first frame, and the island stood
    /// at its resting size meanwhile, then grew late, in a second stage.
    /// The spring is solved exactly, so any step is stable.
    func advanceHoverFollow(at timestamp: CFTimeInterval) {
        let elapsed = timestamp - followLastTimestamp
        guard elapsed >= 0.001 else { return }
        let dt = CGFloat(min(0.1, elapsed))
        followLastTimestamp = timestamp
        // The island's own hover springs, as its first growth and the
        // content's step out of the system pill use: on a stiffer spring of
        // its own, the outline arrived while the content was still on its way.
        func stepSpring(_ x: inout CGFloat, _ v: inout CGFloat, _ goal: CGFloat,
                        _ spring: NotchMotion.Spring = NotchMotion.growingWidth) {
            let natural = 2 * CGFloat.pi / CGFloat(spring.duration)
            let damping = min(1, max(0, 1 - CGFloat(spring.bounce)))
            let err = x - goal
            if damping >= 0.999 {
                let decay = exp(-natural * dt)
                let temp = (v + natural * err) * dt
                v = (v - natural * temp) * decay
                x = goal + (err + temp) * decay
                return
            }
            let damped = natural * (1 - damping * damping).squareRoot()
            let decay = exp(-damping * natural * dt)
            let a = err
            let b = (v + damping * natural * err) / damped
            let c = cos(damped * dt), s = sin(damped * dt)
            x = goal + decay * (a * c + b * s)
            v = decay * ((b * damped - damping * natural * a) * c - (a * damped + damping * natural * b) * s)
        }
        if let oTarget = overlayTarget {
            stepSpring(&overlayCurrent.dx, &overlayVelocity.vx, oTarget.dx)
            stepSpring(&overlayCurrent.dy, &overlayVelocity.vy, oTarget.dy)
            let settled = abs(overlayCurrent.dx - oTarget.dx) < 0.02
                && abs(overlayCurrent.dy - oTarget.dy) < 0.02
                && abs(overlayVelocity.vx) < 0.15 && abs(overlayVelocity.vy) < 0.15
            if settled {
                overlayCurrent = oTarget
                overlayVelocity = (0, 0)
                followDisplayLink?.invalidate()
                followDisplayLink = nil
            }
            let t = CATransform3DMakeTranslation(overlayCurrent.dx, overlayCurrent.dy, 0)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            silhouette.transform = t
            edge.transform = t
            // The content's lift goes beneath the layer's own transform, which
            // the running motion animates: on one transform, the frame a
            // retargeted motion began drew the motion's value alone and the
            // content dipped by the lift at every pointer move.
            host.layer?.sublayerTransform = CATransform3DMakeTranslation(0, overlayCurrent.dy, 0)
            CATransaction.commit()
            return
        }
        guard let target = followTarget, var current = followCurrent else {
            followDisplayLink?.invalidate()
            followDisplayLink = nil
            return
        }
        stepSpring(&current.size.width, &followVelocity.width, target.size.width)
        stepSpring(&current.size.height, &followVelocity.height, target.size.height, NotchMotion.growingHeight)
        stepSpring(&current.shift, &followVelocity.shift, target.shift)
        stepSpring(&current.lift, &followVelocity.lift, target.lift)
        // Enforce menu-bar bottom boundary on every rendered frame.
        // The menu bar's bottom edge bounds a swing, never an accepted target
        // taller than it, such as the calendar footer: clamped below it, the
        // follow never reached it and never settled.
        let maxHeight = max(0, followMaxBottomOffset + current.lift, target.size.height)
        if current.size.height > maxHeight {
            current.size.height = maxHeight
            if followVelocity.height > 0 { followVelocity.height = 0 }
        }
        let settled = abs(current.size.width - target.size.width) < 0.02
            && abs(current.size.height - target.size.height) < 0.02
            && abs(current.shift - target.shift) < 0.02
            && abs(current.lift - target.lift) < 0.02
            && abs(followVelocity.width) < 0.15 && abs(followVelocity.height) < 0.15
            && abs(followVelocity.shift) < 0.15 && abs(followVelocity.lift) < 0.15
        if settled {
            current = target
            followVelocity = (0, 0, 0, 0)
            followDisplayLink?.invalidate()
            followDisplayLink = nil
        }
        followCurrent = current
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        renderCurrentHoverFollow()
        CATransaction.commit()
    }

    var usesGlass: Bool { backdropPresentation.usesGlass }

    func setUsesGlass(_ enabled: Bool) {
        guard usesGlass != enabled else { return }
        backdropPresentation.usesGlass = enabled
        updateCanvasBlack()
    }

    /// The island's black is also the canvas's own fill, not only the
    /// SwiftUI backdrop's, which reaches the screen a frame late whenever it
    /// changes: left to the backdrop alone, the island could vanish for a
    /// frame as it began to open or settled after closing. Under glass the
    /// fill gives way as the backdrop's resting black does.
    func updateCanvasBlack() {
        let alpha = usesGlass ? CGFloat(backdropPresentation.restingBlack) : 1
        let color = NSColor.black.withAlphaComponent(alpha).cgColor
        guard layer?.backgroundColor != color else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = color
        CATransaction.commit()
    }

    /// SwiftUI draws the material a frame after it is told, while the mask
    /// moves in step with the screen. Following the frame on screen, the
    /// material trailed the opening island by a frame, and its clear lower
    /// glass showed without the dark gradient meant to cover it.
    fileprivate func advanceBackdrop(to target: CFTimeInterval) {
        backdropTicks += 1
        guard var timeline = motionTimeline else {
            if var spring = pullRelease {
                if let began = silhouette.animation(forKey: Self.pullKey)?.beginTime, began > spring.begin {
                    spring.begin = began
                    pullRelease = spring
                }
                // Glass draws its rim at its own edge: led past the outline,
                // the outline clipped the rim off and the springing edge
                // showed soft and bare. It is aimed at the frame it reaches
                // the screen on instead; black can lead, as nothing marks its edge.
                let time = max(target, spring.begin)
                setBackdropContour(usesGlass ? inCanvas(silhouettePath(for: spring.size(at: time),
                                                                       verticalOffset: releasedDrop(of: spring, at: time)))
                                             : leadingContour(of: spring, at: time))
            } else {
                synchronizeBackdrop()
            }
            return
        }
        // Timed from the moment the motion reached the screen, which Core
        // Animation stamps on it once committed. Timed from when it was made,
        // everything that follows it ran ahead of the drawn island by the
        // commit, as far as tens of points early in a quick move.
        if let began = silhouette.animation(forKey: Self.motionKey)?.beginTime, began > timeline.begin {
            timeline = timeline.rebased(to: began)
            motionTimeline = timeline
        }
        setBackdrop(of: timeline, at: max(target, timeline.begin))
    }

    /// How far ahead the black is drawn: past any stall of the main thread a
    /// resize usually meets, such as the new page it brings laying out.
    private static let backdropLead: CFTimeInterval = 0.12
    private static let backdropTrail: CFTimeInterval = 0.05
    /// The moment of the resize the glass was last drawn for, and when.
    private var glassMoment: CFTimeInterval = 0
    private var glassDrawn: CFTimeInterval = 0
    /// Whether the glass, rather than the mask, draws the island's edge.
    private var glassTookOver = false
    /// An island that opens stays black until its page is built. The mask
    /// alone shapes it meanwhile, on the render server, whatever keeps the
    /// main thread busy; glass is drawn here, and stood still for all of it.
    var awaitsPage = false {
        didSet { if awaitsPage != oldValue { clearsLate = oldValue } }
    }
    private var clearsLate = false
    /// How far ahead of its moment glass that took over late is drawn. It
    /// keeps a frame inside the moving island, and taking over from the mask
    /// at speed, the island jumped back by that frame; it falls back instead.
    private var glassLead: CFTimeInterval = 0
    /// How long the resize under way lasts from its beginning.
    private var motionLength: CFTimeInterval = 0

    /// The material for the island at `time` of a resize.
    ///
    /// Black covers everywhere the island is about to be and has just been:
    /// drawn on the main thread, it trailed the mask whenever that thread was
    /// busy, and nothing marks its edge, so the mask alone shapes it.
    ///
    /// Glass has a rim, which the mask cut off wherever the glass reached past
    /// it: led like the black, it lost its rim on the way and flickered
    /// between the two as the island swung into place. It keeps to the island
    /// instead, never past it, and the edge on screen is always its own.
    private func setBackdrop(of timeline: NotchMotionTimeline, at time: CFTimeInterval) {
        guard usesGlass else {
            let box = timeline.reach(at: time, lead: Self.backdropLead, trail: Self.backdropTrail)
            return setBackdropContour(inCanvas(silhouettePath(for: box.size, offset: box.midX, verticalOffset: box.minY)))
        }
        if awaitsPage, !glassTookOver, backdropPresentation.clearsFromBlack, backdropPresentation.openness == 0 {
            releaseGlassClip()
            return
        }
        // Glass clearing out of black takes over where the black was drawn by
        // the mask: still behind then, the island shrank back as it cleared.
        glassMoment = backdropPresentation.clearsFromBlack && !glassTookOver ? time
            : NotchMotionTimeline.glassMoment(after: glassMoment, drawnAt: glassDrawn, at: time,
                                              end: timeline.begin + motionLength)
        if clearsLate { glassLead = NotchMotionTimeline.glassSlack }
        else if glassLead > 0 { glassLead = max(0, glassLead - max(0, time - glassDrawn) / 8) }
        glassDrawn = time
        let box = timeline.within(at: glassMoment + glassLead)
        let path = silhouettePath(for: box.size, offset: box.midX, verticalOffset: box.minY)
        if clearsLate {
            clearsLate = false
            if !glassTookOver { backdropPresentation.clearLate(from: inCanvas(path)) }
        }
        guard backdropPresentation.showsOpeningGlass(at: inCanvas(path)) else {
            glassTookOver = false
            releaseGlassClip()
            return setBackdropContour(inCanvas(path))
        }
        glassTookOver = true
        // The mask moves by itself and the glass is drawn here, so the two
        // were never on the same frame for long. Cut to the glass and drawn
        // in one commit with it, the island moves as one piece.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glassClip.frame = silhouette.frame
        glassClip.path = path
        glassClip.isHidden = false
        silhouette.opacity = 0
        edge.removeAnimation(forKey: Self.motionKey)
        edge.path = path
        setBackdropContour(inCanvas(path))
        backdrop.needsLayout = true
        backdrop.layoutSubtreeIfNeeded()
        CATransaction.commit()
    }

    private func releaseGlassClip() {
        guard !glassClip.isHidden else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        silhouette.opacity = 1
        glassClip.isHidden = true
        CATransaction.commit()
    }

    /// The material for a let-go pull at `time`, led as a resize's is: read
    /// from the outline as it was drawn, it trailed a frame or more, and the
    /// content springing back ahead of it showed past the glass.
    private func leadingContour(of spring: NotchPullSpring, at time: CFTimeInterval) -> CGPath {
        var size = spring.size(at: time)
        var top = releasedDrop(of: spring, at: time)
        var bottom = top + size.height
        for step in 1...8 {
            let aheadTime = time + Self.backdropLead * Double(step) / 8
            let ahead = spring.size(at: aheadTime), drop = releasedDrop(of: spring, at: aheadTime)
            size.width = max(size.width, ahead.width)
            top = min(top, drop)
            bottom = max(bottom, drop + ahead.height)
        }
        size.height = bottom - top
        return inCanvas(silhouettePath(for: size, verticalOffset: top))
    }

    /// How far down a let-go bubble still hangs at `time`.
    private func releasedDrop(of spring: NotchPullSpring, at time: CFTimeInterval) -> CGFloat {
        let travel = spring.from.height - spring.to.height
        guard releasedDrop != 0, abs(travel) > 0.01 else { return 0 }
        return releasedDrop * (spring.size(at: time).height - spring.to.height) / travel
    }

    /// The size shown while a resize is being prepared, before its motion.
    var motionStart: CGSize?
    /// How far that size's centre still sits from the island's new one.
    var motionStartOffset: CGFloat = 0
    /// How far that size's top edge still sits from the island's new one.
    var motionStartVerticalOffset: CGFloat = 0

    /// How far the content is drawn from where it is laid out, sideways.
    var visibleContentOffset: CGFloat? {
        guard let layer = host.layer else { return nil }
        return (layer.presentation() ?? layer).transform.m41 - layer.transform.m41
    }

    /// How far the drawn island's centre sits right of the display's.
    var visibleShift: CGFloat? {
        if let current = followCurrent { return current.shift }
        guard let path = visiblePath, let centre = stageCentreX?() else { return nil }
        let box = path.boundingBoxOfPath
        guard !box.isNull, box.width > 0 else { return nil }
        return box.midX - centre + overlayCurrent.dx
    }

    /// How far the drawn island's top edge lifts above `floatingDrop`.
    var visibleLift: CGFloat? { visibleLift(roundEnds: roundEnds, cameraLift: cameraLift) }

    /// The lift of the island on screen, read through the outline it is
    /// drawn with: a resize begins after the new outline is chosen, and
    /// read through that one, a bare island's camera inset beside the
    /// system's island read as a three-point drop, and back as a lift.
    func visibleLift(roundEnds: Bool, cameraLift: (lift: CGFloat, cameraWidth: CGFloat)) -> CGFloat? {
        if let current = followCurrent { return current.lift }
        guard let path = visiblePath, let topLift = panelTopLift?() else { return nil }
        let box = path.boundingBoxOfPath
        guard !box.isNull, box.width > 0 else { return nil }
        let approxWidth = box.width + NotchLayout.shoulder(height: box.height) * 2
        let inset = roundEnds ? NotchLayout.cameraLiftInset(width: approxWidth, cameraWidth: cameraLift.cameraWidth, lift: cameraLift.lift) : 0
        return topLift - (box.minY + overlayCurrent.dy - inset)
    }

    fileprivate func synchronizeBackdrop() {
        // Immediately use the final model path after stopping the scheduler;
        // the presentation layer can still describe the preceding frame until
        // Core Animation commits this transaction.
        let path = backdropDisplayLink == nil ? silhouette.path.map(inCanvas) : visiblePath
        if let path { setBackdropContour(path) }
    }

    /// A canvas path in the backdrop's own coordinates.
    private func backdropContour(_ path: CGPath) -> Path {
        var offset = CGAffineTransform(translationX: -backdrop.frame.minX, y: -backdrop.frame.minY)
        return Path(path.copy(using: &offset) ?? path)
    }

    private func setBackdropContour(_ path: CGPath) {
        let contour = backdropContour(path)
        guard backdropPresentation.contour != contour else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { backdropPresentation.contour = contour }
        updateCanvasBlack()
    }

    deinit {
        backdropDisplayLink?.invalidate()
        followDisplayLink?.invalidate()
    }

    // MARK: - Pull

    /// The size the island is drawn at while the fingers pull it, before it
    /// opens or closes; nil at rest.
    private(set) var pulledSize: CGSize?
    /// How far down the pull draws the whole island, and how far down a
    /// let-go one began its way back.
    private(set) var pulledDrop: CGFloat = 0
    private var releasedDrop: CGFloat = 0
    private var pullSpringGeneration = 0
    /// The spring a let-go pull is settling by, while it runs.
    private var pullRelease: NotchPullSpring?

    /// Draws the island pulled to `size` while its content stretches by
    /// `stretch` (vertical scale from the top) and blurs by `blur` points.
    /// The outline is the island's own at that size, so corners stay true and
    /// the glass follows it.
    func setPull(size: CGSize, stretch: CGFloat, blur: CGFloat, drop: CGFloat = 0) {
        guard silhouette.animation(forKey: Self.motionKey) == nil else { return }
        pullSpringGeneration += 1
        pullRelease = nil
        // A pull that could not draw while another resize moved, or that
        // jumps between events, eases the gap instead of snapping across it.
        let drawn = visibleSize ?? silhouetteSize
        let from = visiblePath.map { path -> CGPath in
            var back = CGAffineTransform(translationX: -silhouette.frame.minX, y: 0)
            return path.copy(using: &back) ?? path
        }
        let eases = abs(drawn.height - size.height) > 8 || abs(drawn.width - size.width) > 8
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let drawn = shownPath { silhouette.path = drawn }
        if let drawnEdge = edge.presentation()?.path { edge.path = drawnEdge }
        silhouette.removeAnimation(forKey: Self.pullKey)
        edge.removeAnimation(forKey: Self.pullKey)
        pulledSize = size
        pulledDrop = drop
        silhouetteSize = size
        silhouette.path = silhouettePath(for: size, verticalOffset: drop)
        edge.path = silhouette.path
        if eases, let from, let to = silhouette.path {
            let ease = CABasicAnimation(keyPath: "path")
            ease.fromValue = from
            ease.toValue = to
            ease.duration = 0.12
            ease.timingFunction = CAMediaTimingFunction(name: .easeOut)
            silhouette.add(ease, forKey: Self.pullKey)
            if let border = ease.copy() as? CAAnimation { edge.add(border, forKey: Self.pullKey) }
            if backdropDisplayLink == nil {
                let link = displayLink(target: backdropTick, selector: #selector(NotchBackdropTick.fire(_:)))
                backdropDisplayLink = link
                link.add(to: .main, forMode: .common)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { [weak self] in
                // Whichever step's ease ends last stops the link; one that a
                // later step replaced must not leave it running for good.
                guard let self, self.silhouette.animation(forKey: Self.pullKey) == nil,
                      self.silhouette.animation(forKey: Self.motionKey) == nil, self.motionTimeline == nil else { return }
                self.backdropDisplayLink?.invalidate()
                self.backdropDisplayLink = nil
                self.synchronizeBackdrop()
            }
        } else if let path = silhouette.path {
            // A step drawn at once: no ease of an earlier step is left to
            // follow, so the link it started stops here.
            if backdropDisplayLink != nil, motionTimeline == nil {
                backdropDisplayLink?.invalidate()
                backdropDisplayLink = nil
            }
            setBackdropContour(inCanvas(path))
        }
        // Moving as one, the content grows evenly with its island.
        applyPullContent(stretch: stretch, blur: blur, even: drop > 0, drop: drop)
        CATransaction.commit()
    }

    /// Springs a pulled island back to its resting shape. `completion` runs
    /// once it has settled, unless a newer pull or resize took over.
    func releasePull(completion: @escaping () -> Void) {
        guard pulledSize != nil, silhouette.animation(forKey: Self.motionKey) == nil,
              let modelPath = silhouette.path else { endPull(); completion(); return }
        // From the outline as drawn: a step's short ease may still be under
        // way, and sprung from where that ease was headed, the outline
        // jumped ahead of the content and then trailed it home.
        let easing = silhouette.animation(forKey: Self.pullKey) != nil
        let from = easing ? shownPath ?? modelPath : modelPath
        let fromSize = easing ? surfaceSize(of: from) : pulledSize ?? contentSize
        pullSpringGeneration += 1
        let generation = pullSpringGeneration
        let rest = silhouettePath(for: contentSize)
        // Pulled out, it bounces back past rest and settles, like a band.
        // Pushed in, it has no room beyond its window to overshoot into.
        // Nor has a bubble drawn down whole: the screen's edge cut its top flat.
        let stretched = (pulledSize?.height ?? 0) > contentSize.height && pulledDrop == 0
        let spring = CASpringAnimation(keyPath: "path")
        spring.fromValue = from
        spring.toValue = rest
        spring.mass = 1
        spring.stiffness = 260
        spring.damping = stretched ? 17 : 30
        spring.initialVelocity = 0
        spring.duration = min(0.9, spring.settlingDuration)
        // One spring times the outline, the glass behind it and the content
        // in it, so the content cannot settle ahead of its island.
        let release = NotchPullSpring(from: fromSize, to: contentSize, begin: CACurrentMediaTime(),
                                      stiffness: Double(spring.stiffness), damping: Double(spring.damping),
                                      duration: spring.duration)
        pullRelease = release
        releasedDrop = pulledDrop
        pulledDrop = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pulledSize = nil
        silhouetteSize = contentSize
        silhouette.path = rest
        edge.path = rest
        silhouette.add(spring, forKey: Self.pullKey)
        if let border = spring.copy() as? CAAnimation { edge.add(border, forKey: Self.pullKey) }
        if let layer = host.layer {
            let presentedTransform = layer.presentation()?.transform ?? layer.transform
            // Frame by frame from the outline's own spring. A spring
            // animation of the layer's transform never reached the screen:
            // the content stood at rest the moment the fingers let go while
            // the outline still sprang back around it.
            let curve = release.curve()
            let unstretch = CAKeyframeAnimation(keyPath: "transform")
            unstretch.values = curve.fractions.map { fraction -> NSValue in
                let left = 1 - CGFloat(fraction)
                var transform = CATransform3DIdentity
                transform.m11 = 1 + (presentedTransform.m11 - 1) * left
                transform.m22 = 1 + (presentedTransform.m22 - 1) * left
                transform.m41 = presentedTransform.m41 * left
                transform.m42 = presentedTransform.m42 * left
                return NSValue(caTransform3D: transform)
            }
            unstretch.keyTimes = curve.keyTimes
            unstretch.duration = spring.duration
            unstretch.calculationMode = .linear
            layer.transform = CATransform3DIdentity
            layer.add(unstretch, forKey: Self.pullKey)
            if layer.filters?.isEmpty == false {
                let presentedRadius = layer.presentation()?.value(forKeyPath: "filters.\(Self.pullBlurName).inputRadius") as? NSNumber
                let radius = (presentedRadius ?? layer.value(forKeyPath: "filters.\(Self.pullBlurName).inputRadius") as? NSNumber)?.doubleValue ?? 0
                // Sharpening as the outline comes home, by its spring. A
                // point or so of blur already reads as sharp, so the radius
                // follows the root of the way left: kept in step with the
                // travel itself, the content looked whole with a third of
                // the edge's way still to go.
                let curve = release.curve()
                let unblur = CAKeyframeAnimation(keyPath: "filters.\(Self.pullBlurName).inputRadius")
                unblur.values = curve.fractions.map { NSNumber(value: radius * max(0, 1 - min(1, $0)).squareRoot()) }
                unblur.keyTimes = curve.keyTimes
                unblur.duration = spring.duration
                unblur.calculationMode = .linear
                layer.setValue(0, forKeyPath: "filters.\(Self.pullBlurName).inputRadius")
                layer.add(unblur, forKey: Self.pullKey + ".blur")
            }
        }
        CATransaction.commit()
        // The glass follows the springing outline frame by frame.
        if backdropDisplayLink == nil {
            let link = displayLink(target: backdropTick, selector: #selector(NotchBackdropTick.fire(_:)))
            backdropDisplayLink = link
            link.add(to: .main, forMode: .common)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + spring.duration) { [weak self] in
            guard let self, self.pullSpringGeneration == generation else { return }
            self.endPull()
            completion()
        }
    }

    /// Drops the pull at once: the content loses its stretch and blur, and
    /// the outline keeps whatever it shows for a resize to start from.
    /// `handoff`: an open or close the pull committed takes over, and the
    /// content eases out of its stretch and blur instead of snapping, which
    /// a fast swipe, committing a frame or two after it began, made a jump.
    func endPull(handoff: Bool = false) {
        pullSpringGeneration += 1
        pullRelease = nil
        pulledSize = nil
        pulledDrop = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let drawn = shownPath { silhouette.path = drawn }
        if let drawnEdge = edge.presentation()?.path { edge.path = drawnEdge }
        silhouette.removeAnimation(forKey: Self.pullKey)
        edge.removeAnimation(forKey: Self.pullKey)
        if let layer = host.layer {
            let presented = layer.presentation()
            let shownTransform = presented?.transform ?? layer.transform
            let shownBlur = (presented?.value(forKeyPath: "filters.\(Self.pullBlurName).inputRadius") as? NSNumber)?.doubleValue ?? 0
            layer.removeAnimation(forKey: Self.pullKey)
            layer.removeAnimation(forKey: Self.pullKey + ".blur")
            layer.transform = CATransform3DIdentity
            let hasPullBlur = layer.filters?.contains(where: {
                ($0 as? NSObject)?.value(forKey: "name") as? String == Self.pullBlurName }) == true
            if handoff, !CATransform3DIsIdentity(shownTransform) {
                let ease = CABasicAnimation(keyPath: "transform")
                ease.fromValue = NSValue(caTransform3D: shownTransform)
                ease.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                ease.duration = 0.3
                ease.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
                layer.add(ease, forKey: Self.handoffKey)
            }
            if handoff, hasPullBlur, shownBlur > 0.1 {
                let unblur = CABasicAnimation(keyPath: "filters.\(Self.pullBlurName).inputRadius")
                unblur.fromValue = shownBlur
                unblur.toValue = 0
                unblur.duration = 0.26
                unblur.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.setValue(0, forKeyPath: "filters.\(Self.pullBlurName).inputRadius")
                layer.add(unblur, forKey: Self.handoffKey + ".blur")
                // A filter left in place, even at no radius, costs a render pass.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
                    guard let self, self.pulledSize == nil, let layer = self.host.layer,
                          layer.filters?.contains(where: {
                              ($0 as? NSObject)?.value(forKey: "name") as? String == Self.pullBlurName }) == true
                    else { return }
                    layer.filters = nil
                }
            } else if hasPullBlur, layer.animation(forKey: Self.handoffKey + ".blur") == nil {
                layer.filters = nil
            }
        }
        if silhouette.animation(forKey: Self.motionKey) == nil, motionTimeline == nil {
            backdropDisplayLink?.invalidate()
            backdropDisplayLink = nil
            // The glass and black behind the content follow the outline only
            // while the link runs; its last tick may have drawn a frame of
            // the stretch. Without this they kept that shape, short of the
            // island, and the content below them showed over the desktop.
            synchronizeBackdrop()
        }
        CATransaction.commit()
    }

    private func applyPullContent(stretch: CGFloat, blur: CGFloat, even: Bool, drop: CGFloat) {
        guard let layer = host.layer else { return }
        // What is on screen now, so a step too big for one frame (a fast
        // swipe covers the whole pull in an event or two) eases across.
        let presented = layer.presentation()
        let shownTransform = presented?.transform ?? layer.transform
        let shownBlur = (presented?.value(forKeyPath: "filters.\(Self.pullBlurName).inputRadius") as? NSNumber)?.doubleValue ?? 0
        layer.removeAnimation(forKey: Self.pullKey)
        layer.removeAnimation(forKey: Self.pullKey + ".blur")
        layer.removeAnimation(forKey: Self.handoffKey)
        layer.removeAnimation(forKey: Self.handoffKey + ".blur")
        let target = CATransform3DConcat(
            stretchTransform(scaleX: even ? stretch : 1 + (stretch - 1) * 0.35, scaleY: stretch, in: layer),
            CATransform3DMakeTranslation(0, drop, 0))
        layer.transform = target
        if abs(shownTransform.m22 - target.m22) > 0.03 || abs(shownTransform.m42 - target.m42) > 3 {
            let ease = CABasicAnimation(keyPath: "transform")
            ease.fromValue = NSValue(caTransform3D: shownTransform)
            ease.toValue = NSValue(caTransform3D: target)
            ease.duration = 0.12
            ease.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(ease, forKey: Self.pullKey)
        }
        if blur > 0.1 {
            if layer.filters?.contains(where: { ($0 as? NSObject)?.value(forKey: "name") as? String == Self.pullBlurName }) != true,
               let filter = Self.makeArrivalBlur() {
                filter.setValue(Self.pullBlurName, forKey: "name")
                layer.filters = [filter]
            }
            layer.setValue(blur, forKeyPath: "filters.\(Self.pullBlurName).inputRadius")
            if abs(shownBlur - Double(blur)) > 1.5 {
                let ease = CABasicAnimation(keyPath: "filters.\(Self.pullBlurName).inputRadius")
                ease.fromValue = shownBlur
                ease.toValue = blur
                ease.duration = 0.12
                ease.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(ease, forKey: Self.pullKey + ".blur")
            }
        } else if layer.filters?.contains(where: { ($0 as? NSObject)?.value(forKey: "name") as? String == Self.pullBlurName }) == true {
            layer.filters = nil
        }
    }

    /// A scale about the island's top centre, as the arrival's growth. The
    /// island need not sit in the middle of the content's frame: beside the
    /// system's island it is off to one side, and scaled about the frame's
    /// middle its content slid sideways as it stretched.
    private func stretchTransform(scaleX: CGFloat, scaleY: CGFloat, in layer: CALayer) -> CATransform3D {
        let anchor = CGPoint(x: layer.anchorPoint.x * layer.bounds.width, y: layer.anchorPoint.y * layer.bounds.height)
        let top = layer.contentsAreFlipped() ? layer.bounds.minY : layer.bounds.maxY
        let middle = islandX(contentSize) + contentSize.width / 2 - host.frame.minX + layer.bounds.minX
        let offset = CGPoint(x: middle - anchor.x, y: top - anchor.y)
        let transform = CATransform3DScale(CATransform3DMakeTranslation(offset.x, offset.y, 0), scaleX, scaleY, 1)
        return CATransform3DTranslate(transform, -offset.x, -offset.y, 0)
    }

    func transitionContent(_ kind: NotchContentTransition, shapeSnaps: Bool = false) {
        guard kind != .none else { return }
        let currentOpacity = contentVisibility.presentation()?.opacity ?? contentVisibility.opacity
        let presentedArrival = self.presentedArrival
        contentVisibility.removeAnimation(forKey: "notch.opacity")
        host.layer?.removeAnimation(forKey: kCATransition)
        endArrival()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if kind == .page {
            if pageSnapshot != nil {
                contentVisibility.opacity = 0
                fadePageTransitionSnapshot()
            } else {
                contentVisibility.opacity = 1
            }
        } else if kind == .replace {
            clearPageTransitionSnapshot()
            contentVisibility.opacity = 1
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.18
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            host.layer?.add(transition, forKey: kCATransition)
        } else {
            clearPageTransitionSnapshot()
            // Mask only the content pixels. A black overlay would obscure the
            // glass; alphaValue would remove the hosting view's AX/hit frame.
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            let start: Float = (kind == .dismiss || kind == .afterMorph || currentOpacity == 1) ? 0 : currentOpacity
            // Give the silhouette a head start before revealing full-width
            // content; content arriving small and out of focus can show
            // sooner than sharp content could. Reversals continue from the
            // opacity already on screen. A shape that snaps into place only
            // needs its first frames drawn.
            // Revealed content shows almost at once, deep out of focus, and
            // sharpens as the island grows, never an empty island it pops into.
            let keyTimes: [NSNumber] = kind == .afterMorph ? [0, 0.78, 1]
                : kind == .dismiss ? [0, 0.65, 1]
                : shapeSnaps ? [0, 0.25, 1] : [0, 0.06, 1]
            let duration: CFTimeInterval = kind == .afterMorph ? 0.62
                : kind == .dismiss ? 0.40
                : shapeSnaps ? 0.2 : 0.55
            animation.values = [start, start, 1]
            animation.keyTimes = keyTimes
            animation.duration = duration
            animation.calculationMode = .linear
            animation.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeOut)]
            if kind == .depart {
                // Departing content shrinks with the shape and stays hidden
                // until the view has swapped it out, however late that is.
                animation.values = [currentOpacity, 0]
                animation.keyTimes = [0, 1]
                animation.duration = 0.16
                animation.timingFunctions = [CAMediaTimingFunction(name: .easeIn)]
                animation.fillMode = .forwards
                animation.isRemovedOnCompletion = false
                animation.setValue(true, forKey: Self.departureKey)
            }
            contentVisibility.opacity = 1
            contentVisibility.add(animation, forKey: "notch.opacity")
            // Content still arriving leaves as it was drawn, out of focus,
            // rather than snapping sharp and full size for its last frames.
            if kind == .depart, let presentedArrival { holdArrival(presentedArrival) }
            // A fade is not motion; a shape that snaps into place brings no
            // blur or growth, and departing or post-morph content only fades.
            if !shapeSnaps, kind != .depart, kind != .afterMorph {
                beginArrival(opening: kind == .reveal, keyTimes: keyTimes, duration: duration,
                             resuming: start > 0 ? presentedArrival ?? (blur: 0, scale: 1) : nil)
            }
        }
        CATransaction.commit()
    }

    /// A still of the content on screen, drawn over the island while it
    /// closes and fading as it goes, for content the view replaces at once.
    /// Full screen paints the menu bar black, so the island's own edges are
    /// lost against it; the content they close over is what shows the motion.
    func departWithSnapshot(duration: CFTimeInterval, shrinks: Bool = false) {
        departureSnapshot?.removeFromSuperlayer()
        departureSnapshot = nil
        // Drawn as it is on screen: a page still arriving OR currently pulled
        // keeps its blur, scale, transform and opacity rather than resetting
        // sharp/full-size for several frames before collapsing.
        let arrival = presentedArrival ?? (blur: 0, scale: 1)
        let pullBlur: Double = {
            guard let hostLayer = host.layer else { return 0 }
            let keyPath = "filters.\(Self.pullBlurName).inputRadius"
            if let live = (hostLayer.presentation()?.value(forKeyPath: keyPath) as? NSNumber)?.doubleValue {
                return live
            }
            return (hostLayer.value(forKeyPath: keyPath) as? NSNumber)?.doubleValue ?? 0
        }()
        let pullTransform = host.layer?.presentation()?.transform ?? host.layer?.transform ?? CATransform3DIdentity
        let startBlur = arrival.blur + pullBlur
        let opacity = contentVisibility.presentation()?.opacity ?? contentVisibility.opacity
        let captureRect = host.convert(bounds, from: self).intersection(host.bounds).integral
        guard let layer, captureRect.width > 0, captureRect.height > 0, opacity > 0.02,
              let bitmap = host.bitmapImageRepForCachingDisplay(in: captureRect) else { return }
        host.cacheDisplay(in: captureRect, to: bitmap)
        guard let image = bitmap.cgImage else { return }
        let snapshot = CALayer()
        snapshot.name = "notch.departureSnapshot"
        snapshot.contents = image
        snapshot.contentsGravity = .resize
        snapshot.zPosition = 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Match the host layer's top-center anchor so arrival and pull
        // transforms scale the cropped snapshot identically to the live view.
        let canvasRect = convert(captureRect, from: host)
        snapshot.bounds = CGRect(origin: .zero, size: canvasRect.size)
        snapshot.anchorPoint = CGPoint(x: 0.5, y: 0)
        snapshot.position = CGPoint(x: canvasRect.midX, y: canvasRect.minY)
        snapshot.contentsScale = window?.backingScaleFactor ?? 2
        layer.addSublayer(snapshot)
        departureSnapshot = snapshot
        CATransaction.setCompletionBlock { [weak self, weak snapshot] in
            guard let self, let snapshot, self.departureSnapshot === snapshot else { return }
            snapshot.removeFromSuperlayer()
            self.departureSnapshot = nil
        }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = shrinks ? [opacity, 0] : [opacity, opacity * 0.85, 0]
        fade.keyTimes = shrinks ? [0, 1] : [0, 0.45, 1]
        fade.duration = duration
        fade.timingFunctions = shrinks ? [CAMediaTimingFunction(name: .easeOut)]
            : [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeIn)]
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        snapshot.add(fade, forKey: "fade")
        // Closing, the page draws up toward the camera with the shape.
        let geometry = host.layer ?? snapshot
        func scaled(_ factor: CGFloat) -> CATransform3D { arrivalTransform(scale: factor, in: geometry) }
        let hasPullTransform = !CATransform3DIsIdentity(pullTransform)
        if shrinks || arrival.scale != 1 || hasPullTransform {
            let fromTransform = hasPullTransform
                ? CATransform3DConcat(scaled(arrival.scale), pullTransform)
                : scaled(arrival.scale)
            let scale = CABasicAnimation(keyPath: "transform")
            scale.fromValue = fromTransform
            scale.toValue = scaled(shrinks ? arrival.scale * 0.86 : arrival.scale)
            scale.duration = duration
            scale.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scale.fillMode = .forwards
            scale.isRemovedOnCompletion = false
            snapshot.add(scale, forKey: "scale")
        }
        if let filter = Self.makeArrivalBlur() {
            filter.setValue(startBlur, forKey: kCIInputRadiusKey)
            snapshot.filters = [filter]
            let blur = CABasicAnimation(keyPath: "filters.\(Self.arrivalBlurName).inputRadius")
            blur.fromValue = startBlur
            blur.toValue = max(startBlur + 6, 10)
            blur.duration = duration
            blur.timingFunction = CAMediaTimingFunction(name: .easeIn)
            blur.fillMode = .forwards
            blur.isRemovedOnCompletion = false
            snapshot.add(blur, forKey: "blur")
        }
        CATransaction.commit()
    }

    private var departureSnapshot: CALayer?
    private var pageSnapshot: CALayer?
    private var pageSnapshotFadeWork: DispatchWorkItem?

    func holdPageTransitionSnapshot() {
        clearPageTransitionSnapshot()
        let captureRect = host.convert(bounds, from: self).intersection(host.bounds).integral
        guard let layer, captureRect.width > 0, captureRect.height > 0,
              let bitmap = host.bitmapImageRepForCachingDisplay(in: captureRect) else { return }
        host.cacheDisplay(in: captureRect, to: bitmap)
        guard let image = bitmap.cgImage else { return }
        let snapshot = CALayer()
        snapshot.name = "notch.pageSnapshot"
        snapshot.contents = image
        snapshot.contentsGravity = .resize
        snapshot.zPosition = 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let canvasRect = convert(captureRect, from: host)
        snapshot.bounds = CGRect(origin: .zero, size: canvasRect.size)
        snapshot.anchorPoint = CGPoint(x: 0.5, y: 0)
        snapshot.position = CGPoint(x: canvasRect.midX, y: canvasRect.minY)
        snapshot.contentsScale = window?.backingScaleFactor ?? 2
        snapshot.opacity = 1
        layer.addSublayer(snapshot)
        pageSnapshot = snapshot
        CATransaction.commit()
    }

    func fadePageTransitionSnapshot() {
        guard let snapshot = pageSnapshot else {
            if contentVisibility.opacity == 0 {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                contentVisibility.opacity = 1
                CATransaction.commit()
            }
            return
        }
        pageSnapshotFadeWork?.cancel()
        // The still holds no Liquid Glass, so a page of glass tiles is gone
        // from the moment it covers them. Draw the next page now, however long
        // that takes, while the screen still shows the old one, and begin the
        // fade with it: a fixed wait left the panel empty in between, and a
        // fade begun before the layout spent its first frames on it.
        let work = DispatchWorkItem { [weak self, weak snapshot] in
            guard let self, let snapshot, self.pageSnapshot === snapshot else { return }
            self.pageSnapshotFadeWork = nil
            self.host.layoutSubtreeIfNeeded()
            CATransaction.flush()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            CATransaction.setCompletionBlock { [weak self, weak snapshot] in
                guard let self, let snapshot, self.pageSnapshot === snapshot else { return }
                snapshot.removeFromSuperlayer()
                self.pageSnapshot = nil
            }
            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = Float(1)
            fadeOut.toValue = Float(0)
            fadeOut.duration = 0.16
            fadeOut.timingFunction = CAMediaTimingFunction(name: .easeOut)
            fadeOut.fillMode = .forwards
            fadeOut.isRemovedOnCompletion = false
            snapshot.add(fadeOut, forKey: "fade")

            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = Float(0)
            fadeIn.toValue = Float(1)
            fadeIn.duration = 0.18
            fadeIn.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.contentVisibility.opacity = 1
            self.contentVisibility.add(fadeIn, forKey: "notch.opacity")
            CATransaction.commit()
        }
        pageSnapshotFadeWork = work
        DispatchQueue.main.async(execute: work)
    }

    func clearPageTransitionSnapshot() {
        pageSnapshotFadeWork?.cancel()
        pageSnapshotFadeWork = nil
        let hadSnapshot = pageSnapshot != nil
        pageSnapshot?.removeFromSuperlayer()
        pageSnapshot = nil
        if hadSnapshot, contentVisibility.opacity == 0 {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            contentVisibility.opacity = 1
            CATransaction.commit()
        }
    }

    func finishDeparture() {
        guard departsContent else { return }
        endArrival()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 0
        animation.toValue = 1
        // The swapped view reaches the screen with a later update.
        animation.beginTime = CACurrentMediaTime() + 0.06
        animation.fillMode = .backwards
        animation.duration = 0.14
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        contentVisibility.removeAnimation(forKey: "notch.opacity")
        contentVisibility.add(animation, forKey: "notch.opacity")
        CATransaction.commit()
    }

    func restoreContent() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentVisibility.removeAnimation(forKey: "notch.opacity")
        contentVisibility.opacity = 1
        host.layer?.removeAnimation(forKey: kCATransition)
        CATransaction.commit()
        endArrival()
    }

    /// Content arrives out of focus, and an opening page a little small, and
    /// both settle with the island, as the phone's island brings its content in.
    private struct Arrival {
        let begin: CFTimeInterval
        let duration: CFTimeInterval
        let scale: CGFloat
        /// The hosting layer's width the growth was centred for.
        var width: CGFloat = 0
    }

    private static let arrivalBlurName = "notchArrival"
    private static let arrivalBlurKey = "notch.arrival.blur"
    private static let arrivalScaleKey = "notch.arrival.scale"
    private var arrival: Arrival?
    private var arrivalGeneration = 0

    /// Core Animation's own blur, which the window server renders with the
    /// rest of the island; a Core Image filter would need the hosting view's
    /// whole layer tree rendered in this process. Without it, content only
    /// fades and grows in.
    private static func makeArrivalBlur() -> NSObject? {
        let make = NSSelectorFromString("filterWithType:")
        guard let type = NSClassFromString("CAFilter") as? NSObject.Type, type.responds(to: make),
              let filter = type.perform(make, with: "gaussianBlur")?.takeUnretainedValue() as? NSObject else { return nil }
        filter.setValue(arrivalBlurName, forKey: "name")
        filter.setValue(0, forKey: "inputRadius")
        return filter
    }

    /// The blur and growth on screen while content is still arriving.
    private var presentedArrival: (blur: CGFloat, scale: CGFloat)? {
        guard arrival != nil || host.layer?.animation(forKey: Self.arrivalBlurKey) != nil,
              let presentation = host.layer?.presentation() else { return nil }
        let blur = presentation.value(forKeyPath: "filters.\(Self.arrivalBlurName).inputRadius") as? NSNumber
        return (CGFloat(blur?.doubleValue ?? 0), presentation.transform.m11)
    }

    /// The farthest arriving content's bottom edge trails the island's.
    private static let arrivalTrail: CGFloat = 36

    private func beginArrival(opening: Bool, keyTimes: [NSNumber], duration: CFTimeInterval,
                              resuming: (blur: CGFloat, scale: CGFloat)?) {
        guard let layer = host.layer else { return }
        arrivalGeneration += 1
        let generation = arrivalGeneration
        let begin = layer.convertTime(CACurrentMediaTime(), from: nil)
        let radius = resuming?.blur ?? (opening ? 16 : 6)
        if radius > 0, let filter = Self.makeArrivalBlur() {
            layer.filters = [filter]
            let blur = CAKeyframeAnimation(keyPath: "filters.\(Self.arrivalBlurName).inputRadius")
            blur.values = [radius, opening ? radius * 0.85 : radius, 0]
            blur.keyTimes = keyTimes
            blur.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeOut)]
            blur.beginTime = begin
            blur.duration = duration
            layer.add(blur, forKey: Self.arrivalBlurKey)
        }
        // Growing from the top, the content's bottom edge trails the island's
        // by its height times the missing scale. On a tall page (Agents,
        // Window Layout) 86% left a band of empty island below it that filled
        // in late; the trail stays within a few dozen points instead.
        let scale = resuming?.scale ?? (opening ? max(0.86, 1 - Self.arrivalTrail / max(1, layer.bounds.height)) : 1)
        if scale != 1 {
            arrival = Arrival(begin: begin, duration: duration, scale: scale)
            installArrivalScale()
        }
        // A filter left in place, even at no radius, keeps an extra render pass.
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.arrivalGeneration == generation else { return }
            self.endArrival()
        }
    }

    /// Content grows from the island's top centre, which moves within the
    /// hosting layer whenever the reserved area changes width, so the
    /// growth is centred again for each width.
    private func installArrivalScale() {
        guard var arrival, let layer = host.layer,
              layer.convertTime(CACurrentMediaTime(), from: nil) < arrival.begin + arrival.duration else { return }
        arrival.width = layer.bounds.width
        self.arrival = arrival
        // Content grows on a spring, swinging a touch past full size and
        // settling, as the island's outline does around it.
        let growth = CAKeyframeAnimation(keyPath: "transform")
        let spring = NotchMotion.Spring(duration: arrival.duration * 1.1, bounce: 0.25)
        let steps = 40
        growth.values = (0...steps).map { step -> NSValue in
            let t = Double(step) / Double(steps)
            let progress = step == steps ? 1 : spring.progress(at: t * arrival.duration)
            let scale = arrival.scale + (1 - arrival.scale) * CGFloat(progress)
            return NSValue(caTransform3D: arrivalTransform(scale: scale, in: layer))
        }
        growth.calculationMode = .linear
        growth.beginTime = arrival.begin
        growth.duration = arrival.duration
        layer.add(growth, forKey: Self.arrivalScaleKey)
    }

    private func arrivalTransform(scale: CGFloat, in layer: CALayer) -> CATransform3D {
        let anchor = CGPoint(x: layer.anchorPoint.x * layer.bounds.width, y: layer.anchorPoint.y * layer.bounds.height)
        let top = layer.contentsAreFlipped() ? layer.bounds.minY : layer.bounds.maxY
        let offset = CGPoint(x: layer.bounds.midX - anchor.x, y: top - anchor.y)
        let transform = CATransform3DScale(CATransform3DMakeTranslation(offset.x, offset.y, 0), scale, scale, 1)
        return CATransform3DTranslate(transform, -offset.x, -offset.y, 0)
    }

    func showMascotBridge(look: NotchMascotLook, size: CGFloat, mood: NotchMascotMood, from: CGFloat, to: CGFloat,
                          baseline: CGFloat, duration: CFTimeInterval, scale: (from: CGFloat, to: CGFloat),
                          trailsGrowth: Bool, hop: CGFloat) {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Toward an edge still growing, it starts slowly and lets the edge
        // lead; otherwise it sets off at once and settles.
        let timing = trailsGrowth ? CAMediaTimingFunction(controlPoints: 0.6, 0, 0.3, 1)
            : CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        mascotBridgeSpot = (to, baseline, size)
        // Its layer is its own, which Core Animation would fade in and move
        // from where it last was.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mascotBridge.configure(look: look, size: size, mood: mood, idles: false, reduceMotion: reduceMotion,
                               animated: false)
        layoutMascotBridge()
        mascotBridge.place(at: nil, visible: nil)
        mascotBridge.layer?.removeAnimation(forKey: "slide")
        mascotBridge.layer?.removeAnimation(forKey: "fade")
        mascotBridge.scale(from: scale.from, to: scale.to, duration: duration, timing: timing)
        mascotBridge.isHidden = false
        CATransaction.commit()
        guard !reduceMotion, abs(from - to) > 0.25, let layer = mascotBridge.layer else { return }
        // The little way between where the island rests with it and the notice.
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = from - to
        slide.toValue = 0
        slide.isAdditive = true
        slide.duration = duration
        slide.timingFunction = timing
        layer.add(slide, forKey: "slide")
        layer.removeAnimation(forKey: "hop")
        guard hop > 0 else { return }
        // Up and down again over the first part of the way, the canvas
        // counting down from its top.
        let arc = CAKeyframeAnimation(keyPath: "position.y")
        arc.values = [0, -hop, 0]
        arc.keyTimes = [0, 0.3, 0.62]
        arc.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        arc.isAdditive = true
        arc.duration = duration
        layer.add(arc, forKey: "hop")
    }

    func reactMascotBridge(_ event: NotchMascotReactionEvent, lift: CGFloat) {
        guard mascotBridgeSpot != nil else { return }
        mascotBridge.react(event, lift: lift)
    }

    /// Out of sight at once, or with `fading` over a moment, for a stand-in
    /// whose place went to something else while it was on its way.
    func hideMascotBridge(fading: Bool = false) {
        mascotBridgeSpot = nil
        guard fading, !mascotBridge.isHidden, let layer = mascotBridge.layer,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { concealMascotBridge(); return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? 1
        fade.toValue = 0
        fade.duration = 0.12
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            // Shown again meanwhile, it stays.
            guard let self, self.mascotBridgeSpot == nil else { return }
            self.concealMascotBridge()
        }
        layer.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    private func concealMascotBridge() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mascotBridge.layer?.removeAnimation(forKey: "slide")
        mascotBridge.layer?.removeAnimation(forKey: "hop")
        mascotBridge.layer?.removeAnimation(forKey: "fade")
        mascotBridge.isHidden = true
        mascotBridge.scale(from: 1, to: 1, duration: 0)
        CATransaction.commit()
    }

    /// Placed again whenever the canvas moves under the display's centre.
    private func layoutMascotBridge() {
        guard let spot = mascotBridgeSpot else { return }
        let box = spot.size + 8
        let centre = (stageCentreX?() ?? bounds.midX) + spot.offset
        let frame = CGRect(x: centre - box / 2, y: spot.baseline - box / 2, width: box, height: box)
        if mascotBridge.frame != frame { mascotBridge.frame = frame }
    }

    /// Freezes an interrupted arrival's blur and growth on departing content,
    /// blurring it a little further as it fades.
    private func holdArrival(_ held: (blur: CGFloat, scale: CGFloat)) {
        guard let layer = host.layer else { return }
        if held.blur > 0.5, let filter = Self.makeArrivalBlur() {
            filter.setValue(held.blur, forKey: "inputRadius")
            layer.filters = [filter]
            let blur = CABasicAnimation(keyPath: "filters.\(Self.arrivalBlurName).inputRadius")
            blur.fromValue = held.blur
            blur.toValue = held.blur + 6
            blur.duration = 0.16
            blur.fillMode = .forwards
            blur.isRemovedOnCompletion = false
            layer.add(blur, forKey: Self.arrivalBlurKey)
        }
        if abs(held.scale - 1) > 0.001 {
            let growth = CABasicAnimation(keyPath: "transform")
            let transform = NSValue(caTransform3D: arrivalTransform(scale: held.scale, in: layer))
            growth.fromValue = transform
            growth.toValue = transform
            growth.duration = 0.16
            growth.fillMode = .forwards
            growth.isRemovedOnCompletion = false
            layer.add(growth, forKey: Self.arrivalScaleKey)
        }
    }

    private func endArrival() {
        arrivalGeneration += 1
        arrival = nil
        guard let layer = host.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: Self.arrivalBlurKey)
        layer.removeAnimation(forKey: Self.arrivalScaleKey)
        if layer.filters?.isEmpty == false { layer.filters = nil }
        CATransaction.commit()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        updateGeometry()
    }

    func updateGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage = NotchStage.size(including: CGSize(width: max(stage.width, bounds.width), height: max(stage.height, bounds.height)))
        let centre = stageCentreX?() ?? bounds.midX
        // The mask keeps the stage's size too: resized with the window, it was
        // drawn anew for the new bounds and could come up empty for the frame
        // the window changed, hiding the whole island as it began to open.
        let maskFrame = CGRect(x: centre - stage.width / 2, y: 0, width: stage.width, height: stage.height)
        if silhouette.frame != maskFrame {
            silhouette.frame = maskFrame
            edge.frame = maskFrame
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            neck.frame = CGRect(origin: .zero, size: maskFrame.size)
            neckFill.frame = maskFrame
            CATransaction.commit()
        }
        let topY = islandMinY?() ?? 0
        if let current = followCurrent {
            silhouetteSize = current.size
            silhouette.path = continuousSilhouettePath(for: current.size, shift: current.shift, lift: current.lift)
            edge.path = silhouette.path
        } else {
            silhouetteSize = motionStart ?? pulledSize ?? contentSize
            let restingVerticalOffset = pulledSize == nil ? 0 : pulledDrop
            silhouette.path = silhouettePath(for: silhouetteSize, offset: motionStart == nil ? 0 : motionStartOffset,
                                             verticalOffset: motionStart == nil ? restingVerticalOffset : motionStartVerticalOffset)
            edge.path = silhouette.path
        }
        updateContrast()
        // Keep foreground layout fixed inside the reserved reveal area. Only
        // the separate backdrop's contour changes on animation frames.
        var hostFrame = NotchStage.frame(stage, in: bounds)
        hostFrame.origin.x = centre - stage.width / 2
        hostCentring = contentCentring(for: contentSize.height)
        hostFrame.origin.y += topY + hostCentring
        if host.frame != hostFrame {
            host.frame = hostFrame
            // A follow under way keeps the content where it drew it.
            applyFollowContentTransform()
        }
        contentVisibility.frame = host.bounds
        layoutMascotBridge()
        if let arrival, arrival.width != host.layer?.bounds.width { installArrivalScale() }
        var backdropFrame = NotchStage.frame(stage, in: bounds)
        backdropFrame.origin.x = hostFrame.minX
        // Keep the backdrop anchored at the top of the canvas (not shifted down
        // by `topY`) so its black fill and dark top shade gradient always cover
        // a silhouette lifted above `topY` (e.g. opening from a lifted hover).
        if backdrop.frame != backdropFrame { backdrop.frame = backdropFrame }
        if followCurrent != nil {
            renderCurrentHoverFollow()
        } else {
            synchronizeBackdrop()
        }
        updateCameraPatch()
        activationButton.frame = activationRect.offsetBy(dx: islandX(contentSize), dy: topY)
        let hoverRect = CGRect(x: islandX(contentSize), y: topY, width: contentSize.width, height: contentSize.height)
        if hoverTrackingArea?.rect != hoverRect {
            if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
            let area = NSTrackingArea(rect: hoverRect, options: [.mouseEnteredAndExited, .activeAlways, .enabledDuringMouseDrag], owner: self, userInfo: nil)
            hoverTrackingArea = area
            addTrackingArea(area)
        }
        CATransaction.commit()
    }
}

final class NotchActivationButton: NSButton {
    var willPress: (() -> Void)?
    var activate: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // With Keyboard navigation on, a click would focus the button, and macOS
    // draws its focus ring around the camera it sits behind.
    override var acceptsFirstResponder: Bool { false }
    override func mouseDown(with event: NSEvent) {
        willPress?()
        super.mouseDown(with: event)
    }
    @objc func invoke() { activate?() }
    /// A tap on a touchscreen, as a click would press it.
    func pressFromTouch() {
        willPress?()
        activate?()
    }
}

private final class NotchHostingView: NSHostingView<AnyView> {
    var allowsFirstResponder = true
    override var acceptsFirstResponder: Bool { allowsFirstResponder ? super.acceptsFirstResponder : false }
    override var focusRingType: NSFocusRingType { get { .none } set {} }
    override func drawFocusRingMask() {}
    override func setKeyboardFocusRingNeedsDisplay(_ rect: NSRect) {}
    override func noteFocusRingMaskChanged() {}
    override func viewWillDraw() {
        super.viewWillDraw()
        focusRingType = .none
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func touchesBegan(with event: NSEvent) {
        if let panel = window as? NotchPanel, panel.takesKeyForInput(), !panel.isKeyWindow { panel.makeKey() }
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesBegan(with: event) }
    }
    override func touchesMoved(with event: NSEvent) {
        if let panel = window as? NotchPanel, panel.takesKeyForInput(), !panel.isKeyWindow { panel.makeKey() }
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesMoved(with: event) }
    }
    override func touchesEnded(with event: NSEvent) {
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesEnded(with: event) }
    }
    override func touchesCancelled(with event: NSEvent) {
        if (window as? NotchPanel)?.handleIndirectTouches?(event, self) != true { super.touchesCancelled(with: event) }
    }
}
