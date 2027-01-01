// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Production presentation and consumer methods run against a controlled
/// playback reader. Its last reply deliberately survives stop, so cached music
/// cannot make the assertions pass merely because a test double cleared it.
enum NotchMusicVisibilityTests {
    enum ReviewDefaults { static var current: UserDefaults! }
    final class NotchMusicService {
        static var shared = NotchMusicService()
        struct Track { var appPID: Int32? = nil; var appBundleIdentifier: String? = nil }
        struct Playback { var isPlaying: Bool; var commandContext: NotchPlaybackContext? = nil; var track = Track() }
        var playback: Playback?
        var sources: [NotchPlaybackSource] = []
        var running = false
        func start() { running = true }
        func stop() { running = false }
    }
    enum PowerSampler { static var hasInternalBattery = true }
    final class CameraPreviewService {
        static let shared = CameraPreviewService()
        func hideEmbedded() {}
    }
    enum NotchContentTransition { case none, dismiss }
    struct Host { func containsHover(_ point: CGPoint) -> Bool { false }; func holdCollapsingContent() {} }
    struct Panel {
        var acceptsKeyFocus = false
        var level = 0
        func resignKey() {}
    }
    enum NotchPanel { static let normalLevel = 0 }
    enum NSEvent { static let mouseLocation = CGPoint.zero }
    final class LatticeHubService {
        static let shared = LatticeHubService()
        var hubIslandPage = 0
    }

    class State {
        var measuredActivities: [NotchCompactActivity]?
        var islandConfirmationDepth = 0
        var activitySelection = NotchActivitySelection()
        var timerCompanions: [NotchCompactActivity] = []
        func compactCompanions(of primary: NotchCompactActivity) -> [NotchCompactActivity] {
            primary == .timer ? timerCompanions : []
        }
        var hiddenInFullscreen = false
        var running = true
        var suspended = false
        var expanded = false
        var showingSections = false
        var lastVisitedSections = false
        var showingCommandBar = false
        var commandBarClosings = 0
        var commandBarSurfaceSize = CGSize(width: 616, height: 132)
        func commandBarDidClose() { commandBarClosings += 1 }
        var selected: NotchModule = .hub
        var modules: [NotchModule] = []
        var captureSelectionInProgress = false
        var captureClose: (() -> Void)?
        var captureClosesOnCollapse = false
        var notice: NotchNotice?
        var noticeExpanded = false
        var noticeWork: DispatchWorkItem?
        var dragPlaceholder = false
        var hasTimerActivity = false
        var hasWatchActivity = false
        var hasDownloadActivity = false
        var downloadName: String?
        var hasAgentActivity = false
        var hasKeepAwakeActivity = false
        var awaitsTrackNotice = false
        var timerStripWing: CGFloat = 44
        func timerStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat { timerStripWing }
        var agentStripWing: CGFloat = 58
        func agentStripWing(in geometry: NotchGeometry) -> CGFloat { agentStripWing }
        var watchStripWing: CGFloat = 60
        func watchStripWing(in geometry: NotchGeometry) -> CGFloat { watchStripWing }
        var calendarStripWing: CGFloat = 120
        func calendarStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat { calendarStripWing }
        var keepAwakeStripWing: CGFloat = 44
        func keepAwakeStripWing(in geometry: NotchGeometry) -> CGFloat { keepAwakeStripWing }
        var heldDrag = false
        var pinned = false
        var clipboardPinnedOnly = false
        var openedByHover = false
        var sectionQuery = ""
        var highlightedSection: NotchModule?
        var sectionRow = 0
        var hoverState = NotchHoverState()
        var hoverEmphasized = false
        var hoverLean: CGFloat = 0
        var hoverDrop: CGFloat = 0
        func prepareCollapseHover(wasOpen: Bool) {
            hoverEmphasized = false
            hoverLean = 0
            hoverDrop = 0
        }
        func scheduleHoverRecheckAfterCollapse(wasOpen: Bool) {}
        var hoverWork: DispatchWorkItem?
        var windowHost: Host?
        var panel: Panel? = Panel()
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                     safeAreaTop: 32, cameraWidth: 180, compactSideRoom: 100)
        var expandedSize: CGSize { geometry.expanded }
        var capsuleSurfaceSize: CGSize? { nil }
        var namedMusicWings: NotchNoticeWings?
        var watchStripWings: NotchNoticeWings?
        var calendarStripWings: NotchNoticeWings?
        var persistentMicMuteExtraWidth: CGFloat = 0
        var persistentMicMuteSlot: CGFloat = 0
        var persistentMicMuteShift: CGFloat = 0
        var persistentMicMuteSymmetric = false
        var showsPersistentMicMuteIndicator = false
        var wantsPersistentMicMuteIndicator = false
        var musicStripHeldSong: NotchPlaybackContext?
        var showsCopies = false
        func syncMenuSpaceMonitoring() {}
        func refreshPresentation() {}
        var capsuleRestingSize: CGSize? { nil }
        func removeEventMonitors() {}
        func clearCapture() {
            captureClose = nil
            captureClosesOnCollapse = false
        }
        func mutatePresentation(transitionContent: NotchContentTransition, _ change: () -> Void) { change() }
    }

    static func run(_ suite: TestSuite) {
        let domain = "io.github.sam32j.lattice.tests.notch-music-visibility"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        ReviewDefaults.current = defaults
        defer {
            ReviewDefaults.current = nil
            NotchMusicService.shared = NotchMusicService()
            defaults.removePersistentDomain(forName: domain)
        }
        for (key, value) in Defaults.registeredDefaults where key.hasPrefix("notch") { defaults.set(value, forKey: key) }
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(false, forKey: DefaultsKey.notchTrackChange)
        let service = Service()
        let reader = NotchMusicService.shared
        service.modules = NotchSupport.modules(in: defaults)

        let persistentCapture = Service()
        var persistentCloseCount = 0
        persistentCapture.expanded = true
        persistentCapture.captureClose = { persistentCloseCount += 1 }
        persistentCapture.captureClosesOnCollapse = true
        persistentCapture.collapse()
        persistentCapture.collapse()
        suite.expect(persistentCloseCount == 1 && persistentCapture.captureClose == nil
                     && !persistentCapture.captureClosesOnCollapse,
                     "collapsing a persistent capture closes and detaches it exactly once")

        let timedCapture = Service()
        var timedCloseCount = 0
        timedCapture.expanded = true
        timedCapture.captureClose = { timedCloseCount += 1 }
        timedCapture.collapse()
        suite.expect(timedCloseCount == 0 && timedCapture.captureClose != nil,
                     "collapsing a timed capture leaves its timer-owned close path intact")

        // The clipboard's pinned filter sits in the header now, which shows
        // it only under the pointer; like the page that kept it, it lasts one opening.
        let clipboard = Service()
        clipboard.expanded = true
        clipboard.selected = .clipboard
        clipboard.clipboardPinnedOnly = true
        clipboard.collapse()
        suite.expect(!clipboard.clipboardPinnedOnly, "closing the island turns the clipboard's pinned filter off")

        for physical in [true, false] {
            service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                            safeAreaTop: physical ? 32 : 0, cameraWidth: physical ? 180 : 0,
                                            menuBarHeight: 32, compactSideRoom: 100)
            let closed = service.geometry.restingSize(showsContent: false)
            defaults.set(NotchIdleContent.music.rawValue, forKey: DefaultsKey.notchIdleContent)
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            reader.playback = .init(isPlaying: true)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == .music && service.surfaceSize.width > closed.width,
                   "enabled playback first appears beside both physical and simulated cameras")

            service.hiddenInFullscreen = true
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.surfaceSize == closed,
                         "fullscreen keeps a black cutout and stops the automatic playback reader")
            service.showsCopies = true
            service.syncVisibleConsumers()
            suite.expect(reader.running, "copies on other displays keep the song while the island rests in fullscreen")
            service.showsCopies = false
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "without copies fullscreen stops the reader again")
            service.expanded = true
            service.selected = .music
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.surfaceSize == service.expandedSize,
                         "manually opening Music in fullscreen starts its reader")
            service.collapse()
            suite.expect(!reader.running && service.surfaceSize == closed,
                         "closing Music in fullscreen stops its reader and restores the black cutout")
            service.hiddenInFullscreen = false
            service.syncVisibleConsumers()
            suite.expect(reader.running, "leaving fullscreen restarts the playback reader when music is enabled")

            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.compactActivity == nil && service.idleContent == .none
                   && service.surfaceSize == closed,
                   "turning off show playing music retracts already visible music and stops its reader with cached playback still present")
            let reopened = Service()
            reopened.modules = service.modules
            reopened.geometry = service.geometry
            reopened.syncVisibleConsumers()
            suite.expect(!reader.running && reopened.compactActivity == nil && reopened.surfaceSize == closed,
                   "a fresh island honors disabled music presentation while playback metadata is still available")
            defaults.set(true, forKey: DefaultsKey.notchTrackChange)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == nil && service.surfaceSize == closed,
                   "announcing new songs keeps the reader on with automatic music disabled, without a music strip")
            defaults.set(false, forKey: DefaultsKey.notchTrackChange)
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "turning new song notices off stops that reader again")
            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.selected = .music
            service.expanded = true
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.surfaceSize == service.expandedSize,
                   "Nothing still starts the music reader when its explicit controls open")
            for playing in [true, false, true] {
                reader.playback = .init(isPlaying: playing)
                service.syncVisibleConsumers()
                suite.expect(reader.running && service.compactActivity == nil,
                       "playback updates keep manually opened controls usable without enabling automatic music")
            }
            service.collapse()
            suite.expect(!reader.running && !service.expanded && service.surfaceSize == closed,
                   "closing manually opened controls stops the reader and never leaves a music strip behind")

            defaults.set(NotchIdleContent.music.rawValue, forKey: DefaultsKey.notchIdleContent)
            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.idleContent == .none && service.compactActivity == nil
                   && service.surfaceSize == closed,
                   "disabled automatic music stops the reader even when resting content is Music")
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            for playing in [true, false, true] {
                reader.playback = .init(isPlaying: playing)
                service.syncVisibleConsumers()
                suite.expect(reader.running && (service.compactActivity == .music) == playing
                       && (service.surfaceSize == closed) == !playing,
                       "re-enabling music detects resume while paused playback occupies no wings")
            }
            service.awaitsTrackNotice = true
            suite.expect(service.compactActivity == nil && service.idleContent == .none && service.surfaceSize == closed,
                   "a new song waiting for its notice leaves the closed island at rest, cover included")
            service.awaitsTrackNotice = false
            suite.expect(service.compactActivity == .music, "once released, the playing song takes the strip")
            defaults.set(true, forKey: DefaultsKey.notchOpenOnHover)
            defaults.set(true, forKey: DefaultsKey.notchHideUntilHover)
            service.syncVisibleConsumers()
            // Hidden while idle, it shows the song's strip, and paused it
            // keeps reading so the next song can bring it into view.
            suite.expect(reader.running && service.compactActivity == .music && !service.hiddenUntilHover,
                   "an island hidden while idle reads the song and shows its strip")
            reader.playback = .init(isPlaying: false)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == nil && service.hiddenUntilHover,
                   "paused and out of sight, a hidden island keeps reading for the next song")
            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "turning music's own live activity off stops the hidden island's music reader")
            // The new song's notice is an indicator with a switch of its own.
            let announces = defaults.object(forKey: DefaultsKey.notchTrackChange)
            defaults.set(true, forKey: DefaultsKey.notchTrackChange)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.hiddenUntilHover,
                   "set to announce new songs, a hidden island keeps reading for them without showing activity")
            defaults.set(announces, forKey: DefaultsKey.notchTrackChange)
            service.syncVisibleConsumers()
            reader.playback = .init(isPlaying: true)
            service.selected = .music
            service.expanded = true
            service.syncVisibleConsumers()
            suite.expect(reader.running, "revealing hidden music controls starts their reader on demand")
            service.collapse()
            suite.expect(!reader.running && service.hiddenUntilHover,
                   "closing hidden music controls releases their reader again")
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            defaults.set(false, forKey: DefaultsKey.notchHideUntilHover)
            defaults.set(false, forKey: DefaultsKey.notchOpenOnHover)
            service.syncVisibleConsumers()
            suite.expect(reader.running, "returning to a visible mode resumes the resting music reader")
            defaults.set(NotchIdleContent.battery.rawValue, forKey: DefaultsKey.notchIdleContent)
            defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(!reader.running && service.idleContent == .battery && service.compactActivity == nil
                   && service.surfaceSize == service.geometry.restingSize(showsContent: true),
                   "hiding music preserves the chosen battery indicator during active playback")
            PowerSampler.hasInternalBattery = false
            service.syncVisibleConsumers()
            suite.expect(service.idleContent == .none && service.compactActivity == nil && service.surfaceSize == closed,
                   "a Mac without a battery rests empty instead of showing a battery without its charge")
            defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
            service.syncVisibleConsumers()
            suite.expect(reader.running && service.compactActivity == .music,
                   "a saved battery choice keeps showing playing music on a Mac without a battery")
            PowerSampler.hasInternalBattery = true
        }

        defaults.set(false, forKey: DefaultsKey.notchShowPlayingMusic)
        service.selected = .music
        service.expanded = true
        for surface in ["sections", "unrelated", "hiddenModule", "hub"] {
            service.showingSections = surface == "sections"
            service.selected = surface == "unrelated" ? .files : surface == "hub" ? .hub : .music
            defaults.set(surface == "hiddenModule" ? "music" : "", forKey: DefaultsKey.notchHiddenModules)
            service.modules = NotchSupport.modules(in: defaults)
            service.syncVisibleConsumers()
            suite.expect(!reader.running, "\(surface) cannot retain an invisible on-demand music reader")
        }
        defaults.set("", forKey: DefaultsKey.notchHiddenModules)
        service.modules = NotchSupport.modules(in: defaults)
        service.collapse()
        reader.playback = nil
        service.hasTimerActivity = true
        service.hasDownloadActivity = true
        suite.expect(service.compactActivity == .timer, "Nothing for resting music preserves a running timer")
        service.timerCompanions = [.downloads]
        service.activitySelection.select(.timer, available: service.compactActivities)
        suite.expect(service.compactCompanion == nil,
                     "the production Timer selection does not borrow the active download wing")
        service.activitySelection.pair(.downloads, with: .timer)
        suite.expect(service.compactCompanion == .downloads,
                     "the production strip shows only the explicitly selected companion")
        service.activitySelection.select(.timer, available: service.compactActivities)
        suite.expect(service.compactCompanion == nil,
                     "choosing Timer again removes the explicit pair in the production strip")
        service.activitySelection = NotchActivitySelection()
        service.hasTimerActivity = false
        suite.expect(service.compactActivity == .downloads, "Nothing for resting music preserves active downloads")
        let notice = NotchNotice(event: .accessory, title: "Wireless Headphones", detail: "Connected", symbol: "headphones")
        service.notice = notice
        suite.expect(service.surfaceSize == service.geometry.noticeSize(wings: notice.wings(in: service.geometry))
               && service.surfaceSize.width > service.geometry.notice.width
               && service.surfaceShift == service.geometry.noticeShift(notice.wings(in: service.geometry))
               && service.surfaceShift < 0,
               "a device notice widens the actual presentation toward its longer name")
        let noticeSize = service.surfaceSize
        service.hoverEmphasized = true
        suite.expect(service.surfaceSize == NotchHoverEmphasis.size(
                         from: noticeSize, geometry: service.geometry,
                         reach: abs(service.geometry.noticeShift(notice.wings(in: service.geometry))),
                         lean: service.hoverLean, drop: service.hoverDrop),
                     "a hovered indicator grows from its own size, as the activity it covers does, not from the bare island")
        service.hoverEmphasized = false
        service.notice = nil
        suite.expect(service.surfaceShift == 0, "the island returns to the camera's centre once the notice ends")
        suite.expect(service.surfaceSize == service.compactActivityGeometry.compactActivitySize,
               "dismissing a device notice restores the underlying activity's width")
        service.hasKeepAwakeActivity = true
        suite.expect(service.compactActivity == .downloads, "a download outranks a running Stay Awake session")
        service.hasDownloadActivity = false
        suite.expect(service.compactActivity == .keepAwake
                     && service.compactActivityGeometry == service.geometry.compactTimerGeometry(
                        showsDownloads: false, wing: service.keepAwakeStripWing)
                     && service.surfaceSize == service.compactActivityGeometry.compactActivitySize,
                     "a running Stay Awake session takes the timer's wings in the closed island")
        service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                         cameraWidth: 180, menuBarHeight: 32, compactSideRoom: 100)
        service.calendarStripWing = 66
        suite.expect(service.compactGeometry(for: .calendar, companion: .music).compactActivityWingWidth == 66
                     && service.compactGeometry(for: .calendar).compactActivityWingWidth == 72,
                     "an event beside music takes the wings its pair needs, and alone keeps room for its title")

        // The music strip naming its song reaches further on its cover's side
        // only, and the camera keeps the gap between its sides.
        let naming = Service()
        naming.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                        cameraWidth: 180, menuBarHeight: 32, compactSideRoom: 100)
        naming.modules = NotchSupport.modules(in: defaults)
        defaults.set(NotchIdleContent.music.rawValue, forKey: DefaultsKey.notchIdleContent)
        defaults.set(true, forKey: DefaultsKey.notchShowPlayingMusic)
        reader.playback = .init(isPlaying: true)
        let plainStrip = naming.surfaceSize
        let musicWing = naming.compactActivityGeometry.compactActivityWingWidth
        suite.expect(naming.compactActivity == .music && musicWing > 0 && naming.surfaceShift == 0,
                     "precondition: the music strip rests beside the camera with even wings")
        naming.namedMusicWings = NotchNoticeWings(leading: musicWing + 120, trailing: musicWing)
        suite.expect(naming.surfaceSize == CGSize(width: plainStrip.width + 120, height: plainStrip.height)
                     && naming.surfaceShift == -60,
                     "a strip naming its song grows only toward its cover, and its centre moves half as far")
        naming.hoverEmphasized = true
        suite.expect(naming.surfaceSize == NotchHoverEmphasis.size(
                        from: CGSize(width: plainStrip.width + 120, height: plainStrip.height), geometry: naming.geometry,
                        reach: 60)
                     && naming.surfaceShift == -60,
                     "the hover emphasis grows around the named strip without moving its centre")
        // Four points short of the menus on the named side, the pulse grows by those four.
        let room = naming.geometry.compactSideRoom!
        naming.namedMusicWings = NotchNoticeWings(leading: room - 4, trailing: musicWing)
        suite.expect(naming.surfaceSize.width == plainStrip.width + (room - 4 - musicWing) + 8,
                     "its pulse stops at the menus on the named side, the side with the least room")
        naming.namedMusicWings = NotchNoticeWings(leading: musicWing + 120, trailing: musicWing)
        naming.notice = notice
        suite.expect(naming.surfaceShift == naming.geometry.noticeShift(notice.wings(in: naming.geometry)),
                     "a notice over the strip keeps its own sides")
        // A short notice grows the activity's sides alike, so the island's
        // centre stays put as it comes and goes, and neither side draws in.
        suite.expect(naming.activityWings == NotchNoticeWings(leading: musicWing, trailing: musicWing),
                     "a song's name, which follows the pointer, is not part of the strip a notice covers")
        var copied = NotchNotice(event: .clipboard, title: "", detail: "Copied", symbol: "doc.on.clipboard")
        let alone = copied.preferredWings
        suite.expect(alone.trailing > alone.leading, "precondition: a copy alone reaches further toward its word")
        naming.namedMusicWings = nil
        naming.notice = nil
        naming.persistentMicMuteExtraWidth = 24
        naming.persistentMicMuteShift = 12
        for activity in [nil, NotchNoticeWings(leading: 38, trailing: 60), NotchNoticeWings(leading: 72, trailing: 46)] {
            naming.watchStripWings = activity
            let strip = naming.surfaceSize, shift = naming.surfaceShift
            copied.coveredWings = naming.activityWings
            naming.notice = copied
            suite.expect(naming.surfaceShift == shift && naming.surfaceSize.width >= strip.width,
                         "a copy over an activity keeps the island's centre and never narrows it")
            let wings = copied.preferredWings
            suite.expect(wings.leading >= alone.leading && wings.trailing >= alone.trailing
                         && (naming.surfaceSize.width == strip.width || wings.leading == alone.leading
                             || wings.trailing == alone.trailing),
                         "a copy over an activity fits its word and grows no further than it needs")
            naming.notice = nil
        }
        naming.watchStripWings = nil
        naming.persistentMicMuteExtraWidth = 0
        naming.persistentMicMuteShift = 0
        for kept in [notice, NotchNotice(event: .download, title: "Completed", detail: "Archive.zip", symbol: "arrow.down"),
                     NotchNotice(event: .volume, title: "Volume", detail: "50%", symbol: "speaker.wave.2", level: 0.5)] {
            var covering = kept
            covering.coveredWings = NotchNoticeWings(leading: 90, trailing: 50)
            suite.expect(covering.preferredWings == kept.preferredWings,
                         "names, messages and levels keep the sides their content asks for")
        }
        naming.expanded = true
        suite.expect(naming.surfaceShift == 0, "the open island stays on the camera's centre")
        naming.expanded = false
        naming.hoverEmphasized = false
        naming.namedMusicWings = nil
        suite.expect(naming.surfaceSize == plainStrip && naming.surfaceShift == 0,
                     "taking the name back restores the even strip on the camera's centre")
        // A song paused from the strip's button stays while the pointer does.
        let pausedSong = NotchPlaybackContext(pid: 42, revision: UUID())
        reader.playback = .init(isPlaying: false, commandContext: pausedSong)
        suite.expect(naming.compactActivity == nil, "a paused song leaves the closed island as before")
        naming.musicStripHeldSong = pausedSong
        suite.expect(naming.compactActivity == .music && naming.surfaceSize == plainStrip,
                     "a song paused from the strip's button keeps its strip for the button to play it again")
        reader.playback = .init(isPlaying: false, track: .init(appPID: 42))
        suite.expect(naming.compactActivity == .music,
                     "a reading from the held song's player without its name keeps the strip")
        reader.playback = .init(isPlaying: false, commandContext: NotchPlaybackContext(pid: 43, revision: UUID()))
        suite.expect(naming.compactActivity == nil,
                     "another player's paused song, taking over as the held one's player quits, is not held")
        reader.playback = .init(isPlaying: false, track: .init(appPID: 43))
        suite.expect(naming.compactActivity == nil, "nor is a reading without a name from another player")
        reader.playback = nil
        suite.expect(naming.compactActivity == nil, "a player that quits takes its held song with it")
        naming.musicStripHeldSong = nil
        reader.playback = nil

        let resting = Service()
        resting.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                         cameraWidth: 180, menuBarHeight: 32, compactSideRoom: 100)
        defaults.set(NotchIdleContent.none.rawValue, forKey: DefaultsKey.notchIdleContent)
        let bare = resting.geometry.restingSize(showsContent: false)
        suite.expect(resting.surfaceSize == bare, "the bare island keeps to the camera")
        resting.hasTimerActivity = true
        suite.expect(resting.surfaceSize == resting.compactActivityGeometry.compactActivitySize,
                     "an activity takes the available strip space")
        resting.hasTimerActivity = false
        resting.geometry.compactSideRoom = 20
        suite.expect(resting.surfaceSize == resting.geometry.restingSize(showsContent: false),
                     "menus that leave no wings keep the strip bare")

        // The Command Bar inside the island takes its own size and closes with it.
        let bar = Service()
        bar.expanded = true
        bar.showingCommandBar = true
        suite.expect(bar.surfaceSize == bar.commandBarSurfaceSize, "the open island fits the Command Bar inside it")
        bar.collapse()
        suite.expect(!bar.showingCommandBar && !bar.expanded && bar.commandBarClosings == 1,
                     "closing the island closes the Command Bar inside it once")
        bar.collapse()
        suite.expect(bar.commandBarClosings == 1, "closing an island without the bar leaves the bar alone")
        bar.expanded = true
        bar.showingCommandBar = true
        bar.selected = .camera
        bar.modules = [.camera]
        bar.syncVisibleConsumers()
        suite.expect(!reader.running, "the bar covering a page keeps that page's readers stopped")
    }
}
