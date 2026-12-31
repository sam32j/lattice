// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit

/// Says when the displays really changed. macOS also reports the panel's HDR
/// headroom as a change of screen parameters, once for every step of a two
/// second ramp, over a hundred times a second. Glass appearing after a quiet
/// moment starts such a ramp, so whatever answered each report landed in the
/// middle of the island opening. Main thread only.
final class ScreenArrangement {
    struct Screen: Equatable {
        var id: UInt32 = 0
        var name = ""
        var frame = CGRect.zero
        var visibleFrame = CGRect.zero
        var topInset: CGFloat = 0
        var besideCamera: [CGRect?] = []
        var scale: CGFloat = 1
        /// What the panel can reach. How much of it is granted right now is
        /// what keeps moving, and is left out.
        var potentialHeadroom: CGFloat = 1
    }

    /// Posted on the default center in place of
    /// `NSApplication.didChangeScreenParametersNotification`.
    static var didChange: Notification.Name {
        _ = shared
        return name
    }
    static let name = Notification.Name("LatticeScreenArrangementDidChange")
    private static let shared = ScreenArrangement()

    private var last: [Screen]
    private var observer: NSObjectProtocol?
    private let center: NotificationCenter

    init(center: NotificationCenter = .default, read: @escaping () -> [Screen] = ScreenArrangement.current) {
        self.center = center
        last = read()
        observer = center.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                      object: nil, queue: .main) { [weak self] _ in
            let now = read()
            guard let self, now != self.last else { return }
            self.last = now
            center.post(name: Self.name, object: nil)
        }
    }

    deinit { if let observer { center.removeObserver(observer) } }

    private static func current() -> [Screen] {
        NSScreen.screens.map { screen in
            Screen(id: (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0,
                   name: screen.localizedName, frame: screen.frame, visibleFrame: screen.visibleFrame,
                   topInset: screen.safeAreaInsets.top,
                   besideCamera: [screen.auxiliaryTopLeftArea, screen.auxiliaryTopRightArea],
                   scale: screen.backingScaleFactor,
                   potentialHeadroom: screen.maximumPotentialExtendedDynamicRangeColorComponentValue)
        }
    }
}
