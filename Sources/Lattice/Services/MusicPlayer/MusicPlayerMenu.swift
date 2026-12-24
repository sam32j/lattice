// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit

/// The menu behind the player's "…" button, a right click on it and the one
/// in the menu bar.
enum MusicPlayerMenu {
    private static var latest = UUID()

    /// Shuffle and repeat are asked of the player as the menu opens: either
    /// may have been changed there since, or never asked for yet. A player
    /// slow to answer holds the menu up for a moment at most.
    static func open(sizes: Bool, show: @escaping (NSMenu) -> Void) {
        let request = UUID()
        latest = request
        let ready = {
            guard latest == request else { return }
            latest = UUID()
            // A menu opened from the main queue would hold up everything
            // else on it until it closed.
            RunLoop.main.perform { show(make(sizes: sizes)) }
        }
        guard let playback = NotchMusicService.shared.playback else { return ready() }
        var waiting = 2
        let answered = {
            waiting -= 1
            if waiting == 0 { ready() }
        }
        NotchShuffleService.shared.refresh(for: playback, then: answered)
        NotchRepeatService.shared.refresh(for: playback, then: answered)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: ready)
    }

    private static func make(sizes: Bool) -> NSMenu {
        let language = L10n.shared.language
        let text = FeatureStrings.musicPlayer(language)
        let music = NotchMusicService.shared
        let shuffle = NotchShuffleService.shared
        let repeating = NotchRepeatService.shared
        let controller = FloatingPlayerController.shared
        let defaults = UserDefaults.standard
        let menu = NSMenu()
        menu.autoenablesItems = false

        if music.playback != nil {
            if shuffle.isOffered {
                menu.add(FeatureStrings.notchMusicExtras(language).shuffle, checked: shuffle.enabled == true,
                         enabled: shuffle.allowed && !shuffle.pending) { shuffle.toggle() }
            }
            if repeating.isOffered {
                let mode = repeating.mode ?? .off
                menu.add(mode.localizedTitle(language), checked: mode != .off, enabled: !repeating.pending) { repeating.cycle() }
            }
        }
        if let track = music.playback?.track, let name = RadialNowPlayingApplication.name(for: track) {
            menu.add(String(format: FeatureStrings.notchMusicExtras(language).openNamedPlayer, name)) {
                RadialNowPlayingApplication.open(track)
            }
        } else if let player = NotchPreferredPlayer.current() {
            menu.add(NotchPreferredPlayer.openTitle(for: player)) { NotchPreferredPlayer.open() }
        }
        menu.addLine()
        if sizes {
            let current = controller.chosenSize
            menu.addItem(.sectionHeader(title: text.size))
            for size in FloatingPlayerSize.allCases {
                menu.add(text.name(of: size), checked: size == current) { controller.setSize(size) }
            }
            menu.addLine()
        }
        let motion = defaults.bool(forKey: DefaultsKey.musicMotionArtwork)
        // Menu commands take title-style capitals in English.
        menu.add(language == .enUS ? text.motionArtwork.capitalized : text.motionArtwork, checked: motion) { defaults.set(!motion, forKey: DefaultsKey.musicMotionArtwork) }
        if FloatingPlayerSupport.isEnabled() {
            menu.add(controller.isShown ? text.hidePlayer : text.showPlayer) { controller.toggle() }
        }
        menu.add(text.openSettings) {
            SettingsRouter.shared.request(FeatureSettingsDestination(.music))
            (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
        }
        return menu
    }
}

/// A menu entry that runs a closure once its menu has closed.
private final class MusicPlayerMenuItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(choose), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func choose() { DispatchQueue.main.async(execute: run) }
}

private extension NSMenu {
    func add(_ title: String, checked: Bool = false, enabled: Bool = true, run: @escaping () -> Void) {
        let item = MusicPlayerMenuItem(title, run: run)
        item.state = checked ? .on : .off
        item.isEnabled = enabled
        addItem(item)
    }

    /// Never first, and never twice in a row.
    func addLine() {
        guard let last = items.last, !last.isSeparatorItem else { return }
        addItem(.separator())
    }
}
