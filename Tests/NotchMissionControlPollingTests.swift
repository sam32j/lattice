// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Runs the production timer and refresh methods with a clock and overview
/// double. It neither opens windows nor queries the window server.
enum NotchMissionControlPollingTests {
    enum ProcessInfo {
        static var processInfo = Clock()
        struct Clock { var systemUptime: TimeInterval = 100 }
    }
    enum NotchFrameProbe {
        static var visible = false
        static var reads = 0
        static func overviewIsVisible(on screen: CGRect) -> Bool { reads += 1; return visible }
    }
    /// Holds what is handed over until the test runs it.
    final class Queue {
        private var held: [() -> Void] = []
        func async(_ work: @escaping () -> Void) { held.append(work) }
        func run() { let work = held; held = []; work.forEach { $0() } }
    }
    enum DispatchQueue { static let main = Queue() }
    class State {
        final class Panel { var isVisible = true }
        static let overviewQueue = Queue()
        var overviewRequested = false
        let panel = Panel()
        var missionControlTimer: Timer?
        var concealedForMissionControl = false
        var overviewWasVisible = false
        var lastMissionControlCheck: TimeInterval = -.infinity
        var lastMissionControlProbe: TimeInterval = -.infinity
        var currentGeometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1440, height: 900),
                                            safeAreaTop: 32, cameraWidth: 210)
        var frameReads = 0
        var desktopReadings = 0
        func sampleMissionControl() { frameReads += 1 }
        var staysInOverview = false
        var mergedInOverview = false
        var missionControlShrank = false
        var missionControlRestorationSize: CGSize?
        var missionControlRestorationGeometry: NotchGeometry?
        var missionControlRestorationUsesGlass = false
        var cameraGeometry: NotchGeometry?
        enum Transition { case none, reveal, depart }
        struct Presentation { let size: CGSize, geometry: NotchGeometry, transition: Transition, joins: Bool }
        var presentations: [Presentation] = []
        func present(size: CGSize, geometry: NotchGeometry, animated: Bool, transitionContent: Transition = .none,
                     usesGlass: Bool = false, steady: Bool, preserveMissionControlRestoration: Bool,
                     joinsSystemIsland: Bool = false) {
            currentGeometry = geometry
            presentations.append(.init(size: size, geometry: geometry, transition: transitionContent, joins: joinsSystemIsland))
        }
        deinit { missionControlTimer?.invalidate() }
    }

    static func run(_ suite: TestSuite) {
        ProcessInfo.processInfo.systemUptime = 100
        NotchFrameProbe.visible = false
        NotchFrameProbe.reads = 0
        let host = Host()
        defer { host.missionControlTimer?.invalidate() }
        host.syncMissionControlMonitoring()
        suite.expect(host.missionControlTimer?.timeInterval == 0.1 && host.frameReads == 0,
                     "resting islands use ten light window-list checks per second and no frame probe")
        let idleTimer = host.missionControlTimer!
        host.syncMissionControlMonitoring()
        suite.expect(host.missionControlTimer === idleTimer, "presentation updates reuse the idle timer")
        let before = NotchFrameProbe.reads
        ProcessInfo.processInfo.systemUptime += 0.1
        host.refreshMissionControlState()
        suite.expect(NotchFrameProbe.reads == before, "incidental idle checks respect the reduced cadence")
        NotchFrameProbe.visible = true
        host.refreshMissionControlState(now: true)
        suite.expect(host.missionControlTimer?.timeInterval == 0.08 && !idleTimer.isValid && host.frameReads == 1,
                     "an immediate reveal check detects overview and replaces the idle timer with the fast timer")
        let activeTimer = host.missionControlTimer!
        ProcessInfo.processInfo.systemUptime += 0.1
        host.refreshMissionControlState()
        suite.expect(host.missionControlTimer === activeTimer && host.frameReads == 1,
                     "an open overview keeps fast detection but throttles expensive frame probes")
        host.concealedForMissionControl = true
        host.panel.isVisible = false
        NotchFrameProbe.visible = false
        ProcessInfo.processInfo.systemUptime += 0.1
        host.refreshMissionControlState()
        suite.expect(host.missionControlTimer === activeTimer && host.frameReads == 2,
                     "a concealed island retains fast restoration after the overview disappears")
        host.concealedForMissionControl = false
        host.panel.isVisible = true
        host.syncMissionControlMonitoring()
        suite.expect(host.missionControlTimer?.timeInterval == 0.1 && !activeTimer.isValid,
                     "a restored island returns to the idle cadence")
        let restoredTimer = host.missionControlTimer!
        host.panel.isVisible = false
        host.syncMissionControlMonitoring()
        suite.expect(host.missionControlTimer == nil && !restoredTimer.isValid,
                     "an ordinary hidden island stops polling completely")
        timerPoll(suite)
        sideIsland(suite)
    }

    /// The timer's look at the window list never waits on the main thread.
    private static func timerPoll(_ suite: TestSuite) {
        let host = Host()
        defer { host.missionControlTimer?.invalidate() }
        host.syncMissionControlMonitoring()
        ProcessInfo.processInfo.systemUptime += 0.2
        NotchFrameProbe.visible = true
        let reads = NotchFrameProbe.reads
        host.pollMissionControlState()
        suite.expect(NotchFrameProbe.reads == reads && !host.overviewWasVisible, "the timer never reads the window list itself")
        host.pollMissionControlState()
        Host.overviewQueue.run()
        suite.expect(NotchFrameProbe.reads == reads + 1 && !host.overviewWasVisible,
                     "one look at a time is under way, and its answer waits for the main thread")
        DispatchQueue.main.run()
        suite.expect(host.overviewWasVisible && host.frameReads == 1 && !host.overviewRequested,
                     "an overview the timer finds is taken in")
        ProcessInfo.processInfo.systemUptime += 0.2
        host.pollMissionControlState()
        Host.overviewQueue.run()
        NotchFrameProbe.visible = false
        ProcessInfo.processInfo.systemUptime += 0.01
        host.refreshMissionControlState(now: true)
        DispatchQueue.main.run()
        suite.expect(!host.overviewWasVisible && !host.overviewRequested, "an older answer never replaces one read at once")
        ProcessInfo.processInfo.systemUptime += 0.2
        NotchFrameProbe.visible = true
        host.pollMissionControlState()
        Host.overviewQueue.run()
        host.panel.isVisible = false
        host.updateMissionControlTimer()
        DispatchQueue.main.run()
        suite.expect(!host.overviewWasVisible && host.missionControlTimer == nil,
                     "an answer for an island gone meanwhile starts nothing")
        NotchFrameProbe.visible = false
    }

    /// In Mission Control a side island goes by the system's island alone.
    private static func sideIsland(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        func geometry(_ system: CGRect?) -> NotchGeometry {
            NotchGeometry(screen: screen, safeAreaTop: 0, cameraWidth: 0, menuBarHeight: 40,
                          silhouette: .capsule, besideSystemIsland: system)
        }
        let entry = geometry(CGRect(x: 690, y: 942, width: 143, height: 34))
        let narrow = geometry(CGRect(x: 699.5, y: 942, width: 113, height: 34))
        let size = CGSize(width: 46, height: 33)
        let host = Host()
        host.currentGeometry = entry
        host.staysInOverview = true
        func request(_ geometry: NotchGeometry, size: CGSize? = size) {
            host.missionControlRestorationSize = size
            host.missionControlRestorationGeometry = geometry
            host.followSystemIslandInOverview()
        }
        request(narrow)
        suite.expect(host.presentations.last?.geometry.besideSystemIsland == narrow.besideSystemIsland
                     && host.presentations.last?.size == size && !host.mergedInOverview,
                     "a side island stays out in Mission Control and moves with the system's island")
        request(narrow, size: CGSize(width: 400, height: 300))
        suite.expect(host.presentations.count == 1, "an island opened meanwhile waits for Mission Control to close")
        request(geometry(nil))
        suite.expect(host.mergedInOverview && host.missionControlShrank && host.presentations.last?.joins == true
                     && host.presentations.last?.size == entry.mergedSize && host.presentations.last?.transition == .depart,
                     "the system's island gone, the side island merges away after it")
        let merged = host.presentations.count
        request(geometry(nil))
        suite.expect(host.presentations.count == merged, "merged away, it stays there")
        request(narrow)
        suite.expect(!host.mergedInOverview && host.presentations.last?.transition == .reveal
                     && host.presentations.last?.size == size && host.presentations.last?.joins == false,
                     "it comes out again as the system's island returns, whether or not Mission Control has closed")
        request(narrow, size: nil)
        suite.expect(host.mergedInOverview && host.presentations.last?.geometry.besideSystemIsland == narrow.besideSystemIsland,
                     "with nothing left to show it merges into the system's island")
    }
}
