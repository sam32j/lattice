// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import SwiftUI

/// The lock screen's picture and the colours that cover it where a list
/// stands. It moves aside for the list as one layer, on the window server's
/// clock: whatever the app has to build for the list at that moment, the
/// picture never waits for it.
struct LockScreenCover: NSViewRepresentable {
    let stage: LockScreenStage?
    let ground: CGImage?
    let shift: CGFloat
    let open: Bool
    let isPlaying: Bool
    let animates: Bool

    /// The same spring moves the controls over the picture.
    static let response = 0.55
    static let damping = 0.9
    static var animation: Animation { .spring(response: response, dampingFraction: damping) }

    func makeNSView(context: Context) -> LockScreenCoverView { LockScreenCoverView() }

    func updateNSView(_ view: LockScreenCoverView, context: Context) {
        view.show(stage, animated: animates)
        view.setGround(ground, animated: animates)
        view.isPlaying = isPlaying
        view.move(to: shift, open: open, animated: animates)
    }

    static func dismantleNSView(_ view: LockScreenCoverView, coordinator: ()) { view.stop() }
}

final class LockScreenCoverView: NSView {
    /// One cover and its video. The next song's fades in over it.
    private final class Slab: NSView {
        let motion: MotionArtworkLayerView?

        init(_ stage: LockScreenStage) {
            motion = stage.motion.map { MotionArtworkLayerView(file: $0.file, ignoresOcclusion: true, composition: stage.composition) }
            super.init(frame: .zero)
            wantsLayer = true
            layer?.contents = stage.picture
            layer?.contentsGravity = .resize
            if let motion { addSubview(motion) }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override var wantsUpdateLayer: Bool { true }
        override func layout() {
            super.layout()
            motion?.frame = bounds
        }
    }

    private let mover = NSView()
    private let cloth = CALayer()
    private let clothHolder = NSView()
    private var slab: Slab?
    private var picture: CGImage?
    private var shift: CGFloat = 0
    private var open = false
    private var placed = false
    private var power: NSObjectProtocol?

    var isPlaying = false { didSet { if isPlaying != oldValue { syncMotion() } } }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        mover.wantsLayer = true
        clothHolder.wantsLayer = true
        cloth.contentsGravity = .resize
        cloth.opacity = 0
        clothHolder.layer?.addSublayer(cloth)
        addSubview(mover)
        addSubview(clothHolder)
        power = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.syncMotion()
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private var canvas: CGRect { CGRect(origin: .zero, size: LockScreenStage.canvas(for: bounds.size)) }

    override func layout() {
        super.layout()
        still {
            mover.frame = canvas.offsetBy(dx: shift, dy: 0)
            mover.subviews.forEach { $0.frame = canvas }
            clothHolder.frame = bounds
            cloth.frame = bounds
        }
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    func show(_ stage: LockScreenStage?, animated: Bool) {
        guard let stage, stage.picture !== picture else { return }
        picture = stage.picture
        let old = mover.subviews.compactMap { $0 as? Slab }
        let next = Slab(stage)
        next.frame = canvas
        mover.addSubview(next)
        slab = next
        syncMotion()
        guard animated, !old.isEmpty else { return old.forEach(remove) }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.7
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in old.forEach { self?.remove($0) } }
        next.layer?.add(fade, forKey: "appear")
        CATransaction.commit()
    }

    private func remove(_ slab: Slab) {
        slab.motion?.stop()
        slab.removeFromSuperview()
    }

    func setGround(_ image: CGImage?, animated: Bool) {
        guard (cloth.contents as AnyObject?) !== image else { return }
        if animated, cloth.contents != nil {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.7
            cloth.add(fade, forKey: "ground")
        }
        still { cloth.contents = image }
    }

    func move(to shift: CGFloat, open: Bool, animated: Bool) {
        guard shift != self.shift || open != self.open || !placed else { return }
        let travel = self.shift - shift, veil: Float = (self.open ? 1 : 0) - (open ? 1 : 0)
        self.shift = shift
        self.open = open
        still {
            mover.frame = canvas.offsetBy(dx: shift, dy: 0)
            cloth.opacity = open ? 1 : 0
        }
        guard animated, placed else { placed = true; return }
        // Added to where it is going rather than run from where it was: a
        // change of mind halfway bends the motion instead of restarting it.
        if let layer = mover.layer { layer.add(spring("position.x", from: travel), forKey: nil) }
        cloth.add(spring("opacity", from: CGFloat(veil)), forKey: nil)
    }

    private func spring(_ path: String, from: CGFloat) -> CASpringAnimation {
        let animation = CASpringAnimation(keyPath: path)
        let omega = 2 * CGFloat.pi / LockScreenCover.response
        animation.mass = 1
        animation.stiffness = omega * omega
        animation.damping = 2 * LockScreenCover.damping * omega
        animation.isAdditive = true
        animation.fromValue = from
        animation.toValue = 0
        animation.duration = animation.settlingDuration
        return animation
    }

    private func syncMotion() {
        // The still cover beneath stays where power is to be saved.
        let saves = ProcessInfo.processInfo.isLowPowerModeEnabled
        slab?.motion?.isHidden = saves
        slab?.motion?.isPlaying = isPlaying && !saves
    }

    func stop() {
        if let power { NotificationCenter.default.removeObserver(power) }
        power = nil
        mover.subviews.compactMap { $0 as? Slab }.forEach(remove)
        slab = nil
    }
}
