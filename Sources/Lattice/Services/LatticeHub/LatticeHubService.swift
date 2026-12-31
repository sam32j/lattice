// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// The central controller for Lattice Hub: presents either a floating HUD
/// (summoned via ⌃⌘V or anchored below the menu bar) or coordinates with the
/// Dynamic Island.
final class LatticeHubService: ObservableObject {
    static let shared = LatticeHubService()
    static let columns = 3

    @Published private(set) var shortcutRegistrationFailed = false
    @Published var stayAwakeOptionsPresented = false
    let editingPresentation = HubEditingPresentation()
    /// Until this uptime, hosted content animates its own height frame by
    /// frame, so the panel follows each reported size instead of starting a
    /// second, lagging resize animation toward it.
    private(set) var contentDrivenResizeUntil: TimeInterval = -.infinity

    func followContentDrivenResize(for duration: TimeInterval) {
        contentDrivenResizeUntil = ProcessInfo.processInfo.systemUptime + duration
    }
    @Published var isEditing = false {
        didSet {
            guard isEditing != oldValue else { return }
            if isEditing, NotchSupport.usesHapticFeedback() {
                TrackpadActuator.shared.actuate(waveform: 3) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            editingPresentation.setEditing(isEditing, options: editingOptionsItem)
            if !isEditing { editingOptionsItem = nil }
        }
    }
    @Published var editingOptionsItem: LatticeHubItem?
    /// A dedicated utility hotkey skips the floating Hub root-page crossfade.
    /// Cleared when users navigate normally or dismiss the Hub.
    @Published var opensUtilityDirectly = false
    @Published var activeUtility: LatticeHubItem? {
        didSet {
            // The write below is followed by a preference sync that would
            // stall the pages' fade and the resize that goes with it.
            if activeUtility != oldValue { InterfaceMotionHold.hold(for: 0.5) }
            if let activeUtility,
               UserDefaults.standard.string(forKey: DefaultsKey.recentHubUtility) != activeUtility.rawValue {
                UserDefaults.standard.set(activeUtility.rawValue, forKey: DefaultsKey.recentHubUtility)
            }
            guard activeUtility != oldValue else { return }
            // Leaving Device Controls from App Volumes, straight to All Tools
            // or by closing, lands back on its own page next time.
            if oldValue == .deviceControls {
                DeviceControlsNavigationState.shared.leavePage()
            } else if activeUtility == .deviceControls {
                DeviceControlsNavigationState.shared.enterPage()
            }
            let island = NotchService.shared
            if island.expanded, !island.showingSections,
               island.selected == .hub {
                // The Hub fades between its own pages (HubPageCrossfade).
                island.refreshPresentation(turnsHubPage: true)
            }
        }
    }
    // One stable layout budget for the floating panel, established when it is
    // positioned. SwiftUI must never derive its content height from the
    // *animating* window frame, or the two systems feed back into each other.
    @Published private(set) var floatingPanelHeightBudget: CGFloat = .greatestFiniteMagnitude
    let panelResizer = HubPanelResizer()
    // The All Tools page's laid-out height, so a page that should match it
    // (Recent Captures) opens without the panel changing size.
    @Published private(set) var floatingRootPageHeight: CGFloat = 0

    func setFloatingRootPageHeight(_ height: CGFloat) {
        guard height.isFinite, height > 0, abs(floatingRootPageHeight - height) > 0.5 else { return }
        floatingRootPageHeight = height
    }

    func setFloatingPanelHeightBudget(_ height: CGFloat) {
        guard height.isFinite, height >= 100,
              abs(floatingPanelHeightBudget - height) > 0.5 else { return }
        floatingPanelHeightBudget = height
    }
    var recentUtility: LatticeHubItem? {
        guard let raw = UserDefaults.standard.string(forKey: DefaultsKey.recentHubUtility),
              let item = LatticeHubItem(rawValue: raw),
              item.isAvailable() else {
            return nil
        }
        return item
    }
    @Published var isPinned: Bool = false
    @Published var selectedIndex: Int?
    @Published var keyboardIndex: Int?
    @Published var navigationToken = UUID()
    /// Not published: the strip reads it only when it mounts, and it changes
    /// mid-swipe, where a change broadcast would redraw the whole island.
    var hubIslandPage: Int = 0
    var lastDismissedTime: TimeInterval = 0
    /// The menu bar reading the Hub is showing, while it was opened from
    /// one; kept through a dismissal so that reading's own click can tell
    /// it closed the Hub rather than asked for it again.
    var systemMetricFromMenuBar: MetricDetailKind?
    var lastKeyboardActionTimestamp: TimeInterval = 0
    @Published var presentationID = UUID() {
        didSet { editingPresentation.reset() }
    }
    @Published var hiddenItemsRaw: String = UserDefaults.standard.string(
        forKey: DefaultsKey.quickLauncherHiddenItems) ?? ""

    private let hotkey = QuickToolHotkey(id: 14)
    var panel: NSPanel?
    var previousApp: NSRunningApplication?
    var keyMonitor: Any?
    var localClickMonitor: Any?
    var outsideClickMonitor: Any?
    var globalKeyMonitor: Any?
    var activationObserver: NSObjectProtocol?
    var resignActiveObserver: NSObjectProtocol?
    var otherKeyObserver: NSObjectProtocol?
    /// Until this uptime, a Hub brought back after an editor ignores the
    /// activation and focus changes that closing the editor sets off.
    var restoreGraceUntil: TimeInterval = 0
    var inRestoreGrace: Bool { ProcessInfo.processInfo.systemUptime < restoreGraceUntil }
    var spaceChangeObserver: NSObjectProtocol?
    var screenChangeObserver: NSObjectProtocol?
    var missionControlTimer: Timer?

    private var notchSubscription: AnyCancellable?

    private init() {
        hotkey.onPress = { [weak self] in self?.toggle() }
        notchSubscription = NotchService.shared.$expanded
            .dropFirst()
            .sink { [weak self] expanded in
                guard let self, !expanded, NotchService.shared.selected == .hub else { return }
                if UserDefaults.standard.bool(forKey: DefaultsKey.notchReturnHome) {
                    // Once the island has closed: cleared at once, the closing
                    // island showed All Tools on its way out.
                    NotchService.shared.perform(collapsing: false) { [weak self] in
                        guard !NotchService.shared.expanded else { return }
                        self?.activeUtility = nil
                    }
                }
                self.isEditing = false
                self.isPinned = false
            }
    }

    func syncWithPreferences() {
        guard AppFeature.quickLauncher.isAvailable else {
            suspend()
            return
        }
        let enabled = AppFeature.quickLauncher.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.quickLauncherShortcutEnabled)
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.quickLauncherShortcut,
                                            fallback: .quickLauncherDefault)
        shortcutRegistrationFailed = !hotkey.sync(enabled: enabled, shortcut: shortcut,
                                                  storageKey: DefaultsKey.quickLauncherShortcut)
        setHoldsKeys(!shortcutRegistrationFailed)
    }

    /// The island's own shortcut stands in while this one has no keys.
    private func setHoldsKeys(_ holds: Bool) {
        guard GlobalShortcutRole.openLatticeHoldsKeys != holds else { return }
        GlobalShortcutRole.openLatticeHoldsKeys = holds
        if NotchSupport.isEnabled() { NotchService.shared.syncShortcut() }
    }

    func suspend() {
        hotkey.unregister()
        setHoldsKeys(false)
        hide()
    }

    func openSettings() {
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    var isVisible: Bool {
        panel?.isVisible == true
    }

    // MARK: - Items

    var visibleItems: [LatticeHubItem] {
        let hidden = QuickToolsSupport.hiddenIDs(from: hiddenItemsRaw)
        return orderedItems.filter { !hidden.contains($0.rawValue) }
    }

    var hiddenItems: [LatticeHubItem] {
        let hidden = QuickToolsSupport.hiddenIDs(from: hiddenItemsRaw)
        return orderedItems.filter { hidden.contains($0.rawValue) }
    }

    var enabledItems: [LatticeHubItem] {
        orderedItems
    }

    var enabledCount: Int { enabledItems.count }
    var visibleCount: Int { visibleItems.count }

    private var orderedItems: [LatticeHubItem] {
        let saved = UserDefaults.standard.string(forKey: DefaultsKey.quickLauncherItemOrder) ?? ""
        if savedOrder?.raw != saved {
            savedOrder = (saved, PanelLayout.itemOrder(LatticeHubItem.self, key: DefaultsKey.quickLauncherItemOrder))
        }
        return (savedOrder?.items ?? []).filter { $0.isAvailable() }
    }
    /// The saved order as last read: a page asks for it several times as it is laid out.
    private var savedOrder: (raw: String, items: [LatticeHubItem])?

    func setHidden(_ item: LatticeHubItem, _ hidden: Bool) {
        var ids = QuickToolsSupport.hiddenIDs(from: hiddenItemsRaw)
        if hidden {
            ids.insert(item.rawValue)
            if editingOptionsItem == item { editingOptionsItem = nil }
        } else {
            ids.remove(item.rawValue)
        }
        hiddenItemsRaw = QuickToolsSupport.serializeHiddenIDs(ids)
        UserDefaults.standard.set(hiddenItemsRaw, forKey: DefaultsKey.quickLauncherHiddenItems)
        clampSelection()
    }

    var typeaheadBuffer = ""
    var typeaheadTimestamp: TimeInterval = 0
    static let typeaheadCooldown: TimeInterval = 0.8

    // MARK: - Actions

    func activateSelection() {
        guard let selectedIndex, visibleItems.indices.contains(selectedIndex) else { return }
        run(visibleItems[selectedIndex])
    }

    func activate(at index: Int) {
        guard visibleItems.indices.contains(index) else { return }
        run(visibleItems[index])
    }

    func moveSelection(_ direction: QuickToolsSupport.GridDirection,
                       flow: QuickToolsSupport.GridFlow = .rows(columns: LatticeHubService.columns),
                       isIsland: Bool = false) {
        let count = visibleItems.count
        guard count > 0 else { return }
        clearTypeahead()
        guard let current = selectedIndex else {
            selectedIndex = 0
            keyboardIndex = 0
            lastKeyboardActionTimestamp = ProcessInfo.processInfo.systemUptime
            navigationToken = UUID()
            return
        }
        if isIsland {
            selectedIndex = HubStripLayout.railIndex(after: current,
                                                     count: count,
                                                     columns: NotchSupport.toolColumns,
                                                     direction: direction)
        } else {
            selectedIndex = QuickToolsSupport.gridIndex(after: current,
                                                        count: count,
                                                        flow: flow,
                                                        direction: direction)
        }
        keyboardIndex = selectedIndex
        lastKeyboardActionTimestamp = ProcessInfo.processInfo.systemUptime
        navigationToken = UUID()
    }

    func advanceSelection(backwards: Bool = false) {
        let count = visibleItems.count
        guard count > 0 else { return }
        clearTypeahead()
        guard let current = selectedIndex else {
            selectedIndex = backwards ? count - 1 : 0
            keyboardIndex = selectedIndex
            lastKeyboardActionTimestamp = ProcessInfo.processInfo.systemUptime
            navigationToken = UUID()
            return
        }
        if backwards {
            selectedIndex = (current - 1 + count) % count
        } else {
            selectedIndex = (current + 1) % count
        }
        keyboardIndex = selectedIndex
        lastKeyboardActionTimestamp = ProcessInfo.processInfo.systemUptime
        navigationToken = UUID()
    }

    func clearTypeahead() {
        typeaheadBuffer = ""
    }

    func handleTypeahead(_ string: String) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if now - typeaheadTimestamp > Self.typeaheadCooldown {
            typeaheadBuffer = ""
        }
        typeaheadTimestamp = now
        let newBuffer = typeaheadBuffer + string
        let query = newBuffer.lowercased()
        let items = visibleItems
        guard !items.isEmpty else { return false }
        let language = L10n.shared.language

        if newBuffer.count > 1, let firstChar = newBuffer.first, newBuffer.allSatisfy({ $0 == firstChar }) {
            let prefix = String(firstChar).lowercased()
            let matches = items.filter { $0.title(language: language).lowercased().hasPrefix(prefix) }
            if !matches.isEmpty {
                let currentItem = selectedIndex.flatMap { items.indices.contains($0) ? items[$0] : nil }
                let currentIndex = currentItem.flatMap { matches.firstIndex(of: $0) } ?? -1
                let nextIndex = (currentIndex + 1) % matches.count
                let targetItem = matches[nextIndex]
                if let targetIndex = items.firstIndex(of: targetItem) {
                    typeaheadBuffer = newBuffer
                    selectedIndex = targetIndex
                    keyboardIndex = targetIndex
                    lastKeyboardActionTimestamp = now
                    navigationToken = UUID()
                    return true
                }
            }
        }

        if let matchIndex = items.firstIndex(where: {
            $0.title(language: language).lowercased().hasPrefix(query)
        }) {
            typeaheadBuffer = newBuffer
            selectedIndex = matchIndex
            keyboardIndex = matchIndex
            lastKeyboardActionTimestamp = now
            navigationToken = UUID()
            return true
        }

        typeaheadBuffer = newBuffer
        NSSound.beep()
        return true
    }

    func select(_ item: LatticeHubItem) {
        selectedIndex = visibleItems.firstIndex(of: item)
        keyboardIndex = nil
    }

    func run(_ item: LatticeHubItem) {
        guard !isEditing, item.isAvailable() else { return }
        switch item {
        case .screenshot:
            hide()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                ScreenshotService.shared.capture()
            }
        case .screenRecorder:
            hide()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                ScreenRecorderService.shared.toggle()
            }
        case .scratchpad:
            let origin: CapturePresentationRouting.Origin = isVisible ? .floatingWindow : .dynamicIsland
            hideThenOpen { ScratchpadService.shared.show(origin: origin) }
        case .clipboard:
            hideThenOpen(after: 0.1) { ClipboardHistoryService.shared.showHistoryWindow() }
        case .shelf:
            let origin: CapturePresentationRouting.Origin = isVisible ? .floatingWindow : .dynamicIsland
            hideThenOpen { FileCacheService.shared.summon(origin: origin) }
        case .textSnippets:
            let origin: CapturePresentationRouting.Origin = isVisible ? .floatingWindow : .dynamicIsland
            hideThenOpen { SnippetLibraryService.shared.show(origin: origin) }
        case .watch:
            let fromFloatingHUD = isVisible
            let origin: CapturePresentationRouting.Origin = fromFloatingHUD ? .floatingWindow : .dynamicIsland
            if ScreenWatcherSupport.destination(origin: origin) == .dynamicIsland {
                hideThenOpen(after: 0.1) { NotchService.shared.open(.watch) }
            } else if fromFloatingHUD {
                hide()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    ScreenCaptureService.shared.captureForWatcher(fromShortcut: false, origin: .external)
                }
            } else {
                NotchService.shared.perform {
                    ScreenCaptureService.shared.captureForWatcher(fromShortcut: false, origin: .floatingWindow)
                }
            }
        case .recentCaptures:
            // A click on the floating Hub tile stays floating in Automatic;
            // the Island tile stays in the Island. Explicit preference wins.
            RecentCaptureService.shared.showHistoryWindow(
                origin: isVisible ? .floatingWindow : .dynamicIsland)
        case .windowLayout, .media, .urlCleaner, .appManager, .cleaner,
             .killProcess, .wallpaper, .videoDownloader, .deviceControls, .system, .aiUsage:
            if item == .system {
                SystemNavigationState.shared.reset()
            }
            opensUtilityDirectly = false
            activeUtility = item
        }
    }

    /// The floating Hub leaves the screen before the tool comes up. The island
    /// turns to the tool's page itself, so nothing holds it back.
    private func hideThenOpen(after delay: Double = 0.15, _ open: @escaping () -> Void) {
        let leavesScreen = isVisible
        hide()
        guard leavesScreen else { open(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: open)
    }

    func clampSelection() {
        let count = visibleItems.count
        guard count > 0, let current = selectedIndex else {
            return
        }
        selectedIndex = min(current, count - 1)
    }
}
