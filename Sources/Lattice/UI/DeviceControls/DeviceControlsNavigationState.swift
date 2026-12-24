// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji


import Foundation
import Combine

enum DeviceControlsAppVolumesLayout {
    static let verticalInset: CGFloat = 4
    static let headerHeight: CGFloat = 16
    static let sectionSpacing: CGFloat = 10
    static let rowHeight: CGFloat = 78
    static let dividerHeight: CGFloat = 1
    static let emptyMessageHeight: CGFloat = 64
    static let emptyActiveHeight: CGFloat = 102

    static func isActive(_ app: MixerApp, arrangement: MixerAppArrangement? = nil) -> Bool {
        app.isPlaying
    }

    static func isVisible(_ app: MixerApp, showInactive: Bool, arrangement: MixerAppArrangement? = nil) -> Bool {
        if showInactive || app.isPlaying { return true }
        let arr = arrangement ?? MixerAppArrangement(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.mixerAppArrangement) ?? "")
        return arr.isPinned(app.persistenceID)
    }

    static func height(
        apps: [MixerApp],
        showInactive: Bool
    ) -> CGFloat {
        let listHeight: CGFloat

        if !AppVolumeMixer.isSupported || apps.isEmpty {
            listHeight = emptyMessageHeight
        } else {
            let arr = MixerAppArrangement(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.mixerAppArrangement) ?? "")
            let count = apps.filter { isVisible($0, showInactive: showInactive, arrangement: arr) }.count

            if count == 0 {
                listHeight = emptyActiveHeight
            } else {
                listHeight =
                    CGFloat(count) * rowHeight +
                    CGFloat(count - 1) * dividerHeight
            }
        }

        return verticalInset * 2 +
            headerHeight +
            sectionSpacing +
            listHeight
    }
}

final class DeviceControlsNavigationState: ObservableObject {
    static let shared = DeviceControlsNavigationState()

    enum Subpage: Equatable {
        case main
        case appVolumes
    }

    private struct AppLayoutKey: Equatable {
        let id: String
        let persistenceID: String?
        let isPlaying: Bool
    }

    @Published var currentSubpage: Subpage = .main {
        didSet {
            guard currentSubpage != oldValue else { return }
            updateContentHeight()
        }
    }

    @Published private(set) var contentHeight: CGFloat = 450

    @Published var showInactiveApps = false {
        didSet {
            guard showInactiveApps != oldValue else { return }
            measuredAppVolumesHeight = 0
            updateContentHeight()
        }
    }

    private(set) var measuredMainHeight: CGFloat = 450
    private(set) var measuredAppVolumesHeight: CGFloat = 0
    private var latestApps: [MixerApp] = []
    private var latestLayoutKeys: [AppLayoutKey] = []
    private var subscriptions = Set<AnyCancellable>()

    private init() {
        AppVolumeMixer.shared.$apps
            .receive(on: DispatchQueue.main)
            .sink { [weak self] apps in
                guard let self else { return }
                let keys = apps.map { AppLayoutKey(id: $0.id, persistenceID: $0.persistenceID, isPlaying: $0.isPlaying) }
                guard keys != self.latestLayoutKeys else { return }
                self.latestLayoutKeys = keys
                self.latestApps = apps
                self.measuredAppVolumesHeight = 0
                self.updateContentHeight()
            }
            .store(in: &subscriptions)
    }

    /// How many panels have the page mounted: the island, the floating Hub.
    private var mounted = 0
    private var resetsOnceGone = false

    func pageAppeared() { mounted += 1 }

    func pageDisappeared() {
        mounted = max(0, mounted - 1)
        if mounted == 0, resetsOnceGone { resetSubpage() }
    }

    /// The next visit starts on the main page. The one being left keeps what
    /// it shows until it has faded away.
    func leavePage() {
        if mounted > 0 { resetsOnceGone = true } else { resetSubpage() }
    }

    /// Back before the last visit had faded away.
    func enterPage() {
        if resetsOnceGone { resetSubpage() }
    }

    func resetSubpage() {
        resetsOnceGone = false
        currentSubpage = .main
    }

    func updateMeasuredMainHeight(_ height: CGFloat) {
        guard height.isFinite, height > 0 else { return }

        let target = ceil(height)
        guard abs(measuredMainHeight - target) > 1 else {
            return
        }

        measuredMainHeight = target
        scheduleContentHeightUpdate()
    }

    func updateMeasuredAppVolumesHeight(_ height: CGFloat) {
        guard height.isFinite, height > 0 else { return }

        let target = ceil(height)
        guard abs(measuredAppVolumesHeight - target) > 1 else {
            return
        }

        measuredAppVolumesHeight = target
        scheduleContentHeightUpdate()
    }

    private func scheduleContentHeightUpdate() {
        // Defer `@Published contentHeight` updates out of the active SwiftUI
        // `.onGeometryChange` layout pass to avoid AttributeGraph cycles.
        DispatchQueue.main.async { [weak self] in
            self?.updateContentHeight()
        }
    }

    private func updateContentHeight() {
        let target: CGFloat

        switch currentSubpage {
        case .main:
            target = measuredMainHeight

        case .appVolumes:
            let calculated = DeviceControlsAppVolumesLayout.height(
                apps: latestApps,
                showInactive: showInactiveApps
            ) + 10
            let actual = measuredAppVolumesHeight > 0 ? measuredAppVolumesHeight : calculated
            // Minimal height of the inherited height of the device control page and max height of 670 px
            target = min(670, max(measuredMainHeight, actual))
        }

        guard abs(contentHeight - target) > 1 else { return }
        contentHeight = target
    }
}
