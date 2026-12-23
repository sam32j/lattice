// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Combine
import SwiftUI

/// The song in the menu bar: its cover, with its name or the moving bars. A
/// click opens and closes the floating player, or its menu while that player
/// is off.
final class MusicMenuBarController: NSObject {
    static let shared = MusicMenuBarController()
    private static let holder = "menu-bar"

    private var item: NSStatusItem?
    private var host: MusicMenuBarHostingView?
    private var subscriptions: Set<AnyCancellable> = []

    func sync(enabled: Bool) {
        guard enabled else {
            guard item != nil || !subscriptions.isEmpty else { return }
            subscriptions.removeAll()
            remove()
            NotchMusicService.shared.release(for: Self.holder)
            return
        }
        NotchMusicService.shared.hold(for: Self.holder)
        if subscriptions.isEmpty {
            let music = NotchMusicService.shared
            // A gap between two songs must not take the item away and shift
            // everything beside it.
            music.$playback.map { $0 != nil }.removeDuplicates()
                .debounce(for: .seconds(1.5), scheduler: DispatchQueue.main)
                .prepend(music.playback != nil)
                .sink { [weak self] in $0 ? self?.install() : self?.remove() }
                .store(in: &subscriptions)
        }
        resize()
    }

    private func install() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: 40)
        item.autosaveName = "io.github.sam32j.lattice.music"
        guard let button = item.button else { return }
        let host = MusicMenuBarHostingView(rootView: MusicMenuBarLabel { [weak self] in self?.resize() })
        button.addSubview(host)
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.setAccessibilityLabel(NotchModule.music.title(L10n.shared.language))
        self.item = item
        self.host = host
        resize()
    }

    private func remove() {
        host?.removeFromSuperview()
        host = nil
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    private func resize() {
        guard let item, let host, let button = item.button else { return }
        // After the label has drawn the new song.
        DispatchQueue.main.async { [weak item] in
            guard let item else { return }
            let width = ceil(host.fittingSize.width)
            if abs(item.length - width) > 0.5 { item.length = width }
            host.frame = CGRect(x: 0, y: 0, width: width, height: button.bounds.height)
        }
    }

    @objc private func clicked() {
        guard let button = item?.button else { return }
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
                || !FloatingPlayerSupport.isEnabled() else {
            FloatingPlayerController.shared.toggle()
            return
        }
        let music = NotchMusicService.shared
        NotchShuffleService.shared.refresh(for: music.playback)
        NotchRepeatService.shared.refresh(for: music.playback)
        MusicPlayerMenu.make(sizes: FloatingPlayerController.shared.isShown)
            .popUp(positioning: nil, at: CGPoint(x: 0, y: button.bounds.height + 5), in: button)
    }
}

/// Drawn in the status item's button, which keeps every click for itself.
private final class MusicMenuBarHostingView: NSHostingView<MusicMenuBarLabel> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct MusicMenuBarLabel: View {
    let resized: () -> Void
    @ObservedObject private var music = NotchMusicService.shared
    @AppStorage(DefaultsKey.musicMenuBarTitle) private var showsTitle = true

    private var title: String {
        FloatingPlayerSupport.menuBarTitle(title: music.playback?.track.title, artist: music.playback?.track.artist)
    }

    var body: some View {
        HStack(spacing: 6) {
            NotchArtwork(image: music.artwork, size: 17, source: music.playback?.track)
            if showsTitle, !title.isEmpty {
                Text(title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
            } else {
                NotchEqualizerBars(isPlaying: music.playback?.isPlaying == true, bars: 4, barWidth: 2.5, height: 12,
                                   tint: .primary)
            }
        }
        .opacity(music.playback?.isPlaying == false ? 0.6 : 1)
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
        .fixedSize(horizontal: true, vertical: false)
        .onChange(of: title) { resized() }
        .onChange(of: showsTitle) { resized() }
        .onAppear(perform: resized)
    }
}
