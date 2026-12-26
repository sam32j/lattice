// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Production Space selection and visibility transitions, with no desktop changes.
enum NotchFullscreenTests {
    enum UserDefaults {
        static let standard = Preferences()
        final class Preferences {
            var enabled = false
            var preciseVolume = false
            func bool(forKey key: String) -> Bool {
                switch key {
                case DefaultsKey.notchShowActivityInFullscreen: return !enabled
                case DefaultsKey.preciseVolumeRollerEnabled: return preciseVolume
                default: return false
                }
            }
        }
    }
    enum AppFeature {
        static let mixer = Feature()
        static let brightness = Feature()
        struct Feature { let isAvailable = true }
    }
    final class BrightnessService {
        static let shared = BrightnessService()
        var syncs = 0
        func syncWithPreferences() { syncs += 1 }
    }
    enum NotchSupport {
        enum Event { case volume }
        static var routesVolume = true
        static func routes(_ event: Event) -> Bool { routesVolume }
    }
    enum SessionActivity {
        static let shared = Session()
        struct Session { let isActive = true }
    }
    static func AXIsProcessTrusted() -> Bool { true }
    enum NotchService { static var shared = Service() }
    class VolumeState {
        var running = false
        var nativeOutputKeysHeld: [Int32: NativeVolumeKeyPress] = [:]
        var drainingNativeKeys = false
        var nativeDrainWork: DispatchWorkItem?
        func scheduleNativeDrainExpiry(_ work: DispatchWorkItem) {}
        func start() { running = true }
        func stop() { running = false }
    }
    enum NSScreen { static var screensHaveSeparateSpaces = true }
    enum SpaceWindowBridge {
        static var value: Topology?
        static var reads = 0
        static func topology() -> Topology? { reads += 1; return value }
    }
    enum NotchAppFullscreen {
        static var covered: Set<CGDirectDisplayID> = []
        static var looks = 0, answers: [(Bool) -> Void] = []
        static func coveredDisplays() -> Set<CGDirectDisplayID> { looks += 1; return covered }
        static func mayCoverDisplay(_ answer: @escaping (Bool) -> Void) { answers.append(answer) }
    }
    class State {
        var running = true, suspended = false, hiddenInFullscreen = false
        var pendingFullscreenTransition: Bool?
        var expanded = false
        var coverageSnapshot: Set<CGDirectDisplayID>?
        var dismissalRestarts = 0
        func restartNoticeDismissalIfHeld() { dismissalRestarts += 1 }
        var appFullscreenDisplays: Set<CGDirectDisplayID> = []
        var followsFileDrag = false
        var appFullscreenRequest: UUID?
        var appFullscreenTimer: Bool? = true
        var hoverEmphasized = false
        var hoverLean: CGFloat = 0
        var hoverDrop: CGFloat = 0
        var panel: Bool? = true
        var windowHost: Host? = Host()
        struct Host { var isConcealedForMissionControl = false; func holdDepartingContent() {} }
        var screenUpdate: (() -> Void)?
        var heldDrag = true, dragPlaceholder = true, noticeExpanded = true
        var hoverWork: DispatchWorkItem?, noticeWork: DispatchWorkItem?
        var notice: Bool? = true
        var collapses = 0, cancellations = 0, screenUpdates = 0, consumerSyncs = 0, refreshes = 0, departures = 0
        func endDeparture() { departures += 1 }
        func collapse() { collapses += 1 }
        func updateScreen() { screenUpdates += 1; screenUpdate?() }
        func syncVisibleConsumers() { consumerSyncs += 1 }
        func refreshPresentation(animated: Bool, fullscreen: Bool? = nil) { refreshes += 1 }
        func updateFullscreenDisplays() {}
        func syncMirrors() {}
    }

    static func run(_ suite: TestSuite) {
        defer {
            UserDefaults.standard.enabled = false
            UserDefaults.standard.preciseVolume = false
            NSScreen.screensHaveSeparateSpaces = true
            SpaceWindowBridge.value = nil
            NotchAppFullscreen.covered = []
            NotchService.shared = Service()
            PreciseVolumeRollerService.shared.stop()
        }
        let topology = Topology(displays: [
            .init(displayID: 1, spaces: [10, 11], fullscreenSpaces: [11], currentSpace: 10),
            .init(displayID: 2, spaces: [20, 21], fullscreenSpaces: [21], currentSpace: 21)
        ])
        suite.expect(!topology.isFullscreen(on: 1, separateSpaces: true)
                     && topology.isFullscreen(on: 2, separateSpaces: true),
                     "fullscreen on another monitor does not hide the island's desktop")
        suite.expect(topology.isFullscreen(on: 1, separateSpaces: false),
                     "a shared fullscreen Space applies to all monitors")
        suite.expect(!topology.isFullscreen(on: 99, separateSpaces: true),
                     "an unknown monitor is not mistaken for another monitor's fullscreen Space")
        let unknown = Topology(displays: [
            .init(displayID: nil, spaces: [10, 11], fullscreenSpaces: [11], currentSpace: 11)
        ])
        suite.expect(unknown.isFullscreen(on: 1, separateSpaces: false)
                     && !unknown.isFullscreen(on: 1, separateSpaces: true),
                     "a shared Space can omit its display UUID")

        let service = Service()
        SpaceWindowBridge.value = topology
        SpaceWindowBridge.reads = 0
        service.updateFullscreenVisibility(displayID: 2)
        suite.expect(!service.hiddenInFullscreen && SpaceWindowBridge.reads == 0,
                     "the opt-in preference avoids Space queries while disabled")
        UserDefaults.standard.enabled = true
        service.hoverEmphasized = true
        service.hoverWork = DispatchWorkItem {}
        service.noticeWork = DispatchWorkItem {}
        let hover = service.hoverWork!, notice = service.noticeWork!
        let brightnessSyncs = BrightnessService.shared.syncs
        service.updateFullscreenVisibility(displayID: 2)
        suite.expect(service.hiddenInFullscreen && service.collapses == 1 && service.cancellations == 0
                     && !service.heldDrag && !service.dragPlaceholder
                     && !service.hoverEmphasized && hover.isCancelled && service.departures == 1,
                     "entering fullscreen clears hover emphasis, pending reveals, departing notices and drags")
        suite.expect(service.notice == nil && notice.isCancelled,
                     "entering fullscreen dismisses an active indicator so it transits directly to hidden")
        suite.expect(BrightnessService.shared.syncs == brightnessSyncs + 1,
                     "entering fullscreen re-syncs brightness key routing")
        service.updateFullscreenVisibility(displayID: 2)
        suite.expect(service.collapses == 1 && BrightnessService.shared.syncs == brightnessSyncs + 1,
                     "unchanged fullscreen state does not repeat dismissal or key routing")
        service.updateFullscreenVisibility(displayID: 1)
        suite.expect(!service.hiddenInFullscreen && !service.hoverEmphasized
                     && BrightnessService.shared.syncs == brightnessSyncs + 2,
                     "returning to a desktop restores eligibility without retaining the old hover emphasis")
        service.updateFullscreenVisibility(displayID: 2)
        UserDefaults.standard.enabled = false
        service.updateFullscreenVisibility(displayID: 2)
        suite.expect(!service.hiddenInFullscreen, "disabling the option restores eligibility in fullscreen")
        UserDefaults.standard.enabled = true
        SpaceWindowBridge.value = nil
        service.updateFullscreenVisibility(displayID: 2)
        suite.expect(!service.hiddenInFullscreen, "unavailable Space queries leave the island reachable")
        service.fullscreenEnvironmentDidChange()
        suite.expect(service.screenUpdates == 1 && service.consumerSyncs == 0 && service.refreshes == 0,
                     "an unchanged fullscreen state leaves consumers and a transition on screen alone")
        service.screenUpdate = { [weak service] in service?.hiddenInFullscreen = true }
        service.fullscreenEnvironmentDidChange()
        suite.expect(service.screenUpdates == 2 && service.consumerSyncs == 1 && service.refreshes == 1,
                     "a fullscreen change reevaluates the display, consumers and presentation together")
        service.screenUpdate = nil
        service.suspended = true
        service.fullscreenEnvironmentDidChange()
        suite.expect(service.screenUpdates == 2, "Space changes cannot reveal a locked or sleeping session")
        UserDefaults.standard.enabled = false
        let idle = Service()
        idle.fullscreenEnvironmentDidChange()
        suite.expect(idle.screenUpdates == 0 && idle.consumerSyncs == 0 && idle.refreshes == 0,
                     "with the option off, app and Space changes do no fullscreen work")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.notchShowActivityInFullscreen] as? Bool == false
                     && SettingsBackupSupport.exportKeys().contains(DefaultsKey.notchShowActivityInFullscreen)
                     && !SettingsBackupSupport.exportKeys().contains(DefaultsKey.notchHideInFullscreen),
                     "live activity in fullscreen is opt-in and included in settings backup")
        let migrationSuite = "io.github.sam32j.lattice.tests.fullscreen-activity"
        if let defaults = Foundation.UserDefaults(suiteName: migrationSuite) {
            defer { defaults.removePersistentDomain(forName: migrationSuite) }
            for (hid, shows) in [(true, false), (false, true)] {
                defaults.removePersistentDomain(forName: migrationSuite)
                defaults.set(hid, forKey: DefaultsKey.notchHideInFullscreen)
                Defaults.migrateFullscreenActivityVisibility(in: defaults)
                suite.expect(defaults.object(forKey: DefaultsKey.notchShowActivityInFullscreen) as? Bool == shows
                             && defaults.object(forKey: DefaultsKey.notchHideInFullscreen) == nil,
                             "a choice made with the old hide switch keeps its meaning (hid: \(hid))")
            }
            defaults.removePersistentDomain(forName: migrationSuite)
            Defaults.migrateFullscreenActivityVisibility(in: defaults)
            suite.expect(defaults.object(forKey: DefaultsKey.notchShowActivityInFullscreen) == nil,
                         "an untouched setup takes the new default of hiding live activity in fullscreen")
        }
        appFullscreenChecks(topology, suite)
        appFullscreenWindowChecks(suite)
        volumeDrainChecks(suite)
        volumeLifecycleChecks(topology, suite)
    }

    private static func appFullscreenChecks(_ topology: Topology, _ suite: TestSuite) {
        UserDefaults.standard.enabled = true
        SpaceWindowBridge.value = topology
        let service = Service()
        NotchAppFullscreen.covered = [1]
        service.updateFullscreenVisibility(displayID: 1)
        suite.expect(service.hiddenInFullscreen && service.collapses == 1,
                     "a game's own full screen on a desktop Space hides the island like a full-screen Space")
        NotchAppFullscreen.covered = []
        service.updateFullscreenVisibility(displayID: 1)
        suite.expect(!service.hiddenInFullscreen, "leaving a game's own full screen brings the island back")
        NotchAppFullscreen.covered = [2]
        service.updateFullscreenVisibility(displayID: 1)
        suite.expect(!service.hiddenInFullscreen,
                     "a game in full screen on another display leaves the island's display alone")
        UserDefaults.standard.enabled = false
        NotchAppFullscreen.covered = [1]
        service.updateFullscreenVisibility(displayID: 1)
        suite.expect(!service.hiddenInFullscreen, "a game's own full screen keeps the island while the option is off")
        NotchAppFullscreen.covered = []
    }

    /// Window lists recorded from GLFW full screen (Minecraft) and ordinary
    /// desktop windows on a 14-inch notched display.
    private static func appFullscreenWindowChecks(_ suite: TestSuite) {
        typealias Real = LatticeTests.NotchAppFullscreen
        let built = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let external = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let displays: [CGDirectDisplayID: CGRect] = [1: built, 2: external]
        func window(_ bounds: CGRect, pid: pid_t = 42, layer: Int = 25, alpha: Double = 1) -> Real.WindowInfo {
            Real.WindowInfo(ownerPID: pid, layer: layer, alpha: alpha, bounds: bounds)
        }
        func covered(_ windows: [Real.WindowInfo], front: pid_t? = 42) -> Set<CGDirectDisplayID> {
            Real.coveredDisplays(windows: windows, frontmostPID: front, ownPID: 7, displays: displays)
        }
        suite.expect(covered([window(built)]) == [1],
                     "a raised borderless window over the whole display is an app's own full screen")
        // A capture tool's preview overlay is a raised, screen-wide window of
        // the frontmost app, but neither its main window nor hiding the menu bar.
        let shown = NSApplication.PresentationOptions()
        suite.expect(Real.takesOverScreen(presentation: shown, mainWindow: .some(built), display: built),
                     "a covering window that is the app's main window takes the screen")
        suite.expect(!Real.takesOverScreen(presentation: shown, mainWindow: .some(nil), display: built),
                     "an overlay with no main window behind it does not hide the island")
        suite.expect(!Real.takesOverScreen(presentation: shown,
                                           mainWindow: .some(CGRect(x: 200, y: 200, width: 400, height: 300)),
                                           display: built),
                     "an overlay over an ordinary window does not hide the island")
        suite.expect(Real.takesOverScreen(presentation: [.hideMenuBar, .hideDock], mainWindow: .some(nil), display: built),
                     "an app that hides the menu bar and Dock takes the screen")
        suite.expect(Real.takesOverScreen(presentation: shown, mainWindow: nil, display: built),
                     "without Accessibility a covering window still counts")
        suite.expect(covered([window(external)]) == [2], "a game on a second display covers only that display")
        suite.expect(covered([window(CGRect(x: 0.5, y: -0.4, width: 1511.2, height: 982.6))]) == [1],
                     "a point of rounding on an edge still covers the display")
        suite.expect(covered([window(built)], front: 99).isEmpty,
                     "a full-screen game in the background does not hide the island")
        suite.expect(covered([window(built)], front: nil).isEmpty, "no frontmost app hides nothing")
        suite.expect(covered([window(built, pid: 7)], front: 7).isEmpty, "the island's own windows never count")
        suite.expect(covered([window(built, layer: 0)]).isEmpty,
                     "a normal window filling the display under an auto-hidden menu bar keeps the island")
        suite.expect(covered([window(CGRect(x: 0, y: 33, width: 1512, height: 949), layer: 3)]).isEmpty,
                     "a raised window below the menu bar is not full screen")
        suite.expect(covered([window(built, alpha: 0)]).isEmpty, "an invisible overlay is not full screen")
        let dragLevel = Int(CGWindowLevelForKey(.draggingWindow))
        suite.expect(covered([window(built, layer: dragLevel)]).isEmpty, "the picture of a dragged file is not full screen")
        suite.expect(covered([window(built, layer: dragLevel), window(external)]) == [2],
                     "a drag does not hide what is full screen besides it")
        let dragging = Service()
        NotchAppFullscreen.covered = [1]
        dragging.followsFileDrag = true
        suite.expect(dragging.readCoveredDisplays().isEmpty, "nothing new takes the screen while a file is dragged")
        dragging.appFullscreenDisplays = [2]
        suite.expect(dragging.readCoveredDisplays() == [2], "what had the screen before the drag keeps it")
        dragging.followsFileDrag = false
        suite.expect(dragging.readCoveredDisplays() == [1], "the check goes on after the drag")

        let polling = Service()
        SpaceWindowBridge.value = nil
        UserDefaults.standard.enabled = true
        NotchAppFullscreen.looks = 0
        polling.readAppFullscreen()
        polling.readAppFullscreen()
        suite.expect(NotchAppFullscreen.answers.count == 1 && NotchAppFullscreen.looks == 0,
                     "the poll asks once at a time and never holds the main thread for its answer")
        NotchAppFullscreen.answers.removeFirst()(false)
        suite.expect(NotchAppFullscreen.looks == 0 && polling.screenUpdates == 0,
                     "no window over a display needs no closer look")
        polling.readAppFullscreen()
        NotchAppFullscreen.answers.removeFirst()(true)
        suite.expect(polling.appFullscreenDisplays == [1] && polling.screenUpdates == 1,
                     "a window over a display is looked at and reaches the island")
        NotchAppFullscreen.covered = []
        polling.readAppFullscreen()
        NotchAppFullscreen.answers.removeFirst()(false)
        suite.expect(polling.appFullscreenDisplays.isEmpty && polling.screenUpdates == 2,
                     "the island comes back once nothing covers its display")
        polling.readAppFullscreen()
        polling.appFullscreenTimer = nil
        NotchAppFullscreen.covered = [1]
        NotchAppFullscreen.answers.removeFirst()(true)
        suite.expect(polling.appFullscreenDisplays.isEmpty, "an answer after the poll has ended changes nothing")
        polling.appFullscreenTimer = true
        polling.readAppFullscreen()
        polling.fullscreenEnvironmentDidChange()
        NotchAppFullscreen.answers.removeFirst()(false)
        suite.expect(polling.appFullscreenDisplays == [1], "a delayed negative poll cannot undo a newer activation")
        polling.followsFileDrag = true
        polling.readAppFullscreen()
        suite.expect(NotchAppFullscreen.answers.isEmpty, "a file drag is not interrupted by the poll")
        NotchAppFullscreen.covered = []
        suite.expect(!Real.covers(built, .zero), "an empty display frame is never covered")
    }

    private static func volumeDrainChecks(_ suite: TestSuite) {
        let volume = PreciseVolumeRollerService.shared
        NotchSupport.routesVolume = false
        UserDefaults.standard.preciseVolume = false
        volume.syncWithPreferences()
        suite.expect(!volume.running, "idle volume tap stays off when volume features are off")

        volume.nativeOutputKeysHeld[0] = .fine
        volume.syncWithPreferences()
        suite.expect(volume.running && volume.drainingNativeKeys,
                     "turning off volume handling keeps the tap until a modified native key is released")
        let firstDeadline = volume.nativeDrainWork
        volume.syncWithPreferences()
        suite.expect(firstDeadline != nil && firstDeadline === volume.nativeDrainWork,
                     "unrelated preference refreshes cannot postpone a lost release")
        volume.renewNativeKeyDrain()
        suite.expect(firstDeadline?.isCancelled == true && volume.nativeDrainWork?.isCancelled == false,
                     "activity from the held key renews the quiet deadline without leaving the old one active")
        volume.nativeDrainWork?.perform()
        suite.expect(!volume.running && !volume.drainingNativeKeys && volume.nativeOutputKeysHeld.isEmpty,
                     "a keyboard disconnected without an up or a tap timeout cannot keep the tap running")
        volume.nativeOutputKeysHeld[0] = .fine
        volume.syncWithPreferences()
        let releaseDeadline = volume.nativeDrainWork
        volume.nativeOutputKeysHeld.removeAll()
        volume.syncWithPreferences()
        suite.expect(!volume.running && !volume.drainingNativeKeys && releaseDeadline?.isCancelled == true,
                     "the idle volume tap stops after the last modified native key is released")
        NotchSupport.routesVolume = true
    }
    private static func volumeLifecycleChecks(_ topology: Topology, _ suite: TestSuite) {
        // Run the production volume eligibility and fullscreen callbacks with
        // an inert tap. No hardware keys, permissions or desktop Spaces change.
        UserDefaults.standard.enabled = true
        SpaceWindowBridge.value = topology
        for preciseVolume in [false, true] {
            UserDefaults.standard.preciseVolume = preciseVolume
            let service = Service()
            NotchService.shared = service
            let volume = PreciseVolumeRollerService.shared
            var displayID: CGDirectDisplayID = 2
            service.screenUpdate = { [weak service] in service?.updateFullscreenVisibility(displayID: displayID) }
            service.updateScreen()
            volume.syncWithPreferences()
            suite.expect(service.hiddenInFullscreen && service.acceptsIndicators && volume.running,
                         "fullscreen startup keeps the volume tap, so volume indicators still show")
            displayID = 1
            service.fullscreenEnvironmentDidChange()
            suite.expect(!service.hiddenInFullscreen && service.acceptsIndicators && volume.running,
                         "returning to the desktop restores the volume tap without a preference change")
            displayID = 2
            service.fullscreenEnvironmentDidChange()
            suite.expect(service.hiddenInFullscreen && volume.running,
                         "entering fullscreen keeps the volume tap for indicators")
        }
    }
}
