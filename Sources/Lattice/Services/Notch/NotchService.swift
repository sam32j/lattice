// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import IOKit.ps
import SwiftUI

extension Notification.Name {
    static let notchMicMuteOwnershipChanged = Notification.Name("NotchMicMuteOwnershipChanged")
}

struct NotchNotice: Equatable {
    let event: NotchEvent
    let title: String
    let detail: String
    let symbol: String
    var accessibilityDetail: String? = nil
    var level: Double? = nil
    var notification: NotchNotificationContent? = nil
    var notificationID: UUID? = nil
    /// The agent an AI notice is about, which tints its mark.
    var agent: AgentProvider? = nil
    /// With the companion on, it takes the symbol's place in the notice and
    /// plays this, so the notice itself is its reaction.
    var mascot: NotchMascotReaction? = nil
    /// A banner that replaces one still on screen keeps at least its wings,
    /// so a burst of messages does not resize the island with each one.
    var minimumWings = NotchNoticeWings.zero
    /// Actual battery percentage (0–100) for `.battery` and `.accessory` notices.
    var batteryPercent: Int? = nil
    /// Whether the Mac battery is plugged in / charging for `.battery` notices.
    var batteryCharging: Bool = false
    /// macOS CoreTypes UTType identifier for rendered `.accessory` product artwork.
    var productTypeID: String? = nil

    enum ClickTarget: Hashable {
        case event(NotchEvent, title: String, detail: String?)
        case notification(UUID)
    }

    /// A new reading can keep the same action. Each mirrored message has its own.
    var clickTarget: ClickTarget {
        if let notificationID { return .notification(notificationID) }
        return .event(event, title: title, detail: level == nil ? detail : nil)
    }

    /// The sides this notice takes beside a camera, as its strip draws them.
    func wings(in geometry: NotchGeometry) -> NotchNoticeWings {
        if event == .track { return NotchMusicNoticeLayout.wings(title: title, artist: detail, geometry: geometry) }
        return geometry.noticeWings(preferredWings)
    }

    /// Each side as wide as what it shows, so neither ends in a band of
    /// empty black: the island reaches further toward its wider side.
    var preferredWings: NotchNoticeWings {
        if let notification {
            let fitted = NotchNotificationBannerLayout.wings(for: notification)
            return NotchNoticeWings(leading: max(minimumWings.leading, fitted.leading),
                                    trailing: max(minimumWings.trailing, fitted.trailing))
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        func measured(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        var leading = measured(level == nil ? title : detail)
        if event == .keyboardLight {
            leading = max(leading, Self.keyboardLightMaxReadoutWidth(font: font, detail: detail))
        }
        // A level's wings are as wide as its mark and its widest reading, so
        // the island holds still as the value gains or loses a digit; the
        // meter takes the same width on the other side.
        if level != nil, event != .accessory {
            let wing = ceil(Self.levelInset + 18 + 8 + max(leading, measured("100%")))
            return NotchNoticeWings(leading: wing, trailing: wing)
        }
        // Long accessory names still use bounded truncation.
        let maximum: CGFloat = event == .accessory && level == nil ? 184 : 240
        func fitted(_ content: CGFloat) -> CGFloat { min(maximum, max(Self.minimumWing, ceil(content) + 16 + cameraGap)) }
        if event == .accessory, level == nil {
            let leadingWidth = fitted(leading > 0 ? leading + 20 + 7 : 22)
            let trailingWidth = fitted(20)
            return NotchNoticeWings(leading: leadingWidth, trailing: trailingWidth)
        }
        if event == .battery, level == nil, title.isEmpty {
            let batteryFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            let detailWidth = (detail as NSString).size(withAttributes: [.font: batteryFont]).width
            let maxPercentWidth = ("100%" as NSString).size(withAttributes: [.font: batteryFont]).width
            let leadingWidth = fitted(26)
            let trailingWidth = fitted(max(detailWidth, maxPercentWidth) + 6)
            return NotchNoticeWings(leading: leadingWidth, trailing: trailingWidth)
        }
        // An empty title leaves the mark alone, without the space after it.
        let mark = fitted(leading > 0 ? leading + 18 + 8 : 18)
        guard level == nil else { return NotchNoticeWings(leading: mark, trailing: mark) }
        if event == .capsLock {
            // The dot alone on the left; "On" and "Off" share one width on
            // the right, so toggling never resizes the island.
            let hub = FeatureStrings.keepAwakeHub(L10n.shared.language)
            let widest = max(measured(hub.on), measured(hub.off), measured(detail))
            return NotchNoticeWings(leading: fitted(Self.capsLockDot), trailing: fitted(widest))
        }
        if event == .microphone {
            // Keep fixed wings accommodating both "Unmuted" and "Muted" so the
            // island width, placement, and icon do not shift when toggling.
            let text = L10n.shared.s
            let mutedWidth = (text.micMutedHUD as NSString).size(withAttributes: [.font: font]).width
            let unmutedWidth = (text.micUnmutedHUD as NSString).size(withAttributes: [.font: font]).width
            let detailWidth = (detail as NSString).size(withAttributes: [.font: font]).width
            let maxTextWidth = max(mutedWidth, unmutedWidth, detailWidth)
            return NotchNoticeWings(leading: mark, trailing: fitted(maxTextWidth))
        }
        return NotchNoticeWings(leading: mark, trailing: fitted((detail as NSString).size(withAttributes: [.font: font]).width))
    }

    /// The wider side, for what still takes one width for both.
    var preferredWingWidth: CGFloat { preferredWings.widest }

    /// The Caps Lock notice's dot, alone on its left wing.
    static let capsLockDot: CGFloat = 8

    /// The narrowest side a text notice keeps: its curved end and some air.
    static let minimumWing: CGFloat = 36

    /// Room a level keeps inside its curved ends, as wide as its wings had
    /// when they were a fixed 80 pt.
    static let levelInset: CGFloat = 13

    /// Fixed width accommodating on/off and the corresponding percent baseline in the
    /// keyboard light notice so the dynamic island does not change width between states.
    static func keyboardLightMaxReadoutWidth(font: NSFont, detail: String) -> CGFloat {
        let percentBaseline = ("0%" as NSString).size(withAttributes: [.font: font]).width
        guard !detail.hasSuffix("%") else {
            return (detail as NSString).size(withAttributes: [.font: font]).width
        }
        let hubStrings = FeatureStrings.keepAwakeHub(L10n.shared.language)
        let onWidth = (hubStrings.on as NSString).size(withAttributes: [.font: font]).width
        let offWidth = (hubStrings.off as NSString).size(withAttributes: [.font: font]).width
        return max(percentBaseline, onWidth, offWidth)
    }

    /// Two lines of text sit at the island's two ends, each as far from its
    /// curved edge, so a short one leaves its spare room beside the camera
    /// rather than at one end. Levels and banners keep their own layout.
    var readsFromEnds: Bool { level == nil && notification == nil }

    /// Room text keeps from the camera; battery labels need breathing room
    /// at both the curved edge and the camera.
    var cameraGap: CGFloat { event == .battery ? 16 : readsFromEnds ? 6 : 0 }

    var accessibilityText: String {
        notification?.accessibilityText ?? [title, accessibilityDetail ?? detail].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Room a closed notice keeps inside its curved ends, which a side as
    /// narrow as its content still clears; only a display too narrow for a
    /// side's content takes some of it.
    func inset(wing: CGFloat) -> CGFloat {
        level != nil && event != .accessory ? Self.levelInset : min(NotchNotificationBannerLayout.inset, wing / 2)
    }

    /// Where the companion stands in this notice, as an offset of its centre
    /// from the camera's: at the leading end, past the inset, since a notice
    /// that carries it reads from the ends.
    func mascotOffset(in geometry: NotchGeometry) -> CGFloat {
        let wing = wings(in: geometry).leading
        return -(geometry.noticeCameraGap / 2 + wing) + inset(wing: wing) + NotchMascotSupport.noticeSize / 2
    }

    func previewContentHeight(width: CGFloat) -> CGFloat {
        guard let notification else { return 0 }
        return NotchNotificationPreviewLayout.contentHeight(for: notification, width: width)
    }
}

/// Owns presentation only. Clipboard, files, captures, audio and metrics keep
/// their original owners, gates and privacy rules.
final class NotchService: ObservableObject {
    static let shared = NotchService()
    static let fullscreenVisibilityDidChange = Notification.Name("NotchFullscreenVisibilityDidChange")

    @Published private(set) var geometry = NotchGeometry(
        screen: CGRect(x: 0, y: 0, width: 1440, height: 900), safeAreaTop: 0, cameraWidth: 0)
    @Published private(set) var expanded = false {
        didSet {
            if oldValue != expanded {
                musicSwipe.cancel()
                if !expanded { quickAccessEditingPopoverID = nil }
            }
        }
    }
    @Published var quickAccessEditingPopoverID: UUID?
    /// The system's own island, which the island makes way for.
    private let systemIslandMonitor = NotchSystemIslandMonitor()
    private var capsuleHoverMonitors: [Any] = []
    @Published private(set) var showsKeyboardFocus = false
    /// Extra room below the page's clip while a page shrinks with the island.
    /// The page takes its final size as the outline starts to spring, so
    /// without this its rows would be cut at that size while the outline,
    /// which masks the island anyway, was still closing over them.
    @Published private(set) var pageClipOverflow: CGFloat = 0
    private var pageClipOverflowGeneration = 0

    func allowPageClipOverflow(_ amount: CGFloat, for duration: TimeInterval) {
        guard amount > 0 else { return }
        pageClipOverflowGeneration += 1
        let generation = pageClipOverflowGeneration
        if pageClipOverflow < amount { pageClipOverflow = amount }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.pageClipOverflowGeneration == generation else { return }
            self.pageClipOverflow = 0
        }
    }

    /// Keeps crossfading content unclipped while an open page shrinks into a
    /// shorter utility (such as Device Controls), letting the island's own
    /// animated mask close over it instead of cutting the lower half to black.
    private func applyShrinkingPageClipOverflow(to size: CGSize, transition: NotchContentTransition,
                                                turnsHubPage: Bool) {
        guard expanded, turnsHubPage || transition == .page || transition == .replace,
              let previousHeight = windowHost?.targetSize.height,
              previousHeight > size.height + 0.5 else { return }
        allowPageClipOverflow(previousHeight - size.height, for: 0.48)
    }
    /// True when macOS refused the island's own shortcut, so Settings can say so.
    @Published private(set) var shortcutRegistrationFailed = false
    private let hotkey = QuickToolHotkey(id: 81)
    @Published private(set) var peeking = false
    @Published private(set) var dragPlaceholder = false
    weak var directMediaDropWorkspace: MediaWorkspaceSelection?
    @Published private(set) var choosingFileDropDestination = false
    @Published private(set) var targetsMediaDrop = false
    @Published private(set) var targetsEditorDrop = false
    @Published private(set) var editorDropAvailable = false
    @Published private(set) var optimizationDropAvailable = false
    /// A disk image to install or an app to uninstall, while one is dragged in.
    @Published private(set) var appDrop: NotchAppDrop?
    @Published private(set) var targetsAppDrop = false
    /// A drag the island has accepted but not opened for yet.
    private var pendingFileDrop: NSPasteboard?
    /// The surface size SwiftUI has already been told to lay out for.
    private var announcedSurfaceSize: CGSize?
    @Published var pinned = false
    @Published private(set) var selected: NotchModule = .hub { didSet { if oldValue != selected { musicSwipe.cancel() } } }
    /// Kept for callers outside this file that still guard against the retired gallery.
    /// Explore is no longer presented; this remains false.
    @Published private(set) var showingSections = false
    @Published private(set) var modules: [NotchModule] = []
    @Published private(set) var notice: NotchNotice?
    @Published private(set) var noticeExpanded = false
    /// A compact notice stays drawn while the island closes around it.
    @Published private(set) var departingNotice: NotchNotice?
    @Published private(set) var departingMusic: NotchCompactMusicSnapshot?
    /// The compact track on screen when a new song arrives, kept while the
    /// song's notice waits for playback to settle, so the notice rather than
    /// the strip is where the new song first appears.
    @Published private(set) var heldMusic: NotchCompactMusicSnapshot?
    /// The song a track notice names, as it was when the notice came. Skipping
    /// on before the next notice, the player's cover is the next song's while
    /// the notice still names this one; the notice keeps its own cover.
    private var noticedMusic: NotchCompactMusicSnapshot?

    private func rememberNoticedMusic(_ playback: NotchPlayback) {
        let music = NotchMusicService.shared
        noticedMusic = NotchCompactMusicSnapshot(playback: playback, artwork: music.artwork, tint: music.artworkTint,
                                                 palette: music.artworkGlowPalette, geometry: compactActivityGeometry)
    }

    /// The cover a track notice shows: the live one while the player still
    /// plays the song it names, its own once the player has moved on.
    func noticedMusic(for notice: NotchNotice) -> NotchCompactMusicSnapshot? {
        guard notice.event == .track, NotchMusicService.shared.playback?.track.title != notice.title else { return nil }
        if let heldMusic, heldMusic.playback.track.title == notice.title { return heldMusic }
        guard let noticedMusic, noticedMusic.playback.track.title == notice.title else { return nil }
        return noticedMusic
    }
    @Published private(set) var captureActions: AnyView?
    /// The clipboard page keeps its filter here, and the top row's magnifier
    /// asks it to open the search, so both can sit in the row and not in the page.
    /// The filter lasts one opening, as it did while the page kept it.
    @Published var clipboardPinnedOnly = false
    @Published private(set) var clipboardSearchRequest = 0
    func requestClipboardSearch() { clipboardSearchRequest += 1 }
    @Published private(set) var captureContent: AnyView?
    /// Only image previews use the expanded capture area as an edge-to-edge
    /// image canvas; recordings retain their original toolbar and layout.
    @Published private(set) var captureUsesImageOverlay = false
    @Published private(set) var captureHistoryGestureProgress = 0.0
    // The header shows Back for previews explicitly opened from history,
    // instead of assuming every preview shown over the Hub came from history.
    private(set) var captureOpenedFromHistory = false
    // Hub history is a utility page, not the standalone Captures module.
    private var captureReturnsToHubHistory = false
    /// Find runs against the island's own text view, which the page holds;
    /// the key arrives here, so it is passed on.
    @Published private(set) var scratchpadFindSerial = 0
    private(set) var scratchpadFindAction = NSTextFinder.Action.showFindInterface
    /// The last ⌘1–⌘9 pressed on the Clipboard page, which the page turns
    /// into a paste of the entry at that place.
    @Published private(set) var clipboardPastePress: NotchClipboardPastePress?
    /// Whether the island panel holds the keyboard. Opened by hover, or left
    /// open while another app is active, it does not, and its shortcuts then
    /// reach the app in front instead.
    @Published private(set) var panelIsKey = false
    @Published private var captureContentHeight: CGFloat?
    @Published private(set) var power = PowerReading()
    @Published private var musicDetailVisible = false
    var customBackAction: (() -> Bool)?
    /// The Device Controls subpage the island already paged to directly, so
    /// the subpage publisher does not run the same page transition again.
    private var pagedDeviceControlsSubpage: DeviceControlsNavigationState.Subpage?

    func holdPageTransitionSnapshot() {
        windowHost?.holdPageTransitionSnapshot()
    }

    /// Switches Device Controls between its overview and App Volumes and
    /// pages the island in the same pass, so the new page never draws in the
    /// old shape first.
    func showDeviceControlsSubpage(_ subpage: DeviceControlsNavigationState.Subpage) {
        let navigation = DeviceControlsNavigationState.shared
        guard navigation.currentSubpage != subpage else { return }
        if expanded, !showingSections, [.hub, .controls, .mixer].contains(selected),
           LatticeHubService.shared.activeUtility == .deviceControls {
            holdPageTransitionSnapshot()
        }
        navigation.currentSubpage = subpage
        guard expanded, !showingSections, [.hub, .controls, .mixer].contains(selected),
              LatticeHubService.shared.activeUtility == .deviceControls else { return }
        pagedDeviceControlsSubpage = subpage
        refreshPresentation(transitionContent: .page)
    }

    private var windowHost: NotchWindowHost?
    private var panel: NotchPanel? { windowHost?.panel }
    /// A file from another app is on its way, as the shelf's monitor tells.
    private var followsFileDrag = false
    private var fileDragCatchWork: DispatchWorkItem?
    /// The drag whose destinations the open page offers.
    @Published private(set) var offeredFileDrop: Int?
    /// Out of sight for the rest of a tile's drag.
    private var steppedAside = false
    private var heldDrag = false {
        didSet {
            guard oldValue != heldDrag else { return }
            musicSwipe.cancel()
            if heldDrag { dragTouches.start() } else { dragTouches.stop() }
        }
    }
    private let dragTouches = DragTouchFilter()
    private var capturePreviewDragging = false
    private var shelfDragExitWork: DispatchWorkItem?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var subscriptions = Set<AnyCancellable>()
    private var eventMonitors: [Any] = []
    private var screenEdgeClickMonitors: [Any] = []
    private let systemIslandClicks = NotchSystemIslandClicks()
    /// Until then, the island's own button is told of a click that has
    /// already opened it, and would close it again.
    private var clickReadAheadUntil: TimeInterval = 0
    private var screenEdgePress: (area: CGRect, point: CGPoint, notice: NotchNotice?, whole: Bool)?
    private var hiddenHoverMonitors: [Any] = []
    private var hoverExitMonitors: [Any] = []
    private var hoverWork: DispatchWorkItem?
    // A click-away dismissal must finish contracting before a hover can
    // request another expansion; otherwise the shape animations fight.
    private var defersHoverRevealForOutsideDismiss = false
    /// Set by a notice that replaces one of its own kind, for the refresh it
    /// triggers, so the island eases to the new width rather than springing.
    private var noticeFitsInPlace = false
    private var noticeWork: DispatchWorkItem?
    private var departureWork: DispatchWorkItem?
    private var musicDepartureWork: DispatchWorkItem?
    private var presentedMusic: NotchCompactMusicSnapshot?
    private var trackWork: DispatchWorkItem?
    /// A new song with no strip song to keep in its place stays out of the
    /// closed island until its notice, as scheduleTrackNotice() explains.
    private var awaitsTrackNotice = false
    private var powerSource: CFRunLoopSource?
    private var powerSampler: PowerSampler?
    private var clipboardTimer: Timer?
    private var lastClipboardChangeCount = 0
    private var lastOwnClipboardChangeCount = 0
    private var clipboardMonitoringGeneration = UUID()
    private var clipboardReadInFlight = false
    private var clipboardBaselinePending = false
    private var captureID: UUID?
    private let deferredCapturePresentation = CapturePresentationDeferral()
    private var captureFallback: (() -> Void)?
    private var captureClose: (() -> Void)?
    private var captureHover: ((Bool) -> Void)?
    private var captureClosesOnCollapse = false
    private var captureMenuInteractionActive = false
    private var inside = false
    /// Published: a hovered strip lays its wings out clear of the system pill.
    @Published private(set) var hoverEmphasized = false
    /// Around a camera capsule, which way the hovered island leans toward
    /// the pointer, from -1 to 1 in halves.
    private var hoverLean: CGFloat = 0
    /// And how far toward its top or bottom, from -1 to 1.
    private var hoverDrop: CGFloat = 0
    /// True while an open island is animating closed, so pointer moves over
    /// the closed island area do not interrupt the closing spring mid-air.
    private var isCollapsing = false
    private var activitySelection = NotchActivitySelection()
    /// When the current timer activity began, to rank it against an event's countdown.
    private var timerActivityBegan: Date?
    private var activityPickerMenuOpen = false
    private var hoverState = NotchHoverState()
    private var openedByHover = false
    /// A click inside the open island, which may be what brings another app forward.
    private var clickedSinceOpening = false
    /// What a page shows over its own content, such as the mixer's options or
    /// the month grid, and how to close it; Escape closes it before the page.
    private var pageLayers: [NotchModule: () -> Void] = [:]
    private var trackingMenu = false { didSet { if oldValue != trackingMenu { musicSwipe.cancel() } } }
    /// The home page's controls as the preferences last saved them, read with
    /// the preferences: the open page's geometry is read on every layout pass.
    private var homeControls: [NotchControlItem] = []
    private var fileInteractionActive = false
    private var keepsWorkingSurface: Bool {
        keepsWorkingSurfaceOnOutsideClick
            || (expanded && !showingSections && selected == .captures && captureContent != nil)
            || quickLookStandsBeside
    }
    /// Quick Look opened from the island stands beside it: the focus and the
    /// pointer going there and back are not a way out. Clicks are told apart
    /// by place, so one in another app still closes the island.
    private var quickLookStandsBeside: Bool {
        expanded && ScreenshotQuickLookController.shared.isShowing(from: panel)
    }

    private func pointerOverQuickLook(_ point: CGPoint) -> Bool {
        quickLookStandsBeside
            && ScreenshotQuickLookController.shared.presentationWindow?.frame.contains(point) == true
    }

    /// The island's window, for a preview opened from it. Asking for a closer
    /// look is staying: an island opened by hover would otherwise close as the
    /// pointer left the preview's close button, which is nowhere near it.
    func windowForQuickLook() -> NSWindow? {
        guard expanded, let panel else { return nil }
        openedByHover = false
        hoverWork?.cancel(); hoverWork = nil
        removeHoverExitMonitors()
        panel.acceptsKeyFocus = true
        return panel
    }

    private var keepsWorkingSurfaceOnOutsideClick: Bool {
        // A timed screenshot confirmation has its own dismiss deadline.
        // Capture-focus handoff (or activating the app beneath the Island)
        // must not close it early. A persistent history preview still closes
        // on click-away unless pinned.
        (expanded && selected == .captures && captureContent != nil && !captureClosesOnCollapse)
            || (expanded && selected == .hub && LatticeHubService.shared.isEditing)
            || (expanded && !showingSections && selected == .hub && LatticeHubService.shared.keepsSurfaceOpenOnOutsideClick)
            || holdsVideoDownloader
            || pinned || trackingMenu || captureMenuInteractionActive
            || NSApp.modalWindow != nil || panel?.attachedSheet != nil
            // Like the lyrics chooser, these panels stand beside the island
            // instead of hanging from it; a click in them is not a click away.
            || (expanded && MediaWorkspaceView.panelModalActive)
            || (expanded && selected == .downloads && NotchDownloadService.shared.isChoosingFolder)
            || (expanded && selected == .scratchpad && ScratchpadService.shared.modalInteractionActive)
            || (expanded && !showingSections && selected == .calendar && Permissions.shared.keepsCalendarPrompt)
            || (expanded && !showingSections && selected == .files && fileInteractionActive)
            || CameraPreviewService.shared.keepsNotchPermissionPrompt
    }
    /// Up and measuring its display. Settings previews read the island's
    /// size only then.
    private(set) var running = false
    private var session = NotchSessionState()
    private var suspended: Bool { !session.canPresent }
    @Published private(set) var hiddenInFullscreen = false {
        didSet {
            guard hiddenInFullscreen != oldValue else { return }
            NotificationCenter.default.post(name: Self.fullscreenVisibilityDidChange, object: self,
                                            userInfo: ["hidden": hiddenInFullscreen])
        }
    }
    private var settingsSignature = ""
    private let musicSwipe = NotchMusicSwipeController(onStart: {
        if NotchSupport.usesHapticFeedback() { NotchMusicSwipeHaptics.shared.tap() }
    }, onArm: {
        if NotchSupport.usesHapticFeedback() { NotchMusicSwipeHaptics.shared.tap() }
    }, commit: { NotchMusicService.shared.skipFromGesture(forward: $0) })
    private var gesture = NotchGestureSupport()
    /// A trackpad pull is being drawn on the island.
    private var pulling = false
    /// The fingers left the trackpad during this scroll sequence.
    private var pullLifted = false
    /// Fingers just set down, before their pull has drawn anything.
    private var pullTouchFresh = false
    private var pullLiftWork: DispatchWorkItem?
    private var captureTrackpadGesture = NotchCaptureTrackpadGesture()
    private var volumeBaseline: Double?
    private var muteBaseline: Bool?
    private var volumeDeviceUID: String?
    private struct NativeVolumeKey {
        let key: PreciseVolumeMediaKey
        let volume: Double
        let muted: Bool?
        let lifetime: UUID
        let generation: Int
        let expiresAt: TimeInterval
    }
    private var pendingNativeVolumeKey: NativeVolumeKey?
    /// System uptime until which an output change counts as the island's own.
    private var ownVolumeAdjustmentUntil: TimeInterval = 0
    /// When the output last moved its own level, so the rest of that ramp
    /// stays quiet with it.
    private var lastVolumeRide: TimeInterval = -.infinity
    /// The source the layout notice last read, so a repeated announcement of
    /// the same source, and the one the system posts at launch, say nothing.
    private var inputSourceID: String?
    private var capsLockOn = false
    /// The accepted Command Bar selection awaiting its source-change reading.
    private var ownInputSourceID: String?
    private var menuSpaceTimer: Timer?
    private var appFullscreenTimer: Timer?
    private var appFullscreenRequest: UUID?
    private var appFullscreenDisplays: Set<CGDirectDisplayID> = []
    /// One reading of app-covered displays for a whole reevaluation, so the
    /// island, its copies and the poll's cache never act on different reads.
    private var coverageSnapshot: Set<CGDirectDisplayID>?
    private var menuSpaceReading = false
    private var menuSpaceGeneration = 0
    private var menuBarMeasurements = NotchMenuBarMeasurements()
    private var screenRefreshWork: DispatchWorkItem?
    private var preferenceSyncWork: DispatchWorkItem?
    private var sessionResumeWork: DispatchWorkItem?
    private let menuSpaceQueue = DispatchQueue(label: "io.github.sam32j.lattice.notch-menu-space", qos: .utility)
    /// Set while the live window is on its way to another display, so the copy
    /// there stays up until that window has been drawn for it and ordered in.
    private var mirrorHeldForArrival: CGDirectDisplayID?
    /// Bumped on every move, so a reveal queued for the display just left does
    /// not order the window in after a newer move, or after the island stops.
    private var relocationTicket = 0
    /// The display the island is on. The pointer choice keeps it there until
    /// the island rests, so a preference sync never moves an open island.
    private var displayID: CGDirectDisplayID?
    private var followsPointer = false
    /// Every other display shows a copy of the closed island.
    private var showsOnAllDisplays = false
    /// A capsule names a song only for a moment as it starts.
    @Published private(set) var capsuleMusicTitleShown = false
    /// The part of the closed music strip under the pointer, as the strip reports it.
    @Published private(set) var musicStripPointer: NotchMusicStripPart?
    /// The pointer rested on the strip's cover, so the strip names the song
    /// until the pointer leaves the island.
    @Published private(set) var musicStripNamed = false
    /// What a click on the strip's button asked for, shown at once while a
    /// player the island writes to directly answers. It gives way to the
    /// player's word, or after a moment to a player that never answers.
    @Published private(set) var musicStripRequest: Bool?
    /// A song paused from the strip's button stays on the island while the
    /// pointer does, so the same button can play it again. Held by its player
    /// and recording, so no other song paused meanwhile takes its place.
    private var musicStripHeldSong: NotchPlaybackContext?
    /// The held song as its strip last showed it, which a player can drop for
    /// a moment and give back as a new recording.
    private var musicStripHeldMusic: NotchCompactMusicSnapshot?
    private var musicNamingWork: DispatchWorkItem?
    private var musicRequestWork: DispatchWorkItem?
    /// The next refresh fits the strip to its name, or back, without a swing.
    private var musicStripFitsInPlace = false
    /// The companion's stroll through the closed island, or its moment out
    /// over what the island shows.
    @Published private(set) var mascotVisit: NotchMascotVisit? {
        didSet { noteMascotStirred() }
    }
    /// What the island shows steps aside while the companion is out over it,
    /// and comes back as a cameo heads home behind the camera.
    @Published private(set) var mascotStepsAside = false
    private var mascotStepBackWork: DispatchWorkItem?
    private var mascotVisitWork: DispatchWorkItem?
    private var nextMascotVisitWork: DispatchWorkItem?
    /// Visits were on at the last preference sync, so turning them on is greeted.
    private var mascotVisitsWereOn = false
    /// How often it visited as of the last preference sync.
    private var mascotFrequencyAtSync: NotchMascotVisitFrequency?
    /// Whether the companion was on at the last preference sync, nil before the first.
    private var mascotWasEnabled: Bool?
    /// The side it rested on at the last preference sync, nil before the first.
    private var mascotSideAtSync: NotchMascotSide?
    /// Whether it hid in the island when idle at the last preference sync,
    /// nil before the first.
    private var mascotHidesAtSync: Bool?
    /// Hidden in the island: the closed island keeps its own size without
    /// it, and it comes out only to visit or to react.
    @Published private(set) var mascotTucked = false
    /// When it last did something, or came to rest, on the media clock.
    private var mascotStirred: CFTimeInterval = -.infinity
    private var mascotTuckWork: DispatchWorkItem?
    /// The last reaction published for the companion to play where it rests.
    @Published private(set) var mascotReaction: NotchMascotReactionEvent? {
        didSet { noteMascotStirred() }
    }
    /// A reaction waiting for the companion to show, until its deadline, and
    /// not before its time when it was asked to wait.
    private var pendingMascotReaction: (reaction: NotchMascotReaction, deadline: CFTimeInterval,
                                        notBefore: CFTimeInterval)?
    private var mascotReactionFlushWork: DispatchWorkItem?
    private var mascotReactionGate = NotchMascotReactionGate()
    /// When music last brought it out, on the media clock.
    private var lastMascotGroove: CFTimeInterval = -.infinity
    /// Whether Keep Awake held the Mac up when the companion last looked,
    /// nil before it first did.
    private var mascotSawKeepAwake: Bool?
    /// Whether an AI agent was at work when the companion last looked, nil
    /// before it first did, and when it last handed the island to one.
    private var mascotSawAgents: Bool?
    /// The calendar countdown the island showed when the companion last looked.
    private var mascotSawCountdown: NotchCalendarCountdown?
    private var lastMascotAgentStart: CFTimeInterval = -.infinity
    /// The companion is out in the Command Bar's drop, and the island rests without it.
    @Published private(set) var mascotInBar = false
    /// The companion stands in the window's own layer while the island opens
    /// or closes around it, and the strip and the page leave theirs out.
    @Published private(set) var mascotBridging = false
    private var mascotBridgeWork: DispatchWorkItem?
    /// Where the stand-in is headed: the island at rest or a notice.
    private enum MascotBridgeTarget: Equatable { case rest, notice(NotchNotice) }
    private var mascotBridgeTarget: MascotBridgeTarget?
    /// How high the stand-in hops for a reaction, as the strip it stands for does.
    private var mascotBridgeLift: CGFloat = 0
    /// The closed island showed the companion at rest as of the last refresh.
    /// Activities arrive on live state before the next one runs, so the
    /// island can still tell the companion was there and crossfade from it.
    private(set) var mascotRestedInView = false {
        didSet {
            if oldValue, !mascotRestedInView { mascotLeftRest = CACurrentMediaTime() }
            if !oldValue, mascotRestedInView {
                mascotBackAtRest = CACurrentMediaTime()
                noteMascotStirred()
                mascotReturnedToRest()
                // A reaction asked for as it came back waits for it to show.
                if pendingMascotReaction != nil { flushMascotReaction() }
            }
        }
    }
    private var mascotLeftRest: CFTimeInterval = -.infinity
    /// When the island last drew it back at rest, crossfading in.
    private var mascotBackAtRest: CFTimeInterval = -.infinity
    /// At rest in view as of the last refresh, or until a moment ago, since
    /// another refresh can run between an activity arriving and the island
    /// drawing it: what arrives crossfades from the companion, and a reaction
    /// asked for with it plays where the companion stood.
    var mascotJustRested: Bool { mascotRestedInView || CACurrentMediaTime() - mascotLeftRest < 0.35 }

    /// It stays where it rested to react as an activity takes its place.
    var mascotLingers: Bool {
        if case .linger = mascotVisit?.kind { return true }
        return false
    }
    /// The Command Bar open inside the island, in place of its pages.
    @Published private(set) var showingCommandBar = false { didSet { if oldValue != showingCommandBar { musicSwipe.cancel() } } }
    @Published private var commandBarHeight: CGFloat?
    /// The bar's height as SwiftUI measured it, until the next turn of the main loop.
    private var measuredCommandBarHeight: CGFloat?
    private var musicTitleWork: DispatchWorkItem?
    private static let musicTitleDuration: TimeInterval = 4
    private var mirrors: [CGDirectDisplayID: NotchMirror] = [:]
    /// Displays showing a full-screen Space, read as Spaces change.
    private var fullscreenDisplays: Set<CGDirectDisplayID> = []
    private var pointerMonitors: [Any] = []
    private var pointerFollowWork: DispatchWorkItem?
    /// How long the pointer stays on another display before the island
    /// follows, so passing over a display edge does not move it.
    private static let pointerFollowDelay: TimeInterval = 0.2

    private init() {
        hotkey.onPress = { [weak self] in self?.toggleFromShortcut() }
    }

    private var hiddenUntilHover: Bool {
        !hiddenInFullscreen && UserDefaults.standard.bool(forKey: DefaultsKey.notchHideUntilHover)
            && UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover)
            && !expanded && !peeking && !dragPlaceholder
            // Set to show activity, it comes into sight while one runs or a
            // notice shows. Closed beside a simulated cutout with no room
            // from the menus, it draws no activity, so it keeps waiting for
            // the pointer to reach its place.
            && !(NotchSupport.hiddenShowsActivity() && (notice != nil
                || compactActivity != nil && (geometry.isNotched || geometry.compactSideRoom != nil)))
    }

    /// Full screen keeps a clickable black cutout until the user opens it.
    /// Only live activity hides there: an indicator still shows as a notice.
    var fullscreenCompact: Bool {
        hiddenInFullscreen && !expanded && !peeking && notice == nil
    }

    /// A simulated cutout covers no camera, so in full screen it stays out
    /// of the picture until a shortcut opens it.
    private var hiddenAtRestInFullscreen: Bool {
        fullscreenCompact && !geometry.isNotched
    }

    /// Out of sight at rest, the island has no window for the pointer to
    /// enter, so hover follows the pointer over its place instead.
    private var watchesHiddenHover: Bool {
        hiddenUntilHover || (hiddenAtRestInFullscreen && !dragPlaceholder
            && UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover))
    }

    /// A Mac without a battery has no charge to show, so a saved battery
    /// choice rests empty there; playing music still shows as before.
    var idleContent: NotchIdleContent {
        let content = NotchSupport.visibleIdleContent(isPlaying: !awaitsTrackNotice && NotchMusicService.shared.playback?.isPlaying == true)
        return content == .battery && !PowerSampler.hasInternalBattery ? .none : content
    }

    /// The companion as the island last synced its preferences. The views
    /// read this rather than the live preference, so switching it off takes
    /// it away only once its farewell is set up, with no frame between where
    /// it is simply gone.
    var mascotOn: Bool { mascotWasEnabled ?? false }

    /// The camera side it rests on, as the island last synced it, so a side
    /// changed in Settings moves it only together with the stroll across.
    var mascotSide: NotchMascotSide { mascotSideAtSync ?? NotchMascotSupport.side() }

    /// The companion rests in the closed island when nothing else is there,
    /// unless it hides in the island.
    var mascotAtRest: Bool { mascotOn && idleContent == .none && !mascotInBar && !mascotTucked }

    /// The face it keeps at rest: wide awake while Keep Awake holds the Mac up.
    var mascotRestingMood: NotchMascotMood { KeepAwakeManager.shared.isActive ? .alert : .idle }

    /// Whether the closed island on `geometry` draws the companion: resting,
    /// or strolling through, where its wings fit beside the camera. A capsule
    /// holds it inside, as it holds the charge.
    func mascotShows(on geometry: NotchGeometry) -> Bool {
        // Resting means the island has no live activity to occupy its place.
        // Visits remain visible over content as intentional, temporary reactions.
        (mascotRestsInView || mascotVisit != nil) && (geometry.floats || geometry.restingWingWidth > 0)
    }

    /// The companion needs the menu bar measured to know where its wings fit.
    private var mascotWantsRoom: Bool { NotchMascotSupport.isEnabled() }

    var hasTimerActivity: Bool {
        NotchTimerSupport.showsActivity(NotchTimerService.shared.session)
    }

    var hasWatchActivity: Bool {
        NotchWatchSupport.isEnabled() && NotchWatchService.shared.isActive
            && NotchWatchService.shared.activeDestination == .dynamicIsland
    }

    var hasDownloadActivity: Bool {
        NotchSupport.routes(.download)
            && NotchDownloadService.shared.items.contains { $0.active && !$0.completed }
    }

    var hasMusicActivity: Bool {
        let music = NotchMusicService.shared
        let playback = music.playback
        // A song paused from the strip's button counts as playing while the pointer stays.
        let held = playback.map { musicStripHolds(context: $0.commandContext, player: $0.track.appPID) } ?? false
        let pausedMusicApp: Bool
        if let playback, !playback.isPlaying {
            let source = music.sources.first { $0.pid == playback.track.appPID }
            pausedMusicApp = source?.isMusicApp
                ?? NotchPlaybackSource.isMusicApplication(bundleIdentifier: playback.track.appBundleIdentifier,
                                                          parentBundleIdentifier: nil, category: nil)
        } else {
            pausedMusicApp = false
        }
        return NotchSupport.showsMusicActivity(isPlaying: held || playback?.isPlaying == true,
                                               hasPausedMusicApp: pausedMusicApp)
    }

    var hasAgentActivity: Bool {
        NotchAgentSupport.showsLiveActivity() && !AgentUsageService.shared.snapshot.live.isEmpty
    }

    var hasCalendarActivity: Bool {
        let calendar = NotchCalendarService.shared
        guard let countdown = calendar.countdown,
              countdown.ongoing ? NotchCalendarSupport.showsTimeLeft()
                : NotchCalendarSupport.showsCountdown(chosen: calendar.isChosen(countdown.event))
        else { return false }
        return countdown.isShown(at: Date(), leadTime: calendar.countdownLeadTime)
    }

    var hasKeepAwakeActivity: Bool {
        NotchKeepAwakeSupport.showsActivity() && KeepAwakeManager.shared.isActive
    }

    /// The Video Downloader's page is open in the island, on its own or from the Hub.
    private var showsVideoDownloader: Bool {
        expanded && !showingSections
            && (selected == .videoDownloader || (selected == .hub && LatticeHubService.shared.activeUtility == .videoDownloader))
    }

    private var holdsVideoDownloader: Bool {
        showsVideoDownloader && VideoDownloader.shared.holdsSurface
    }

    /// A download goes on without its page: the closed island shows how far
    /// it is. An island the person pinned stays, and so does the floating Hub.
    func videoDownloadBegan() {
        guard showsVideoDownloader, !pinned, VideoDownloader.shared.isDownloading else { return }
        collapse()
    }

    var hasVideoDownloadActivity: Bool {
        guard modules.contains(.videoDownloader) else { return false }
        let dl = VideoDownloader.shared
        return dl.isDownloading || dl.isPaused || (dl.busy && dl.progress != nil) || dl.isCompletedSustaining
    }

    var compactActivity: NotchCompactActivity? {
        // A new song waiting for its notice is not drawn yet.
        activitySelection.display(available: awaitsTrackNotice ? compactActivities.filter { $0 != .music } : compactActivities,
                                  pairs: { compactCompanions(of: $0).contains($1) }).primary
    }

    var compactActivities: [NotchCompactActivity] {
        measuredActivities ?? readCompactActivities()
    }

    /// What the closed island has to show, held while one of its measures is
    /// worked out. The mute indicator's place asks for it at every step, and
    /// each answer reads every module's settings: with the microphone muted a
    /// single size took most of a millisecond, many times over in an opening.
    private var measuredActivities: [NotchCompactActivity]?

    private func measuring<Measure>(_ measure: () -> Measure) -> Measure {
        guard measuredActivities == nil else { return measure() }
        measuredActivities = readCompactActivities()
        defer { measuredActivities = nil }
        return measure()
    }

    private func readCompactActivities() -> [NotchCompactActivity] {
        NotchSupport.compactActivities(timer: hasTimerActivity, watch: hasWatchActivity, downloads: hasDownloadActivity,
                                      agents: hasAgentActivity, calendar: hasCalendarActivity,
                                      music: hasMusicActivity, keepAwake: hasKeepAwakeActivity,
                                      videoDownloader: hasVideoDownloadActivity,
                                      calendarArrived: calendarHasArrived, timerLeadsCalendar: timerLeadsCalendar)
    }

    private func noteTimerActivityStart() {
        if hasTimerActivity { if timerActivityBegan == nil { timerActivityBegan = Date() } } else { timerActivityBegan = nil }
    }

    /// An event under way outranks everything on the closed island.
    private var calendarHasArrived: Bool { NotchCalendarService.shared.countdown?.ongoing == true }

    /// A finished timer, or one started after the event's countdown appeared,
    /// shows before the countdown; one already running when it appeared follows it.
    private var timerLeadsCalendar: Bool {
        if NotchTimerService.shared.session.completed { return true }
        let calendar = NotchCalendarService.shared
        guard let countdown = calendar.countdown, !countdown.ongoing, let began = timerActivityBegan else { return true }
        return began >= countdown.event.start.addingTimeInterval(-calendar.countdownLeadTime)
    }

    /// Hover-to-open only: in click-to-open mode the closed island shows no
    /// more than it does at rest, and its activities live in the right-click menu.
    var showsCompactActivityPicker: Bool {
        UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover)
            && (inside || activityPickerMenuOpen) && !hiddenInFullscreen && !hiddenUntilHover && !expanded && !peeking
            && !dragPlaceholder && notice == nil
            && compactActivities.count > 1
    }

    var compactActivityPickerLayout: NotchActivityPickerLayout {
        let activities = compactActivities
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let labelWidth = activities.map {
            ($0.title(L10n.shared.language) as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 0
        let combinations = compactActivityCombinations
        let sizes = activities.map { compactStripSize(for: $0) }
            + combinations.map { compactStripSize(for: $0.primary, companion: $0.companion) }
        // Switching the chosen strip must not move the buttons under the pointer.
        let strip = CGSize(width: sizes.map(\.width).max() ?? geometry.cameraWidth,
                           height: sizes.map(\.height).max() ?? geometry.stripHeight)
        return NotchActivityPickerLayout(count: activities.count, labelWidth: labelWidth,
                                         stripSize: strip, screenWidth: geometry.screen.width,
                                         hasCombinations: !combinations.isEmpty)
    }

    func selectCompactActivity(_ activity: NotchCompactActivity) {
        guard compactActivities.contains(activity) else { return }
        hoverWork?.cancel(); hoverWork = nil
        switchCompactSelection {
            activitySelection.select(activity, available: compactActivities)
        }
    }

    /// The picker keeps its size whatever is chosen, so the choice moves inside
    /// the surface, the highlight sliding and the strip changing in place,
    /// instead of the whole content fading through the host.
    private func switchCompactSelection(_ change: () -> Void) {
        let animation: Animation? = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil : .smooth(duration: 0.26)
        withAnimation(animation) {
            objectWillChange.send()
            change()
        }
        // A song chosen away is not music disappearing, which the host would
        // fade out through the whole picker as another activity takes its place.
        presentedMusic = nil
        refreshPresentation()
    }

    // MARK: - Activity menu (click-to-open mode)

    /// macOS gives right-clicks at the screen's top edge and over the camera
    /// to the menu bar, above the island's own window, so they never reach it.
    /// In click-to-open mode a session tap catches a right-click on the closed
    /// island first, while an activity is live, and keeps it from the menu bar.
    private var rightClickTap: CFMachPort?
    private var rightClickTapSource: CFRunLoopSource?

    private func syncRightClickTap() {
        let wanted = running && !UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover) && AXIsProcessTrusted()
        if wanted, rightClickTap == nil { startRightClickTap() }
        else if !wanted { stopRightClickTap() }
    }

    private func startRightClickTap() {
        let mask = CGEventMask(1 << CGEventType.rightMouseDown.rawValue) | CGEventMask(1 << CGEventType.rightMouseUp.rawValue)
        guard let tap = InputEventTap.create(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<NotchService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handleRightClickTap(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        rightClickTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        rightClickTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        InputEventTap.enable(tap: tap, enable: true)
    }

    private func stopRightClickTap() {
        if let rightClickTap { InputEventTap.enable(tap: rightClickTap, enable: false) }
        if let rightClickTapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), rightClickTapSource, .commonModes) }
        if let rightClickTap { CFMachPortInvalidate(rightClickTap) }
        rightClickTap = nil
        rightClickTapSource = nil
    }

    /// Marks the press the tap re-issues below the top row, so it passes.
    private static let rightClickReissueMarker: Int64 = 0x4C_4E_4F_54

    private func handleRightClickTap(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let rightClickTap, AXIsProcessTrusted() { InputEventTap.enable(tap: rightClickTap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        // Quartz places every display relative to the main one; the island's
        // own display may start lower (or higher), so its top edge is the origin.
        let displayTop = displayID.map { CGDisplayBounds($0).minY } ?? 0
        guard type == .rightMouseDown,
              event.getIntegerValueField(.eventSourceUserData) != Self.rightClickReissueMarker,
              (0..<1.5).contains(event.location.y - displayTop), running, !suspended, !expanded, !peeking,
              !UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover),
              !compactActivities.isEmpty else { return Unmanaged.passUnretained(event) }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let point = CGPoint(x: event.location.x, y: primaryHeight - event.location.y)
        guard windowHost?.containsHover(point) == true || windowHost?.contains(point) == true,
              let lowered = event.copy() else { return Unmanaged.passUnretained(event) }
        // macOS gives a press on the screen's top pixel row, and the drag and
        // release that follow it, to the menu bar. The same press a couple of
        // points lower reaches the island's own window, which then owns the
        // held button: its native menu follows the drag and the release picks.
        lowered.location = CGPoint(x: event.location.x, y: displayTop + 2.5)
        lowered.setIntegerValueField(.eventSourceUserData, value: Self.rightClickReissueMarker)
        lowered.post(tap: .cgSessionEventTap)
        return nil
    }

    /// Click-to-open: a right-click on the closed island lists the live
    /// activities, and nothing else opens there. True when it was answered.
    func handleClosedIslandRightClick(event: NSEvent?) -> Bool {
        guard !expanded, !peeking, !UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover) else { return false }
        showActivityMenu(with: event)
        return true
    }

    /// The closed island's right-click menu: every live activity once. A row
    /// shows that activity alone; a row that can share the island with the
    /// one shown opens a flyout to attach it beside it, or to detach the pair.
    /// Nothing opens while no activity is live.
    func showActivityMenu(with event: NSEvent? = nil) {
        let live = compactActivities
        guard !live.isEmpty else { return }
        let language = L10n.shared.language
        // What the island draws: a new song waiting for its notice is held
        // back there, so the marked row and the attach target follow that.
        let drawn = awaitsTrackNotice ? live.filter { $0 != .music } : live
        let shown = activitySelection.display(available: drawn, pairs: { self.compactCompanions(of: $0).contains($1) })
        let displayed = [shown.primary, shown.companion].compactMap { $0 }
        let main = activitySelection.anchor.flatMap { displayed.contains($0) ? $0 : nil } ?? shown.companion ?? shown.primary
        let companion = displayed.count == 2 ? displayed.first { $0 != main } : nil
        func pairsNow(_ a: NotchCompactActivity, _ b: NotchCompactActivity) -> Bool {
            compactCompanions(of: a).contains(b) || compactCompanions(of: b).contains(a)
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        func item(_ title: String, _ run: @escaping () -> Void) -> NSMenuItem {
            let action = NotchActivityMenuAction(run)
            let item = NSMenuItem(title: title, action: #selector(NotchActivityMenuAction.runItem), keyEquivalent: "")
            item.target = action
            item.representedObject = action
            return item
        }
        for activity in live {
            let row = item(activity.title(language)) { [weak self] in
                // Only an activity already chosen, and shown alone, has nothing
                // to do; picking the one shown automatically makes it the choice.
                guard let self, activity != main || companion != nil || self.activitySelection.preferred != activity else { return }
                self.switchCompactSelection { self.activitySelection.select(activity, available: self.compactActivities) }
            }
            row.state = activity == main ? .on : activity == companion ? .mixed : .off
            // The companion shares the island: a split mark, not the mixed dash.
            row.mixedStateImage = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: nil)
            if let main, let companion, activity == main || activity == companion {
                let title = activity == main
                    ? NotchActivityMenuStrings.detach(companion.title(language), language: language)
                    : NotchActivityMenuStrings.detach(from: main.title(language), language: language)
                let flyout = NSMenu()
                // A row with a flyout opens it instead of acting, so showing
                // the companion alone lives here.
                if activity == companion {
                    flyout.addItem(item(NotchActivityMenuStrings.showAlone(language)) { [weak self] in
                        guard let self else { return }
                        self.switchCompactSelection { self.activitySelection.select(activity, available: self.compactActivities) }
                    })
                }
                flyout.addItem(item(title) { [weak self] in
                    guard let self else { return }
                    self.switchCompactSelection {
                        self.activitySelection.unpair(keeping: main, available: self.compactActivities)
                    }
                })
                row.submenu = flyout
            } else if let main, companion == nil, activity != main,
                      NotchSupport.canPair(main, activity), pairsNow(main, activity) {
                let flyout = NSMenu()
                flyout.addItem(item(NotchActivityMenuStrings.showAlone(language)) { [weak self] in
                    guard let self else { return }
                    self.switchCompactSelection { self.activitySelection.select(activity, available: self.compactActivities) }
                })
                flyout.addItem(item(NotchActivityMenuStrings.attach(to: main.title(language), language: language)) {
                    [weak self] in
                    guard let self else { return }
                    self.switchCompactSelection { self.activitySelection.pair(activity, with: main) }
                })
                row.submenu = flyout
            }
            menu.addItem(row)
        }
        menu.addItem(.separator())
        let hide = item(NotchActivityMenuStrings.hide(language)) { [weak self] in
            guard let self else { return }
            self.switchCompactSelection { self.activitySelection.hide(available: self.compactActivities) }
        }
        hide.isEnabled = main != nil
        menu.addItem(hide)
        // From the triggering click, the menu follows a held button: press,
        // drag onto an item, release to choose it.
        if let event, let view = panel?.contentView {
            NSMenu.popUpContextMenu(menu, with: event, for: view)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    func selectCompactCombination(_ combination: NotchActivityCombination) {
        let companions = compactCompanions(of: combination.primary)
        guard companions.contains(combination.companion) else { return }
        hoverWork?.cancel(); hoverWork = nil
        switchCompactSelection {
            activitySelection.select(combination.primary, companion: combination.companion,
                                     available: compactActivities, companions: companions)
        }
    }

    /// The pairs `primary` supports now.
    func compactCompanions(of primary: NotchCompactActivity) -> [NotchCompactActivity] {
        NotchSupport.compactCompanions(of: primary, timer: hasTimerActivity,
                                       running: NotchTimerService.shared.session.isRunning,
                                       downloads: hasDownloadActivity, agents: hasAgentActivity,
                                       calendar: hasCalendarActivity, music: hasMusicActivity)
    }

    /// Every pair the picker offers, in the activities' own order.
    var compactActivityCombinations: [NotchActivityCombination] {
        compactActivities.flatMap { primary in
            compactCompanions(of: primary).map { NotchActivityCombination(primary: primary, companion: $0) }
        }
    }

    /// A single activity never borrows another activity's wing implicitly:
    /// only a chosen plus pairs.
    var compactCompanion: NotchCompactActivity? {
        activitySelection.display(available: awaitsTrackNotice ? compactActivities.filter { $0 != .music } : compactActivities,
                                  pairs: { compactCompanions(of: $0).contains($1) }).companion
    }

    private var compactActivityIsVisible: Bool {
        !fullscreenCompact && !expanded && (!peeking || !geometry.floats) && !dragPlaceholder
            && (notice == nil || (notice?.event == .track && compactActivity == .music))
            && compactActivity != nil
    }

    private var compactMusicIsVisible: Bool { compactActivityIsVisible && compactActivity == .music }

    /// Between a track change and the new song's notice the island holds the
    /// song back, but the strip is still the music's: a quick second swipe
    /// there must not find the swipe switched off and blocked until lift.
    private var musicLeadsAcrossTrackChange: Bool {
        awaitsTrackNotice && !expanded && !peeking
            && activitySelection.display(available: compactActivities,
                                         pairs: { compactCompanions(of: $0).contains($1) }).primary == .music
    }

    private var compactMusicSwipeIsVisible: Bool {
        musicLeadsAcrossTrackChange || NotchMusicSwipeController.permitsCompact(stripVisible: compactMusicIsVisible, expanded: expanded, peeking: peeking,
            trackNotice: notice?.event == .track, noticeExpanded: noticeExpanded, noticeCanPresent: noticeCanPresent)
    }

    /// The song the closed island drew at its last refresh, for the frames
    /// between the music stopping and the refresh that lets it depart. The
    /// view reads playback live, so it kept drawing what rests under the
    /// song for that frame: the companion flashed there.
    var lingeringMusic: NotchCompactMusicSnapshot? {
        guard let presentedMusic, departingMusic == nil, compactActivity == nil, !expanded, !peeking,
              notice == nil, !dragPlaceholder else { return nil }
        return heldMusic ?? presentedMusic
    }

    var compactActivityGeometry: NotchGeometry {
        measuring { compactGeometry(for: compactActivity, companion: compactCompanion) }
    }

    /// On the island's own display unless `base` is another display's.
    private func compactGeometry(for activity: NotchCompactActivity?, companion: NotchCompactActivity? = nil,
                                 base: NotchGeometry? = nil) -> NotchGeometry {
        var geometry = base ?? self.geometry
        if base == nil, showsCompactActivityPicker {
            let room = max(0, (geometry.screen.width - 24 - NotchActivityPickerLayout.horizontalInset * 2
                               - geometry.cameraWidth) / 2)
            geometry.compactSideRoom = min(geometry.compactSideRoom ?? 0, room)
        }
        // Hovered, the strip's wings step out of the system pill's reach,
        // as long as that still fits the room the menus left beside the
        // camera: past it, the menus keep their room.
        guard base == nil, hoverEmphasized else { return activityGeometry(activity, companion: companion, in: geometry) }
        var clearing = geometry
        clearing.clearsSystemPill = true
        let cleared = activityGeometry(activity, companion: companion, in: clearing)
        return clearing.fitsMenuRoom(cleared.compactActivitySize) ? cleared
            : activityGeometry(activity, companion: companion, in: geometry)
    }

    private func activityGeometry(_ activity: NotchCompactActivity?, companion: NotchCompactActivity?,
                                  in geometry: NotchGeometry) -> NotchGeometry {
        switch activity {
        case .music: return geometry.compactMusicGeometry
        case .timer: return geometry.compactTimerGeometry(
                        showsDownloads: companion == .downloads,
                        wing: timerStripWing(for: companion, in: geometry),
                        maximumWing: NotchTimerService.shared.session.cycleFinished
                            ? 112
                            : NotchTimerSupport.stripWingRange.upperBound
                    )
        case .downloads:
            return geometry.compactDownloadGeometry(wing: NotchDownloadSupport.compactWing)
        case .agents: return geometry.compactAgentGeometry(wing: agentStripWing(in: geometry))
        case .watch: return geometry.compactWatchGeometry(wing: watchStripWing(in: geometry))
        case .calendar:
            return geometry.compactCalendarGeometry(wing: calendarStripWing(for: companion, in: geometry),
                                                    paired: companion != nil)
        // Its reading is a countdown like the timer's, so it takes the timer's wings.
        case .keepAwake: return geometry.compactTimerGeometry(showsDownloads: false, wing: keepAwakeStripWing(in: geometry))
        case .videoDownloader:
            return geometry.compactVideoDownloaderGeometry
        default: return geometry
        }
    }

    /// The wider side: the eye at the left end, or the reading, or the
    /// area's own picture when it has no text, with air beside the camera.
    private func watchStripWing(in geometry: NotchGeometry) -> CGFloat {
        let provisional = geometry.compactWatchGeometry(wing: NotchWatchSupport.stripWingRange.lowerBound)
        let watch = NotchWatchService.shared
        let size = NotchTimerSupport.stripTextSize(height: provisional.compactActivityContentHeight)
        let reading = watch.showsThumbnail ? NotchWatchSupport.thumbnailWidth
            : (watch.headline as NSString).size(withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
            ]).width.rounded(.up)
        let inset = provisional.compactActivityEdgeInset(boxHeight: size * 0.72, radius: 0)
        return reading + inset + NotchTimerSupport.stripCameraGap
    }

    private func keepAwakeStripWing(in geometry: NotchGeometry) -> CGFloat {
        NotchKeepAwakeSupport.stripWing(until: KeepAwakeManager.shared.endDate, now: Date(),
                                        locale: Locale(identifier: L10n.shared.language.rawValue), in: geometry)
    }

    /// The wider of the two sides, measured with the strip's fonts and its
    /// clearance from the curve: alone, the event's title stacked over its
    /// time or its clock; paired, the event's dot and clock or the mark of
    /// what shares the island, with air beside the camera.
    private func calendarStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat {
        guard let countdown = NotchCalendarService.shared.countdown else {
            return NotchGeometry.calendarWingRange.upperBound
        }
        // Measured at the narrowest wing the strip may take.
        let provisional = geometry.compactCalendarGeometry(wing: 0, paired: companion != nil)
        let inset = provisional.compactActivityEdgeInset(boxHeight: 9, radius: 0)
        if let companion {
            let sides = max(inset + calendarClockWidth, companionMarkWidth(companion, in: provisional))
                + NotchTimerSupport.stripCameraGap
            // A download keeps room for its percentage, as beside a timer.
            return companion == .downloads ? max(80, sides) : sides
        }
        func width(_ text: String, _ font: NSFont) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
        }
        let language = L10n.shared.language
        let trimmed = countdown.event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? FeatureStrings.notchCalendar(language).untitled : trimmed
        // The title, led by the dot, stacks over its bare start or end time.
        let titleSide = max(NotchCalendarSupport.stripDotWidth + NotchCalendarSupport.stripTitleSpacing
                                + width(title, .systemFont(ofSize: NotchCalendarSupport.stripStackedTitleSize,
                                                           weight: .semibold)),
                            width(NotchCalendarSupport.stackedTimeText(countdown, locale: language.formattingLocale()),
                                  .monospacedDigitSystemFont(ofSize: NotchCalendarSupport.stripStackedTimeSize,
                                                             weight: .medium)))
        // The widest clock the selected lead can show, so the island keeps its size
        // while the minutes count down; it is alone on the right wing.
        let clockSide = width(calendarClockShape, .monospacedDigitSystemFont(ofSize: 13, weight: .medium))
        return inset + max(titleSide, clockSide)
    }

    /// The wider of the two sides, the timer's reading or what shares the
    /// island with it, drawn as the strip draws them, with the clearance
    /// from the silhouette's curve and air beside the camera.
    private func timerStripWing(for companion: NotchCompactActivity?, in geometry: NotchGeometry) -> CGFloat {
        let provisional = geometry.compactTimerGeometry(showsDownloads: false,
                                                        wing: NotchTimerSupport.stripWingRange.lowerBound)
        let height = provisional.compactActivityContentHeight
        let timer = NotchTimerService.shared
        let size = NotchTimerSupport.stripTextSize(height: height)
        let text = NotchTimerSupport.compactText(for: timer.session, at: timer.now,
                                                 locale: Locale(identifier: L10n.shared.language.rawValue))
        let reading = (NotchAgentSupport.readingShape(text) as NSString).size(withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
        ]).width.rounded(.up) + provisional.compactActivityEdgeInset(boxHeight: size * 0.72, radius: 0)
        return max(reading, companionMarkWidth(companion, in: provisional)) + NotchTimerSupport.stripCameraGap
    }

    /// The width of the mark at a strip's left end, the timer's own without a
    /// companion, drawn as `NotchCompanionMark` draws it, with its clearance
    /// from the silhouette's curve.
    private func companionMarkWidth(_ companion: NotchCompactActivity?, in provisional: NotchGeometry) -> CGFloat {
        let height = provisional.compactActivityContentHeight
        switch companion {
        case .music:
            return provisional.compactMusicArtworkSide + provisional.compactMusicArtworkInset
        case .agents:
            let working = Set(AgentUsageService.shared.snapshot.live.map(\.provider)).count
            let side = NotchTimerSupport.stripAgentMarkSize(height: height, working: working)
            return CGFloat(max(1, working)) * (side * 1.45 + 1) + CGFloat(max(0, working - 1))
                + provisional.compactActivityEdgeInset(boxHeight: side + 4, radius: (side + 4) / 2)
        case .calendar:
            return provisional.compactActivityEdgeInset(boxHeight: 9, radius: 0) + calendarClockWidth
        case .timer:
            // Beside an event: the timer's state mark and its reading.
            let side = min(13, NotchTimerSupport.stripIconSize(height: height))
            let timer = NotchTimerService.shared
            let text = NotchTimerSupport.compactText(for: timer.session, at: timer.now,
                                                     locale: Locale(identifier: L10n.shared.language.rawValue))
            let reading = (NotchAgentSupport.readingShape(text) as NSString).size(withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            ]).width.rounded(.up)
            return side + NotchCompanionMark.timerSpacing + reading
                + provisional.compactActivityEdgeInset(boxHeight: side, radius: side / 2)
        default:
            // Every mark the strip shows is about a square of its point size.
            let side = NotchTimerSupport.stripIconSize(height: height)
            return side + provisional.compactActivityEdgeInset(boxHeight: side, radius: side / 2)
        }
    }

    private var calendarClockShape: String {
        NotchCalendarSupport.countdownShape(leadTime: NotchCalendarService.shared.countdownLeadTime)
    }

    /// An event's dot and the widest clock its selected lead can show, so the island
    /// keeps its size while the minutes count down.
    private var calendarClockWidth: CGFloat {
        NotchCalendarSupport.stripDotWidth + NotchCalendarSupport.stripClockSpacing
            + (calendarClockShape as NSString).size(withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            ]).width.rounded(.up)
    }

    /// The wider of the two sides, the reading or the working agents' marks,
    /// with the clearance from the silhouette's curve that the strip keeps
    /// and air beside the camera.
    private func agentStripWing(in geometry: NotchGeometry) -> CGFloat {
        let provisional = geometry.compactAgentGeometry(wing: NotchAgentSupport.stripWingRange.lowerBound)
        let size = NotchAgentSupport.stripTextSize(height: provisional.compactActivityContentHeight)
        let shape = NotchAgentSupport.readingShape(NotchAgentSupport.stripReading(
            AgentUsageService.shared.snapshot, readout: NotchAgentSupport.readout(),
            display: NotchAgentSupport.limitDisplay(), focus: NotchAgentSupport.limitFocus(), now: Date()))
        let width = (shape as NSString).size(withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
        ]).width
        let reading = width.rounded(.up) + provisional.compactActivityEdgeInset(boxHeight: size * 0.72, radius: 0)
        // The marks on the other side, drawn as the strip draws them: two
        // working agents share a smaller size, each in a frame wider than it.
        let working = Set(AgentUsageService.shared.snapshot.live.map(\.provider)).count
        let mark = CGFloat(working > 1 ? 11 : 14)
        let frame = mark * 1.45 + 1
        let marks = CGFloat(max(1, working)) * frame + CGFloat(max(0, working - 1))
            + provisional.compactActivityEdgeInset(boxHeight: mark + 4, radius: (mark + 4) / 2)
        return max(reading, marks) + NotchAgentSupport.stripCameraGap
    }


    var isMusicPageExpanded: Bool {
        expanded &&
        selected == .music &&
        !showingSections &&
        !showingCommandBar
    }



    var isTimerPageExpanded: Bool {
        expanded &&
        selected == .timer &&
        !showingSections &&
        !showingCommandBar
    }

    var expandedSize: CGSize {
        let musicExtras = NotchLyricsSupport.isEnabled() || NotchQueueSupport.isEnabled()
        let isHubPage = selected == .hub || selected == .controls || selected == .mixer || selected == .camera
        let launcher = LatticeHubService.shared
        let isEditing = isHubPage && launcher.editingPresentation.isPresented && launcher.activeUtility == nil
        let isRecentCapturesUtility = isHubPage && launcher.activeUtility == .recentCaptures
        let utilityHeight = isHubPage ? hubUtilityContentHeight(for: launcher.activeUtility) : nil
        let controlsHeight: CGFloat? = isHubPage && launcher.activeUtility == nil ? launcher.notchControlsHeight : nil
        let optionsHeight: CGFloat = isEditing && (launcher.editingOptionsItem ?? launcher.editingPresentation.outgoingOptions) != nil ? launcher.editingPresentation.optionsHeight + 6 : 0
        // A compressor or converter opened over the files is as tall as itself.
        let showsFileMedia = selected == .files && !choosingFileDropDestination && AppFeature.mediaTools.isAvailable
            && NotchFileToolsService.shared.mediaPresented
        if Self.inheritsHubSize(selected), !showsFileMedia {
            var inherited = hubRootSize(in: expandedGeometry)
            if selected == .notifications {
                let floor = expandedGeometry.safeContentTop + NotchLayout.bottomInset + 180
                inherited.height = max(inherited.height, floor)
            }
            return inherited
        }
        return pageSize(in: expandedGeometry, module: selected,
                        musicExtraHeight: musicExtras && musicDetailVisible ? geometry.musicExtrasHeight : 0,
                        fileMediaHeight: showsFileMedia ? NotchFileToolsService.shared.mediaContentHeight : nil,
                        toolCount: isHubPage && launcher.activeUtility == nil ? launcher.visibleItems.count : nil,
                        capturePreviewHeight: captureContent == nil ? nil : captureContentHeight,
                        toolsControlsHeight: controlsHeight,
                        hubRecentCaptures: isRecentCapturesUtility,
                        hubIsEditing: isEditing,
                        hubAvailableCount: launcher.hiddenItems.count + launcher.hiddenControls.count,
                        hubOptionsHeight: optionsHeight,
                        hubActiveUtilityHeight: utilityHeight,
                        hubWidgetsHeight: isHubPage && launcher.activeUtility == nil && modules.contains { [.music, .calendar, .timer].contains($0) } ? NotchLayout.hubWidgetTileHeight : nil)
    }

    /// Pages that open at the hub's own size, so the island keeps its shape
    /// going into them and back.
    static func inheritsHubSize(_ module: NotchModule) -> Bool {
        [.camera, .calendar, .downloads, .files, .notifications, .snippets].contains(module)
    }

    func hubRootSize(in geometry: NotchGeometry) -> CGSize {
        let launcher = LatticeHubService.shared
        let widgetsHeight = modules.contains { [.music, .calendar, .timer].contains($0) } ? NotchLayout.hubWidgetTileHeight : nil
        return pageSize(in: geometry, module: .hub,
                        musicExtraHeight: 0,
                        fileMediaHeight: nil,
                        toolCount: launcher.visibleItems.count,
                        capturePreviewHeight: nil,
                        toolsControlsHeight: launcher.notchControlsHeight,
                        hubRecentCaptures: false,
                        hubIsEditing: false,
                        hubAvailableCount: 0,
                        hubOptionsHeight: 0,
                        hubActiveUtilityHeight: nil,
                        hubWidgetsHeight: widgetsHeight)
    }

    private func systemWidgetHeight(for snapshot: SystemSnapshot) -> CGFloat? {
        guard !showingSections, [.hub, .controls, .mixer].contains(selected),
              LatticeHubService.shared.activeUtility == .system else { return nil }
        return SystemNavigationState.shared.height(for: snapshot)
    }

    /// Full screen began (true) or ended (false) since the island last drew.
    private var pendingFullscreenTransition: Bool?

    /// The lyrics and queue toggles the player hands its row while a song
    /// plays, read as the page reads them.
    private var playerToggleCount: Int {
        guard NotchMusicService.shared.playback != nil else { return 0 }
        let defaults = UserDefaults.standard
        var count = 0
        if defaults.bool(forKey: DefaultsKey.notchLyricsEnabled), AppFeature.notchLyrics.isAvailable { count += 1 }
        if defaults.bool(forKey: DefaultsKey.notchQueueEnabled), AppFeature.notchQueue.isAvailable { count += 1 }
        return count
    }

    private func pageSize(in geometry: NotchGeometry, module: NotchModule,
                          musicExtraHeight: CGFloat, fileMediaHeight: CGFloat?, toolCount: Int?,
                          capturePreviewHeight: CGFloat?, toolsControlsHeight: CGFloat? = nil,
                          hubRecentCaptures: Bool = false,
                          hubIsEditing: Bool = false,
                          hubAvailableCount: Int = 0,
                          hubOptionsHeight: CGFloat = 0,
                          hubActiveUtilityHeight: CGFloat? = nil,
                          hubWidgetsHeight: CGFloat? = nil) -> CGSize {
        let controls = NotchSupport.controls()
        let sliders = controls.filter(\.isLevel).count
        let shortcuts = controls.filter { !$0.isLevel && $0 != .music }.count
        return geometry.expandedSize(module: module,
                                     shortcutCount: shortcuts,
                                     sliderCount: sliders, controlsHaveMusic: controls.contains(.music), musicHasContent: NotchMusicService.shared.playback != nil,
                                     musicExtraHeight: musicExtraHeight, fileMediaHeight: fileMediaHeight,
                                     toolCount: toolCount, capturePreviewHeight: capturePreviewHeight,
                                     timerHasSession: NotchTimerService.shared.session.hasSession,
                                     timerMode: NotchTimerService.shared.session.hasSession
                                        ? NotchTimerService.shared.session.mode : NotchTimerSupport.savedMode(),
                                     agentsHeight: module == .agents
                                        ? agentsContentHeight(width: geometry.contentWidth) : nil,
                                     toolsControlsHeight: toolsControlsHeight,
                                     hubRecentCaptures: hubRecentCaptures,
                                     hubIsEditing: hubIsEditing,
                                     hubAvailableCount: hubAvailableCount,
                                     hubOptionsHeight: hubOptionsHeight,
                                     hubActiveUtilityHeight: hubActiveUtilityHeight,
                                     hubWidgetsHeight: hubWidgetsHeight)
    }

    /// The AI page is as tall as the cards it shows; nil while the logs are
    /// first read, when the page fills the island with its progress.
    private func agentsContentHeight(width: CGFloat) -> CGFloat? {
        NotchAgentsView.contentHeight(width: width)
    }

    private func hubUtilityContentHeight(for utility: LatticeHubItem?) -> CGFloat? {
        guard let utility else { return nil }
        switch utility {
        case .appManager:
            // Every App Manager tab takes the All Tools page's height, worked
            // out for two rows of tiles, whatever the Hub holds.
            let geometry = expandedGeometry
            let widgets = modules.contains { [.music, .calendar, .timer].contains($0) } ? NotchLayout.hubWidgetTileHeight : 0
            return geometry.hubContentHeight(toolCount: geometry.hubColumns * 2,
                                             controlsHeight: LatticeHubService.shared.notchControlsHeight,
                                             editing: false, widgetsHeight: widgets)
        case .videoDownloader:
            return VideoDownloader.shared.panelHeight
        case .urlCleaner:
            return URLCleanerIslandLayout.height(for: URLCleanerService.shared)
        case .deviceControls:
            return DeviceControlsNavigationState.shared.contentHeight
        case .system:
            return SystemNavigationState.shared.effectiveHeight
        case .windowLayout:
            return WindowSnappingNavigationState.shared.contentHeight
        case .aiUsage:
            // As tall as the cards, like the AI page of the island.
            return NotchAgentsView.contentHeight(width: expandedGeometry.contentWidth)
                .map { $0 > 0 ? $0 : NotchLayout.emptyHeight }
        case .wallpaper:
            return WallpaperIslandLayout.height(for: WallpaperService.shared)
        default:
            return nil
        }
    }
    var expandedGeometry: NotchGeometry {
        var result = geometry
        // Capture editing has a full toolbar whose actions must stay reachable.
        result.requiresFullWidthHeader = selected == .captures && captureActions != nil
            && !showingSections
        result.pageTop = expandedPageTop
        if result.pageTop == .wrapsCamera { result.pageTrailingControls = playerToggleCount }
        // Under a preset each page takes the width it needs, up to the
        // preset's; the empty island keeps the chosen width.
        if !showingSections, !modules.isEmpty {
            result.pageContentWidth = NotchLayout.naturalContentWidth(selected, controls: homeControls,
                                                                      within: geometry.contentWidth)
        } else {
            result.sectionsButtonInRow = false
        }
        return result
    }
    /// With no sections the island shows only how to add them.
    private var expandedPageTop: NotchPageTop {
        if showingSections { return .row }
        return modules.isEmpty ? .none : selected.pageTop
    }
    /// The page of an island that just opened is still to be built. Building
    /// it takes several frames, and done first, the island stood still for
    /// all of them before it began to open.
    @Published private(set) var pageWaits = false

    /// Builds the page once the motion is on its way, which present() sends
    /// to the render server at once.
    private func bringInPage() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pageWaits else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { self.pageWaits = false }
            self.windowHost?.awaitsPage = false
        }
    }

    var contentSize: CGSize { expandedGeometry.contentSize(for: expandedSize) }
    var usesGlassSurface: Bool {
        // The Command Bar keeps the island black, as its drop is: it changes
        // height with every keystroke, and the glass is drawn a frame behind
        // the shape, which showed rows outside it for that frame.
        (expanded && !showingCommandBar) || peeking || dragPlaceholder || noticeExpanded
    }

    /// Persistent red mute indicator on the right wing of the Dynamic Island
    /// on notched displays while muted (outside transient indicators and expanded views),
    /// where the menus leave it room. Elsewhere the menu bar's own icon shows it.
    var showsPersistentMicMuteIndicator: Bool {
        guard wantsPersistentMicMuteIndicator, let room = geometry.compactSideRoom, room.isFinite else { return false }
        return measuring {
            let clearance = (persistentMicMuteSymmetric ? restingStripGeometry : compactActivityGeometry).pillClearance
            return persistentMicMuteStripRight - clearance + persistentMicMuteSlot - geometry.cameraWidth / 2 <= room + 0.5
        }
    }

    private var wantsPersistentMicMuteIndicator: Bool {
        needsMicMuteRoom && !peeking && !dragPlaceholder && !showsCompactActivityPicker && notice == nil
    }

    // Measure during the transient notice so the persistent indicator can
    // take over without waiting for another settings or activity change.
    private var needsMicMuteRoom: Bool {
        geometry.isNotched
            && !fullscreenCompact
            && !expanded
            && UserDefaults.standard.bool(forKey: DefaultsKey.micMuteMenuBarIndicator)
            && (MicMuteService.shared.isMuted || MicMuteService.shared.warning != nil)
    }

    /// The indicator's glyph, as tall as the strip's own readings.
    var persistentMicMuteGlyphSize: CGFloat {
        min(15, max(11, (geometry.stripHeight - 6) * 0.52))
    }

    /// The box the glyph is centred in.
    var persistentMicMuteBoxWidth: CGFloat {
        (persistentMicMuteGlyphSize + 3).rounded()
    }

    /// Bare around a camera capsule, the indicator takes a wing of its own and
    /// the island grows on both sides, staying centred on the camera: grown
    /// to one side, its other end met the camera's own and showed it as a lump.
    var persistentMicMuteSymmetric: Bool {
        compactActivity == nil && geometry.cameraCapsule && !geometry.floats
            && !(idleContent != .none || mascotShows(on: geometry))
    }

    /// How much one side of the island grows for the indicator: its box, the
    /// strip's own inset from the round end, as the leading icon keeps it, and
    /// beyond a strip's trailing reading the same gap its items keep.
    var persistentMicMuteSlot: CGFloat {
        let strip = compactActivityGeometry
        let box = persistentMicMuteBoxWidth
        let glyph = persistentMicMuteGlyphSize
        let edge = strip.compactActivityEdgeInset(boxHeight: glyph, radius: glyph / 2)
        if persistentMicMuteSymmetric { return (NotchLayout.compactEdgeGap + box + edge).rounded() }
        // A strip's trailing reading already stands this far in from its end.
        let reading = min(16, strip.compactActivityContentHeight - 6) * 0.72
        let trailing = strip.compactActivityEdgeInset(boxHeight: reading, radius: 0)
        return max(box + edge, NotchLayout.persistentMicMuteGap + box + edge - trailing).rounded()
    }

    var persistentMicMuteExtraWidth: CGFloat {
        guard showsPersistentMicMuteIndicator else { return 0 }
        return persistentMicMuteSymmetric ? persistentMicMuteSlot * 2 : persistentMicMuteSlot
    }

    /// How far the island's centre moves right for the indicator.
    var persistentMicMuteShift: CGFloat {
        guard showsPersistentMicMuteIndicator, !persistentMicMuteSymmetric else { return 0 }
        return persistentMicMuteSlot / 2
    }

    /// True when the Dynamic Island is actually visible and owning the
    /// persistent mic mute indicator (not hidden by hide-until-hover or
    /// fullscreen), so `StatusItemController` can fall back to the menu bar
    /// badge whenever the island is hidden.
    var isPresentingPersistentMicMuteIndicator: Bool {
        running && !suspended && showsPersistentMicMuteIndicator && !hiddenUntilHover && !hiddenInFullscreen
    }

    private var lastReportedMicMuteOwnership = false
    private var micMuteOwnershipWaits = false

    /// The menu bar's own icon comes and goes once the island has come to
    /// rest: placing it waits for the menu bar, and in the pass that opens the
    /// island the opening stood still for it.
    private func syncMicMuteOwnership() {
        guard !micMuteOwnershipWaits, isPresentingPersistentMicMuteIndicator != lastReportedMicMuteOwnership else { return }
        if let windowHost, windowHost.isResizing {
            micMuteOwnershipWaits = true
            windowHost.whenSettled { [weak self] in
                self?.micMuteOwnershipWaits = false
                self?.syncMicMuteOwnership()
            }
            return
        }
        let owned = isPresentingPersistentMicMuteIndicator
        lastReportedMicMuteOwnership = owned
        NotificationCenter.default.post(name: .notchMicMuteOwnershipChanged, object: nil)
    }

    /// The indicator's centre right of the camera's, where the strip's
    /// content is laid out: past the strip's right end, which steps out of
    /// the system pill's reach on hover with the wings. The pointer's lean
    /// moves only the outline, as it does for the strip.
    var persistentMicMuteCentreFromCamera: CGFloat {
        measuring {
            let glyph = persistentMicMuteGlyphSize
            let edge = compactActivityGeometry.compactActivityEdgeInset(boxHeight: glyph, radius: glyph / 2)
            return persistentMicMuteStripRight + persistentMicMuteSlot - edge - persistentMicMuteBoxWidth / 2
        }
    }

    /// Where the strip the indicator follows ends, right of the camera's centre.
    private var persistentMicMuteStripRight: CGFloat {
        if persistentMicMuteSymmetric { return geometry.cameraWidth / 2 + restingStripGeometry.pillClearance }
        if compactActivity != nil {
            var width = compactActivityGeometry.compactActivitySize.width
            let asymmetricWings = namedMusicWings ?? watchStripWings ?? calendarStripWings
            if let wings = asymmetricWings {
                width += wings.leading + wings.trailing - compactActivityGeometry.compactActivityWingWidth * 2
            }
            return width / 2 + (asymmetricWings.map { ($0.trailing - $0.leading) / 2 } ?? 0)
        }
        return restingStripGeometry.restingSize(showsContent: true).width / 2
    }

    var surfaceSize: CGSize {
        if let capsule = capsuleSurfaceSize { return capsule }
        if fullscreenCompact { return geometry.bareCutout }
        if expanded { return showingCommandBar ? commandBarSurfaceSize : expandedSize }
        if dragPlaceholder {
            return CGSize(width: geometry.peek.width,
                          height: geometry.safeContentTop + NotchLayout.dropHintHeight + NotchLayout.dropHintInset)
        }
        if let notice, noticeExpanded {
            return geometry.notificationPreviewSize(
                contentHeight: notice.previewContentHeight(width: geometry.notificationPreviewContentWidth))
        }
        if peeking, notice == nil { return geometry.peek }
        if showsCompactActivityPicker, notice == nil { return compactActivityPickerLayout.size }
        // An indicator grows and follows the pointer as the activity it covers does.
        let closed = hoverRestingSurface
        return hoverEmphasized
            ? NotchHoverEmphasis.size(from: closed.size, geometry: geometry, reach: closed.reach, lean: hoverLean,
                                      drop: hoverDrop)
            : closed.size
    }

    /// What the hover emphasis grows from: an indicator showing on the closed
    /// island, or the island itself, and how much further one side reaches.
    private var hoverRestingSurface: (size: CGSize, reach: CGFloat) {
        guard let notice, !noticeExpanded else { return measuring { closedRestingSurface } }
        let geometry = noticeGeometry
        let wings = notice.wings(in: geometry)
        return (geometry.noticeSize(wings: wings), abs(geometry.noticeShift(wings)))
    }

    /// An indicator's geometry: hovered, its sides step out of the system
    /// pill's reach around the camera, as a strip's do, so the pill drawn
    /// above every window never bites into a reading beside the camera.
    var noticeGeometry: NotchGeometry {
        var geometry = geometry
        geometry.clearsSystemPill = hoverEmphasized
        return geometry
    }

    /// The closed island showing an activity or resting, before the hover
    /// emphasis, and how much further than half its width one side reaches.
    private var closedRestingSurface: (size: CGSize, reach: CGFloat) {
        if compactActivity != nil {
            var resting = compactActivityGeometry.compactActivitySize
            // A strip naming its song reaches further on its cover's side,
            // and the Screen Watcher strip keeps its left wing snug to the eye.
            let asymmetricWings = namedMusicWings ?? watchStripWings ?? calendarStripWings
            if let wings = asymmetricWings {
                let wing = compactActivityGeometry.compactActivityWingWidth
                resting.width += wings.leading + wings.trailing - wing * 2
            }
            resting.width += persistentMicMuteExtraWidth
            return (resting, asymmetricWings.map { abs($0.leading - $0.trailing) / 2 } ?? 0)
        }
        var resting = restingStripGeometry.restingSize(showsContent: idleContent != .none || mascotShows(on: geometry))
        resting.width += persistentMicMuteExtraWidth
        // Alone, the indicator steps out of the system pill's reach as a
        // strip's wings do, and the island grows with it: left at its resting
        // width, its round end cut the glyph in half.
        if showsPersistentMicMuteIndicator, persistentMicMuteSymmetric {
            resting.width += restingStripGeometry.pillClearance * 2
        }
        return (resting, 0)
    }

    /// The resting strip's geometry: hovered, its wings step out of the
    /// system pill's reach around a camera capsule.
    var restingStripGeometry: NotchGeometry {
        var resting = geometry
        resting.clearsSystemPill = hoverEmphasized
        // As an activity's strip, it keeps within the room the menus left.
        let needed = persistentMicMuteSymmetric && wantsPersistentMicMuteIndicator
            ? geometry.cameraWidth + (persistentMicMuteSlot + resting.pillClearance) * 2 : resting.collapsed.width
        if hoverEmphasized, !resting.fitsMenuRoom(CGSize(width: needed, height: 0)) { resting.clearsSystemPill = false }
        return resting
    }

    /// How far down the hovered island follows the pointer at `point`.
    private func pointerDrop(at point: CGPoint) -> CGFloat {
        guard geometry.cameraCapsule, !geometry.floats, !showsCompactActivityPicker else { return 0 }
        return NotchHoverEmphasis.drop(pointerY: point.y, top: geometry.screen.maxY - geometry.floatingDrop,
                                       height: hoverRestingSurface.size.height)
    }

    /// Where the hovered island leans, read from the pointer at `point`.
    private func pointerLean(at point: CGPoint) -> CGFloat {
        guard geometry.cameraCapsule, !geometry.floats, !showsCompactActivityPicker,
              let camera = geometry.physicalCamera else { return 0 }
        // Bare, the island is the system's pill, which follows the pointer itself.
        let width = hoverRestingSurface.size.width
        guard width > geometry.cameraWidth else { return 0 }
        return NotchHoverEmphasis.lean(pointerX: point.x, cameraMidX: camera.midX, width: width)
    }

    /// Beside a camera, the Screen Watcher strip keeps its left wing snug to
    /// the eye icon while letting the right wing fit the live reading.
    var watchStripWings: NotchNoticeWings? {
        guard !peeking, !showsCompactActivityPicker, !geometry.floats, compactActivity == .watch else { return nil }
        let strip = compactActivityGeometry
        let trailing = strip.compactActivityWingWidth
        guard trailing > 0 else { return nil }
        let leading = min(trailing, NotchWatchSupport.watchLeadingWing(in: strip))
        guard leading < trailing else { return nil }
        return NotchNoticeWings(leading: leading, trailing: trailing)
    }

    /// Alone beside a camera, the calendar strip's right wing hugs the time
    /// left while the left wing keeps the title stacked over its time.
    var calendarStripWings: NotchNoticeWings? {
        guard !peeking, !showsCompactActivityPicker, !geometry.floats, compactActivity == .calendar,
              compactCompanion == nil, let countdown = NotchCalendarService.shared.countdown else { return nil }
        let strip = compactActivityGeometry
        let leading = strip.compactActivityWingWidth
        guard leading > 0, !strip.compactActivityUsesFooter else { return nil }
        let trailing = NotchCalendarSupport.clockWing(in: strip,
                                                      reading: NotchCalendarSupport.currentReading(countdown))
        guard trailing < leading else { return nil }
        return NotchNoticeWings(leading: leading, trailing: trailing)
    }

    /// How far the island's centre sits right of the camera's. Only a closed
    /// notice beside a camera, the music strip naming its song, or the watch
    /// strip's snug eye wing reaches further toward its wider side.
    var surfaceShift: CGFloat {
        // Beside the system's island the island keeps its right end by it,
        // open or closed, and grows to the left.
        if geometry.besideSystemIsland != nil {
            // Hovered, it grows all around its place instead.
            return geometry.besideShift(width: besideHoverRestingSize?.width ?? surfaceSize.width) ?? 0
        }
        guard !geometry.floats, !fullscreenCompact, !expanded, !peeking, !dragPlaceholder else { return 0 }
        if noticeExpanded { return 0 }
        let leanShift = hoverLeanShift
        if let notice { return noticeGeometry.noticeShift(notice.wings(in: noticeGeometry)) + leanShift }
        let asymmetricWings = namedMusicWings ?? watchStripWings ?? calendarStripWings
        let baseShift = asymmetricWings.map { ($0.trailing - $0.leading) / 2 } ?? 0
        return baseShift + persistentMicMuteShift + leanShift
    }

    /// Hovered beside the system's island, the size it grows from.
    private var besideHoverRestingSize: CGSize? {
        guard geometry.besideSystemIsland != nil, hoverEmphasized,
              notice == nil || (notice?.event == .track && compactActivity == .music) else { return nil }
        return capsuleRestingSize
    }

    /// How far the hovered island's centre leans toward the pointer.
    private var hoverLeanShift: CGFloat {
        guard hoverEmphasized, hoverLean != 0, notice != nil || !showsCompactActivityPicker else { return 0 }
        let resting = hoverRestingSurface
        return NotchHoverEmphasis.shift(from: resting.size, geometry: geometry, reach: resting.reach, lean: hoverLean)
    }

    /// Hovered around a camera capsule, the closed content's own height: the
    /// island grows down past it, and the content stays centred top to
    /// bottom, as a cover in the middle of its end, instead of at the top.
    var hoverCentredContentHeight: CGFloat? {
        if let resting = besideHoverRestingSize { return resting.height }
        guard hoverEmphasized, geometry.cameraCapsule, !geometry.floats, !fullscreenCompact, !expanded, !peeking,
              !dragPlaceholder, !noticeExpanded, notice != nil || !showsCompactActivityPicker else { return nil }
        let resting = hoverRestingSurface.size
        guard NotchHoverEmphasis.systemPill(from: resting, geometry: geometry) == nil else { return nil }
        return resting.height
    }

    /// How far the island's top edge lifts toward the top of the screen while
    /// following the pointer upward around a camera capsule.
    var surfaceLift: CGFloat {
        if besideHoverRestingSize != nil { return NotchHoverEmphasis.sideGrowth / 2 }
        guard geometry.cameraCapsule, !geometry.floats, !fullscreenCompact, !expanded, !peeking,
              !dragPlaceholder, !noticeExpanded, notice != nil || !showsCompactActivityPicker,
              hoverEmphasized else { return 0 }
        return NotchHoverEmphasis.liftUp(geometry: geometry, drop: hoverDrop)
    }

    /// The open island around the Command Bar: the bar's width within the
    /// island's margins, and its height below the camera.
    var commandBarSurfaceSize: CGSize {
        let width = max(geometry.cameraWidth + 80, CommandBarView.width + NotchLayout.horizontalInset * 2)
        let height = geometry.safeContentTop + (commandBarHeight ?? CommandBarView.fieldHeight) + NotchLayout.bottomInset
        return CGSize(width: min(geometry.screen.width - 24, width), height: min(geometry.screen.height - 48, height))
    }

    /// A floating capsule's closed strips run from one round end to the
    /// other and are as wide as what they show. Open, peeking or choosing an
    /// activity, it takes the island's own sizes. Nil when the island hangs.
    private var capsuleSurfaceSize: CGSize? {
        guard geometry.floats, !fullscreenCompact, !expanded, !dragPlaceholder else { return nil }
        if let notice, !(notice.event == .track && compactActivity == .music) { return noticeExpanded ? nil : capsuleNoticeSize(notice) }
        guard let resting = capsuleRestingSize else { return nil }
        return hoverEmphasized ? NotchHoverEmphasis.size(from: resting, geometry: geometry) : resting
    }

    /// The closed capsule before the hover, showing no notice.
    private var capsuleRestingSize: CGSize? {
        guard geometry.floats, !fullscreenCompact, !expanded, !dragPlaceholder, !peeking,
              !showsCompactActivityPicker else { return nil }
        // At rest the charge or the allowance fits inside the bare capsule.
        return compactActivity.map { capsuleStripSize(for: $0, companion: compactCompanion) }
            ?? geometry.restingSize(showsContent: false)
    }

    /// The last banner's capsule. A banner replacing it keeps at least its
    /// width, so a burst of messages does not resize the island with each one.
    private var bannerCapsuleWidth: CGFloat = 0

    private func capsuleNoticeSize(_ notice: NotchNotice) -> CGSize {
        var size = capsuleNoticeSurface(notice)
        guard notice.notification != nil else { return size }
        if notice.minimumWings != .zero { size.width = max(size.width, bannerCapsuleWidth) }
        bannerCapsuleWidth = size.width
        return size
    }

    /// A notice's own capsule, which it keeps while the island closes around it.
    func capsuleNoticeSurface(_ notice: NotchNotice) -> CGSize {
        if notice.event == .track {
            return NotchMusicNoticeLayout.capsuleSize(title: notice.title, artist: notice.detail, geometry: geometry)
        }
        let layout = NotchCapsuleLayout.self
        if notice.notification == nil, notice.event == .accessory, notice.level == nil {
            return layout.surface(content: layout.accessoryContent(title: notice.title, ring: notice.batteryPercent != nil),
                                  maximum: layout.Maximum.notice, geometry: geometry)
        }
        guard let content = notice.notification else {
            return layout.surface(content: layout.noticeContent(title: notice.title, detail: notice.detail,
                                                                level: notice.level != nil),
                                  maximum: layout.Maximum.notice, geometry: geometry)
        }
        return layout.surface(content: layout.notificationContent(title: content.compactTitle, message: content.compactDetail,
                                                                 geometry: geometry),
                              maximum: layout.Maximum.notification, geometry: geometry)
    }

    /// The closed strip an activity takes on its own: a capsule as wide as
    /// what it shows, or the hanging strip around the camera.
    func compactStripSize(for activity: NotchCompactActivity, companion: NotchCompactActivity? = nil) -> CGSize {
        geometry.floats ? capsuleStripSize(for: activity, companion: companion)
            : compactGeometry(for: activity, companion: companion).compactActivitySize
    }

    /// Measured from what the capsule's views show, with their own measures,
    /// on the island's display unless `geometry` is another display's.
    private func capsuleStripSize(for activity: NotchCompactActivity, companion: NotchCompactActivity?,
                                  geometry: NotchGeometry? = nil) -> CGSize {
        // Only the island's own capsule is under the pointer. Its copies name a song as it starts.
        let ownDisplay = geometry == nil
        let named = capsuleMusicTitleShown || ownDisplay && musicStripNamesSong
        let geometry = geometry ?? self.geometry
        let layout = NotchCapsuleLayout.self
        let language = L10n.shared.language
        let download = NotchDownloadService.shared.items.first { $0.active && !$0.completed }
        let working = Set(AgentUsageService.shared.snapshot.live.map(\.provider)).count
        switch activity {
        case .music:
            // A song's notice names it on the strip, as the strip itself
            // reads it, before the song it held lets go: sized by the held
            // song meanwhile, the new name was laid out in the old width and
            // drawn so for a frame, cut short or with the cover where the
            // bars stand.
            if ownDisplay, let trackNotice = notice, trackNotice.event == .track {
                let artist = trackNotice.detail.trimmingCharacters(in: .whitespaces)
                return NotchMusicNoticeLayout.capsuleSize(title: trackNotice.title,
                                                          artist: artist.isEmpty ? nil : artist, geometry: geometry)
            }
            let live = NotchMusicService.shared.playback
            let shown = heldMusic ?? (ownDisplay ? musicStripStandIn(for: live) : nil)
            let playback = shown?.playback ?? live
            return NotchMusicNoticeLayout.capsuleSize(title: named
                                        ? playback?.track.title ?? FeatureStrings.radialMenu(language).mediaNowPlaying : nil,
                                        artist: playback?.track.artist, geometry: geometry)
        case .timer:
            let timer = NotchTimerService.shared
            return layout.timerSurface(reading: NotchTimerSupport.compactText(for: timer.session, at: timer.now,
                                                                              locale: Locale(identifier: language.rawValue)),
                                       companion: companion, workingAgents: working,
                                       downloadPercent: download?.fraction != nil, geometry: geometry, language: language,
                                       calendarLeadTime: NotchCalendarService.shared.countdownLeadTime)
        case .downloads:
            return layout.downloadSurface(geometry: geometry)
        case .agents:
            let reading = NotchAgentSupport.stripReading(AgentUsageService.shared.snapshot, readout: NotchAgentSupport.readout(),
                                                         display: NotchAgentSupport.limitDisplay(),
                                                         focus: NotchAgentSupport.limitFocus(), now: Date())
            return layout.agentSurface(reading: reading, working: working, geometry: geometry)
        case .calendar:
            guard let countdown = NotchCalendarService.shared.countdown else { return geometry.restingSize(showsContent: false) }
            if let companion {
                let timer = NotchTimerService.shared
                let timerReading = companion == .timer
                    ? NotchTimerSupport.compactText(for: timer.session, at: timer.now,
                                                    locale: Locale(identifier: language.rawValue))
                    : nil
                return layout.calendarPairSurface(companion: companion, workingAgents: working,
                                                  downloadPercent: download?.fraction != nil, geometry: geometry,
                                                  language: language, calendarLeadTime: NotchCalendarService.shared.countdownLeadTime,
                                                  timerReading: timerReading)
            }
            return layout.calendarSurface(title: layout.calendarTitle(countdown, language: language),
                                          time: NotchCalendarSupport.timeText(countdown, locale: language.formattingLocale()),
                                          geometry: geometry, calendarLeadTime: NotchCalendarService.shared.countdownLeadTime)
        case .watch:
            let watch = NotchWatchService.shared
            return layout.watchSurface(reading: watch.headline, thumbnail: watch.showsThumbnail, geometry: geometry)
        case .keepAwake:
            let reading = KeepAwakeManager.shared.endDate.map {
                NotchKeepAwakeSupport.compactText(until: $0, now: Date(), locale: Locale(identifier: language.rawValue))
            }
            return layout.keepAwakeSurface(reading: reading, geometry: geometry)
        case .videoDownloader:
            return layout.surface(content: 54, maximum: layout.Maximum.activity, geometry: geometry)
        }
    }

    var presentationWindow: NSPanel? { panel }
    /// User actions can open the island even while full screen hides live activity.
    var acceptsUserInteraction: Bool {
        running && !suspended && panel != nil
            && windowHost?.isConcealedForMissionControl != true
    }
    /// Automatic presentations beyond indicators, such as capture previews
    /// and the companion, stay away while full screen hides live activity.
    var acceptsSystemFeedback: Bool {
        acceptsUserInteraction && !hiddenInFullscreen
    }
    var showsSystemFeedback: Bool {
        acceptsSystemFeedback && (!hiddenUntilHover || NotchSupport.hiddenShowsActivity())
    }
    /// A capture preview is not live activity: when "Open preview and recent
    /// captures at" names the Dynamic Island explicitly, it opens there even
    /// while full screen hides live activity. Auto keeps the floating fallback.
    var acceptsCapturePresentation: Bool {
        acceptsSystemFeedback
            || (acceptsUserInteraction && CapturePresentationRouting.preference() == .dynamicIsland)
    }

    /// Indicators (volume, brightness, microphone, battery and the other
    /// notices) are passive, so full screen never silences them.
    var acceptsIndicators: Bool {
        acceptsUserInteraction
    }
    var showsIndicators: Bool {
        acceptsIndicators && (!hiddenUntilHover || NotchSupport.hiddenShowsActivity())
    }

    var protectedWindowIDs: Set<CGWindowID> {
        islandWindowIDs.subtracting(captureVisibleWindowIDs)
    }

    /// Island windows that should not appear as clickable window boxes in
    /// capture selection: always excludes protected island windows, and also
    /// excludes the main island panel whenever it is collapsed (its transparent
    /// backing window stays at its full expanded frame on screen).
    var unpickableWindowIDs: Set<CGWindowID> {
        var ids = protectedWindowIDs
        if !expanded, let panel, panel.windowNumber > 0 {
            ids.insert(CGWindowID(panel.windowNumber))
        }
        for mirror in mirrors.values where mirror.host.panel.windowNumber > 0 {
            ids.insert(CGWindowID(mirror.host.panel.windowNumber))
        }
        return ids
    }

    var captureVisibleWindowIDs: Set<CGWindowID> {
        ScreenshotCapturePolicy.islandCaptureWindowIDs(
            islandWindowIDs: islandWindowIDs,
            mainWindowID: panel.flatMap { $0.windowNumber > 0 ? CGWindowID($0.windowNumber) : nil },
            showsInCaptures: NotchSupport.showsInCaptures(),
            showsCaptureTool: captureID.map(isCaptureVisible(id:)) == true)
    }

    /// The island's window and its copies on other displays, as shown.
    private var islandWindowIDs: Set<CGWindowID> {
        let panels: [NotchPanel?] = [panel] + mirrors.values.map { $0.host.panel }
        return Set(panels.compactMap { panel -> CGWindowID? in
            guard let panel, panel.isVisible, panel.windowNumber > 0 else { return nil }
            return CGWindowID(panel.windowNumber)
        })
    }

    /// Every island window, whatever the "show in captures" preference says.
    /// Watch keeps them all out while it chooses and reads an area, since
    /// what it watches must never be the island itself.
    var captureChromeWindowIDs: Set<CGWindowID> {
        running ? islandWindowIDs : []
    }

    func syncWithPreferences() {
        NotchVisualizerRuntime.reconcileParents()
        preferenceSyncWork?.cancel(); preferenceSyncWork = nil
        guard NotchSupport.isEnabled() else { stop(); return }
        // While waiting for the unlock/screensaver animation to finish, let
        // `sessionResumeWork` perform the single coalesced rebuild + handoff.
        guard sessionResumeWork == nil else { return }
        if !running {
            running = true
            installObservers()
        }
        syncShortcut()
        if !NotchTimerSupport.isEnabled() { NotchTimerService.shared.stop() }
        syncRightClickTap()
        // A watch keeps reading while the island is away, as on the lock
        // screen, and says so with a notification if it cannot show itself.
        NotchWatchService.shared.syncWithPreferences()
        // Requested file work can continue while locked, but disabling its
        // feature must still cancel it before presentation resumes.
        NotchFileToolsService.shared.syncWithPreferences()
        if !NotchFileToolsService.shared.offersMediaDrop { endFileDrop() }
        // Paused while the island is away, the section still stops at once
        // when it is turned off.
        if !NotchAgentSupport.isEnabled() { AgentUsageService.shared.stop() }
        guard !suspended else {
            if session.canRunTimer { NotchTimerService.shared.syncWithPreferences() }
            else { NotchTimerService.shared.suspend() }
            NotchLockScreenService.shared.sync(session)
            return
        }
        // Checked before any service starts, so each preference change while
        // the lid is closed does not start and stop them all again.
        guard screenIndex(in: NSScreen.screens) != nil else { withdrawFromMissingScreen(); return }
        refreshModules()
        homeControls = NotchSupport.controls()
        NotchDownloadService.shared.syncWithPreferences()
        NotchCalendarService.shared.syncWithPreferences()
        NotchNotificationService.shared.syncWithPreferences()
        NotchVisualizerRuntime.syncWithPreferences()
        AgentUsageService.shared.syncWithPreferences()
        followsPointer = displayPreference == .pointer || displayPreference == .all
        showsOnAllDisplays = displayPreference == .all
        updateFullscreenDisplays()
        updateScreen()
        syncAppFullscreenMonitoring()
        syncPointerFollowing()
        syncGestures()
        NotchTimerService.shared.syncWithPreferences()
        NotchAccessoryService.shared.syncWithPreferences()
        let signature = NotchEvent.allCases.map { String(NotchSupport.routes($0)) }.joined()
            + NotchSupport.idleContent().rawValue + String(NotchSupport.watchesMusicActivity())
            + String(NotchKeepAwakeSupport.showsActivity())
            + modules.map(\.rawValue).joined()
            + String(AppFeature.fanControl.isAvailable)
            + String(NotchSupport.routesShelf()) + String(NotchSupport.revealsShelfDrag())
            + String(NotchMascotSupport.isEnabled())
        if signature != settingsSignature {
            settingsSignature = signature
            bindEvents()
            if AppFeature.shelf.isAvailable { ShelfService.shared.syncWithPreferences() }
        }
        if !NotchSupport.routesCapturePreviews(), captureContent != nil {
            let fallback = captureFallback
            clearCapture()
            fallback?()
        }
        syncNoticeWithPreferences()
        syncVisibleConsumers()
        // Turning the companion on or off grows or folds the wings it rests
        // in, in view, as music arriving does, and so does hiding it in the
        // island when idle. Other preferences apply at once.
        let mascotEnabled = NotchMascotSupport.isEnabled()
        let mascotToggled = mascotWasEnabled.map { $0 != mascotEnabled } ?? false
        mascotWasEnabled = mascotEnabled
        let hidingToggled = syncMascotHiding(switchedOn: mascotToggled && mascotEnabled)
        if mascotToggled, !expanded { stageMascotEntrance(arriving: mascotEnabled) }
        refreshPresentation(animated: (mascotToggled || hidingToggled) && !expanded)
        syncMascotVisits()
        syncMascotSide()
        // Pages read their preferences as they draw, and a change that keeps
        // the island's size publishes nothing else: hiding a control left the
        // open island, and the preview in Settings, as they were. The open
        // island's companion fades in or out where it stands.
        let fade = mascotToggled && expanded && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(fade ? .easeInOut(duration: 0.22) : nil) { objectWillChange.send() }
        if AppFeature.mixer.isAvailable { PreciseVolumeRollerService.shared.syncWithPreferences() }
        if AppFeature.brightness.isAvailable || NotchControlItem.keyboardLightIsSupported() { BrightnessService.shared.syncWithPreferences() }
        resumeDeferredCaptureIfReady()
    }

    /// Like a click on the closed island, the shortcut expands the capture
    /// controls while they are up and otherwise toggles the island. The controls
    /// cover the open page and hold collapsing off, so a plain toggle there
    /// would mark the island open behind them.
    func toggleFromShortcut() {
        guard acceptsUserInteraction else { return }
        toggle()
    }

    /// Registered whenever the island runs, including while it is away, so the
    /// shortcut's state does not flicker with the lid or the lock screen;
    /// `open` already refuses while the island is suspended. Any defaults write
    /// syncs again, so it also waits while another shortcut field is recording,
    /// as the window layout keys do.
    private func syncShortcut() {
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.notchShortcut, fallback: .notchDefault)
        let failed = !hotkey.sync(enabled: NotchSupport.holdsShortcut() && !ShortcutCapture.isCapturing,
                                  shortcut: shortcut, storageKey: DefaultsKey.notchShortcut)
        if failed != shortcutRegistrationFailed { shortcutRegistrationFailed = failed }
    }

    private func refreshModules() {
        if !NotchSupport.isTestHarness {
            // Retired Tools/Explore/Controls cannot disable the Hub root or
            // leave a stale home destination after an upgrade.
            let defaults = UserDefaults.standard
            let hiddenKey = DefaultsKey.notchHiddenModules
            let savedHidden = defaults.string(forKey: hiddenKey) ?? ""
            var hidden = Set(savedHidden.split(separator: ",").map(String.init))
            if hidden.remove("hub") != nil || hidden.contains("tools") {
                hidden.remove("tools")
                defaults.set(hidden.sorted().joined(separator: ","), forKey: hiddenKey)
            }
            let homeKey = DefaultsKey.notchHomeModule
            let savedHome = defaults.string(forKey: homeKey) ?? ""
            if ["tools", "explore", "system", NotchModule.controls.rawValue,
                NotchModule.mixer.rawValue].contains(savedHome) {
                defaults.set(NotchModule.hub.rawValue, forKey: homeKey)
            }
        }
        let updated = NotchSupport.modules()
        if modules != updated { modules = updated }
        let current = (!NotchSupport.isTestHarness && (selected == .controls || selected == .mixer)) ? .hub : selected
        let fallback = (!NotchSupport.isTestHarness && modules.contains(.hub)) ? .hub : (modules.first ?? .controls)
        let selection = modules.contains(current) ? current : fallback
        if selected != selection { selected = selection }
    }

    private func metricIsAvailable(_ metric: MetricDetailKind) -> Bool {
        MenuBarMetric.allCases.contains { $0.detailKind == metric && $0.feature.isAvailable }
    }

    func stop(restoreCapture: Bool = true) {
        // If routing is disabled while Mission Control is up, the pending
        // capture still gets its standalone preview after teardown.
        defer { deferredCapturePresentation.finish(restore: restoreCapture) }
        sessionResumeWork?.cancel(); sessionResumeWork = nil
        preferenceSyncWork?.cancel(); preferenceSyncWork = nil
        hotkey.unregister()
        if shortcutRegistrationFailed { shortcutRegistrationFailed = false }
        NotchLyricsService.shared.stop()
        NotchFileToolsService.shared.stop()
        AgentUsageService.shared.syncWithPreferences()
        guard running else { return }
        running = false
        NotchTimerService.shared.stop()
        NotchAccessoryService.shared.stop()
        NotchWatchService.shared.syncWithPreferences()

        let fallback = restoreCapture ? captureFallback : captureClose
        clearCapture()
        tearDownPresentation()
        NotchLockScreenService.shared.close()
        observers.forEach { $0.0.removeObserver($0.1) }
        observers.removeAll()
        session = NotchSessionState()
        if AppFeature.mixer.isAvailable { PreciseVolumeRollerService.shared.syncWithPreferences() }
        if AppFeature.brightness.isAvailable || NotchControlItem.keyboardLightIsSupported() { BrightnessService.shared.syncWithPreferences() }
        if AppFeature.shelf.isAvailable { ShelfService.shared.syncWithPreferences() }
        fallback?()
    }

    private func tearDownPresentation() {
        cancelRelocation()
        screenRefreshWork?.cancel(); screenRefreshWork = nil
        stopAppFullscreenMonitoring()
        nextMascotVisitWork?.cancel(); nextMascotVisitWork = nil
        mascotVisitWork?.cancel(); mascotVisitWork = nil
        mascotStepBackWork?.cancel(); mascotStepBackWork = nil
        mascotVisit = nil
        // Hiding when idle counts its quiet while again once the island is back.
        mascotTuckWork?.cancel(); mascotTuckWork = nil
        mascotStepsAside = false
        mascotInBar = false
        commandBarHeight = nil
        if showingCommandBar {
            showingCommandBar = false
            commandBarDidClose()
        }
        musicDetailVisible = false
        pageLayers.removeAll()
        clipboardPinnedOnly = false
        panel?.handleScroll = nil
        gesture = NotchGestureSupport()
        stopMenuSpaceMonitoring()
        // The screen setup starts these again when the island comes back.
        stopSystemIslandMonitoring()
        hoverWork?.cancel(); hoverWork = nil
        noticeWork?.cancel(); noticeWork = nil
        endDeparture()
        finishMusicDeparture()
        presentedMusic = nil
        trackWork?.cancel(); trackWork = nil
        heldMusic = nil
        awaitsTrackNotice = false
        subscriptions.removeAll()
        stopPower()
        stopClipboardMonitoring()
        if !session.showsLockScreen || !NotchLockScreenSupport.isEnabled() {
            NotchMusicService.shared.stop()
            NotchMusicSwipeState.shared.stopMonitoringMediaKeys()
        }
        NotchAudioLevelService.shared.stop()
        CameraPreviewService.shared.hideEmbedded()
        NotchAccessoryService.shared.suspend()
        if !session.showsLockScreen || !NotchLockScreenSupport.isEnabled() {
            NotchDownloadService.shared.stop()
            NotchCalendarService.shared.stop()
            // Agents keeps reading: it shows in the Hub and Settings without
            // the island, which may be away for a long time (its display
            // closed or disconnected). A locked Mac still pauses it.
            if session.locked { AgentUsageService.shared.pause() }
        }
        NotchNotificationService.shared.stop()
        settingsSignature = ""
        expanded = false
        // Torn down without a collapse (the Mac locking, say), the island
        // still hands the Hub back as a menu bar reading found it.
        restoreHubAfterMenuBarReading()
        peeking = false
        dragPlaceholder = false
        endFileDrop()
        fileInteractionActive = false
        heldDrag = false
        SystemNavigationState.shared.reset()
        LatticeHubService.shared.hubIslandPage = 0
        pinned = false
        notice = nil
        noticeExpanded = false
        showingSections = false
        inside = false
        _ = endMusicStripHover(leaving: true)
        endMusicStripRequest()
        hoverEmphasized = false
        hoverLean = 0
        hoverDrop = 0
        activitySelection = NotchActivitySelection()
        activityPickerMenuOpen = false
        hoverState = NotchHoverState()
        openedByHover = false
        removeEventMonitors()
        removeGestureScrollMonitors()
        stopRightClickTap()
        removeScreenEdgeClickMonitors()
        removeHiddenHoverMonitors()
        removeHoverExitMonitors()
        removePointerMonitors()
        musicTitleWork?.cancel(); musicTitleWork = nil
        capsuleMusicTitleShown = false
        closeMirrors()
        windowHost?.close()
        windowHost = nil
        // Shown again, an island that follows the pointer starts on its display.
        displayID = nil
        syncPanelKey()
        hiddenInFullscreen = false
    }

    /// Opening without a page shows what the closed island is already
    /// Opening without a page shows what the closed island is already
    /// presenting: a mirrored banner, or an activity unless the user turned
    /// that off. Otherwise the reopening preference decides.
    var defaultDestination: (module: NotchModule, sections: Bool) {
        if UserDefaults.standard.bool(forKey: DefaultsKey.notchReturnHome) {
            let saved = UserDefaults.standard.string(forKey: DefaultsKey.notchHomeModule) ?? ""
            switch NotchReopeningDestination(rawValue: saved) {
            case .explore:
                // Migrate a previously saved Explore reopening choice to Hub.
                return (modules.contains(.hub) ? .hub : (modules.first ?? .hub), false)
            case nil:
                if NotchSupport.isTestHarness {
                    let home = NotchModule(rawValue: saved) ?? .controls
                    return (modules.contains(home) ? home : modules.first ?? .controls, false)
                }
                let home = NotchModule(rawValue: saved) ?? .hub
                let resolved = (home == .controls || home == .mixer) ? .hub : home
                return (modules.contains(resolved) ? resolved : modules.first ?? .hub, false)
            }
        }
        let safeSelected = (!NotchSupport.isTestHarness && (selected == .controls || selected == .mixer)) ? .hub : selected
        let destinationModule = modules.contains(safeSelected) ? safeSelected : (modules.contains(.hub) ? .hub : (modules.first ?? .hub))
        return (destinationModule, false)
    }

    var reopeningDestination: (module: NotchModule, sections: Bool) {
        if !expanded {
            let defaults = UserDefaults.standard
            let opensActivity = defaults.object(forKey: DefaultsKey.notchOpensActivity) as? Bool ?? true
            let isHoverExpand = NotchSupport.isTestHarness
                || openedByHover
                || (defaults.bool(forKey: DefaultsKey.notchOpenOnHover) && defaults.bool(forKey: DefaultsKey.notchHoverExpands))
            if notice?.notificationID != nil, let mod = NotchModule.notifications as NotchModule?, modules.contains(mod) {
                return (mod, false)
            }
            let rawActivity = compactActivity?.module
            let resolvedActivity = (!NotchSupport.isTestHarness && (rawActivity == .controls || rawActivity == .mixer)) ? .hub : rawActivity
            if isHoverExpand && opensActivity, let activity = resolvedActivity, modules.contains(activity) {
                return (activity, false)
            }
            return defaultDestination
        }
        let safeSelected = (!NotchSupport.isTestHarness && (selected == .controls || selected == .mixer)) ? .hub : selected
        return (safeSelected, false)
    }

    var reopeningModule: NotchModule {
        reopeningDestination.module
    }

    func applyHubOpeningDestination() {
        guard !NotchSupport.isTestHarness else { return }
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: DefaultsKey.notchReturnHome) {
            let saved = defaults.string(forKey: DefaultsKey.notchHomeModule) ?? ""
            // Legacy Tools and Controls are now aliases of the single Hub
            // root. They must not retain a previously opened utility.
            if saved == NotchModule.hub.rawValue || saved.isEmpty ||
               saved == NotchModule.controls.rawValue || saved == NotchModule.mixer.rawValue ||
               saved == "tools" || saved == "explore" || saved == "system" {
                LatticeHubService.shared.activeUtility = nil
            }
        } else {
            if let recent = LatticeHubService.shared.recentUtility {
                if recent == .system {
                    SystemNavigationState.shared.reset()
                }
                LatticeHubService.shared.activeUtility = recent
            } else {
                LatticeHubService.shared.activeUtility = nil
            }
        }
    }

    func openDefault(takeFocus: Bool = true) {
        let destination = defaultDestination
        if !NotchSupport.isTestHarness, destination.module == .hub {
            applyHubOpeningDestination()
        }
        open(destination.module, takeFocus: takeFocus)
    }

    /// A compact strip opens its activity's page, as opening the island does:
    /// unless the user turned off opening the visible activity, in which case
    /// the reopening choice decides here too.
    func openActivity(_ module: NotchModule) {
        if module == .timer && !expanded {
            NotchTimerService.shared.dismissCompletedPomodoroFromStrip()
        }
        if peeking {
            open(module)
            return
        }
        let opensActivity = UserDefaults.standard.object(forKey: DefaultsKey.notchOpensActivity) as? Bool ?? true
        if opensActivity { open(module) } else { openDefault() }
    }

    /// Opens the Calendar page scrolled to the countdown's event.
    func openCountdownEvent() {
        let calendar = NotchCalendarService.shared
        calendar.revealing = calendar.countdown?.event.id
        openActivity(.calendar)
        // Hub or an app panel opened in the page's place keeps no event
        // for a later visit to Calendar.
        if !expanded || selected != .calendar || showingSections { calendar.revealing = nil }
    }

    func open(_ module: NotchModule? = nil, pinned: Bool = false, takeFocus: Bool = true,
              feedback: Bool = false,
              sections: Bool = false, // Legacy argument; Explore is retired.
              crossfadeContent: Bool = false) {
        guard NotchSupport.isEnabled(), !suspended else { return }
        // The capture controls cover the open page and hold collapsing off, so
        // an island opened now would wait behind them and open by itself once
        // they end. Like a click on the closed island, opening expands them.
        if !running || self.panel == nil { syncWithPreferences() }
        else { refreshModules() }
        guard let panel else { return }
        // A new island opening starts a new Hub paging session. Switching
        // between pages in an already expanded island must not restart it.
        if !expanded { LatticeHubService.shared.hubIslandPage = 0 }
        let reopening = reopeningDestination
        let targetModule = module.map { (!NotchSupport.isTestHarness && ($0 == .controls || $0 == .mixer)) ? .hub : $0 }
        let rawDestination = targetModule.flatMap { modules.contains($0) ? $0 : nil } ?? reopening.module
        let destination = (!NotchSupport.isTestHarness && (rawDestination == .controls || rawDestination == .mixer)) ? .hub : rawDestination
        // Dismiss a completed Timer only when entering its page.
        // A Timer that finishes while its page is already open remains visible
        // until the user explicitly presses Stop.
        let enteringTimerPage =
            destination == .timer &&
            (!expanded ||
            selected != .timer ||
            showingSections ||
            showingCommandBar)

        if enteringTimerPage, NotchTimerService.shared.session.mode == .timer, NotchTimerService.shared.session.completed {
            NotchTimerService.shared.cancel()
        }

        let closesCommandBar = showingCommandBar
        let changesPresentation = !expanded || selected != destination || closesCommandBar
            || crossfadeContent
        // To and from the Hub, pages change as its own tools do: the tiles go at
        // once and the next page fades in. A layer crossfade would show both,
        // with the glass tiles turned grey and their icons blurred.
        let pagesHub = expanded && selected != destination && !closesCommandBar && !crossfadeContent
            && (selected == .hub || destination == .hub)
        if pagesHub { holdPageTransitionSnapshot() }
        if changesPresentation, destination == .hub {
            let launcher = LatticeHubService.shared
            launcher.prepareForPresentation()
            if !expanded, !NotchSupport.isTestHarness, module == nil {
                applyHubOpeningDestination()
            }
        }
        (NSApp.delegate as? AppDelegate)?.closePopover(preservingNotch: true)
        if !expanded, modules.contains(.clipboard) { ClipboardHistoryService.shared.rememberPasteTarget() }
        if !expanded, modules.contains(.snippets) { SnippetLibraryService.shared.rememberPasteTarget() }
        panel.acceptsKeyFocus = true
        hoverState.open()
        hoverWork?.cancel()
        if !expanded {
            showsKeyboardFocus = false
        }
        // Following the closed island ends the moment it opens, before a page
        // or a capture preview under the pointer can be told the pointer left.
        // An open page is followed again only from an exit report.
        if !expanded { removeHoverExitMonitors() }
        if !expanded { takeSystemPillBeforeOpening() }
        mutatePresentation(transitionContent: !changesPresentation ? .none
                           : !expanded ? .reveal : pagesHub ? .page : .replace) {
            // Assigning a published value lays the island out again even when
            // it stays the same, as on a drop onto the page already open.
            clearHoverForOpening()
            if showingCommandBar { showingCommandBar = false }
            if selected != destination { selected = destination }
            if pinned, !self.pinned { self.pinned = true }
            if peeking { peeking = false }
            openedByHover = !takeFocus
            if !expanded {
                expanded = true
                if let windowHost, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    pageWaits = true
                    windowHost.awaitsPage = true
                }
            }
            // The open island covers a mirrored banner, and the inbox keeps
            // the message; a held one must not reappear after collapsing.
            if notice?.notificationID != nil { noticeWork?.cancel(); noticeWork = nil; notice = nil; noticeExpanded = false }
        }
        if pageWaits { bringInPage() }
        inside = windowHost?.containsHover(NSEvent.mouseLocation) == true
        installEventMonitors()
        syncVisibleConsumers()
        if takeFocus {
            // The nonactivating panel can take keys without raising other Lattice windows.
            panel.makeKey()
        }
        if feedback, changesPresentation { provideHapticFeedback() }
        if closesCommandBar { commandBarDidClose() }
    }

    /// Bare around a camera capsule, the island first takes the system's
    /// pill, which hides it, so it opens out of that pill as a widening
    /// capsule instead of from beneath it as a narrow bar.
    private func takeSystemPillBeforeOpening() {
        guard geometry.cameraCapsule, !geometry.floats, !hoverEmphasized, compactActivity == nil,
              notice == nil, !peeking, !dragPlaceholder,
              NotchHoverEmphasis.systemPill(from: closedRestingSurface.size, geometry: geometry) != nil else { return }
        hoverEmphasized = true
        refreshPresentation(animated: false)
    }

    /// Clears closed-island hover emphasis in the same presentation pass that
    /// opens the island, so the first pointer move mid-open never flips
    /// `@Published hoverEmphasized` and triggers a mid-open SwiftUI re-layout.
    private func clearHoverForOpening() {
        isCollapsing = false
        if hoverEmphasized { hoverEmphasized = false }
        hoverLean = 0
        hoverDrop = 0
    }

    /// A page made for typing (the uninstaller's search) takes the keys even
    /// when the island was opened by hovering, so typing reaches it at once.
    func takeKeyboardFocus() {
        guard expanded, acceptsUserInteraction, islandConfirmationDepth == 0 else { return }
        panel?.makeKey()
    }

    // A destructive confirmation opened from the Island owns keyboard focus
    // until it resolves. Do not close the background Island during that modal.
    private var islandConfirmationDepth = 0
    func beginIslandConfirmation() {
        if islandConfirmationDepth == 0 {
            // Guard at NSWindow.canBecomeKey, not only in Island event monitors:
            // touches, scroll and animated frame restoration can call makeKey().
            panel?.blocksKeyDuringConfirmation = true
            panel?.resignKey()
        }
        islandConfirmationDepth += 1
    }
    func endIslandConfirmation() {
        guard islandConfirmationDepth > 0 else { return }
        islandConfirmationDepth -= 1
        guard islandConfirmationDepth == 0 else { return }
        panel?.blocksKeyDuringConfirmation = false
        if let panel, panel.isVisible, expanded {
            // The alert's shared presenter tries to restore key before its
            // caller's defer executes; restore only after the guard is lifted.
            panel.acceptsKeyFocus = true
            panel.makeKey()
        }
    }

    func collapse() {
        guard islandConfirmationDepth == 0, !heldDrag else { return }
        let closeCapture = detachCaptureIfClosingOnCollapse()
        let closesCommandBar = showingCommandBar
        let wasOpen = expanded || noticeExpanded
        prepareCollapseHover(wasOpen: wasOpen)
        hoverState.close(pointerInside: windowHost?.containsHover(NSEvent.mouseLocation) == true)
        pinned = false
        clipboardPinnedOnly = false
        hoverWork?.cancel(); hoverWork = nil
        if noticeExpanded { noticeWork?.cancel(); noticeWork = nil }
        panel?.acceptsKeyFocus = false
        resignPanelKey()
        if wasOpen { windowHost?.holdCollapsingContent() }
        mutatePresentation(transitionContent: wasOpen ? .dismiss : .none) {
            if noticeExpanded { notice = nil; noticeExpanded = false }
            expanded = false
            openedByHover = false
            peeking = false
            showingSections = false
            showingCommandBar = false
        }
        // End the Hub paging session only when the whole island closes.
        // A subpage's Back button leaves this position untouched.
        LatticeHubService.shared.hubIslandPage = 0
        restoreHubAfterMenuBarReading()
        if closesCommandBar { commandBarDidClose() }
        removeEventMonitors()
        syncVisibleConsumers()
        closeCapture?()
        scheduleHoverRecheckAfterCollapse(wasOpen: wasOpen)
    }

    /// Around a camera capsule, collapsing while the pointer is still over the
    /// closed island's hover band targets the hovered closed state directly
    /// (including any upward lift) so the close animation lands there in one
    /// continuous motion.
    private func prepareCollapseHover(wasOpen: Bool) {
        let point = NSEvent.mouseLocation
        let resumeHover = wasOpen && geometry.cameraCapsule && !geometry.floats && geometry.systemPillGap == 0
            && !hiddenInFullscreen && !hiddenUntilHover
            && !defersHoverRevealForOutsideDismiss
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && closedCapsuleHoverAreaContains(point)
        hoverEmphasized = resumeHover
        hoverLean = resumeHover ? pointerLean(at: point) : 0
        hoverDrop = resumeHover ? pointerDrop(at: point) : 0
    }

    /// Clears stale `inside` state when shrinking away from the pointer, and
    /// holds `isCollapsing` until the closing spring finishes so pointer moves
    /// over the closed island area never interrupt the closing animation.
    private func scheduleHoverRecheckAfterCollapse(wasOpen: Bool) {
        inside = false
        guard wasOpen else { isCollapsing = false; return }
        isCollapsing = true
        windowHost?.whenSettled { [weak self] in
            guard let self else { return }
            self.isCollapsing = false
            guard self.geometry.cameraCapsule, !self.geometry.floats,
                  self.running, !self.suspended, !self.expanded else { return }
            let over = self.containsClosedHover(NSEvent.mouseLocation)
            if over || self.hoverEmphasized {
                self.hover(over)
            }
        }
    }

    func toggle() { expanded ? collapse() : open() }

    /// Closing the island after a menu bar reading puts the Hub back where it
    /// was. A Hub the user moved on to another tool in the meantime is theirs
    /// now and stays as they left it.
    private func restoreHubAfterMenuBarReading() {
        let launcher = LatticeHubService.shared
        // A reading opened on the island's own System page leaves its
        // selection behind; with System not open in the Hub, it is stale.
        if launcher.activeUtility != .system, SystemNavigationState.shared.selectedMetric != nil {
            SystemNavigationState.shared.reset()
        }
        if launcher.activeUtility == .appManager {
            AppManagerPanelState.resetUninstallerIfSelected()
        }
        guard let previous = hubStateBeforeMenuBarReading else { return }
        hubStateBeforeMenuBarReading = nil
        guard launcher.activeUtility == .system else { return }
        SystemNavigationState.shared.reset()
        launcher.activeUtility = previous.utility
        if let recent = previous.recent {
            UserDefaults.standard.set(recent, forKey: DefaultsKey.recentHubUtility)
        } else {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.recentHubUtility)
        }
    }

    /// The island stays on screen, so only a manual resign takes its keyboard.
    /// While Lattice stays the active app (its Settings window is open, for
    /// example), that clears just the panel's own flag: AppKit keeps the island
    /// as its key window, typing still lands there, and a later makeKey()
    /// changes nothing, so a reopened Scratchpad gets no caret. The keyboard
    /// goes back to the app's frontmost regular window on this Space, as
    /// closing a window does.
    func resignPanelKey() {
        guard let panel else { return }
        let wasKey = panel.isKeyWindow
        panel.resignKey()
        // The island never activates Lattice, but while key it held the
        // keyboard of the app in front; that app gets it back, text caret and all.
        if wasKey, let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            front.activate()
        }
        guard NSApp.keyWindow === panel,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier,
              let next = NSApp.orderedWindows.first(where: {
                  $0 !== panel && $0.isVisible && $0.isOnActiveSpace && $0.canBecomeMain
                      && String(describing: type(of: $0)) != "SettingsWindow"
              })
        else { return }
        next.makeKey()
    }

    func setMusicDetailsVisible(_ visible: Bool) {
        guard visible != musicDetailVisible else { return }
        mutatePresentation { musicDetailVisible = visible }
    }

    @discardableResult
    func showClipboard(toggle: Bool = false) -> Bool {
        guard acceptsUserInteraction, NotchSupport.routesClipboardWindow() else { return false }
        if toggle, expanded, selected == .clipboard, !showingSections, !showingCommandBar { collapse() }
        else { open(.clipboard) }
        return true
    }

    @discardableResult
    func showSnippets(toggle: Bool = false) -> Bool {
        guard acceptsUserInteraction, NotchSupport.routesSnippetsWindow() else { return false }
        if toggle, expanded, selected == .snippets, !showingSections, !showingCommandBar { collapse() }
        else { open(.snippets) }
        return true
    }

    func hover(_ entered: Bool) {
        guard running, !suspended, !hiddenAtRestInFullscreen || watchesHiddenHover else { removeHoverExitMonitors(); return }
        let point = NSEvent.mouseLocation
        let wasInside = inside
        let showedPicker = showsCompactActivityPicker
        inside = watchesHiddenHover ? hiddenHoverContains(point)
            && windowHost?.isConcealedForMissionControl == false
            : containsClosedHover(point) || pointerOverChildWindow(point) || holdsFileDrag(at: point)
        hoverState.update(pointerInside: inside)
        // The music strip names its song only while the pointer stays on the
        // island: leaving ends it, and a name left from before goes on return.
        let unnamesMusic = inside != wasInside && endMusicStripHover(leaving: !inside)
        // A full hover opening goes straight from its resting size to the page.
        // The activity picker replaces that opening and keeps its hover response.
        let hoverExpands = UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover)
            && UserDefaults.standard.bool(forKey: DefaultsKey.notchHoverExpands)
        let opensOnHover = hoverExpands && !showsCompactActivityPicker
        let clearsCapsuleHover = geometry.cameraCapsule && !geometry.floats
        let emphasize = inside && !isCollapsing && !defersHoverRevealForOutsideDismiss
            && (!hoverState.suppressed || clearsCapsuleHover) && !hiddenInFullscreen && !hiddenUntilHover
            && !expanded && !peeking && !dragPlaceholder
            && !noticeExpanded && (!opensOnHover || (clearsCapsuleHover && hoverState.suppressed))
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Around a camera capsule the emphasis leans toward the pointer, as
        // the system's own pill there does; each move is followed while it shows.
        // While fingers are actively pulling the closed island, freeze lean/drop
        // so micro pointer jitter never fights the pull stretch.
        let lean = emphasize ? (pulling ? hoverLean : pointerLean(at: point)) : 0
        let drop = emphasize ? (pulling ? hoverDrop : pointerDrop(at: point)) : 0
        let followOnly = emphasize && hoverEmphasized && showedPicker == showsCompactActivityPicker && !unnamesMusic
        if hoverEmphasized != emphasize || hoverLean != lean || hoverDrop != drop
            || showedPicker != showsCompactActivityPicker || unnamesMusic {
            hoverEmphasized = emphasize
            hoverLean = lean
            hoverDrop = drop
            // A song held on the island goes as the pointer leaves.
            if unnamesMusic { syncMenuSpaceMonitoring() }
            if !followOnly || windowHost?.updateHoverFollow(size: surfaceSize, shift: surfaceShift, lift: surfaceLift) != true {
                refreshPresentation()
            }
        }
        defer { syncHoverExitMonitoring(entered: entered, point: point) }
        // Out of sight, hidden until hover or kept out of full screen, the
        // island hears every move on screen. A timed capture still attached
        // to it hears only the pointer reaching the island's place or leaving
        // it: each move told as an entry would hold its dismissal off for as
        // long as the island stays out of sight.
        if !watchesHiddenHover { captureHover?(entered) }
        else if inside != wasInside { captureHover?(inside) }
        guard !pinned, !heldDrag, !keepsWorkingSurface else {
            hoverWork?.cancel(); hoverWork = nil
            // A dialog or menu keeps the island, not a banner the pointer left.
            if !inside { releaseNotification() }
            return
        }
        // Overlapping tracking areas can report the same presence repeatedly.
        // Keep the first deadline until the pointer actually crosses the boundary.
        if inside == wasInside, let hoverWork, !hoverWork.isCancelled { return }
        hoverWork?.cancel(); hoverWork = nil
        // The visible choices replace automatic opening while several
        // activities compete. Clicking the strip still opens its full page.
        if showsCompactActivityPicker { return }
        if inside {
            if holdsNotification, let id = notice?.notificationID { holdNotification(id); return }
            guard !defersHoverRevealForOutsideDismiss, !hoverState.suppressed,
                  (notice == nil || hiddenUntilHover), !expanded, !peeking, !dragPlaceholder,
                  UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover) else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hoverWork = nil
                // An opening that is no longer eligible keeps any following:
                // an emphasis or a picker may still show, and the next move
                // decides whether it is still needed.
                guard self.running, !self.suspended, self.inside,
                      !self.defersHoverRevealForOutsideDismiss, !self.hoverState.suppressed,
                      !self.expanded, !self.peeking, !self.pinned, !self.heldDrag, !self.keepsWorkingSurface,
                      !self.showsCompactActivityPicker,
                      (self.notice == nil || self.hiddenUntilHover), !self.dragPlaceholder,
                      UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover),
                      self.windowHost?.blocksHoverReveal() == false else { return }
                // The pointer is still where its entry was heard: the same
                // places count at the deadline as they did then.
                let point = NSEvent.mouseLocation
                let over: Bool
                if self.openSystemIslandContains(point) {
                    over = false
                } else if self.watchesHiddenHover {
                    over = self.hiddenHoverContains(point)
                } else if self.geometry.besideSystemIsland != nil {
                    over = self.besideColumnContains(point)
                } else {
                    var hoverGeometry = self.geometry
                    hoverGeometry.surfaceShift = self.surfaceShift
                    hoverGeometry.surfaceLift = self.surfaceLift
                    over = hoverGeometry.contains(point, in: self.surfaceSize)
                }
                guard over else { return }
                // Following the closed island ends as it opens or peeks.
                self.removeHoverExitMonitors()
                if UserDefaults.standard.bool(forKey: DefaultsKey.notchHoverExpands) {
                    self.open(takeFocus: false, feedback: true)
                } else {
                    self.mutatePresentation(transitionContent: .none) { self.peeking = true }
                    self.provideHapticFeedback()
                }
            }
            hoverWork = work
            let delay = NotchSupport.sanitizedHoverDelay(UserDefaults.standard.double(forKey: DefaultsKey.notchHoverDelay))
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        } else if holdsNotification
                    || NotchSupport.closesOnPointerExit(expanded: expanded, peeking: peeking, openedByHover: openedByHover) {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hoverWork = nil
                guard self.running, !self.suspended, !self.inside,
                      self.windowHost?.containsHover(NSEvent.mouseLocation) != true,
                      !self.pointerOverChildWindow(NSEvent.mouseLocation),
                      !self.holdsFileDrag(at: NSEvent.mouseLocation) else { return }
                self.releaseNotification()
                guard !self.pinned, !self.heldDrag, !self.keepsWorkingSurface,
                      !AssistiveKeyboard.ownsCocoaPoint(NSEvent.mouseLocation),
                      NotchSupport.closesOnPointerExit(expanded: self.expanded, peeking: self.peeking, openedByHover: self.openedByHover) else { return }
                self.collapse()
            }
            hoverWork = work
            let delay = NotchSupport.closeDelay()
            DispatchQueue.main.asyncAfter(deadline: .now() + (expanded || noticeExpanded ? delay : 0.12), execute: work)
        }
    }

    /// AppKit reports hover from the mouse moves it receives, and those can
    /// stop while the pointer crosses the transparent margin around the
    /// floating controls. One can even carry another window's coordinates.
    /// An exit can then arrive with the pointer still in that margin and be
    /// the last report. From such an exit until AppKit reports the pointer
    /// again, every move is checked here, so leaving still closes the island.
    /// The closed island's hover emphasis has the same gap, and worse: a fast
    /// pass up through the top edge to a display above can report its exit
    /// while the pointer still touches the island, or no exit at all. So while
    /// the emphasis shows or hover waits for an opening or reentry after an
    /// explicit close, moves are followed. A pointer at rest costs nothing.
    private func syncHoverExitMonitoring(entered: Bool, point: CGPoint) {
        // A timed capture stays attached to the closed island until its timer
        // ends, and each followed move would tell it the pointer left, which
        // restarts its dismissal under a pointer that came back to reopen it.
        let followsClosedHover = inside && !expanded && !peeking && notice == nil
            && (hoverWork?.isCancelled == false
                || hoverState.suppressed && UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover))
        // The music strip's name, or a song paused from its button, lasts
        // until the pointer leaves, with or without an emphasis to follow.
        let keepsMusicStrip = musicStripNamed || musicStripHeldSong != nil
        let watching = ((hoverEmphasized || followsClosedHover || keepsMusicStrip) && captureHover == nil
                || !entered && NotchSupport.closesOnPointerExit(expanded: expanded, peeking: peeking, openedByHover: openedByHover))
            && !pinned && !heldDrag && !hiddenUntilHover && !keepsWorkingSurface
            // Once watching, a pointer that leaves and slips back unreported is still seen.
            && (!hoverExitMonitors.isEmpty || containsClosedHover(point))
        guard watching else { removeHoverExitMonitors(); return }
        guard hoverExitMonitors.isEmpty else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let token = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            self?.hover(false)
        }) { hoverExitMonitors.append(token) }
        if let token = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            self?.hover(false)
            return event
        }) { hoverExitMonitors.append(token) }
    }

    private func removeHoverExitMonitors() {
        hoverExitMonitors.forEach(NSEvent.removeMonitor)
        hoverExitMonitors.removeAll()
    }

    /// A mirrored banner the pointer can hold: on screen and not covered.
    /// Hidden mode keeps its notices out of reach, as the surface is not shown.
    private var holdsNotification: Bool {
        notice?.notificationID != nil && noticeCanPresent && !hiddenUntilHover
    }

    /// A mirrored banner waits under the pointer, as the native one does, and
    /// a deliberate hover opens its whole message in place.
    private func holdNotification(_ id: UUID) {
        noticeWork?.cancel(); noticeWork = nil
        guard !noticeExpanded, !hoverState.suppressed,
              UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hoverWork = nil
            guard self.running, !self.suspended, self.inside, !self.hoverState.suppressed, !self.pinned, !self.heldDrag,
                  !self.keepsWorkingSurface, self.holdsNotification, self.notice?.notificationID == id, !self.noticeExpanded,
                  UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover),
                  self.geometry.contains(NSEvent.mouseLocation, in: self.surfaceSize) else { return }
            self.mutatePresentation(transitionContent: .reveal) { self.peeking = false; self.noticeExpanded = true }
            self.provideHapticFeedback()
        }
        hoverWork = work
        let delay = NotchSupport.sanitizedHoverDelay(UserDefaults.standard.double(forKey: DefaultsKey.notchHoverDelay))
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Leaving closes an opened preview; a banner that was only held gets its
    /// full time again, so a quick pass over it never cuts it short.
    private func releaseNotification() {
        guard let notice, notice.notificationID != nil else { return }
        if noticeExpanded { dismissNotice() }
        else if noticeWork == nil { scheduleNoticeDismissal(after: notice.event.duration) }
    }

    private func syncNoticeWithPreferences() {
        guard let notice else { return }
        if !NotchSupport.routes(notice.event) || (notice.notificationID != nil && hiddenUntilHover) {
            dismissNotice()
        }
    }

    /// A held banner lost its timer; once nothing holds it, it gets its time.
    private func restartNoticeDismissalIfHeld() {
        guard let notice, noticeWork == nil else { return }
        scheduleNoticeDismissal(after: notice.event.duration)
    }

    private func scheduleNoticeDismissal(after duration: TimeInterval) {
        noticeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.dismissNotice() }
        noticeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    /// The floating pad's shortcuts work on its page too. From the list,
    /// Command-W closes the island the way it hides the pad.
    private func handleScratchpadKey(_ event: NSEvent) -> Bool {
        guard selected == .scratchpad, !showingSections else { return false }
        let pad = ScratchpadService.shared
        let commandOnly = event.modifierFlags.intersection([.command, .control, .option]) == .command
        let shift = event.modifierFlags.contains(.shift)
        guard let action = ScratchpadFocusedShortcut.action(charactersIgnoringModifiers: event.charactersIgnoringModifiers,
                                                               commandOnly: commandOnly,
                                                               shift: shift,
                                                               canCreatePad: pad.canCreatePad,
                                                               showsNotes: pad.showsNotes) else {
            // With no room left, the keys still belong to the pad, not the text.
            return commandOnly && !shift && ["t", "n"].contains(event.charactersIgnoringModifiers?.lowercased())
        }
        switch action {
        case .createPad: pad.createPad(defaultName: FeatureStrings.scratchpad(L10n.shared.language).pageTitle)
        case .showNotes: pad.showNotes()
        case .search: pad.requestSearch()
        case .hidePad: collapse()
        case .find: requestScratchpadFind(.showFindInterface)
        case .findNext: requestScratchpadFind(.nextMatch)
        case .findPrevious: requestScratchpadFind(.previousMatch)
        }
        return true
    }

    /// The editor lives in the view, so the request goes out as a serial and
    /// the view reads which of the finder's actions it was for.
    private func requestScratchpadFind(_ action: NSTextFinder.Action) {
        scratchpadFindAction = action
        scratchpadFindSerial += 1
    }

    private func handleClipboardPasteKey(_ event: NSEvent) -> Bool {
        guard selected == .clipboard, !showingSections else { return false }
        let commandOnly = event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command
        guard let index = NotchClipboardPastePress.index(keyCode: event.keyCode, commandOnly: commandOnly)
        else { return false }
        clipboardPastePress = NotchClipboardPastePress(serial: (clipboardPastePress?.serial ?? 0) &+ 1, index: index)
        return true
    }

    func activateQuickAction(_ action: NotchQuickAction) {
        guard NotchSupport.isEnabled(), action.isAvailable() else { return }
        switch action {
        case .explore: select(.hub) // Legacy Quick Access action
        case .settings: openSettings()
        case .pin: pinned.toggle()
        case .module(let module):
            if module == .watch, NotchWatchSupport.destination(origin: .dynamicIsland) != .dynamicIsland {
                perform { ScreenCaptureService.shared.captureForWatcher(fromShortcut: false, origin: .floatingWindow) }
            } else {
                select(module)
            }
        case .control(let item):
            switch item {
            case .keepAwake: KeepAwakeManager.shared.toggle()
            case .microphone: MicMuteService.shared.toggle()
            case .screenshot: perform { ScreenshotService.shared.capture() }
            case .recording: perform { ScreenRecorderService.shared.toggle() }
            case .speedTest: showMetricFromMenuBar(.network)
            case .mixer: select(.hub)
            case .music: select(.music)
            case .timer: select(.timer)
            case .calendar: select(.calendar)
            case .commandBar: if AppFeature.commandBar.isAvailable { perform { CommandBarService.shared.show() } }
            case .scratchpad: openScratchpad()
            case .volume, .brightness, .keyboardLight: select(.hub)
            }
        case .utility(let tool):
            switch tool {
            case .recentCaptures:
                RecentCaptureService.shared.showHistoryWindow(origin: .dynamicIsland)
            case .shelf:
                if let module = tool.islandModule(availableModules: modules) { select(module) }
                else { perform { ShelfService.shared.summon() } }
            case .textSnippets:
                if SnippetPresentationRouting.opensInIsland(origin: .dynamicIsland),
                   let module = tool.islandModule(availableModules: modules) { select(module) }
                else { perform { SnippetLibraryService.shared.show(origin: .dynamicIsland) } }
            case .system, .deviceControls, .windowLayout, .media, .urlCleaner,
                 .appManager, .cleaner, .killProcess, .wallpaper, .videoDownloader:
                let item = tool.hubItem
                if item == .system { SystemNavigationState.shared.reset() }
                LatticeHubService.shared.opensUtilityDirectly = false
                let alreadyOnHub = expanded && selected == .hub && !showingSections && !showingCommandBar
                if !alreadyOnHub {
                    if captureContent != nil {
                        let close = captureClose
                        clearCapture()
                        close?()
                    }
                    LatticeHubService.shared.activeUtility = item
                    open(.hub)
                } else {
                    LatticeHubService.shared.activeUtility = item
                }
            }
        case .quickControl(let control):
            control.hubControl.run(onDismiss: { [weak self] in self?.collapse() }, fromNotch: true)
        }
    }

    func select(_ module: NotchModule) {
        let target = (!NotchSupport.isTestHarness && (module == .controls || module == .mixer)) ? .hub : module
        guard modules.contains(target) else { return }
        if target != .captures, captureContent != nil {
            let close = captureClose
            clearCapture()
            close?()
        }
        if target == .hub {
            // Already open on a Hub utility: closing the utility pages back to
            // All Tools in one pass without a redundant `open(.hub)` refresh.
            if expanded, selected == .hub, !showingSections, !showingCommandBar,
               LatticeHubService.shared.activeUtility != nil {
                LatticeHubService.shared.closeUtility()
                return
            }
            LatticeHubService.shared.closeUtility()
        }
        open(target)
    }

    /// The pad stays in the island unless its settings open it in its window.
    func openScratchpad() {
        if IslandPageRouting.scratchpad.opensInIsland(origin: .dynamicIsland), showScratchpad() { return }
        perform { ScratchpadService.shared.show(origin: .dynamicIsland) }
    }

    @discardableResult
    func showScratchpad(toggle: Bool = false) -> Bool {
        guard NotchSupport.routesScratchpad(), acceptsUserInteraction else { return false }
        // Without a regular window to take the keyboard back, resignPanelKey()
        // leaves AppKit keeping the island as its key window while the panel's
        // own flag is clear. AppKit's record still means the island has the keyboard.
        if toggle, expanded, selected == .scratchpad, !showingSections, !showingCommandBar,
           let panel, panel.isKeyWindow || NSApp.keyWindow === panel { collapse() }
        else { open(.scratchpad) }
        return true
    }

    func openQuickPanel(toggle: Bool = false) -> Bool {
        guard NotchSupport.routesQuickPanel(), acceptsUserInteraction else { return false }
        if LatticeHubService.shared.isVisible {
            LatticeHubService.shared.hide()
        }
        if toggle, expanded, selected == defaultDestination.module, !showingSections,
           !showingCommandBar { collapse() }
        else {
            if !NotchSupport.isTestHarness {
                openDefault()
            } else {
                open(.hub)
            }
        }
        return true
    }

    func openShelf() -> Bool {
        guard NotchSupport.routesShelf(), acceptsUserInteraction else { return false }
        open(.files)
        return true
    }

    /// A menu bar reading's click: the island opens on the Hub with System
    /// at that reading, the same place stepping in through the Hub's System
    /// tool reaches, so it is sized the same way. A second click on the same
    /// reading closes it.
    /// What the Hub showed, and remembered as its last tool, before a menu
    /// bar reading took it over. Put back when the island closes, so a
    /// reading's one-off view never becomes the Hub's last place.
    private var hubStateBeforeMenuBarReading: (utility: LatticeHubItem?, recent: String?)?

    func showMetricFromMenuBar(_ metric: MetricDetailKind) {
        guard metricIsAvailable(metric) else { return }
        let launcher = LatticeHubService.shared
        let navigation = SystemNavigationState.shared
        if expanded, selected == .hub, launcher.activeUtility == .system,
           navigation.selectedMetric == metric, !showingCommandBar {
            collapse()
            return
        }
        guard modules.contains(.hub), LatticeHubItem.system.isAvailable() else { return }
        if hubStateBeforeMenuBarReading == nil {
            hubStateBeforeMenuBarReading = (launcher.activeUtility,
                                            UserDefaults.standard.string(forKey: DefaultsKey.recentHubUtility))
        }
        // A floating Hub left open would hide as the island takes focus and
        // take the shared System state with it, so it goes first.
        if launcher.isVisible { launcher.hide() }
        navigation.selectMetric(metric)
        launcher.opensUtilityDirectly = false
        launcher.activeUtility = .system
        open(.hub)
        refreshPresentation(transitionContent: .page)
    }

    /// Back-stack navigation for page/detail flows; the Island's Escape
    /// shortcut now uses collapse() directly instead of this helper.
    private func stepBack() {
        // Edit mode ends only through the explicit Done control; an accidental
        // Escape or click-away must not discard an in-progress rearrangement.
        if selected == .hub && LatticeHubService.shared.isEditing { return }
        guard !heldDrag else { return }
        if let custom = customBackAction, custom() { return }
        if selected == .hub, let utility = LatticeHubService.shared.activeUtility {
            if utility == .deviceControls, DeviceControlsNavigationState.shared.currentSubpage == .appVolumes {
                DeviceControlsNavigationState.shared.currentSubpage = .main
            } else if utility == .system, SystemNavigationState.shared.selectedMetric != nil {
                // The speed-test subpage backs out to Network, not Hub home.
                // Also works before the SwiftUI custom back action is installed.
                let navigation = SystemNavigationState.shared
                if navigation.showingSpeedTest {
                    SpeedTest.shared.cancel()
                    navigation.showingSpeedTest = false
                } else {
                    navigation.reset()
                }
            } else {
                if utility == .deviceControls {
                    DeviceControlsNavigationState.shared.resetSubpage()
                }
                if utility == .system {
                    SystemNavigationState.shared.reset()
                }
                LatticeHubService.shared.closeUtility()
            }
        } else if let close = pageLayers[selected] {
            close()
        } else {
            collapse()
        }
    }

    /// A page reports the layer it shows over its content with how to close
    /// it, and nil once the layer or the page is gone.
    func setPageLayer(_ module: NotchModule, close: (() -> Void)?) {
        pageLayers[module] = close
    }

    func provideHapticFeedback(pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment) {
        guard acceptsUserInteraction, panel?.isVisible == true, NotchSupport.usesHapticFeedback() else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    /// Provides gentle tactile impulse by firing level 3 actuation on Force Touch trackpads.
    func provideStrongHapticFeedback() {
        guard acceptsUserInteraction, NotchSupport.usesHapticFeedback() else { return }
        TrackpadActuator.shared.actuate(waveform: 3) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    func fileDragChanged(_ active: Bool, internalDrag: Bool = false) {
        let followed = followsFileDrag
        followsFileDrag = active && !internalDrag
        // Whatever else changed meanwhile, the island does not stay unseen.
        if !active, steppedAside { comeBack() }
        guard running, !suspended, internalDrag || NotchSupport.routesShelf() else { return }
        // Every click in another app ends a gesture too, with nothing to undo.
        guard active || followed || internalDrag || heldDrag || dragPlaceholder else { return }
        heldDrag = active && internalDrag
        if !heldDrag { shelfDragExitWork?.cancel(); shelfDragExitWork = nil }
        // Every move of the drag reports here, and the hint is already up
        // after the first.
        if active, !internalDrag, !expanded, !dragPlaceholder || peeking, NotchSupport.revealsShelfDrag() {
            mutatePresentation { dragPlaceholder = true; peeking = false }
        } else if !active {
            fileDragCatchWork?.cancel(); fileDragCatchWork = nil
            if dragPlaceholder { mutatePresentation { dragPlaceholder = false } }
            // A drop reaches the island after the button that ends the drag.
            if followed {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    guard let self, !self.followsFileDrag else { return }
                    self.endFileDrop()
                }
            }
            inside = windowHost?.containsHover(NSEvent.mouseLocation) == true
            if !inside, !pinned { hover(false) }
        }
        if followsFileDrag { followFileDrag(at: NSEvent.mouseLocation) }
        // The companion in the drop hint watches the file come.
        if active, dragPlaceholder, NotchMascotSupport.isEnabled() {
            NotificationCenter.default.post(name: .notchMascotDragMoved, object: nil)
        }
    }

    /// The island catches a file that comes near its offer, not only one held
    /// right over it, and stays open until the file is clearly gone again.
    private func followFileDrag(at point: CGPoint) {
        if expanded {
            fileDragCatchWork?.cancel(); fileDragCatchWork = nil
            hover(false)
            return
        }
        // Closed again on the way: what it offered went with the page.
        if pendingFileDrop == nil, offeredFileDrop != nil { _ = clearFileDrop() }
        guard dragPlaceholder, pendingFileDrop == nil, fileDragArea.contains(point) else {
            fileDragCatchWork?.cancel(); fileDragCatchWork = nil
            return
        }
        guard fileDragCatchWork == nil else { return }
        // A file only passing by does not open it.
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.fileDragCatchWork = nil
            let pasteboard = NSPasteboard(name: .drag)
            guard self.followsFileDrag, self.dragPlaceholder, !self.expanded, self.pendingFileDrop == nil,
                  self.fileDragArea.contains(NSEvent.mouseLocation),
                  self.canAcceptFilePayload(pasteboard) else { return }
            self.scheduleFileDrop(pasteboard)
        }
        fileDragCatchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    /// The island as it is or is becoming, and some room around it.
    private var fileDragArea: CGRect {
        let size = surfaceSize, screen = geometry.screen
        return CGRect(x: screen.midX + surfaceShift - size.width / 2, y: screen.maxY - size.height,
                      width: size.width, height: size.height)
            .insetBy(dx: -NotchLayout.fileDragReach, dy: -NotchLayout.fileDragReach)
    }

    private func holdsFileDrag(at point: CGPoint) -> Bool {
        followsFileDrag && expanded && fileDragArea.contains(point)
    }

    /// The file left the island itself. Close by, it is still being aimed.
    private func fileDropLeft() {
        pendingFileDrop = nil
        if holdsFileDrag(at: NSEvent.mouseLocation) {
            if targetsMediaDrop { targetsMediaDrop = false }
            if targetsEditorDrop { targetsEditorDrop = false }
            return
        }
        endFileDrop()
        hover(windowHost?.contains(NSEvent.mouseLocation) == true)
    }

    /// The drag is over: the island closes unseen and shows again closed.
    private func comeBack() {
        steppedAside = false
        heldDrag = false
        collapse()
        windowHost?.whenSettled { [weak self] in
            guard let self, !self.steppedAside else { return }
            self.windowHost?.setSteppedAside(false)
        }
    }

    /// The window was called for while a file is dragged, and one place to
    /// drop it is enough: the island takes its own offer back.
    func makeWayForShelfWindow() {
        guard running else { return }
        fileDragChanged(false)
        if expanded, !pinned, !keepsWorkingSurface { collapse() }
    }

    /// A tile dragged out of the island's shelf is usually headed for
    /// something the open island covers, such as a browser's tabs. Once it
    /// stays out for the close delay, the island goes for the rest of the
    /// drag, unless it is pinned; coming back in first keeps it open. Closing
    /// takes the time of several frames, which would hold the dragged picture
    /// up, so until the drop it is only out of sight.
    func shelfDragMoved(to point: CGPoint) {
        // AppKit reports every move of the drag, so the cheap checks go first.
        guard heldDrag, expanded, !steppedAside, !pinned, windowHost?.containsHover(point) != true,
              !pointerOverChildWindow(point), !keepsWorkingSurface else {
            shelfDragExitWork?.cancel(); shelfDragExitWork = nil
            return
        }
        guard shelfDragExitWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.shelfDragExitWork = nil
            guard self.heldDrag, self.expanded, !self.pinned, !self.keepsWorkingSurface,
                  self.windowHost?.containsHover(NSEvent.mouseLocation) != true,
                  !self.pointerOverChildWindow(NSEvent.mouseLocation) else { return }
            self.steppedAside = true
            self.windowHost?.setSteppedAside(true)
        }
        shelfDragExitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NotchSupport.closeDelay(), execute: work)
    }

    func deferCaptureUntilMissionControlRestores(id: UUID, present: @escaping () -> Void) -> Bool {
        guard running, !suspended, windowHost?.isConcealedForMissionControl == true else { return false }
        deferredCapturePresentation.enqueue(id: id, action: present)
        return true
    }

    func cancelDeferredCapturePresentation(id: UUID) {
        deferredCapturePresentation.cancel(id: id)
    }

    func resumeDeferredCaptureIfReady() {
        guard deferredCapturePresentation.hasPending, acceptsUserInteraction else { return }
        deferredCapturePresentation.restore()
    }

    private func missionControlDidConceal() {
        trackWork?.cancel()
        trackWork = nil
        releaseTrackHold()
        if notice != nil {
            dismissNotice()
        }
        if !pinned, !keepsWorkingSurfaceOnOutsideClick {
            collapse()
        }
        if !LatticeHubService.shared.effectivelyPinned {
            LatticeHubService.shared.hide()
        }
    }

    private func missionControlDidRestore() {
        // Read the landed Space before choosing island vs floating fallback.
        fullscreenEnvironmentDidChange()
        hover(windowHost?.containsHover(NSEvent.mouseLocation) == true)
        // A pointer that crossed displays during Mission Control is followed now.
        schedulePointerFollow()
        resumeDeferredCaptureIfReady()
    }

    func prepareForSettings() {
        // Settings is an explicit navigation request, including during an internal drag.
        heldDrag = false
        dragPlaceholder = false
        guard running else {
            hoverState.close(pointerInside: true)
            return
        }
        dismissForOutsideClick()
        hoverState.close(pointerInside: true)
    }

    func openSettings() {
        // Finish the Island dismissal before Settings activates the app.
        prepareForSettings()
        let show = {
            SettingsRouter.shared.request(FeatureSettingsDestination(.notch))
            (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
        }
        if let windowHost { windowHost.whenSettled(show) }
        else { DispatchQueue.main.async(execute: show) }
    }

    /// Opens the Dynamic Island settings on one section's options.
    func openSettings(showing module: NotchModule) {
        SettingsRouter.shared.notchModule = module
        openSettings()
    }

    func perform(collapsing: Bool = true, _ action: @escaping () -> Void) {
        if collapsing { collapse() }
        if let windowHost { windowHost.whenSettled(action) }
        else { DispatchQueue.main.async(execute: action) }
    }

    func canAcceptFileDrop(_ pasteboard: NSPasteboard) -> Bool {
        // Leave file drags to the open media card as they cross the island's
        // edge. The Files page keeps its own Shelf / Optimize destination.
        acceptsUserInteraction
            && !(directMediaDropWorkspace != nil && pasteboard.types?.contains(.fileURL) == true)
            && (canDropOnShelf || AppFeature.screenshot.isAvailable || AppFeature.screenRecorder.isAvailable
                || AppFeature.diskImageInstaller.isAvailable || AppFeature.uninstaller.isAvailable)
    }

    var canDropOnShelf: Bool {
        modules.contains(.files) && AppFeature.shelf.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.shelfEnabled)
    }

    private func canAcceptFilePayload(_ pasteboard: NSPasteboard) -> Bool {
        guard canAcceptFileDrop(pasteboard),
              !ShelfPasteboardSupport.isReorderDrag((pasteboard.types ?? []).map(\.rawValue)) else { return false }
        let urls = MediaEditorFileSupport.urls(from: pasteboard)
        if MediaEditorFileOpener.shared.canOpen(urls) || NotchAppDrop(urls: urls) != nil { return true }
        return canDropOnShelf && !ShelfService.shared.isInternalDragActive
            && ShelfService.shared.canAcceptPasteboard(pasteboard)
    }

    /// Opening lays out a whole page, and the app dragging the file waits for
    /// an answer meanwhile. The answer goes first, then the island takes its
    /// place around the camera, and then the page opens, each in a frame of
    /// its own.
    private func scheduleFileDrop(_ pasteboard: NSPasteboard) {
        pendingFileDrop = pasteboard
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingFileDrop != nil else { return }
            if !self.expanded { self.inOnePass { self.takeSystemPillBeforeOpening() } }
            DispatchQueue.main.async { [weak self] in self?.beginPendingFileDrop() }
        }
    }

    private func beginPendingFileDrop() {
        guard let pasteboard = pendingFileDrop else { return }
        pendingFileDrop = nil
        inOnePass { beginFileDrop(pasteboard) }
    }

    /// SwiftUI lays out what is waiting whenever a change arrives under a
    /// different transaction, so everything a drop changes shares the one the
    /// presentation uses.
    private func inOnePass<T>(_ change: () -> T) -> T {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        return withTransaction(transaction, change)
    }

    func beginFileDrop(_ pasteboard: NSPasteboard) {
        guard canAcceptFileDrop(pasteboard) else { return }
        // The same drag, back over a page that still offers what it takes.
        if expanded, offeredFileDrop == pasteboard.changeCount { return }
        offeredFileDrop = pasteboard.changeCount
        let urls = MediaEditorFileSupport.urls(from: pasteboard)
        editorDropAvailable = MediaEditorFileOpener.shared.canOpen(urls)
        optimizationDropAvailable = canDropOnShelf && NotchFileToolsService.shared.mediaDropContent(for: pasteboard) != nil
        appDrop = NotchAppDrop(urls: urls)
        choosingFileDropDestination = editorDropAvailable || optimizationDropAvailable || appDrop != nil
        targetsMediaDrop = false
        targetsEditorDrop = false
        // Without the Shelf the whole island is the install or uninstall zone.
        targetsAppDrop = appDrop != nil && !canDropOnShelf
        // The destinations take the place of an open page softly.
        open(canDropOnShelf ? .files : .captures, takeFocus: false,
             crossfadeContent: expanded && choosingFileDropDestination)
    }

    @discardableResult
    func updateFileDrop(at point: CGPoint) -> Bool {
        let area = NotchFileToolsSupport.mediaDropArea(in: expandedGeometry, size: surfaceSize)
        if appDrop != nil {
            let targeted = !canDropOnShelf || area.contains(point)
            if targetsAppDrop != targeted { targetsAppDrop = targeted }
            return targeted || canDropOnShelf
        }
        let right = choosingFileDropDestination && area.contains(point)
        let editor = right && editorDropAvailable && (!optimizationDropAvailable || point.y >= area.midY)
        let targeted = right && optimizationDropAvailable && !editor
        if targetsMediaDrop != targeted { targetsMediaDrop = targeted }
        if targetsEditorDrop != editor { targetsEditorDrop = editor }
        return editor || (targeted ? NotchFileToolsService.shared.canAcceptMediaDrop : canDropOnShelf)
    }

    func endFileDrop() {
        if clearFileDrop(), acceptsUserInteraction { refreshPresentation(transitionContent: .replace) }
    }

    /// True when the page stops offering destinations, which changes its size.
    private func clearFileDrop() -> Bool {
        let changed = choosingFileDropDestination
        // Setting it is a change to SwiftUI even when it is unset already.
        if offeredFileDrop != nil { offeredFileDrop = nil }
        if changed { choosingFileDropDestination = false }
        if targetsMediaDrop { targetsMediaDrop = false }
        if targetsEditorDrop { targetsEditorDrop = false }
        if editorDropAvailable { editorDropAvailable = false }
        if optimizationDropAvailable { optimizationDropAvailable = false }
        if appDrop != nil { appDrop = nil }
        if targetsAppDrop { targetsAppDrop = false }
        return changed
    }

    /// Installs a dropped disk image with the usual prompt, or opens the App
    /// Manager's uninstaller on a dropped app (also one dropped on Lattice's
    /// icon).
    func perform(_ drop: NotchAppDrop) {
        heldDrag = false
        dragPlaceholder = false
        switch drop {
        case let .install(url):
            collapse()
            DiskImageInstallerService.shared.open(diskImage: url)
        case let .uninstall(url):
            MainActor.assumeIsolated { AppManagerPanelState.shared.tab = .uninstaller }
            AppUninstaller.shared.select(appURL: url)
            guard modules.contains(.hub), LatticeHubItem.appManager.isAvailable() else {
                collapse()
                SettingsRouter.shared.request(AppFeature.uninstaller.settingsDestination)
                (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
                return
            }
            let launcher = LatticeHubService.shared
            if launcher.isVisible { launcher.hide() }
            launcher.opensUtilityDirectly = false
            launcher.activeUtility = .appManager
            open(.hub)
            refreshPresentation(transitionContent: .page)
        }
    }

    func keepFileInteractionOpen(_ active: Bool) {
        fileInteractionActive = active
        hover(false)
    }

    func accept(_ pasteboard: NSPasteboard) -> Bool {
        defer { endFileDrop() }
        guard canAcceptFileDrop(pasteboard) else { return false }
        if let appDrop, targetsAppDrop {
            perform(appDrop)
            return true
        }
        let editor = choosingFileDropDestination && targetsEditorDrop
        let optimize = choosingFileDropDestination && targetsMediaDrop
        let accepted = editor ? MediaEditorFileOpener.shared.open(MediaEditorFileSupport.urls(from: pasteboard)) : optimize
            ? NotchFileToolsService.shared.openMediaDrop(pasteboard)
            : canDropOnShelf && ShelfService.shared.acceptDrop(pasteboard: pasteboard)
        if accepted {
            heldDrag = false
            if dragPlaceholder { dragPlaceholder = false }
            // Opening presents the page once, at the size it has without the
            // destinations; clearing them afterwards would lay it out twice.
            let offered = !editor && clearFileDrop()
            if canDropOnShelf, !optimize { NotchFileToolsService.shared.hideMedia() }
            if !editor { open(.files, crossfadeContent: offered && expanded) }
            // A little hop for the file it watched come in, once the island rests again.
            reactMascot(.celebrate, patience: 30)
        }
        return accepted
    }

    @discardableResult
    func show(_ incoming: NotchNotice) -> Bool {
        guard showsIndicators, NotchSupport.routes(incoming.event),
              NotchSupport.shouldReplace(notice?.event, with: incoming.event, held: noticeExpanded) else { return false }
        noticeWork?.cancel(); noticeWork = nil
        var incoming = incoming
        if incoming.notification != nil, let shown = notice, shown.notification != nil, noticeCanPresent, !noticeExpanded {
            incoming.minimumWings = shown.wings(in: geometry)
        }
        let keepsPreview = noticeExpanded && incoming.notificationID != nil
            && windowHost?.containsHover(NSEvent.mouseLocation) == true
        // Slider and key bursts only replace the displayed value. They never
        // restart a window resize or enqueue another layout animation.
        let isMusicTrackNotice = incoming.event == .track && compactActivity == .music
        let transition: NotchContentTransition = !noticeCanPresent ? .none
            : isMusicTrackNotice ? .none
            : notice == nil ? .reveal : notice?.event != incoming.event || noticeExpanded ? .replace : .none
        let mascotFrom = mascotNoticeBridgeStart(for: incoming)
        // The same notice with a new reading only fits its width, steadily.
        noticeFitsInPlace = noticeCanPresent && !noticeExpanded && !keepsPreview && notice?.event == incoming.event
        mutatePresentation(transitionContent: transition) {
            notice = incoming
            noticeExpanded = keepsPreview
        }
        if let mascotFrom { bridgeMascotIntoNotice(incoming, from: mascotFrom) }
        // A banner arriving under the pointer is held at once, whether the
        // pointer was already inside or an opening was pending.
        if let id = incoming.notificationID, holdsNotification, windowHost?.containsHover(NSEvent.mouseLocation) == true {
            hoverWork?.cancel(); hoverWork = nil
            inside = true
            holdNotification(id)
        } else {
            scheduleNoticeDismissal(after: incoming.event.duration)
        }
        return true
    }

    /// The strip keeps its outgoing button until another notice or page takes its place.
    var stripNotice: NotchNotice? {
        notice ?? (expanded || peeking ? nil : departingNotice)
    }

    func activateNotice(_ selectedNotice: NotchNotice, fromEdgePress: Bool = false) {
        guard acceptsSystemFeedback, noticeCanPresent, NotchSupport.routes(selectedNotice.event) else { return }
        let shown = stripNotice
        guard shown?.clickTarget == selectedNotice.clickTarget
            || (fromEdgePress && shown == nil) else { return }
        if let id = selectedNotice.notificationID {
            guard NotchNotificationService.shared.openingID == nil else { return }
            // The pointer stays where the banner was; like a click on the
            // island itself, this must not turn into a hover opening.
            settleNotificationHover()
            NotchNotificationService.shared.open(id) { [weak self] result in
                guard let self, self.acceptsSystemFeedback, self.noticeCanPresent, NotchSupport.routes(selectedNotice.event),
                      self.stripNotice == nil || self.stripNotice?.notificationID == id else { return }
                if self.notice?.notificationID == id { self.dismissNotice() }
                if result == .unavailable || result == .uncertain { self.open(.notifications) }
            }
            return
        }
        if selectedNotice.event == .accessory {
            openAccessoryNotice()
        } else {
            open(selectedNotice.event == .download ? .downloads : selectedNotice.event == .timer ? .timer
                 : selectedNotice.event == .systemNotification ? .notifications
                 : selectedNotice.event == .clipboard ? .clipboard : selectedNotice.event == .agents ? .agents
                 : selectedNotice.event == .track ? .music : selectedNotice.event == .microphone ? .mixer
                 : selectedNotice.event == .watch ? .watch : .controls)
        }
        // The notice grows into the page it led to, and stays gone after it closes.
        if expanded, (notice ?? departingNotice)?.clickTarget == selectedNotice.clickTarget { dismissNotice() }
    }

    private func openAccessoryNotice() {
        if metricIsAvailable(.connectedDevices), modules.contains(.hub), LatticeHubItem.system.isAvailable() {
            showMetricFromMenuBar(.connectedDevices)
        } else {
            open(.hub)
        }
    }

    /// Skipping through songs, or a title that lands before its artist, shows
    /// one notice for where playback settles. Until then the compact strip
    /// keeps the song it showed.
    private func scheduleTrackNotice() {
        trackWork?.cancel()
        if heldMusic == nil, let presentedMusic { heldMusic = presentedMusic }
        // With no song on the strip, as after a long gap between songs, the
        // new one waits too, so the notice is still where it first appears.
        if heldMusic == nil { awaitsTrackNotice = true }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.trackWork = nil
            // Released once the notice covers the strip, or when none can.
            defer { self.releaseTrackHold() }
            // The open island already shows the song, or holds something else
            // the person is doing.
            guard !self.expanded, !self.peeking, !self.dragPlaceholder,
                  self.windowHost?.isConcealedForMissionControl != true,
                  let playback = NotchMusicService.shared.playback, playback.isPlaying,
                  let title = playback.track.title, !title.isEmpty else { return }
            self.rememberNoticedMusic(playback)
            self.show(NotchNotice(event: .track, title: title, detail: playback.track.artist ?? "",
                                  symbol: "waveform"))
        }
        trackWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// The reading that ends the song names nothing, another player's song or
    /// the next one paused. Held, the strip leaves as the song it showed, and
    /// its hiding ends the hold.
    private func holdEndingTrack() {
        if heldMusic == nil, let presentedMusic { heldMusic = presentedMusic }
    }

    /// The closed island turns to the live song. A song that waited for its
    /// notice appears now, unless a notice covers it, and the menu room is
    /// read again for the strip it brings.
    private func releaseTrackHold() {
        if heldMusic != nil {
            heldMusic = nil
            // A strip naming the song it held names the live one.
            fitNamedMusicStrip()
        }
        guard awaitsTrackNotice else { return }
        awaitsTrackNotice = false
        syncMenuSpaceMonitoring()
        if notice == nil { refreshPresentation() }
    }

    func showBrightness(_ level: Double) -> Bool {
        if ownsLevelAdjustment(.brightness) { return true }
        let text = FeatureStrings.notch(L10n.shared.language)
        return show(NotchNotice(event: .brightness, title: text.brightness,
                                detail: "\(BrightnessSupport.wholePercent(level))%",
                                symbol: "sun.max.fill", level: level))
    }

    @discardableResult
    func showKeyboardLight(_ level: Double, readout: String? = nil) -> Bool {
        guard level.isFinite, (0...1).contains(level) else { return false }
        if ownsLevelAdjustment(.keyboardLight) { return true }
        let text = readout ?? "\(BrightnessSupport.wholePercent(level))%"
        return show(NotchNotice(event: .keyboardLight,
                                title: FeatureStrings.brightness(L10n.shared.language).keyboardLight,
                                detail: text,
                                symbol: "keyboard", level: level))
    }

    /// The microphone switch reports here the way the volume does: its mark
    /// on one side of the camera, what happened on the other. False leaves
    /// the confirmation to its own panel.
    @discardableResult
    /// `unchanged` reports a press that could not change any microphone: the
    /// state that still holds, marked with a crossed badge.
    func showMicrophone(muted: Bool, unchanged: Bool = false) -> Bool {
        // Only the closed island draws this notice. While it is open or busy
        // the floating confirmation keeps the job.
        guard noticeCanPresent else { return false }
        let text = L10n.shared.s
        let symbol = unchanged ? "mic.badge.xmark" : muted ? "mic.slash.fill" : "mic.fill"
        return show(NotchNotice(event: .microphone, title: "",
                                detail: muted ? text.micMutedHUD : text.micUnmutedHUD,
                                symbol: symbol, mascot: unchanged ? nil : muted ? .hush : .perk))
    }

    /// The close button of a held preview also takes the message out of the
    /// inbox, like the close button of the inbox row.
    func dismissNotification(_ selectedNotice: NotchNotice) {
        guard notice == selectedNotice, let id = selectedNotice.notificationID else { return }
        settleNotificationHover()
        NotchNotificationService.shared.dismiss(id)
        dismissNotice()
    }

    private func settleNotificationHover() {
        hoverWork?.cancel(); hoverWork = nil
        hoverState.close(pointerInside: windowHost?.containsHover(NSEvent.mouseLocation) == true)
    }

    private func dismissNotice() {
        noticeWork?.cancel(); noticeWork = nil
        endDeparture()
        let isMusicTrackNotice = notice?.event == .track && compactActivity == .music
        let transition: NotchContentTransition = notice == nil || !noticeCanPresent || isMusicTrackNotice ? .none
            : noticeExpanded ? .dismiss : .depart
        let departing = (transition == .depart && !isMusicTrackNotice) ? notice : nil
        let mascotBack = mascotNoticeBridgeBackStart(from: departing)
        mutatePresentation(transitionContent: transition) {
            departingNotice = departing
            notice = nil
            noticeExpanded = false
        }
        if let mascotBack { bridgeMascotHome(from: mascotBack) }
        guard departingNotice != nil else { return }
        // Without motion the host hides the content at once; so does the view.
        guard windowHost?.departsContent == true else { endDeparture(restoringClicks: true); return }
        let work = DispatchWorkItem { [weak self] in self?.endDeparture(restoringClicks: true) }
        departureWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NotchMotion.departureHidden, execute: work)
    }

    private func endDeparture(restoringClicks: Bool = false) {
        departureWork?.cancel(); departureWork = nil
        guard departingNotice != nil else { return }
        departingNotice = nil
        windowHost?.finishDeparture()
        if restoringClicks { refreshPresentation() }
    }

    private var noticeCanPresent: Bool {
        !expanded && !dragPlaceholder
    }

    func presentCapture(id: UUID, content: AnyView, actions: AnyView? = nil, height: CGFloat,
                        fromHistory: Bool = false, imageOverlay: Bool = false,
                        takeFocus: Bool, closeOnCollapse: Bool,
                        fallback: @escaping () -> Void,
                        close: @escaping () -> Void, hover: @escaping (Bool) -> Void) -> Bool {
        guard acceptsCapturePresentation, NotchSupport.routesCapturePreviews() else { return false }
        let keepOpen = expanded && pinned
        let replacesPage = expanded && selected == .captures && captureID != id
        if captureID != id {
            captureMenuInteractionActive = false
            // Record the actual entry path before open(.captures) changes the page.
            // A newly taken screenshot may appear while Hub history is visible;
            // that is still a new capture, not a history-navigation action.
            captureOpenedFromHistory = fromHistory
            captureReturnsToHubHistory = fromHistory && selected == .hub
                && LatticeHubService.shared.activeUtility == .recentCaptures
            captureTrackpadGesture = NotchCaptureTrackpadGesture()
            captureHistoryGestureProgress = 0
        }
        captureID = id
        captureContentHeight = height
        captureContent = content
        captureUsesImageOverlay = imageOverlay
        captureActions = actions
        captureFallback = fallback
        captureClose = close
        captureHover = hover
        captureClosesOnCollapse = closeOnCollapse
        open(.captures, pinned: keepOpen,
             takeFocus: takeFocus, feedback: false, crossfadeContent: replacesPage)
        captureHover?(inside)
        return true
    }

    /// An open quick-link popup sits outside the Island window. Keep
    /// capture interaction alive until the popup and submenus are dismissed.
    func setCaptureMenuInteractionActive(_ active: Bool) {
        guard captureContent != nil else { return }
        captureMenuInteractionActive = active
    }

    func updateCaptureHeight(id: UUID, height: CGFloat) {
        guard captureID == id, captureContent != nil, height.isFinite, height > 0,
              captureContentHeight != height else { return }
        captureContentHeight = height
        refreshPresentation()
    }

    func isCaptureVisible(id: UUID) -> Bool {
        acceptsCapturePresentation && expanded && selected == .captures
            && !showingSections && !showingCommandBar
            && captureID == id && captureContent != nil
    }

    func removeCapture(id: UUID) {
        guard captureID == id else { return }
        clearCapture()
        if expanded, selected == .captures, !showingSections, !showingCommandBar {
            if pinned { refreshPresentation() }
            else { collapse() }
        }
    }

    func showCaptureHistory() {
        let replacesPage = expanded && selected == .captures && captureContent != nil
        let destination: NotchModule = captureReturnsToHubHistory && modules.contains(.hub) ? .hub : .captures
        let close = captureClose
        clearCapture()
        close?()
        // The preview can be opened from the Hub's Recent Captures utility.
        // Return there instead of creating a parallel standalone history page.
        open(destination, pinned: false, takeFocus: true, feedback: false, crossfadeContent: replacesPage)
    }

    private func clearCapture() {
        captureOpenedFromHistory = false
        captureReturnsToHubHistory = false
        captureHistoryGestureProgress = 0
        captureTrackpadGesture = NotchCaptureTrackpadGesture()
        captureID = nil
        captureContent = nil
        captureUsesImageOverlay = false
        captureActions = nil
        captureContentHeight = nil
        captureFallback = nil
        captureClose = nil
        captureHover = nil
        captureClosesOnCollapse = false
        captureMenuInteractionActive = false
    }

    /// Persistent captures must detach before their close callback runs so a
    /// replaced island surface cannot be collapsed again by that callback.
    /// Timed captures remain attached to their existing dismissal timer.
    private func detachCaptureIfClosingOnCollapse() -> (() -> Void)? {
        guard captureClosesOnCollapse else { return nil }
        let close = captureClose
        clearCapture()
        return close
    }

    private func mutatePresentation(
        transitionContent: NotchContentTransition = .none,
        _ change: () -> Void
    ) {
        let timerWasExpanded = isTimerPageExpanded

        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            change()
            // Part of the same change: sent by the refresh below, it would
            // first lay the new content out at the size being left.
            let size = surfaceSize
            if let windowHost, windowHost.targetSize != size {
                objectWillChange.send()
                announcedSurfaceSize = size
            }
        }

        if timerWasExpanded != isTimerPageExpanded {
            NotchTimerService.shared.pomodoroPresentationDidChange(
                timerPageExpanded: isTimerPageExpanded
            )
        }

        refreshPresentation(transitionContent: transitionContent)
    }

    private func finishMusicDeparture() {
        musicDepartureWork?.cancel(); musicDepartureWork = nil
        guard departingMusic != nil else { return }
        departingMusic = nil
        if windowHost?.departsContent == true { windowHost?.finishDeparture() }
    }

    private func compactMusicTransition(_ requested: NotchContentTransition, animated: Bool) -> NotchContentTransition {
        let musicVisible = compactMusicIsVisible
        let canKeepDeparting = !musicVisible && compactActivity == nil && !expanded && !peeking
            && notice == nil && !dragPlaceholder
        if departingMusic != nil {
            if canKeepDeparting && requested == .none && animated
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return .none }
            musicDepartureWork?.cancel(); musicDepartureWork = nil
            departingMusic = nil
            // A new presentation must replace the departure's forward-filled mask.
            return requested == .none ? (animated ? .reveal : .replace) : requested
        }
        guard requested == .none, animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              panel?.isVisible == true, let presentedMusic, !musicVisible else { return requested }
        if canKeepDeparting {
            // A held track is the one on screen.
            departingMusic = heldMusic ?? presentedMusic
            return .depart
        }
        // Another compact activity took the same place as the disappearing track.
        return !expanded && !peeking && compactActivity != nil && notice == nil ? .replace : requested
    }

    private func rememberPresentedMusic(playback: NotchPlayback?, artwork: NSImage?, tint: NotchArtworkTint?) {
        guard compactMusicIsVisible, panel?.isVisible == true, let playback else {
            presentedMusic = nil
            // Whatever hid the strip ends the hold; it comes back with the live song.
            if heldMusic != nil { heldMusic = nil }
            return
        }
        // A strip naming its song leaves with its name, and a held song with
        // what it showed through a reading without one.
        var shown = musicStripSnapshot(for: NotchCompactMusicSnapshot(playback: playback, artwork: artwork,
                                                                      tint: tint,
                                                                      palette: NotchMusicService.shared.artworkGlowPalette,
                                                                      geometry: compactActivityGeometry))
        shown.namedWing = namedMusicWings?.leading
        shown.namesSong = musicStripNamesSong
        presentedMusic = shown
    }

    /// `fullscreen` is set when full screen has just begun (true) or ended
    /// (false): the island draws into the notch at the camera's height, as it
    /// does for Mission Control, and grows back out with its content arriving.
    func refreshPresentation(animated: Bool = true, transitionContent: NotchContentTransition = .none,
                             fullscreen entering: Bool? = nil, steady forceSteady: Bool = false,
                             turnsHubPage: Bool = false) {
        // Full screen can begin or end through any path that reads the
        // screen, some of which refresh without animating, such as the menu
        // bar hiding as an app takes the screen. The first refresh after the
        // change carries the transition, whichever path it is.
        var animated = animated
        var entering = entering
        if let pending = pendingFullscreenTransition {
            pendingFullscreenTransition = nil
            entering = entering ?? pending
            animated = true
        }
        let transitionContent = entering == false ? .reveal : transitionContent
        placeForOpening()
#if LATTICE_DEVELOPMENT
        if entering != nil { NotchTrace.log("refresh fullscreen entering=\(entering!) animated=\(animated) expanded=\(expanded) compact=\(fullscreenCompact) size=\(surfaceSize)") }
#endif
        musicSwipe.synchronizeSurface(expanded ? "expanded-\(selected.rawValue)-\(showingSections)-\(showingCommandBar)"
                                     : "compact-\(compactMusicSwipeIsVisible)")
        // A notice with a new reading, or the music strip naming its song,
        // fits its new width in place.
        let fitsInPlace = noticeFitsInPlace && notice != nil && !noticeExpanded
            || musicStripFitsInPlace && compactMusicIsVisible
        noticeFitsInPlace = false
        musicStripFitsInPlace = false
        // SwiftUI reports no exit from a view it removes, so whatever takes
        // the strip's place ends the part under the pointer. A name and a held
        // song stay through a notice or an opening while the pointer does, and
        // a pointer left elsewhere as the island closes never reports leaving.
        var releasedMusicStrip = false
        if !compactMusicSwipeIsVisible {
            musicNamingWork?.cancel(); musicNamingWork = nil
            if musicStripPointer != nil { musicStripPointer = nil }
            if !(inside && windowHost?.containsHover(NSEvent.mouseLocation) == true) {
                releasedMusicStrip = endMusicStripHover(leaving: true)
            }
        }
        // The menus' room follows the strip once this refresh is done, as
        // measuring it can refresh again.
        defer { if releasedMusicStrip { syncMenuSpaceMonitoring() } }
        syncMascotKeepAwake()
        syncMascotAgents()
        noteTimerActivityStart()
        activitySelection.reconcile(available: compactActivities)
        if fullscreenCompact {
            finishMusicDeparture()
            presentedMusic = nil
        }
        syncHiddenHoverMonitoring()
        // Closing, or a notice ending, can leave the island at rest away from
        // a pointer that has not moved since; it follows it then. The copies
        // on other displays follow what it shows closed.
        defer {
            schedulePointerFollow()
            syncMirrors()
            flushMascotReaction()
            // Hidden until hover, the closed island shows no companion either,
            // so an activity bringing it into view has none to take over from.
            mascotRestedInView = mascotRestsInView && !expanded && !hiddenUntilHover
            syncMicMuteOwnership()
        }
        if hiddenUntilHover {
            finishMusicDeparture()
            presentedMusic = nil
            // Hiding the strip ends a hold, as rememberPresentedMusic does, so
            // a song held as it ended never comes back over the next one.
            if heldMusic != nil { heldMusic = nil }
            windowHost?.hide(animated: animated, transitionContent: transitionContent)
            removeScreenEdgeClickMonitors()
            return
        }
        let open = expanded || peeking || notice != nil || dragPlaceholder
        guard open || (!hiddenAtRestInFullscreen && (geometry.isNotched || geometry.compactSideRoom != nil)) else {
            finishMusicDeparture()
            presentedMusic = nil
            if heldMusic != nil { heldMusic = nil }
            windowHost?.hide(animated: animated, transitionContent: transitionContent)
            removeScreenEdgeClickMonitors()
            return
        }
        let access = NotchQuickAccessEditing.presentationConfiguration(
            editing: expanded && selected == .hub && LatticeHubService.shared.isEditing)
        // The native size calculation must include the live Quick Access
        // placeholder gutter on the very first editing frame.
        let bottomInset = access.hasBottom ? NotchQuickAccessLayout.gutter : 0
        if geometry.quickAccessBottomInset != bottomInset {
            geometry.quickAccessBottomInset = bottomInset
        }
        let size = surfaceSize
        let contentTransition = compactMusicTransition(transitionContent, animated: animated)
        // A simulated cutout yields to the menu bar when it reappears in full screen.
        panel?.level = hiddenInFullscreen && !geometry.isNotched && !NotchSupport.coversMenus()
            ? NotchPanel.fullscreenLevel : NotchPanel.normalLevel
        // Preferences can change computed dimensions without publishing a
        // service property. Update SwiftUI's layout along with the native host.
        if let windowHost, windowHost.targetSize != size, announcedSurfaceSize != size { objectWillChange.send() }
        announcedSurfaceSize = nil
        windowHost?.setOutline(enabled: !fullscreenCompact && UserDefaults.standard.bool(forKey: DefaultsKey.notchOutlineEnabled),
                               color: compactActivityIsVisible && compactActivity == .timer ? .systemOrange : .white)
        // Something else took the place the stand-in was headed for, as music
        // arriving while the island closes: it goes now rather than stand
        // over what came instead.
        if mascotBridging, !mascotBridgeTargetShows { endMascotBridgeNow(fading: true) }
        // An activity takes the companion's place at rest: it fades out ahead
        // of the strip coming in, unless it stays to react over the strip.
        if mascotRestedInView, compactActivity != nil, !mascotLingers,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NotificationCenter.default.post(name: .notchMascotRestYields, object: nil)
        }
        // Beside the system's island, naming the song, a new one's name or
        // the name going grows or shrinks the strip at its left end, and its
        // cover and bars stay as they are.
        let musicLabel = shownMusicStripLabel
        // Beside the system's island the strip's far end is where the cover
        // and bars stay, whatever resizes it: a new name, and the refresh that
        // follows it a moment later to the same size.
        let musicStripHoldsPlace = geometry.besideSystemIsland != nil && musicLabel != nil
            && presentedMusicStripLabel != nil
        presentedMusicStripLabel = musicLabel
        var presented = expanded ? expandedGeometry : geometry
        presented.surfaceShift = surfaceShift
        presented.surfaceLift = surfaceLift
        applyShrinkingPageClipOverflow(to: size, transition: contentTransition, turnsHubPage: turnsHubPage)
        windowHost?.setContentRestingHeight(hoverCentredContentHeight)
        windowHost?.present(size: size, geometry: presented, animated: animated,
                            transitionContent: contentTransition,
                            quickAccess: expanded && !showingCommandBar && !access.buttons.isEmpty
                                ? access : nil,
                            revealFromHidden: !hiddenInFullscreen
                                && UserDefaults.standard.bool(forKey: DefaultsKey.notchHideUntilHover)
                                && UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover),
                            usesGlass: !fullscreenCompact && usesGlassSurface,
                            steady: fitsInPlace || entering == true || forceSteady,
                            keepHoverRoom: hoverEmphasized && geometry.cameraCapsule && !geometry.floats
                                && !expanded && !peeking && !noticeExpanded,
                            // Beside the system's island, naming the song or
                            // naming another grows or shrinks the strip at its
                            // left end, and its cover and bars stay as they are.
                            contentHoldsPlace: musicStripHoldsPlace)
        // Closing can shrink the island away from a pointer that has not moved,
        // with no boundary crossing to report it. Only a pointer still over the
        // island may keep its next approach from opening it.
        if windowHost?.containsHover(NSEvent.mouseLocation) != true { hoverState.update(pointerInside: false) }
        // Areas laid out around the camera stay over it, wherever a strip
        // reaching to one side puts the island. Beside the system's island
        // nothing wraps the camera: the content moves with the island, and
        // the area with it.
        let cameraOffset = geometry.besideAnchor == nil ? -surfaceShift : 0
        let activationRect: CGRect
        if stripNotice != nil || dragPlaceholder || (expanded && selected == .captures && captureContent != nil) {
            // The transparent native activation button is layered above SwiftUI.
            // In a capture preview its legacy camera-height strip can cover
            // Back and History, turning those clicks into Island collapse.
            // Keep explicit Close and the preview controls interactive instead.
            activationRect = .zero
        } else if !expanded && geometry.floats && (compactActivity == .music || compactActivity == .agents) {
            // The floating music and agent strips manage their own explicit
            // SwiftUI buttons (content opens the activity; blank space opens default).
            activationRect = .zero
        } else if !expanded && geometry.floats && compactActivity == .timer && !showsCompactActivityPicker {
            // Leave the leading Timer (or companion) mark to its SwiftUI
            // button while retaining native default activation to its right.
            let area = geometry.activationArea(in: size, hasHeader: false, compactActivity: true)
            activationRect = NotchCapsuleLayout.timerActivationArea(
                area, geometry: geometry, companion: compactCompanion)
        } else if showsCompactActivityPicker {
            let strip = compactActivityGeometry.compactActivitySize
            let stripArea = compactActivityGeometry.activationArea(
                in: strip, hasHeader: false, compactActivity: true)
                .offsetBy(dx: (size.width - strip.width) / 2 + cameraOffset, dy: 0)
            activationRect = compactActivity == .timer && geometry.floats
                ? NotchCapsuleLayout.timerActivationArea(
                    stripArea, geometry: compactActivityGeometry, companion: compactCompanion)
                : stripArea
        } else {
            var area = (expanded ? expandedGeometry : compactActivityIsVisible ? compactActivityGeometry : geometry)
                .activationArea(in: size, hasHeader: expanded || peeking, compactActivity: compactActivityIsVisible, expandedHeader: expanded)
                .offsetBy(dx: cameraOffset, dy: 0)
            // Keep the persistent mic mute button clickable above the native
            // activation layer when the island is closed.
            if !expanded && showsPersistentMicMuteIndicator && area.width > persistentMicMuteSlot {
                area.size.width -= persistentMicMuteSlot
            }
            activationRect = area
        }
        let clickToCloseDisabled = UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover)
            && UserDefaults.standard.bool(forKey: DefaultsKey.notchHoverExpands)
        let text = FeatureStrings.notch(L10n.shared.language)
        windowHost?.setActivationArea(activationRect, title: expanded ? (clickToCloseDisabled ? text.open : text.collapse) : text.open,
            willPress: { [weak self] in
                guard let self else { return }
                self.hoverWork?.cancel()
                // Playing or pausing from a capsule's bars opens nothing, so hover carries on.
                if !clickToCloseDisabled, !(self.geometry.floats && self.musicStripShowsControl) {
                    self.hoverState.close(pointerInside: true)
                }
            }, activate: { [weak self] in
                guard let self, ProcessInfo.processInfo.systemUptime >= self.clickReadAheadUntil else { return }
                if LatticeHubService.shared.isVisible {
                    LatticeHubService.shared.previousApp = nil
                    LatticeHubService.shared.hide()
                    self.open(.hub)
                    return
                }
                // The capsule's button covers its music bars too, which play or pause there.
                if self.geometry.floats, self.musicStripShowsControl { self.toggleMusicStripSong() }
                else if let module = self.closedStripModule(at: NSEvent.mouseLocation) {
                    if module == .agents { self.open(.agents) } else { self.openActivity(module) }
                }
                else if !self.expanded, self.compactActivity == .calendar {
                    self.openCountdownEvent()
                } else if clickToCloseDisabled {
                    if !self.expanded { self.openDefault(takeFocus: false) }
                } else {
                    if !self.expanded { self.openDefault() }
                    else { self.collapse() }
                }
            })
        // A move between displays brings the window back on the next turn, once
        // what it shows has been drawn for the display it landed on. Ordering
        // it in here would flash the shape it had on the display it left.
        if panel?.isVisible != true, mirrorHeldForArrival == nil { panel?.orderFrontRegardless() }
        let music = NotchMusicService.shared
        rememberPresentedMusic(playback: music.playback, artwork: music.artwork, tint: music.artworkTint)
        if contentTransition == .depart {
            if windowHost?.departsContent == true {
                let work = DispatchWorkItem { [weak self] in self?.finishMusicDeparture() }
                musicDepartureWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + NotchMotion.departureHidden, execute: work)
            } else { finishMusicDeparture() }
        }
        syncScreenEdgeClicks()
    }

    private func syncHiddenHoverMonitoring() {
        guard running, !suspended, watchesHiddenHover, windowHost != nil else {
            removeHiddenHoverMonitors()
            return
        }
        guard hiddenHoverMonitors.isEmpty else { return }
        // The window is ordered out, so native tracking areas cannot see entry.
        // Observe movement without intercepting the menu bar or polling at rest.
        if let token = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
            self?.hover(true)
        }) { hiddenHoverMonitors.append(token) }
        if let token = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] event in
            self?.hover(true)
            return event
        }) { hiddenHoverMonitors.append(token) }
    }

    private func removeHiddenHoverMonitors() {
        hiddenHoverMonitors.forEach(NSEvent.removeMonitor)
        hiddenHoverMonitors.removeAll()
    }

    /// Movement is watched only while the island can follow the pointer to
    /// another display, and each event only checks whether it left the
    /// island's display; nothing polls at rest.
    private func syncPointerFollowing() {
        guard running, !suspended, followsPointer, windowHost != nil, NSScreen.screens.count > 1 else {
            removePointerMonitors()
            return
        }
        guard pointerMonitors.isEmpty else { return }
        // A drag moves the pointer without mouse-moved events.
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let token = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            self?.schedulePointerFollow()
        }) { pointerMonitors.append(token) }
        if let token = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            self?.schedulePointerFollow()
            return event
        }) { pointerMonitors.append(token) }
    }

    private func removePointerMonitors() {
        pointerMonitors.forEach(NSEvent.removeMonitor)
        pointerMonitors.removeAll()
        pointerFollowWork?.cancel(); pointerFollowWork = nil
    }

    /// Only a closed island moves. A file dragged toward it brings the drop
    /// area along, so the file can land on either display; an open page, a
    /// notice or a drag out of the island stays where it is.
    private var canFollowPointer: Bool {
        // A song held for its New track notice keeps its old display's geometry.
        !expanded && !peeking && notice == nil && !heldDrag
            && !choosingFileDropDestination && !keepsWorkingSurface && heldMusic == nil
    }

    private func schedulePointerFollow() {
        guard followsPointer, windowHost != nil else { return }
        guard !NSMouseInRect(NSEvent.mouseLocation, geometry.screen, false) else {
            pointerFollowWork?.cancel(); pointerFollowWork = nil
            return
        }
        guard pointerFollowWork == nil, canFollowPointer else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pointerFollowWork = nil
            // A closing island finishes on the display it closed on.
            self.windowHost?.whenSettled { [weak self] in self?.followPointer() }
        }
        pointerFollowWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pointerFollowDelay, execute: work)
    }

    private func followPointer() {
        // Mission Control spans the displays; the island moves once it is back.
        guard running, !suspended, followsPointer, canFollowPointer,
              windowHost?.isConcealedForMissionControl == false,
              let screen = NSScreen.withMouse, screen.notchDisplayID != displayID else { return }
        move(to: screen)
    }

    private func move(to screen: NSScreen) {
        guard let host = windowHost else { return }
        let destination = screen.notchDisplayID
        // On screen now: a copy has to be underneath before this window leaves,
        // or the display it leaves blinks empty, and the window server would
        // stretch it across to the display the pointer entered.
        let reveal = host.canRelocateOnScreen()
        relocationTicket += 1
        let ticket = relocationTicket
        let origin = displayID
        displayID = destination
        mirrorHeldForArrival = reveal ? destination : nil
        if reveal {
            // Keep the copy on the display being entered until this window is
            // drawn for it. The copy on the display being left goes underneath.
            syncMirrors()
            guard relocationTicket == ticket, windowHost === host else { return }
            // Only the copy that was covered. The one on the display being
            // entered is already drawing its wave; laying it out again flickers it.
            if let origin { holdMusicWave(on: origin) }
            _ = host.orderOutForRelocation()
        } else {
            releaseMusicWave()
        }
        guard relocationTicket == ticket, windowHost === host else { return }
        updateScreen()
        guard relocationTicket == ticket, windowHost === host else { return }
        // Preferences or a disconnected display may choose a different screen.
        if reveal { mirrorHeldForArrival = displayID }
        // The menu space measured so far belongs to the display it left.
        invalidateMenuSpace()
        syncVisibleConsumers()
        refreshPresentation(animated: false)
        guard reveal, relocationTicket == ticket, windowHost === host else { return }
        let arrival = displayID
        // SwiftUI draws the new display's shape at the end of this turn, while
        // the window is still out. It comes back on the next one, over the copy.
        let work = DispatchWorkItem { [weak self, weak host] in
            guard let self, let host, self.relocationTicket == ticket, self.windowHost === host else { return }
            guard self.running, !self.suspended else {
                self.cancelRelocation()
                host.hide(animated: false)
                host.cancelRelocation()
                self.syncMirrors()
                return
            }
            // A screen can disappear before its debounced notification runs.
            // Settle on the currently selected screen, or let teardown cancel us.
            let missing = !NSScreen.screens.contains { $0.notchDisplayID == self.displayID }
            if missing {
                self.updateScreen()
                guard self.relocationTicket == ticket, self.windowHost === host else { return }
                self.invalidateMenuSpace()
                self.syncVisibleConsumers()
            }
            if missing || self.displayID != arrival {
                self.mirrorHeldForArrival = self.displayID
                self.refreshPresentation(animated: false)
                guard self.relocationTicket == ticket, self.windowHost === host else { return }
            }
            // Take the bars already on that display, then cover them. Hiding
            // the copy while it still holds its wave keeps those bars from
            // falling to dots on the way out.
            self.matchMusicWave()
            guard self.relocationTicket == ticket, self.windowHost === host else { return }
            host.orderFrontForRelocation()
            guard self.relocationTicket == ticket, self.windowHost === host else { return }
            self.mirrorHeldForArrival = nil
            self.keepMusicWave()
            self.syncMirrors()
            guard self.relocationTicket == ticket, self.windowHost === host else { return }
            self.releaseMusicWave()
            self.syncScreenEdgeClicks()
        }
        DispatchQueue.main.async(execute: work)
    }

    private func cancelRelocation() {
        relocationTicket += 1
        mirrorHeldForArrival = nil
        releaseMusicWave()
    }

    /// The copy on `id` draws the wave before it is uncovered. A newer move
    /// takes the hold over; this one lets it go.
    private func holdMusicWave(on id: CGDirectDisplayID) {
        guard let mirror = mirrors[id], mirror.model.shown else { return }
        mirror.host.holdWave()
    }

    /// The window that is about to cover this display repeats the bars the
    /// copy there is already showing.
    private func matchMusicWave() {
        guard let id = displayID, let mirror = mirrors[id], mirror.model.shown else { return }
        windowHost?.matchWave(from: mirror.host.panel.contentView)
    }

    /// The copy about to leave this display keeps its bars through the hide.
    private func keepMusicWave() {
        guard let id = displayID, let mirror = mirrors[id] else { return }
        mirror.host.keepWave()
    }

    private func releaseMusicWave() {
        for mirror in mirrors.values { mirror.host.releaseWave() }
    }

    /// A new song's title shows in the capsule for a few seconds, then the
    /// capsule keeps only the cover and the bars.
    private func nameCapsuleSong() {
        // The song held for the next one's notice is the one that ended; the
        // next song is named once the notice lets it go.
        guard heldMusic == nil else { return }
        musicTitleWork?.cancel()
        capsuleMusicTitleShown = true
        refreshCapsuleMusic()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.musicTitleWork = nil
            self.capsuleMusicTitleShown = false
            self.refreshCapsuleMusic()
        }
        musicTitleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.musicTitleDuration, execute: work)
    }

    /// A capsule is as wide as what it shows of the song, here or on another display.
    private func refreshCapsuleMusic() {
        guard compactActivity == .music,
              geometry.floats || mirrors.values.contains(where: { $0.model.geometry.floats }) else { return }
        refreshPresentation()
    }

    // MARK: The closed music strip under the pointer

    /// Whether the closed music strip answers the pointer on `part` itself.
    /// Hovering must not open the island over it, which would show the song
    /// and its buttons anyway. The activity picker, which takes the place of
    /// that opening while several activities run, keeps the bars' button, but
    /// the strip at its top has no room to name the song.
    func musicStripAnswers(_ part: NotchMusicStripPart) -> Bool {
        guard compactMusicSwipeIsVisible, !hiddenUntilHover else { return false }
        if showsCompactActivityPicker { return part == .bars }
        guard UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover) else { return true }
        // A preview opens over a strip without wings, as a capsule's is where
        // the menus leave it little room.
        return !UserDefaults.standard.bool(forKey: DefaultsKey.notchHoverExpands)
            && compactActivityGeometry.compactActivityWingWidth > 0
    }

    /// The strip shows the song's name for the pointer resting on its cover.
    var musicStripNamesSong: Bool {
        musicStripNamed && musicStripAnswers(.cover)
    }

    /// Beside a camera, the sides of a strip naming its song: the words and
    /// the cover on the camera's left, the bars alone on its right. Nil while
    /// it shows only the cover and the bars, or already shows the song.
    var namedMusicWings: NotchNoticeWings? {
        guard !peeking, musicStripNamesSong, !geometry.floats else { return nil }
        // The song the strip shows, which may still be the one a skip left.
        let live = NotchMusicService.shared.playback
        let track = (heldMusic ?? musicStripStandIn(for: live))?.playback.track ?? live?.track
        return NotchMusicStripLayout.namedWings(title: track?.title, artist: track?.artist, geometry: compactActivityGeometry,
                                                room: geometry.compactSideRoom ?? 0)
    }

    /// Whether a reading is the song paused from the strip's button, or one
    /// from its player without a name, which some players send for a moment.
    private func musicStripHolds(context: NotchPlaybackContext?, player: Int32?) -> Bool {
        guard let held = musicStripHeldSong else { return false }
        return context.map { $0 == held } ?? (player == held.pid)
    }

    /// The held song, which the strip shows whole in place of a reading from
    /// its player without a name, so neither its words, cover nor width change.
    func musicStripStandIn(for playback: NotchPlayback?) -> NotchCompactMusicSnapshot? {
        guard let playback, playback.commandContext == nil,
              musicStripHolds(context: nil, player: playback.track.appPID) else { return nil }
        return musicStripHeldMusic
    }

    /// What the strip shows for `reading`. The held song's own readings keep
    /// what stands in for it current.
    private func musicStripSnapshot(for reading: NotchCompactMusicSnapshot) -> NotchCompactMusicSnapshot {
        guard let held = musicStripHeldSong else { return reading }
        if reading.playback.commandContext == held { musicStripHeldMusic = reading }
        return musicStripStandIn(for: reading.playback) ?? reading
    }

    /// The name the closed music strip shows, empty while it shows none, and
    /// nil without the strip; and the one it showed when last laid out.
    private var shownMusicStripLabel: String? {
        guard !expanded, !peeking else { return nil }
        if let notice, notice.event == .track { return notice.title }
        guard compactMusicIsVisible else { return nil }
        guard capsuleMusicTitleShown || musicStripNamesSong else { return "" }
        return NotchMusicService.shared.playback?.track.title ?? "-"
    }
    private var presentedMusicStripLabel: String?

    /// A strip beside a camera naming its song fits the name it shows now in place.
    private func fitNamedMusicStrip() {
        guard musicStripNamesSong, !geometry.floats else { return }
        musicStripFitsInPlace = true
        refreshPresentation()
    }

    /// The bars show the play or pause button: the pointer rests on them, the
    /// strip shows the song playing now, and its player takes the command.
    var musicStripShowsControl: Bool {
        musicStripPointer == .bars && musicStripAnswers(.bars) && heldMusic == nil && musicStripCanToggle
    }

    /// A command still on its way keeps the button, and a click then waits for it.
    private var musicStripCanToggle: Bool {
        let music = NotchMusicService.shared
        return music.canPerform(.toggle) || music.commandPending
    }

    /// The strip reports the pointer resting on its cover or its bars, or
    /// leaving them. A rest on the cover names the song after a moment.
    func hoverMusicStrip(_ part: NotchMusicStripPart, entered: Bool) {
        guard entered else {
            if musicStripPointer == part { musicStripPointer = nil }
            if part == .cover { musicNamingWork?.cancel(); musicNamingWork = nil }
            return
        }
        guard musicStripAnswers(part) else { return }
        if musicStripPointer != part { musicStripPointer = part }
        guard part == .cover, !musicStripNamed, musicNamingWork == nil, !pulling else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.musicNamingWork = nil
            guard self.inside, self.musicStripPointer == .cover, self.musicStripAnswers(.cover),
                  !self.pulling else { return }
            self.musicStripNamed = true
            self.musicStripFitsInPlace = true
            if self.geometry.floats { self.refreshCapsuleMusic() } else { self.refreshPresentation() }
            self.syncHoverExitMonitoring(entered: true, point: NSEvent.mouseLocation)
        }
        musicNamingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NotchMusicStripLayout.namingDelay, execute: work)
    }

    /// Leaving the island, or the strip giving way while the pointer is off
    /// the island, takes back what the strip showed for the pointer and lets a
    /// song paused from its button go, as any paused song goes. So does tearing
    /// the island down. A name left from an earlier visit goes as the pointer
    /// returns. True when the strip changes, for the caller's refresh to fit it.
    private func endMusicStripHover(leaving: Bool) -> Bool {
        var changed = false
        if leaving {
            musicNamingWork?.cancel(); musicNamingWork = nil
            if musicStripPointer != nil { musicStripPointer = nil }
            if musicStripHeldSong != nil { musicStripHeldSong = nil; musicStripHeldMusic = nil; changed = true }
        }
        if musicStripNamed { musicStripNamed = false; changed = true }
        return changed
    }

    /// A click on the strip's bars while they show the button plays or pauses
    /// the song in place. Anywhere else it opens the island on the song.
    func activateMusicStrip() {
        guard musicStripShowsControl else { openActivity(.music); return }
        toggleMusicStripSong()
    }

    /// Plays or pauses the strip's song where it stands. False when its
    /// player cannot take the command.
    @discardableResult
    func toggleMusicStripSong() -> Bool {
        let music = NotchMusicService.shared
        guard heldMusic == nil, musicStripCanToggle, let playback = music.playback else { return false }
        let playing = musicStripRequest ?? playback.isPlaying
        // A command still on its way keeps the button, and a click meanwhile only waits for it.
        guard music.send(.toggle, context: playback.commandContext) else { return music.commandPending }
        // Paused under the pointer, the song stays for the button to play it
        // again, and it keeps staying while the player takes the word back.
        if playing && inside {
            musicStripHeldSong = playback.commandContext
            musicStripHeldMusic = presentedMusic
            syncHoverExitMonitoring(entered: true, point: NSEvent.mouseLocation)
        }
        // Only a player the island writes to directly answers fast enough to
        // show its word early. A slower path waits for the player.
        guard playback.canSendCommandsDirectly else { return true }
        musicStripRequest = !playing
        musicRequestWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endMusicStripRequest() }
        musicRequestWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
        return true
    }

    private func endMusicStripRequest() {
        musicRequestWork?.cancel(); musicRequestWork = nil
        if musicStripRequest != nil { musicStripRequest = nil }
    }

    /// Another song or player takes over: what a click asked of the last one,
    /// and its hold on the island, end with it. A player can drop the song's
    /// name for a moment, which reads as no recording, and give the same song
    /// back as a new one, which keeps the hold.
    private func endMusicStripSong(_ playback: NotchPlayback?) {
        endMusicStripRequest()
        guard let held = musicStripHeldSong, playback?.commandContext != held else { return }
        if let playback, playback.track.appPID == held.pid {
            guard let context = playback.commandContext else { return }
            let shown = musicStripHeldMusic?.playback.track
            if playback.track.title == shown?.title, playback.track.artist == shown?.artist {
                musicStripHeldSong = context
                return
            }
        }
        musicStripHeldSong = nil
        musicStripHeldMusic = nil
        syncMenuSpaceMonitoring()
        refreshPresentation()
    }

    // MARK: Every display

    /// The closed island as another display draws it, in a window of its own.
    private struct NotchMirror {
        let host: NotchWindowHost
        let model: NotchMirrorModel
    }

    /// With the island on every display, it follows the pointer as it does
    /// when it only follows it, and each other display shows a copy of what
    /// it shows closed. The copies are drawn for their own displays, a
    /// capsule or a notch, and they take no part in hovering or notices.
    private func syncMirrors() {
        guard showsOnAllDisplays, running, !suspended, windowHost != nil else { closeMirrors(); return }
        let screens = NSScreen.screens
        for (id, mirror) in mirrors where !screens.contains(where: { $0.notchDisplayID == id }) {
            mirror.host.close()
            mirrors[id] = nil
        }
        let activity = compactActivity
        // An island hidden until the pointer reaches it hides its copies as
        // well, unless it shows the activity they would draw.
        let hidesAtRest = NotchSupport.hidesUntilHover() && (activity == nil || !NotchSupport.hiddenShowsActivity())
        let outline = UserDefaults.standard.bool(forKey: DefaultsKey.notchOutlineEnabled)
        for screen in screens {
            let id = screen.notchDisplayID
            var base: NotchGeometry?
            if id != displayID || id == mirrorHeldForArrival, !hidesAtRest, !fullscreenDisplays.contains(id) {
                var geometry = baseGeometry(for: screen)
                geometry.compactSideRoom = mirrorSideRoom(on: screen, geometry: geometry)
                // A simulated island needs the menus' room at rest, as the island does.
                if geometry.isNotched || geometry.compactSideRoom != nil {
                    // Keep the arriving copy only while it may still show.
                    // Fullscreen and hide-until-hover must also hide a held copy.
                    if id == mirrorHeldForArrival { continue }
                    base = geometry
                }
            }
            guard let shown = base else {
                if let mirror = mirrors[id], mirror.model.shown {
                    mirror.model.shown = false
                    mirror.host.hide(animated: false)
                }
                continue
            }
            var (strip, size) = mirrorSurface(on: shown, activity: activity)
            var placed = shown
            if let shift = placed.besideShift(width: size.width) { placed.surfaceShift = shift; strip.surfaceShift = shift }
            let mirror = mirrors[id] ?? makeMirror(geometry: placed, size: size)
            mirrors[id] = mirror
            if mirror.model.outline != outline || mirror.model.timerOutline != (activity == .timer) {
                mirror.model.outline = outline
                mirror.model.timerOutline = activity == .timer
                mirror.host.setOutline(enabled: outline, color: activity == .timer ? .systemOrange : .white)
            }
            let sharing: NSWindow.SharingType = NotchSupport.showsInCaptures() ? .readOnly : .none
            if mirror.host.panel.sharingType != sharing { mirror.host.panel.sharingType = sharing }
            let revealing = !mirror.model.shown
            let previous = mirror.model.activity
            guard mirror.model.update(geometry: placed, strip: strip, size: size, activity: activity) || revealing else { continue }
            mirror.model.shown = true
            // Shown at once where the island just left, so the two trade places.
            mirror.host.present(size: size, geometry: placed, animated: !revealing,
                                transitionContent: !revealing && previous != activity ? .replace : .none)
            mirror.host.setActivationArea(CGRect(origin: .zero, size: size),
                                          title: FeatureStrings.notch(L10n.shared.language).open,
                                          willPress: {}, activate: { [weak self] in self?.bringIsland(to: id) })
            guard !mirror.host.panel.isVisible else { continue }
            // Under the window that is about to leave, so that display keeps
            // an island when the window goes. In front, the copy would cover
            // it and the two would blink as they traded.
            if mirrorHeldForArrival != nil, let live = windowHost?.panel, live.isVisible, live.windowNumber > 0 {
                mirror.host.panel.order(.below, relativeTo: live.windowNumber)
            } else {
                mirror.host.panel.orderFrontRegardless()
            }
        }
    }

    /// A copy's closed surface: the strip of what the island shows, drawn
    /// for that display, or the island at rest there.
    private func mirrorSurface(on base: NotchGeometry, activity: NotchCompactActivity?) -> (strip: NotchGeometry, size: CGSize) {
        guard let activity else {
            return (base, base.restingSize(showsContent: !base.floats && (idleContent != .none || mascotShows(on: base))))
        }
        let companion = compactCompanion
        if base.floats { return (base, capsuleStripSize(for: activity, companion: companion, geometry: base)) }
        let strip = compactGeometry(for: activity, companion: companion, base: base)
        return (strip, strip.compactActivitySize)
    }

    /// Another display's menus are never measured. A copy covers them when
    /// the island may, or where there are none, and otherwise gives way.
    private func mirrorSideRoom(on screen: NSScreen, geometry: NotchGeometry) -> CGFloat? {
        let hasMenuBar = NSScreen.screensHaveSeparateSpaces || NSScreen.withMenuBar == screen
        guard NotchSupport.coversMenus() || !hasMenuBar else { return nil }
        return NotchMenuBarLayout.sideRoom(screen: geometry.screen, cameraWidth: geometry.cameraWidth,
                                           barHeight: geometry.menuBarHeight, occupied: [])
    }

    private func makeMirror(geometry: NotchGeometry, size: CGSize) -> NotchMirror {
        let model = NotchMirrorModel(geometry: geometry, size: size)
        let host = NotchWindowHost(content: AnyView(NotchMirrorView(service: self, mirror: model)),
                                   geometry: geometry, size: size,
                                   background: { AnyView(NotchWindowBackground(presentation: $0)) })
        host.panel.title = FeatureStrings.notch(L10n.shared.language).title
        return NotchMirror(host: host, model: model)
    }

    private func closeMirrors() {
        guard !mirrors.isEmpty else { return }
        mirrors.values.forEach { $0.host.close() }
        mirrors.removeAll()
    }

    /// Whether another display shows a copy of the closed island now.
    private var showsCopies: Bool { mirrors.values.contains { $0.model.shown } }

    /// Only the copies ask which displays are in full screen, and only when
    /// the island hides there; the island asks for its own display.
    private func updateFullscreenDisplays() {
        guard showsOnAllDisplays, !UserDefaults.standard.bool(forKey: DefaultsKey.notchShowActivityInFullscreen)
        else { fullscreenDisplays = []; return }
        let covered = coverageSnapshot ?? NotchAppFullscreen.coveredDisplays()
        guard let topology = SpaceWindowBridge.topology() else { fullscreenDisplays = covered; return }
        let separate = NSScreen.screensHaveSeparateSpaces
        fullscreenDisplays = Set(NSScreen.screens.map(\.notchDisplayID).filter {
            topology.isFullscreen(on: $0, separateSpaces: separate) || covered.contains($0)
        })
    }

    /// A click on a copy brings the island to its display, open, closing it
    /// on the display it was open on.
    private func bringIsland(to id: CGDirectDisplayID) {
        guard running, !suspended, showsOnAllDisplays, id != displayID else { return }
        if expanded || peeking { collapse() }
        windowHost?.whenSettled { [weak self] in
            guard let self, self.running, !self.suspended, self.canFollowPointer,
                  let screen = NSScreen.screens.first(where: { $0.notchDisplayID == id }) else { return }
            self.move(to: screen)
            if self.compactActivity == .calendar { self.openCountdownEvent() } else { self.open() }
        }
    }

    private var screenEdgeClickArea: CGRect? {
        // A notice takes these clicks as well.
        guard running, !suspended, !expanded, !noticeExpanded,
              !dragPlaceholder, !heldDrag, let panel, panel.isVisible, !panel.ignoresMouseEvents else { return nil }
        var geometry = compactActivityIsVisible ? compactActivityGeometry : self.geometry
        // Around the camera the area stays over it, whichever side a strip
        // reaches to. Beside the system's island it goes where the island is.
        if self.geometry.besideSystemIsland != nil { geometry.surfaceShift = surfaceShift }
        // A notice can be visible even when a menu occupies the simulated cutout.
        guard geometry.isNotched || geometry.compactSideRoom != nil else { return nil }
        var size = surfaceSize
        if geometry.floats { size.width = min(size.width, NotchCapsuleLayout.availableWidth(geometry)) }
        // The menu bar still gets these clicks, so beside a camera a notice
        // leaves the items under its wings alone, as an activity's strip does.
        // Around a camera capsule showing AI, include the wings so clicks on
        // the AI icon or readout intercepted by the system pill still open AI.
        let wholeAgentStrip = geometry.cameraCapsule && !geometry.floats
            && compactActivity == .agents && !peeking && stripNotice == nil
        let area = geometry.activationArea(in: size, hasHeader: peeking,
                                           compactActivity: !wholeAgentStrip && (compactActivityIsVisible || stripNotice != nil))
        guard !area.isEmpty else { return nil }
        let frame = geometry.frame(for: size)
        // The bar above an island hung below the top edge takes its clicks too.
        return CGRect(x: frame.minX + area.minX, y: frame.maxY - area.maxY, width: area.width,
                      height: area.height + geometry.floatingDrop)
    }

    private func syncScreenEdgeClicks() {
        // A press the system's island closes on is followed to its release,
        // whatever the island beside it does meanwhile.
        if screenEdgePress?.whole == true, running, !suspended, !expanded { return }
        guard screenEdgeClickArea != nil else { removeScreenEdgeClickMonitors(); return }
        systemIslandClicks.onClick = { [weak self] type, location in
            guard let self, let primary = NSScreen.withMenuBar else { return }
            self.handleScreenEdgeClick(type, at: CGPoint(x: location.x, y: primary.frame.maxY - location.y),
                                       isNotchWindow: false)
        }
        systemIslandClicks.watch(geometry.besideSystemIsland != nil && systemIslandMonitor.showsOpen)
        if let original = screenEdgePress?.notice, let shown = stripNotice, original.clickTarget != shown.clickTarget {
            screenEdgePress = nil
        }
        guard screenEdgeClickMonitors.isEmpty else { return }
        // The menu bar owns the first screen row even above its window level.
        // Observe only mouse clicks, with no event tap or Accessibility requirement.
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .leftMouseDragged]
        if let token = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handleScreenEdgeEvent(event)
        }) { screenEdgeClickMonitors.append(token) }
        if let token = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handleScreenEdgeEvent(event)
            return event
        }) { screenEdgeClickMonitors.append(token) }
    }

    private func handleScreenEdgeEvent(_ event: NSEvent) {
        guard event.type == .leftMouseDown || screenEdgePress != nil else { return }
        // Already read ahead of its window, the island's own included: that
        // one may move from under the pointer before its button is released.
        if systemIslandClicks.isWatching { return }
        guard let location = event.cgEvent?.location, let primary = NSScreen.withMenuBar else {
            screenEdgePress = nil
            return
        }
        handleScreenEdgeClick(event.type, at: CGPoint(x: location.x, y: primary.frame.maxY - location.y),
                              isNotchWindow: event.window === panel)
    }

    /// The page a click on the closed strip opens, where the strip's own
    /// buttons lie under the island's activation area: an agent's mark and
    /// reading open the agents, and a capsule timer's reading the timer. The
    /// camera's gap between the wings keeps the default page.
    private func closedStripModule(at point: CGPoint) -> NotchModule? {
        guard !expanded, !peeking, notice == nil, compactActivityIsVisible, !showsCompactActivityPicker else { return nil }
        let module: NotchModule
        switch compactActivity {
        case .agents: module = .agents
        case .timer where geometry.floats: module = .timer
        default: return nil
        }
        if module == .agents, geometry.floats {
            // On a floating/side capsule, only clicks on the leading AI mark
            // or the trailing readout open AI; blank space opens the default page.
            var placed = geometry
            if placed.besideSystemIsland != nil { placed.surfaceShift = surfaceShift }
            let frame = placed.frame(for: surfaceSize)
            let side = NotchCapsuleLayout.side(geometry)
            let inset = side + NotchCapsuleLayout.endPadding
            let snapshot = AgentUsageService.shared.snapshot
            let working = Set(snapshot.live.map(\.provider)).count
            let marksWidth = NotchCapsuleLayout.agentMarksWidth(working: working)
            let reading = NotchAgentSupport.stripReading(
                snapshot, readout: NotchAgentSupport.readout(),
                display: NotchAgentSupport.limitDisplay(),
                focus: NotchAgentSupport.limitFocus(), now: Date())
            let readoutWidth = NotchCapsuleLayout.width(reading, font: NotchCapsuleLayout.readingFont)
            let onIcon = point.x >= frame.minX + inset && point.x <= frame.minX + inset + marksWidth
            let onReadout = point.x >= frame.maxX - inset - readoutWidth && point.x <= frame.maxX - inset
            return (onIcon || onReadout) ? .agents : nil
        }
        if !geometry.floats, geometry.besideSystemIsland == nil,
           abs(point.x - geometry.screen.midX) < compactActivityGeometry.compactActivityCameraGap / 2 { return nil }
        return module
    }

    /// The system's island takes the clicks meant for this one: around the
    /// camera its pill lies over it, and open, it takes any click outside
    /// itself as its own dismissal.
    private var screenEdgeTakesWholeIsland: Bool {
        (geometry.cameraCapsule && !geometry.floats)
            || (geometry.besideSystemIsland != nil && systemIslandMonitor.showsOpen)
    }

    private func handleScreenEdgeClick(_ type: NSEvent.EventType, at point: CGPoint, isNotchWindow: Bool) {
        // The press that closed the system's island keeps its place, as the
        // island beside it may be on the move by the release.
        let pressed = type == .leftMouseDown ? nil : screenEdgePress.flatMap { $0.whole ? $0.area : nil }
#if LATTICE_DEVELOPMENT
        if systemIslandClicks.isWatching {
            NotchTrace.log("system island click \(type.rawValue) at=\(point) own=\(isNotchWindow) area=\(String(describing: screenEdgeClickArea)) pressed=\(String(describing: pressed)) keeps=\(keepsWorkingSurface) destination=\(windowHost?.containsDestination(point) == true)")
        }
#endif
        guard let area = screenEdgeClickArea ?? pressed else { screenEdgePress = nil; return }
        let local = CGPoint(x: point.x - area.minX, y: area.maxY - point.y)
        switch type {
        case .leftMouseDown:
            screenEdgePress = nil
            // The menu bar a capsule leaves above itself takes its clicks too.
            // Around a camera capsule the system's own pill lies over the
            // island even with nothing to show, and takes every click there.
            let whole = screenEdgeTakesWholeIsland
            let taken = whole ? area.height
                : 1 + (geometry.floatingGap ?? 0) + geometry.floatingDrop
            guard !isNotchWindow, !keepsWorkingSurface,
                  CGRect(x: 0, y: 0, width: area.width, height: taken).contains(local),
                  windowHost?.containsDestination(point) == true,
                  // A control of the island's own keeps its click.
                  !systemIslandClicks.isWatching || stripNotice != nil
                    || windowHost?.activationButton(at: point) != nil else { return }
            screenEdgePress = (area, point, stripNotice, whole)
            hoverWork?.cancel(); hoverWork = nil
            hoverState.close(pointerInside: true)
        case .leftMouseUp:
            let press = screenEdgePress
            screenEdgePress = nil
            defer { if press?.whole == true { syncScreenEdgeClicks() } }
            // Keep the original action through expiry. A notice arriving under a
            // resting press still leaves its wings to the menu bar.
            guard let press, !keepsWorkingSurface, !expanded else { return }
            // A new banner changes even the generic opening to its inbox.
            guard press.notice != nil || stripNotice?.notificationID == nil else { return }
            if geometry.floats, press.notice != nil, notice == nil, point == press.point {
                // The capsule may have shrunk away from a stationary click.
                // The original point was hit-tested and must still be clear of menus.
                let free = CGSize(width: NotchCapsuleLayout.availableWidth(geometry), height: geometry.stripHeight)
                guard geometry.contains(point, in: free) else { return }
            } else {
                guard NotchSupport.screenEdgeArea(area, contains: point)
                        || (stripNotice == nil && NotchSupport.screenEdgeArea(press.area, contains: point)),
                      // Its hover over, the pressed island is already drawing in.
                      // Beside the system's open one, it is following that one shut.
                      press.whole || windowHost?.containsDestination(point) == true else { return }
            }
            if press.whole { clickReadAheadUntil = ProcessInfo.processInfo.systemUptime + 0.3 }
            if let original = press.notice { activateNotice(original, fromEdgePress: true) }
            else if let module = closedStripModule(at: point) {
                if module == .agents { open(.agents) } else { openActivity(module) }
            }
            else if compactActivity == .calendar { openCountdownEvent() } else { open() }
        case .leftMouseDragged:
            // A press at the screen's edge reports a drag at once, often without
            // moving. Only a drag that leaves the island cancels the click.
            guard !NotchSupport.screenEdgeArea(area, contains: point),
                  !(screenEdgePress.map { NotchSupport.screenEdgeArea($0.area, contains: point) } ?? false) else { return }
            screenEdgePress = nil
        default:
            break
        }
    }

    private func removeScreenEdgeClickMonitors() {
        screenEdgeClickMonitors.forEach(NSEvent.removeMonitor)
        screenEdgeClickMonitors.removeAll()
        systemIslandClicks.watch(false)
        screenEdgePress = nil
    }

    private func stopMenuSpaceMonitoring() {
        menuSpaceTimer?.invalidate()
        menuSpaceTimer = nil
        menuSpaceGeneration += 1
    }

    /// Displays that share Spaces show the menu bar on the main one only.
    private var displayHasMenuBar: Bool {
        NSScreen.screensHaveSeparateSpaces || NSScreen.withMenuBar?.frame == geometry.screen
    }

    private func syncMenuSpaceMonitoring() {
        guard !hiddenInFullscreen else { stopMenuSpaceMonitoring(); return }
        // The explicit cover-menus choice also keeps a simulated island at
        // rest. Otherwise its visibility follows AX menu measurements, which
        // can change just because focus moves to another app or display.
        // A display without a menu bar, beside the main one when displays
        // share Spaces, has no menus to leave room for either.
        if running, !suspended, NotchSupport.coversMenus() || !displayHasMenuBar {
            // Nothing to measure: the island keeps the room an empty bar
            // would leave it, over whatever menus and status items are there.
            stopMenuSpaceMonitoring()
            applyMenuSpace(geometry.besideAnchor.map {
                NotchMenuBarLayout.besideRoom(screen: geometry.screen, anchor: $0, cameraWidth: geometry.cameraWidth,
                                              barHeight: geometry.menuBarHeight, occupied: [])
            } ?? NotchMenuBarLayout.sideRoom(screen: geometry.screen, cameraWidth: geometry.cameraWidth,
                                            barHeight: geometry.menuBarHeight, occupied: []))
            return
        }
        guard AXIsProcessTrusted() else {
            stopMenuSpaceMonitoring()
            if geometry.compactSideRoom != nil {
                geometry.compactSideRoom = nil
                refreshPresentation(animated: false)
            }
            return
        }
        let wanted = running && !suspended && (!hiddenUntilHover || NotchSupport.hiddenShowsActivity())
            && !expanded
            && (idleContent != .none || compactActivity != nil || !geometry.isNotched || mascotWantsRoom
                || needsMicMuteRoom)
        guard wanted else { stopMenuSpaceMonitoring(); return }
        guard menuSpaceTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.readMenuSpace() }
        timer.tolerance = 0.2
        menuSpaceTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        readMenuSpace()
    }

    private func invalidateMenuSpace() {
        menuSpaceGeneration += 1
        // Keep a settled layout during a brief remeasurement; a slow read withdraws the old clearance.
        readMenuSpace()
    }

    private func screenParametersDidChange() {
        guard running, !suspended else { return }
        screenRefreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.screenRefreshWork = nil
            guard self.running, !self.suspended else { return }
            self.invalidateMenuSpace()
            self.syncWithPreferences()
        }
        screenRefreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }

    private func readMenuSpace() {
        // The displayed menus belong to the menu bar's owner, which is not the
        // frontmost application while an accessory app such as a launcher has
        // focus; that app's own menu geometry was never laid out. When our own
        // Settings has focus, the menu owner can briefly be nil.
        guard menuSpaceTimer != nil, !menuSpaceReading else { return }
        guard let pid = NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
            ?? (NSApp.isActive ? getpid() : nil) else { applyMenuSpace(nil); return }
        menuSpaceReading = true
        let generation = menuSpaceGeneration
        let geometry = geometry
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? geometry.screen.maxY
        let window = panel?.windowNumber ?? -1
        var timedOut = false
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.menuSpaceTimer != nil, self.menuSpaceReading else { return }
            timedOut = true
            self.applyMenuSpace(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: timeout)
        menuSpaceQueue.async { [weak self] in
            let room = NotchMenuBarSpace.measure(pid: pid, geometry: geometry,
                                                primaryTop: primaryTop, ownWindow: window)
            DispatchQueue.main.async {
                timeout.cancel()
                guard let self else { return }
                self.menuSpaceReading = false
                guard !timedOut, self.menuSpaceTimer != nil else { return }
                guard self.menuSpaceGeneration == generation,
                      (NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
                        ?? (NSApp.isActive ? getpid() : nil)) == pid else {
                    self.readMenuSpace(); return
                }
                self.applyMenuSpace(room)
            }
        }
    }

    private func applyMenuSpace(_ room: CGFloat?) {
        guard geometry.compactSideRoom != room else { return }
        let previousSize = surfaceSize
        let grows = (room ?? 0) > (geometry.compactSideRoom ?? 0)
        geometry.compactSideRoom = room
        // Losing a safe center must also hide an unchanged bare cutout.
        if previousSize != surfaceSize || panel?.isVisible != true || room == nil {
            refreshPresentation(animated: grows)
        } else { syncScreenEdgeClicks() }
    }

    /// Only a laptop reports its lid, and only a laptop can lose its
    /// built-in screen while it keeps running.
    private static let hasLid = BrightnessService.lidClosed() != nil

    private var displayPreference: NotchDisplay {
        NotchDisplay(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.notchDisplay) ?? "") ?? .automatic
    }

    /// The displays as the choice of display reads them: which are built in,
    /// which have a camera housing, and which one has the menu bar.
    private static func displayLayout(_ screens: [NSScreen]) -> (builtIn: [Bool], notched: [Bool], main: Int) {
        (screens.map { CGDisplayIsBuiltin($0.notchDisplayID) != 0 },
         screens.map { $0.safeAreaInsets.top > 0 },
         screens.firstIndex(where: { $0 === NSScreen.withMenuBar }) ?? 0)
    }

    private func screenIndex(in screens: [NSScreen]) -> Int? {
        let preference = displayPreference
        var pointer: Int?
        if preference == .pointer || preference == .all {
            // The island stays on its display until it can follow the pointer.
            let mouse = NSEvent.mouseLocation
            pointer = screens.firstIndex { $0.notchDisplayID == displayID }
                ?? screens.firstIndex { NSMouseInRect(mouse, $0.frame, false) }
        }
        let layout = Self.displayLayout(screens)
        return NotchSupport.screenIndex(preference: preference, builtIn: layout.builtIn, notched: layout.notched,
                                        main: layout.main, pointer: pointer, hasLid: Self.hasLid)
    }


    /// With the chosen display away, as the built-in one with the lid closed,
    /// nothing keeps working for an island that cannot show. The Mac is still
    /// in use elsewhere, so a capture preview moves to its own window, and a
    /// finished timer waits to ring until the island can be dismissed again.
    private func withdrawFromMissingScreen() {

        let fallback = captureFallback
        clearCapture()
        tearDownPresentation()
        NotchTimerService.shared.suspend()
        // The keys go back to the system while nothing can show them.
        if AppFeature.mixer.isAvailable { PreciseVolumeRollerService.shared.syncWithPreferences() }
        if AppFeature.brightness.isAvailable || NotchControlItem.keyboardLightIsSupported() { BrightnessService.shared.syncWithPreferences() }
        fallback?()
    }

    private func updateScreen() {
        let screens = NSScreen.screens
        menuBarMeasurements.retainDisplays(screens.map(\.notchDisplayID))
        guard let index = screenIndex(in: screens) else { withdrawFromMissingScreen(); return }
        let screen = screens[index]
        displayID = screen.notchDisplayID
        syncSystemIslandMonitoring(on: screen)
        var next = baseGeometry(for: screen)
        let sameMenuBar = next.hasSameMenuBar(as: geometry)
        if sameMenuBar { next.compactSideRoom = geometry.compactSideRoom }
        // Stepping beside the system's island, or back, keeps showing until
        // the menus are measured again. When shifting between two beside
        // anchors, preserve the already-measured left menu edge instead of
        // assuming an empty menu bar (which would briefly widen over app menus).
        else if next.besideSystemIsland != nil || geometry.besideSystemIsland != nil {
            if let oldAnchor = geometry.besideAnchor, let newAnchor = next.besideAnchor,
               let oldRoom = geometry.compactSideRoom {
                let oldAvailable = oldRoom * 2 + geometry.cameraWidth
                let newAvailable = oldAvailable + (newAnchor - oldAnchor)
                next.compactSideRoom = newAvailable >= next.cameraWidth
                    ? ((newAvailable - next.cameraWidth) / 2).rounded(.down)
                    : nil
            } else if geometry.besideAnchor != nil, next.besideAnchor != nil, !NotchSupport.coversMenus() {
                // The menus were measured and left no room: that stands until
                // they are measured again, which this change asks for below,
                // rather than an empty bar's room over the app's menus.
                next.compactSideRoom = nil
            } else {
                next.compactSideRoom = next.besideAnchor.flatMap {
                    NotchMenuBarLayout.besideRoom(screen: next.screen, anchor: $0, cameraWidth: next.cameraWidth,
                                                  barHeight: next.menuBarHeight, occupied: [])
                } ?? geometry.compactSideRoom
            }
        }
        let access = NotchQuickAccessEditing.presentationConfiguration(
            editing: expanded && selected == .hub && LatticeHubService.shared.isEditing)
        next.quickAccessBottomInset = access.hasBottom ? NotchQuickAccessLayout.gutter : 0
        if next != geometry { menuSpaceGeneration += 1; geometry = next }
        // A new camera or bar, such as a notch fit being adjusted, measures the
        // menus again at once rather than leaving the wings off until the timer.
        if !sameMenuBar { readMenuSpace() }
        if windowHost == nil {
            windowHost = NotchWindowHost(content: AnyView(NotchView(service: self)), geometry: geometry, size: surfaceSize,
                                        background: { AnyView(NotchWindowBackground(presentation: $0)) },
                                        quickAccess: { AnyView(NotchQuickAccessView(service: self, motion: $0, side: $2, backdrop: $1)) })
            windowHost?.missionControlDidRestore = { [weak self] in
                self?.missionControlDidRestore()
                self?.systemIslandMonitor.followReturn()
            }
            windowHost?.followsSystemIslandClosely = { [weak self] in self?.systemIslandMonitor.followsClosely = $0 }
            panel?.handleSecondaryClick = { [weak self] event in self?.handleClosedIslandRightClick(event: event) ?? false }
            panel?.handleDirectTouches = { [weak self] event in self?.handleDirectTouch(event) ?? false }
            panel?.ownsTouchClick = { [weak self] event in
                guard let self, let panel = self.panel, event.window === panel else { return false }
                return self.directTouchClaimed
                    || self.closedIslandTakesTouch(at: panel.convertPoint(toScreen: event.locationInWindow))
            }
            panel?.takesKeyForInput = { [weak self] in self?.expanded == true }
            windowHost?.missionControlDidConceal = { [weak self] in self?.missionControlDidConceal() }
            windowHost?.setHoverHandler { [weak self] in self?.hover($0) }
            panel?.title = FeatureStrings.notch(L10n.shared.language).title
            syncGestures()
        }
        // Kept for a side island whose system island goes while Mission Control is up.
        if next.besideSystemIsland != nil { windowHost?.cameraGeometry = baseGeometry(for: screen, aroundCamera: true) }
        if acceptsUserInteraction
            && (canDropOnShelf || AppFeature.screenshot.isAvailable || AppFeature.screenRecorder.isAvailable
                || AppFeature.diskImageInstaller.isAvailable || AppFeature.uninstaller.isAvailable) {
            windowHost?.setFileDropActions(NotchFileDropActions(
                canAccept: { [weak self] pasteboard in
                    self?.canAcceptFilePayload(pasteboard) == true
                },
                enter: { [weak self] in self?.scheduleFileDrop($0) },
                accept: { [weak self] in
                    guard let self else { return false }
                    let pasteboard = $0
                    return self.inOnePass { self.accept(pasteboard) }
                },
                exit: { [weak self] in
                    self?.fileDropLeft()
                },
                update: { [weak self] in
                    guard let self else { return false }
                    return self.pendingFileDrop != nil || self.updateFileDrop(at: $0)
                },
                prepareAcceptance: { [weak self] in self?.beginPendingFileDrop() }))
        } else { windowHost?.setFileDropActions(nil) }
        panel?.sharingType = NotchSupport.showsInCaptures() ? .readOnly : .none
        updateFullscreenVisibility(displayID: screen.notchDisplayID)
    }

    /// The system's island as the capsule beside it follows it: its horizontal
    /// span from accessibility, anchored to the display's fixed resting pill
    /// vertical band so mid-spring vertical bounces or taller banners on the
    /// system island never make our side capsule wobble vertically.
    private func compactSystemIsland(_ frame: CGRect, screenMaxY: CGFloat,
                                     cameraDrop: CGFloat, cameraTop: CGFloat, barHeight: CGFloat) -> CGRect {
        let maxCompactHeight = max(28, (barHeight - 6).rounded(.down))
        let height = min(max(28, (cameraTop + 2).rounded()), maxCompactHeight)
        let topDrop = max(0, (cameraDrop + cameraTop - height).rounded())
        // Drawn half a point inside the frame accessibility gives.
        return CGRect(x: frame.minX, y: screenMaxY - topDrop - height, width: frame.width, height: height)
            .insetBy(dx: 0.5, dy: 0.5)
    }

    /// Follows the system's island on a display whose camera sits in a
    /// capsule, the only kind whose menu bar shows one.
    private func syncSystemIslandMonitoring(on screen: NSScreen) {
        let capsuleCamera = NotchSupport.cameraDrop(housing: NotchSupport.cameraHousing(of: screen), screen: screen.frame) > 0
        syncCapsuleHoverMonitoring(running && !suspended && capsuleCamera)
        guard running, !suspended, capsuleCamera, AXIsProcessTrusted() else {
            if systemIslandMonitor.isRunning { systemIslandMonitor.stop() }
            releaseSystemIslandHold(refresh: false)
            laidOutSystemIsland = nil
            return
        }
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            systemIslandMonitor.cameraWidth = max(0, right.minX - left.maxX)
        }
        systemIslandMonitor.onChange = { [weak self] _ in self?.systemIslandDidChange() }
        systemIslandMonitor.start()
    }

    /// Stops reading the system's island and every pointer watch kept for it.
    private func stopSystemIslandMonitoring() {
        syncCapsuleHoverMonitoring(false)
        if systemIslandMonitor.isRunning { systemIslandMonitor.stop() }
        releaseSystemIslandHold(refresh: false)
        laidOutSystemIsland = nil
    }

    /// The system's pill around a camera capsule takes the pointer's moves
    /// over it, so the island's own tracking never hears the pointer reach
    /// the camera. Moves elsewhere are watched instead, and one that lands on
    /// the island counts as an entry.
    private func syncCapsuleHoverMonitoring(_ watching: Bool) {
        if watching, capsuleHoverMonitors.isEmpty {
            let checkEntry: () -> Void = { [weak self] in
                guard let self, !self.expanded, !self.isCollapsing,
                      (!self.inside || (!self.hoverEmphasized && self.hoverWork == nil)),
                      self.containsClosedHover(NSEvent.mouseLocation) else { return }
#if LATTICE_DEVELOPMENT
                NotchTrace.log("capsule hover entry at=\(NSEvent.mouseLocation)")
#endif
                self.hover(true)
            }
            let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
            if let token = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { _ in checkEntry() }) {
                capsuleHoverMonitors.append(token)
            }
            if let token = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { event in
                checkEntry()
                return event
            }) {
                capsuleHoverMonitors.append(token)
            }
        } else if !watching, !capsuleHoverMonitors.isEmpty {
            capsuleHoverMonitors.forEach(NSEvent.removeMonitor)
            capsuleHoverMonitors.removeAll()
        }
    }

    /// Whether `point` lies in the closed island's menu-bar hover band around
    /// a camera capsule, from the menu bar's bottom edge up to the screen's top
    /// edge, evaluated against the resting closed surface rather than an open
    /// island's frame.
    private func closedCapsuleHoverAreaContains(_ point: CGPoint) -> Bool {
        guard geometry.cameraCapsule, !geometry.floats else { return false }
        let barBottom = geometry.screen.maxY - geometry.menuBarHeight
        guard point.y >= barBottom, point.y <= geometry.screen.maxY else { return false }
        let restingFrame = geometry.frame(for: closedRestingSurface.size)
        if point.x >= restingFrame.minX, point.x <= restingFrame.maxX { return true }
        guard let camera = geometry.physicalCamera else { return false }
        let pillOutset = NotchLayout.systemPillHoverOutset.side
        return point.x >= camera.minX - pillOutset && point.x <= camera.maxX + pillOutset
    }

    /// The island's hover, and around a camera capsule the full menu-bar band
    /// above and below the closed island (from the menu bar's bottom edge up to
    /// the display's top edge): the system's pill expands and follows the
    /// pointer anywhere in that band, so leaving either gap out would let the
    /// system pill grow while our island stayed at rest.
    private func containsClosedHover(_ point: CGPoint) -> Bool {
        if openSystemIslandContains(point) { return false }
        if windowHost?.containsHover(point) == true { return true }
        // Beside the system's island the island floats a few points below
        // the screen's top edge: a pointer moving up over it into that gap
        // left its hover, and it collapsed and grew again under the pointer.
        if geometry.besideSystemIsland != nil {
            guard !expanded, !peeking, !noticeExpanded else { return false }
            return besideColumnContains(point)
        }
        guard geometry.cameraCapsule, !geometry.floats, !expanded,
              !peeking, notice != nil || !showsCompactActivityPicker, !noticeExpanded else { return false }
        return closedCapsuleHoverAreaContains(point)
    }

    /// Shows more than its closed strip, over the camera even while the
    /// system's island is there: that one's pill stays in the room the top
    /// row leaves around the camera.
    private var opensOverCamera: Bool { expanded || peeking || noticeExpanded || dragPlaceholder }

    /// Opening beside the system's island goes to the middle of the display,
    /// and closing back beside it. Only one of the two is ever open.
    private func placeForOpening() {
        let opens = opensOverCamera
        if systemIslandMonitor.watchesOpening != opens { systemIslandMonitor.watchesOpening = opens }
        guard running, (heldSystemIsland ?? systemIslandMonitor.frame) != nil,
              opens == (geometry.besideSystemIsland != nil),
              let screen = NSScreen.screens.first(where: { $0.notchDisplayID == displayID }) else { return }
        var next = baseGeometry(for: screen)
        guard opens == (next.besideSystemIsland == nil) else { return }
        if opens {
            besideRoomBeforeOpening = geometry.besideAnchor.map { ($0, geometry.compactSideRoom) }
            closeSystemIsland()
        } else if let before = besideRoomBeforeOpening, before.anchor == next.besideAnchor {
            next.compactSideRoom = before.room
        } else {
            // Until the menus are measured again.
            next.compactSideRoom = next.besideAnchor.flatMap {
                NotchMenuBarLayout.besideRoom(screen: next.screen, anchor: $0, cameraWidth: next.cameraWidth,
                                              barHeight: next.menuBarHeight, occupied: [])
            }
        }
        next.quickAccessBottomInset = geometry.quickAccessBottomInset
        menuSpaceGeneration += 1
        geometry = next
    }
    private var besideRoomBeforeOpening: (anchor: CGFloat, room: CGFloat?)?

    /// The island opens: the system's closes if it is open. Should it stay
    /// open all the same, the island gives way to it.
    private func closeSystemIsland() {
        let wasOpen = systemIslandMonitor.showsOpen
        systemIslandMonitor.closeOpenIsland()
        guard wasOpen else { return }
        systemIslandClosesUntil = ProcessInfo.processInfo.systemUptime + Self.systemIslandClosing
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.systemIslandClosing) { [weak self] in
            guard let self, self.systemIslandMonitor.showsOpen else { return }
            self.giveWayToOpenSystemIsland()
        }
    }
    private static let systemIslandClosing: TimeInterval = 0.5
    private var systemIslandClosesUntil: TimeInterval = 0

    /// The system's island is open: the island closes, unless that one is
    /// already on its way closed. Held open by a drag or a question, the
    /// island closes the system's instead. True when that leaves nothing to
    /// lay out yet.
    @discardableResult
    private func giveWayToOpenSystemIsland() -> Bool {
        guard opensOverCamera else { return false }
        if ProcessInfo.processInfo.systemUptime < systemIslandClosesUntil { return true }
        if dragPlaceholder || heldDrag || islandConfirmationDepth > 0 {
            systemIslandMonitor.closeOpenIsland()
            return true
        }
        collapse()
        return false
    }

    /// The pointer is over the system's open island, which may cover this one.
    private func openSystemIslandContains(_ point: CGPoint) -> Bool {
        systemIslandMonitor.showsOpen && systemIslandMonitor.frame?.contains(point) == true
    }

    /// The system's pill as last seen closed, and the room it takes around
    /// the camera whichever side it reaches further on.
    private var closedSystemIsland: CGRect?
    private func systemPillGap(on screen: NSScreen, middle: CGFloat) -> CGFloat {
        let shown = heldSystemIsland ?? systemIslandMonitor.frame
        guard let shown, shown.intersects(screen.frame),
              let pill = NotchSystemIslandMonitor.isOpen(shown) ? closedSystemIsland : shown else { return 0 }
        return max(0, middle - pill.minX, pill.maxX - middle) * 2
    }

    /// The system's island began or stopped showing an activity, or changed
    /// shape: the island moves beside it or back over the camera.
    private func systemIslandDidChange() {
#if LATTICE_DEVELOPMENT
        NotchTrace.log("system island \(String(describing: systemIslandMonitor.frame))")
#endif
        guard running, !suspended else { return }
        windowHost?.systemIslandEnded = systemIslandMonitor.frame == nil
            ? systemIslandMonitor.endedAt ?? ProcessInfo.processInfo.systemUptime : nil
        windowHost?.systemIslandOpenHeight = systemIslandMonitor.showsOpen ? systemIslandMonitor.frame?.height : nil
        windowHost?.systemIslandStandsEmpty = systemIslandMonitor.frame == nil && systemIslandMonitor.standsEmpty
        if let frame = systemIslandMonitor.frame, !NotchSystemIslandMonitor.isOpen(frame) { closedSystemIsland = frame }
        if systemIslandMonitor.showsOpen, giveWayToOpenSystemIsland() { return }
        syncScreenEdgeClicks()
        // Hovered, the system's island grows under the pointer: the island
        // beside it keeps its place until the pointer leaves, rather than
        // step away and back with every visit.
        let laidOut = heldSystemIsland ?? laidOutSystemIsland
        if let found = systemIslandMonitor.frame, let laidOut,
           NotchSystemIslandMonitor.growsUnderPointer(from: laidOut, to: found, pointer: NSEvent.mouseLocation) {
            if heldSystemIsland == nil {
                heldSystemIsland = laidOut
                watchSystemIslandHover(true)
            }
            return
        }
        releaseSystemIslandHold(refresh: false)
        laidOutSystemIsland = systemIslandMonitor.frame
        let wasBeside = geometry.besideSystemIsland != nil
        updateScreen()
        let isBeside = geometry.besideSystemIsland != nil
        syncMenuSpaceMonitoring()
        let crossed = wasBeside != isBeside && !expanded
        refreshPresentation(animated: true,
                            transitionContent: crossed ? .afterMorph : .none,
                            steady: !expanded)
        // Back over the camera under a pointer that has not moved, as when
        // a swipe sends the system's island away: the system's pill grows
        // for that pointer, and the island grows with it to cover it.
        if crossed, wasBeside, !isBeside, !hoverEmphasized, hoverWork == nil,
           containsClosedHover(NSEvent.mouseLocation) {
#if LATTICE_DEVELOPMENT
            NotchTrace.log("capsule hover entry at=\(NSEvent.mouseLocation) after the system's island left")
#endif
            hover(true)
        }
    }

    /// Beside the system's island, the island's own column: from its bottom
    /// edge up to the screen's top, where a pointer moving up over it into
    /// the gap above stays on it. The band around the camera is the system's
    /// island now: hovered, it grows on its own, and ours stays as it is.
    private func besideColumnContains(_ point: CGPoint) -> Bool {
        var placed = geometry
        placed.surfaceShift = surfaceShift
        let frame = placed.frame(for: surfaceSize)
        return point.x >= frame.minX && point.x <= frame.maxX && point.y >= frame.minY && point.y <= geometry.screen.maxY
    }

    /// Hidden until hover, where the island would show: beside the system's
    /// island when it stands there, over the camera otherwise.
    private func hiddenHoverContains(_ point: CGPoint) -> Bool {
        var placed = geometry
        if let shift = geometry.besideShift(width: geometry.collapsed.width) { placed.surfaceShift = shift }
        return placed.contains(point, in: geometry.collapsed)
    }

    /// The system island's frame the island was last placed beside, and
    /// the one held while the pointer is over the system's island.
    private var laidOutSystemIsland: CGRect?
    private var heldSystemIsland: CGRect?
    private var systemIslandHoverMonitors: [Any] = []

    private func watchSystemIslandHover(_ watching: Bool) {
        if watching, systemIslandHoverMonitors.isEmpty {
            let check: () -> Void = { [weak self] in
                guard let self, let held = self.heldSystemIsland else { return }
                let point = NSEvent.mouseLocation
                let found = self.systemIslandMonitor.frame ?? held
                guard !found.insetBy(dx: -2, dy: -2).contains(point), !held.insetBy(dx: -2, dy: -2).contains(point) else { return }
                self.releaseSystemIslandHold(refresh: true)
            }
            let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
            if let token = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { _ in check() }) {
                systemIslandHoverMonitors.append(token)
            }
            if let token = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { event in check(); return event }) {
                systemIslandHoverMonitors.append(token)
            }
        } else if !watching, !systemIslandHoverMonitors.isEmpty {
            systemIslandHoverMonitors.forEach(NSEvent.removeMonitor)
            systemIslandHoverMonitors.removeAll()
        }
    }

    /// The pointer left the system's island: the island catches up with
    /// whatever shape it settled on meanwhile.
    private func releaseSystemIslandHold(refresh: Bool) {
        watchSystemIslandHover(false)
        guard heldSystemIsland != nil else { return }
        heldSystemIsland = nil
        if refresh { systemIslandDidChange() }
    }

    /// The island's geometry on a display, before its menus are measured.
    private func baseGeometry(for screen: NSScreen, aroundCamera: Bool = false) -> NotchGeometry {
        let cameraWidth: CGFloat
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            cameraWidth = max(0, right.minX - left.maxX)
        } else { cameraWidth = 0 }
        // A camera in its own capsule clear of the top edge: the island takes
        // the capsule's height and hangs at its drop.
        let housing = NotchSupport.cameraHousing(of: screen)
        let cameraDrop = NotchSupport.cameraDrop(housing: housing, screen: screen.frame)
        let cameraTop = cameraDrop > 0 ? housing?.height.rounded() ?? screen.safeAreaInsets.top : screen.safeAreaInsets.top
        let layout = NotchSize(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.notchSize) ?? "") ?? .spacious
        let barHeight = menuBarMeasurements.height(
            displayID: screen.notchDisplayID, frame: screen.frame,
            visibleTop: screen.visibleFrame.maxY, scale: screen.backingScaleFactor,
            statusBarThickness: NSStatusBar.system.thickness)
        // While the system's own island shows a live activity, the island
        // steps aside as a capsule of its own rather than compete with it.
        if !aroundCamera, !opensOverCamera, cameraDrop > 0, let system = heldSystemIsland ?? systemIslandMonitor.frame, system.intersects(screen.frame) {
            return NotchGeometry(screen: screen.frame, safeAreaTop: 0, cameraWidth: 0, layout: layout,
                                 menuBarHeight: barHeight, silhouette: .capsule,
                                 barEdge: 1 / max(1, screen.backingScaleFactor),
                                 besideSystemIsland: compactSystemIsland(system, screenMaxY: screen.frame.maxY,
                                                                         cameraDrop: cameraDrop, cameraTop: cameraTop,
                                                                         barHeight: barHeight))
        }
        var centred = NotchGeometry(screen: screen.frame, safeAreaTop: cameraTop,
                             cameraWidth: cameraWidth, physicalCameraX: screen.auxiliaryTopLeftArea?.maxX,
                             layout: layout,
                             menuBarHeight: barHeight,
                             cameraFit: NotchCameraFit.current(), silhouette: NotchSilhouette.current(),
                             capsuleFit: NotchCapsuleFit.current(),
                             hideMenuBarGap: UserDefaults.standard.bool(forKey: DefaultsKey.notchHideMenuBarGap),
                             outline: UserDefaults.standard.bool(forKey: DefaultsKey.notchOutlineEnabled),
                             barEdge: 1 / max(1, screen.backingScaleFactor),
                             cameraDrop: cameraDrop)
        if cameraDrop > 0 { centred.systemPillGap = systemPillGap(on: screen, middle: screen.frame.midX) }
        return centred
    }

    private func updateFullscreenVisibility(displayID: CGDirectDisplayID) {
        // A game's own full screen leaves the desktop Space in place, so the
        // frontmost app's windows are read when the Space is not full screen.
        let hidden = !UserDefaults.standard.bool(forKey: DefaultsKey.notchShowActivityInFullscreen)
            && (SpaceWindowBridge.topology()?.isFullscreen(on: displayID, separateSpaces: NSScreen.screensHaveSeparateSpaces) == true
                || (coverageSnapshot ?? readCoveredDisplays()).contains(displayID))
        guard hidden != hiddenInFullscreen else { return }
#if LATTICE_DEVELOPMENT
        NotchTrace.log("fullscreen hidden=\(hidden) \(Thread.callStackSymbols.dropFirst().prefix(4).map { $0.split(separator: " ").dropFirst(3).first ?? "" })")
#endif
        // What showed leaves with the island as it draws into the notch.
        if hidden, !expanded { windowHost?.holdDepartingContent() }
        hiddenInFullscreen = hidden
        pendingFullscreenTransition = hidden
        if hidden {
            hoverWork?.cancel(); hoverWork = nil
            hoverEmphasized = false
            hoverLean = 0
            hoverDrop = 0
            heldDrag = false
            dragPlaceholder = false
            // Dismiss any active indicator immediately so the island shrinks
            // directly from the held indicator snapshot to hidden without
            // flashing through the closed desktop strip.
            noticeWork?.cancel(); noticeWork = nil
            notice = nil
            endDeparture()
            noticeExpanded = false
            collapse()
        }
        // Space changes do not run a full preference sync. Re-sync volume and
        // brightness key routing with the island's new state.
        if AppFeature.mixer.isAvailable { PreciseVolumeRollerService.shared.syncWithPreferences() }
        if AppFeature.brightness.isAvailable || NotchControlItem.keyboardLightIsSupported() { BrightnessService.shared.syncWithPreferences() }
    }

    private func fullscreenEnvironmentDidChange() {
        // Only hiding live activity in full screen depends on Spaces and the active app.
        guard running, !suspended,
              hiddenInFullscreen || !UserDefaults.standard.bool(forKey: DefaultsKey.notchShowActivityInFullscreen)
        else { return }
        let ownsSnapshot = coverageSnapshot == nil
        if ownsSnapshot {
            appFullscreenRequest = nil
            coverageSnapshot = readCoveredDisplays()
        }
        defer { if ownsSnapshot { coverageSnapshot = nil } }
        // The poll compares against what was applied, not a later read.
        if let coverageSnapshot { appFullscreenDisplays = coverageSnapshot }
        let wasHidden = hiddenInFullscreen
        updateScreen()
        // Each copy follows full screen on its own display.
        updateFullscreenDisplays()
        syncMirrors()
        // An unchanged state must not cut short a transition on screen, such
        // as the island closing after a click in another app.
        guard hiddenInFullscreen != wasHidden else { return }
        syncVisibleConsumers()
        refreshPresentation(animated: true, fullscreen: hiddenInFullscreen)
    }

    /// A game can enter or leave its own full screen while it stays
    /// frontmost, with no Space or app change to announce it. A light poll
    /// follows that only while the island hides in full screen.
    private func syncAppFullscreenMonitoring() {
        guard running, !suspended, !UserDefaults.standard.bool(forKey: DefaultsKey.notchShowActivityInFullscreen) else {
            stopAppFullscreenMonitoring()
            return
        }
        // Every settings change comes through here; the poll knows the answer.
        guard appFullscreenTimer == nil else { return }
        appFullscreenDisplays = NotchAppFullscreen.coveredDisplays()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.readAppFullscreen() }
        timer.tolerance = 0.3
        appFullscreenTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopAppFullscreenMonitoring() {
        appFullscreenRequest = nil
        appFullscreenTimer?.invalidate()
        appFullscreenTimer = nil
        appFullscreenDisplays = []
    }

    /// Nothing takes the screen while a file is dragged, and the app it comes
    /// from is too busy to be asked about its windows.
    private func readCoveredDisplays() -> Set<CGDirectDisplayID> {
        followsFileDrag ? appFullscreenDisplays : NotchAppFullscreen.coveredDisplays()
    }

    /// Only a change reevaluates the island, so a steady game costs one
    /// window list read per second. The window server can take a frame or more
    /// to list its windows, so that is asked away from the main thread, which
    /// may be opening the island or moving a tile.
    private func readAppFullscreen() {
        guard appFullscreenRequest == nil, !followsFileDrag else { return }
        let request = UUID()
        appFullscreenRequest = request
        NotchAppFullscreen.mayCoverDisplay { [weak self] mayCover in
            guard let self, self.appFullscreenRequest == request else { return }
            self.appFullscreenRequest = nil
            self.appFullscreenWasRead(mayCover: mayCover)
        }
    }

    private func appFullscreenWasRead(mayCover: Bool) {
        guard appFullscreenTimer != nil else { return }
        // A window that covers a display is rare and looked at more closely.
        let covered = mayCover || followsFileDrag ? readCoveredDisplays() : []
        guard covered != appFullscreenDisplays else { return }
        coverageSnapshot = covered
        defer { coverageSnapshot = nil }
        fullscreenEnvironmentDidChange()
    }

    private func installObservers() {
        observe(.default, NSMenu.didBeginTrackingNotification) { [weak self] in
            guard let self else { return }
            self.activityPickerMenuOpen = self.showsCompactActivityPicker
            self.trackingMenu = true
            self.hoverWork?.cancel()
        }
        observe(.default, NSMenu.didEndTrackingNotification) { [weak self] in
            guard let self else { return }
            self.trackingMenu = false
            self.activityPickerMenuOpen = false
            self.hover(self.windowHost?.contains(NSEvent.mouseLocation) == true)
            self.refreshPresentation()
        }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { [weak self] in
            self?.screenParametersDidChange()
        }
        // The files kept after a drop are saved with the settings but are not
        // one, and a sync for them landed in the middle of the page opening.
        let settings = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { [weak self] _ in
            guard !ShelfService.isPersisting else { return }
            if Thread.isMainThread { self?.schedulePreferenceSync() } else {
                DispatchQueue.main.async { self?.schedulePreferenceSync() }
            }
        }
        observers.append((.default, settings))
        observe(.default, NSWindow.didBecomeKeyNotification) { [weak self] in self?.syncPanelKey() }
        observe(.default, NSWindow.didResignKeyNotification) { [weak self] in
            guard let self else { return }
            self.syncPanelKey()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.expanded, !self.pinned, !self.keepsWorkingSurface else { return }
                if self.panel?.isKeyWindow == false && (NSApp.keyWindow == nil || !self.ownsWindow(NSApp.keyWindow)) {
                    self.collapse()
                }
            }
        }
        session.onConsole = SessionActivity.shared.isActive
        session.locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) { [weak self] in
            self?.schedulePreferenceSync()
        }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { [weak self] in
            guard let self else { return }
            self.fullscreenEnvironmentDidChange()
            if self.expanded, !self.pinned, !self.keepsWorkingSurfaceOnOutsideClick {
                self.collapse()
            }
        }
        observe(NotificationCenter.default, NSApplication.didResignActiveNotification) { [weak self] in
            guard let self, self.expanded, !self.keepsWorkingSurfaceOnOutsideClick else { return }
            self.collapse()
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observe(workspace, name) { [weak self] in
                // The room is measured anew, not given up first: that took the
                // activity off the island whenever any app opened or quit. A
                // slow or unreadable bar still withdraws it.
                guard let self, self.menuSpaceTimer != nil else { return }
                self.invalidateMenuSpace()
            }
        }
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { [weak self] in self?.applicationDidActivate() }
        observe(workspace, NSWorkspace.willSleepNotification) { [weak self] in
            self?.updateSession { $0.sleeping = true }
        }
        observe(workspace, NSWorkspace.didWakeNotification) { [weak self] in
            // Sleep ends a screen saver even when its stop goes unannounced.
            self?.updateSession { $0.sleeping = false; $0.screenSaverRunning = false }
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] in
            self?.updateSession { $0.displaysSleeping = true }
        }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] in
            self?.updateSession { $0.displaysSleeping = false }
        }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in
            self?.updateSession { $0.onConsole = false }
        }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in
            self?.updateSession { $0.onConsole = true }
        }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { [weak self] in
            self?.updateSession { $0.locked = true }
        }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] in
            // No screen saver outlasts an unlock, whether or not its stop was announced.
            self?.updateSession { $0.locked = false; $0.screenSaverRunning = false }
        }
        observe(distributed, Notification.Name("com.apple.screensaver.didstart")) { [weak self] in
            self?.updateSession { $0.screenSaverRunning = true }
        }
        observe(distributed, Notification.Name("com.apple.screensaver.didstop")) { [weak self] in
            self?.updateSession { $0.screenSaverRunning = false }
        }
    }

    /// AppStorage can notify during drawing. A preference import or a group
    /// of edits only needs one deferred pass over the final saved settings.
    /// A preference write answers after Settings has finished animating it.
    /// Republishing the island redraws it and the hub inside it, which costs
    /// a few frames; landing that on the frame a switch starts to slide froze
    /// the knob part-way. A burst of writes still collapses into one sync.
    func schedulePreferenceSync() {
        guard running, preferenceSyncWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.preferenceSyncWork = nil
            guard self.running else { return }
            // A motion that started after this was scheduled finishes first.
            if InterfaceMotionHold.remaining > 0 {
                self.schedulePreferenceSync()
                return
            }
            // The island's glass is drawn frame by frame too: a sync landing
            // while it opened held it in solid black until the sync was done.
            if let host = self.windowHost, host.isAnimating {
                host.whenSettled { [weak self] in self?.schedulePreferenceSync() }
                return
            }
            self.syncWithPreferences()
        }
        preferenceSyncWork = work
        // Past a settings switch's slide and the accordion it opens, and past
        // any frame-by-frame motion still running, such as the Stay Awake
        // countdown, which a sync landing mid-slide froze and then jumped.
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.3, InterfaceMotionHold.remaining), execute: work)
    }

    private func applicationDidActivate() {
        guard !suspended else { return }
        fullscreenEnvironmentDidChange()
        invalidateMenuSpace()
        let identifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard identifier != Bundle.main.bundleIdentifier, identifier != AssistiveKeyboard.bundleID else { return }
        panel?.resignKey()
        if expanded, modules.contains(.clipboard) { ClipboardHistoryService.shared.rememberPasteTarget() }
        if expanded, modules.contains(.snippets) { SnippetLibraryService.shared.rememberPasteTarget() }
        if expanded, !pinned,
           // A transient capture owns its dismissal timer. Closing it here
           // on the capture session's focus handoff made the preview flash
           // open and immediately collapse. Persistent history and the empty
           // Captures page remain dismissible when another app activates.
           ((selected == .captures && (captureContent == nil || captureClosesOnCollapse)) ||
            (!keepsWorkingSurface && (selected == .hub || NotchSupport.closesOnActivation(openedByHover: openedByHover, clicked: clickedSinceOpening,
                                           pointerInside: windowHost?.containsHover(NSEvent.mouseLocation) == true)))) {
            collapse()
        }
    }

    private func syncPanelKey() {
        let isKey = panel?.isKeyWindow == true
        if panelIsKey != isKey { panelIsKey = isKey }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         action: @escaping () -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in action() }
        observers.append((center, token))
    }

    private func updateSession(_ change: (inout NotchSessionState) -> Void) {
        guard running else { return }
        let couldPresent = session.canPresent
        let timerCouldRun = session.canRunTimer
        let wasLocked = session.locked
        let wasScreenSaver = session.screenSaverRunning
        change(&session)
        // The lock screen starts leaving before the island comes back, since
        // rebuilding the island holds the main thread for a moment. It stops
        // none of the sources an island that returns takes back.
        if wasLocked, !session.locked { NotchLockScreenService.shared.sync(session) }
        if couldPresent != session.canPresent {
            if session.canPresent {
                let fromUnlock = wasLocked && !session.locked
                let fromScreenSaver = wasScreenSaver && !session.screenSaverRunning
                scheduleSessionPresentationResume(fromUnlock: fromUnlock, fromScreenSaver: fromScreenSaver) { [weak self] in
                    guard let self, self.running, self.session.canPresent else { return }
                    self.syncWithPreferences()
                    self.finishLockHandoff()
                    if fromUnlock { self.reactMascot(.wakeUp) }
                }
            } else {
                cancelSessionPresentationResume()
                if !wasLocked, session.locked { prepareLockHandoff() }
                captureClose?()
                clearCapture()
                tearDownPresentation()
                // The keys go back to the system while nothing can show them.
                if AppFeature.mixer.isAvailable { PreciseVolumeRollerService.shared.syncWithPreferences() }
                if AppFeature.brightness.isAvailable || NotchControlItem.keyboardLightIsSupported() { BrightnessService.shared.syncWithPreferences() }
            }
        }
        // After the island's own teardown or return: what the lock screen
        // starts is not stopped under it, and what the island takes back is
        // not stopped as the lock screen leaves.
        NotchLockScreenService.shared.sync(session)
        // A dark display does not stop an alarm while the same user and Mac
        // remain awake. Privacy changes still apply when presentation is
        // already suspended by the display.
        guard timerCouldRun != session.canRunTimer, !session.canPresent else { return }
        if session.canRunTimer { NotchTimerService.shared.syncWithPreferences() }
        else { NotchTimerService.shared.suspend() }
    }

    /// Defers rebuilding the desktop island after an unlock or screensaver exit
    /// so macOS's WindowServer transition completes at full frame rate without
    /// competing with SwiftUI layout, SkyLight space updates, and event taps.
    private func scheduleSessionPresentationResume(fromUnlock: Bool, fromScreenSaver: Bool, _ work: @escaping () -> Void) {
        cancelSessionPresentationResume()
        guard fromUnlock || fromScreenSaver else {
            work()
            return
        }
        let delay: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.1 : 0.36
        let item = DispatchWorkItem { [weak self] in
            self?.sessionResumeWork = nil
            work()
        }
        sessionResumeWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelSessionPresentationResume() {
        sessionResumeWork?.cancel()
        sessionResumeWork = nil
    }

    private func prepareLockHandoff() {
        guard NotchLockScreenSupport.isEnabled(), session.showsLockScreen,
              let windowHost, panel?.isVisible == true else { return }
#if LATTICE_DEVELOPMENT
        NotchLockTransitionDiagnostics.begin(outgoingWindow: panel?.windowNumber ?? -1)
#endif
        if NotchLockScreenService.shared.prepareHandoff(from: windowHost.visibleFrame, geometry: geometry) {
            // Retire the outgoing reading before slow service teardown can expose
            // it beside a narrowing backdrop or leave a second strip visible.
            if let panel { NotchLockScreenService.shared.retireDesktop(panel) }
#if LATTICE_DEVELOPMENT
            NotchLockTransitionDiagnostics.event("desktop-ordered-out", window: panel?.windowNumber ?? -1)
#endif
        }
    }

    private func finishLockHandoff() {
        let frame = windowHost?.visibleFrame ?? geometry.frame(for: surfaceSize)
        NotchLockScreenService.shared.desktopReady(frame: frame, panel: panel)
    }

    private func installEventMonitors() {
        guard eventMonitors.isEmpty else { return }
        clickedSinceOpening = false
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let token = NSEvent.addGlobalMonitorForEvents(matching: clicks.union(.keyDown), handler: { [weak self] event in
            guard let self else { return }
            // A modal destructive confirmation is in front; it owns keyboard
            // and pointer input until Cancel or Delete is chosen.
            guard self.islandConfirmationDepth == 0 else { return }
            if event.type == .keyDown {
                guard !self.pinned, self.expanded, !self.keepsWorkingSurface else { return }
                // A note stays open while text for it is copied elsewhere.
                guard self.showingSections || !self.selected.isForWriting else { return }
                // Never close both the island and another app's window on Cmd-W.
                // Only the island's own local key handler may consume this shortcut.
                let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
                if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "w" { return }
                let shortcutModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
                guard !event.modifierFlags.intersection(shortcutModifiers).isEmpty else { return }
                self.collapse()
                return
            }
#if LATTICE_DEVELOPMENT
            NotchTrace.log("touchprobe outside-click expanded=\(self.expanded) pinned=\(self.pinned) keeps=\(self.keepsWorkingSurfaceOnOutsideClick) inside=\(self.windowHost?.contains(NSEvent.mouseLocation) == true) at=\(NSEvent.mouseLocation)")
#endif
            guard !self.keepsWorkingSurfaceOnOutsideClick,
                  self.windowHost?.contains(NSEvent.mouseLocation) != true,
                  !self.pointerOverQuickLook(NSEvent.mouseLocation),
                  (NSApp.delegate as? AppDelegate)?.isOverStatusItem(NSEvent.mouseLocation) != true,
                  !AssistiveKeyboard.ownsCocoaPoint(NSEvent.mouseLocation) else { return }
            self.dismissForOutsideClick()
        }) { eventMonitors.append(token) }
        if let token = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown), handler: { [weak self] event in
            guard let self else { return event }
            guard self.islandConfirmationDepth == 0 else { return event }
            if event.type == .keyDown {
                let keyModifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
                if event.keyCode == 53, keyModifiers.isEmpty,
                   self.expanded, !self.showingCommandBar, self.selected == .hub, LatticeHubService.shared.isEditing,
                   self.ownsWindow(event.window) {
                    if let editor = event.window?.firstResponder as? NSTextView, editor.hasMarkedText() {
                        return event
                    }
                    if self.quickAccessEditingPopoverID != nil {
                        self.quickAccessEditingPopoverID = nil
                    } else if LatticeHubService.shared.editingOptionsItem != nil {
                        LatticeHubService.shared.editingOptionsItem = nil
                    } else {
                        LatticeHubService.shared.isEditing = false
                    }
                    return nil
                }
                // Esc and Cmd-W dismiss the entire island, not just its current
                // subpage. Consume the event so Cmd-W cannot close a different
                // window after this nonactivating panel gives up key focus.
                if event.window === self.panel {
                    if self.showingCommandBar { return event }
                    let modifiers = keyModifiers
                    if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "w" {
                        if self.handleScratchpadKey(event) { return nil }
                        self.collapse()
                        return nil
                    }
                    if event.keyCode == 53, modifiers.isEmpty {
                        // Let the input method cancel composition, or a focused
                        // field/find bar cancel its own editing first.
                        if let editor = self.panel?.firstResponder as? NSTextView {
                            if editor.hasMarkedText() { return event }
                            if editor.isFieldEditor,
                               (editor.delegate as AnyObject?) is MixerPercentNativeTextField { return event }
                        }
                        if PlainTextEditor.findBarHasKeyboard(in: self.panel) { return event }
                        // Dismiss a modal page layer before the entire Island.
                        if let closeLayer = self.pageLayers[self.selected] {
                            closeLayer()
                            return nil
                        }
                        self.collapse()
                        return nil
                    }
                }
                // Embedded capture previews own Space and Command-Y. The
                // Island shortcut monitor must not collapse their parent
                // panel before the preview's key handler runs.
                if event.window === self.panel, self.selected == .captures,
                   self.captureContent != nil, !self.showingSections,
                   (event.keyCode == 49 || ScreenshotWindowLayering.isQuickLookShortcut(event)) {
                    return event
                }
                let shortcutModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
                if !event.modifierFlags.intersection(shortcutModifiers).isEmpty {
                    let editingText = (event.window?.firstResponder as? NSTextView) != nil
                        || (!self.showingSections && self.selected.isForWriting)
                    if QuickToolsSupport.shortcutClosesPanel(keyCode: event.keyCode, editingText: editingText) {
                        if !self.pinned, self.expanded, !self.keepsWorkingSurface {
                            self.collapse()
                            return event
                        }
                    }
                }
            }
            if event.type == .rightMouseDown, self.ownsWindow(event.window) {
                let hoverExpands = UserDefaults.standard.bool(forKey: DefaultsKey.notchOpenOnHover)
                    && UserDefaults.standard.bool(forKey: DefaultsKey.notchHoverExpands)
                if hoverExpands, (self.expanded || self.peeking) {
                    self.collapse()
                    return nil
                }
            }
            if event.type == .keyDown, self.ownsWindow(event.window),
               event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
               event.charactersIgnoringModifiers == "," {
                self.openSettings()
                return nil
            }
            // Opening by pointer may assign a control focus automatically.
            // Restore its visible indicator before handling any keyboard input.
            if event.type == .keyDown, event.window === self.panel, !self.showsKeyboardFocus {
                self.showsKeyboardFocus = true
            }
            // The Command Bar inside the island reads its own keys, Escape included.
            if event.type == .keyDown, event.window === self.panel, self.showingCommandBar { return event }
            if event.type == .keyDown, event.window === self.panel {
                let shortcutModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
                if event.keyCode == 49, !event.modifierFlags.intersection(shortcutModifiers).isEmpty { return event }
                let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
                if !self.showingSections, modifiers == [.command, .option],
                   let module = NotchSupport.moduleShortcut(event.charactersIgnoringModifiers ?? "", modules: self.modules) {
                    self.select(module)
                    return nil
                }
                if event.keyCode == 48, modifiers == .control || modifiers == [.control, .shift],
                   let module = NotchSupport.adjacentModule(to: self.selected, modules: self.modules,
                                                           backwards: modifiers.contains(.shift)) {
                    self.select(module)
                    return nil
                }
                if self.handleScratchpadKey(event) { return nil }
                if self.handleClipboardPasteKey(event) { return nil }
            }
            if event.type == .keyDown, event.window === self.panel, self.selected == .hub, !self.showingSections {
                let launcher = LatticeHubService.shared
                // The rail reads across its rows until it scrolls, in the
                // rows the open page leaves it below its header; the editing
                // grid keeps its own rows.
                let flow: QuickToolsSupport.GridFlow = launcher.isEditing
                    ? .rows(columns: NotchSupport.toolColumns)
                    : self.expandedGeometry.toolFlow(count: launcher.visibleItems.count,
                                                     controlsHeight: launcher.notchControlsHeight)
                return launcher.handlePanelKey(event, flow: flow,
                                               isIsland: !launcher.isEditing,
                                               editingRequiresDone: launcher.isEditing)
            }
            let click = clicks.contains(NSEvent.EventTypeMask(rawValue: 1 << event.type.rawValue))
            let islandWindow = self.ownsWindow(event.window)
            // Capture navigation can live in the camera-side header overlay.
            // A mouse-down delivered to our own panel is an inside click even
            // if the animated silhouette has not yet caught up with that wing.
            // Otherwise the outside-click monitor collapses the Island before
            // SwiftUI's Back/History button receives the matching mouse-up.
            let captureHeaderClick = click && islandWindow && self.expanded
                && self.selected == .captures && self.captureContent != nil
            let insideSurface = islandWindow && (
                self.windowHost?.contains(NSEvent.mouseLocation) == true ||
                self.pointerOverChildWindow(NSEvent.mouseLocation) ||
                captureHeaderClick
            )
            if click, insideSurface { self.clickedSinceOpening = true }
            // Nonactivating panels can become key without activating this
            // accessory app. After switching to another app, a user click on
            // the pinned capture preview must explicitly return app focus;
            // otherwise Space/Cmd-Y still go to the app underneath. Do not
            // activate on hover, drag, external clicks or other Island pages.
            if event.type == .leftMouseDown, insideSurface,
               self.expanded, self.selected == .captures, self.captureContent != nil {
                NSApp.activate(ignoringOtherApps: true)
                self.panel?.acceptsKeyFocus = true
                if self.panel?.isKeyWindow != true { self.panel?.makeKey() }
            }
            if click, !self.keepsWorkingSurfaceOnOutsideClick,
               !insideSurface, !self.pointerOverQuickLook(NSEvent.mouseLocation),
               (NSApp.delegate as? AppDelegate)?.isOverStatusItem(NSEvent.mouseLocation) != true,
               !AssistiveKeyboard.ownsCocoaPoint(NSEvent.mouseLocation) { self.dismissForOutsideClick() }
            return event
        }) { eventMonitors.append(token) }
    }

    /// Detach first so the preview's close callback cannot collapse a new page.
    private func dismissForOutsideClick() {
        let dismissesCapture = selected == .captures && captureContent != nil
        let close = dismissesCapture ? captureClose : nil
        if dismissesCapture { clearCapture() }
        // The pointer may reach the compact hover target while the dismissal
        // is still contracting. Re-arm only after that shape has settled;
        // re-check the actual pointer location then (no new move is required).
        defersHoverRevealForOutsideDismiss = true
        collapse()
        if let windowHost {
            windowHost.whenSettled { [weak self] in
                guard let self else { return }
                self.defersHoverRevealForOutsideDismiss = false
                if !self.expanded { self.hover(false) }
            }
        } else {
            defersHoverRevealForOutsideDismiss = false
        }
        close?()
    }

    /// The panel and what hangs from it: a SwiftUI popover opened in the
    /// island is a child window, so a click in it is not a click away.
    private func ownsWindow(_ window: NSWindow?) -> Bool {
        guard let window, let panel else { return false }
        return sequence(first: window, next: { $0.parent }).contains { $0 === panel }
    }

    private func pointerOverChildWindow(_ point: CGPoint) -> Bool {
        panel?.childWindows?.contains { $0.isVisible && $0.frame.contains(point) } == true
    }

    private var gestureScrollMonitors: [Any] = []

    private func removeGestureScrollMonitors() {
        gestureScrollMonitors.forEach(NSEvent.removeMonitor)
        gestureScrollMonitors.removeAll()
    }

    private func syncGestures() {
        if !NotchGestureSupport.isEnabled() {
            gesture = NotchGestureSupport()
            musicSwipe.cancel()
            removeGestureScrollMonitors()
            panel?.handleScroll = nil
            panel?.handleIndirectTouches = nil
            return
        }
        panel?.handleScroll = { [weak self] event in self?.handleScrollAndPull(event) ?? false }
        panel?.handleIndirectTouches = { [weak self] event, view in
            guard let self, self.islandConfirmationDepth == 0 else { return false }
            // The closed music strip swipes whatever page was last open: tied to
            // `selected`, it fell back to the coarser scroll path, with no haptic
            // stages, until the music page was opened again, and stayed that way
            // after a relaunch, which starts on the hub.
            guard self.selected == .music || self.selected == .captures
                    || (!self.expanded && self.compactMusicSwipeIsVisible) else {
                return false
            }
            // A native capture drag takes priority over gesture navigation.
            guard !self.heldDrag else { return false }
            if self.expanded {
                self.panel?.acceptsKeyFocus = true
                if self.panel?.isKeyWindow != true { self.panel?.makeKey() }
            }
            let music = self.musicSwipe.handle(event, in: view, enabled: self.musicSwipeEnabled(event), expanded: self.expanded)
            return self.handleCaptureTouches(event, in: view) || music
        }
        if gestureScrollMonitors.isEmpty {
            if let token = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
                _ = self?.handleScrollAndPull(event)
            }) {
                gestureScrollMonitors.append(token)
            }
        }
    }

    // MARK: - Touchscreen

    private var directTouch = NotchDirectTouchGesture()
    /// A finger on the closed island is being followed to its end.
    private var directTouchClaimed = false

    /// Where a finger on the closed island is the island's to answer: on its
    /// surface, clear of a control drawn there such as the microphone's.
    private func closedIslandTakesTouch(at point: CGPoint) -> Bool {
        guard running, !suspended, !expanded, islandConfirmationDepth == 0, !heldDrag,
              let panel, windowHost?.contains(point) == true else { return false }
        if windowHost?.activationButton(at: point) != nil { return true }
        let view = panel.contentView?.hitTest(panel.convertPoint(fromScreen: point))
        return !NotchGestureSupport.nativeInteraction(at: view).control
    }

    /// A touchscreen has no pointer to hover the closed island open, so a
    /// finger does it: a tap as a click would, a pull down to open, and a
    /// sideways stroke over the music strip to skip the song.
    private func handleDirectTouch(_ event: NSEvent) -> Bool {
        guard let panel else { return false }
        let touches = event.touches(matching: .any, in: nil).filter { $0.type == .direct }
        guard let lead = touches.first else { return false }
        let touching = touches.filter { !$0.phase.intersection(.touching).isEmpty }
        let point = panel.convertPoint(toScreen: lead.location(in: nil))
        if !directTouchClaimed {
            guard touches.contains(where: { $0.phase == .began }), touching.count == 1,
                  closedIslandTakesTouch(at: point) else { return false }
            directTouchClaimed = true
            directTouch = NotchDirectTouchGesture()
            _ = directTouch.update(.began, at: point, time: event.timestamp)
            return true
        }
        let phase: NotchDirectTouchGesture.Phase =
            touches.contains(where: { $0.phase == .cancelled }) ? .cancelled
            : touching.isEmpty ? .ended
            : touches.contains(where: { $0.phase == .began }) ? .began : .moved
        let swipes = NotchGestureSupport.isEnabled() && modules.contains(.music) && compactMusicSwipeIsVisible
        let outcome = directTouch.update(phase, at: point, time: event.timestamp,
                                         fingers: max(1, touching.count), swipes: swipes)
        if phase == .ended || phase == .cancelled { directTouchClaimed = false }
        guard !expanded else { return true }
        switch outcome {
        case .none: break
        case .tap:
            if let button = windowHost?.activationButton(at: point) { button.pressFromTouch() }
            else { openDefault() }
        case .pullDown:
            hoverWork?.cancel()
            openDefault()
        case .swipe(let forward):
            if NotchMusicService.shared.skipFromGesture(forward: forward), NotchSupport.usesHapticFeedback() {
                NotchMusicSwipeHaptics.shared.tap()
            }
        }
        return true
    }

    private func musicSwipeEnabled(_ event: NSEvent) -> Bool {
        guard running, !suspended, NotchGestureSupport.isEnabled(), let panel,
              !trackingMenu, !heldDrag,
              !showingSections, !showingCommandBar,
              modules.contains(.music), compactMusicSwipeIsVisible || (expanded && selected == .music),
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else {
            return false
        }
        let point = event.window != nil ? panel.convertPoint(toScreen: event.locationInWindow) : NSEvent.mouseLocation
        let windowPoint = event.window != nil ? event.locationInWindow : panel.convertPoint(fromScreen: point)
        let interaction = NotchGestureSupport.nativeInteraction(at: panel.contentView?.hitTest(windowPoint))
        let header = NotchSupport.gestureIsOverHeader(expanded: expanded, peeking: false,
            fromTop: panel.frame.maxY - point.y, safeTop: expanded ? expandedGeometry.headerTopInset : geometry.safeContentTop,
            height: expanded ? expandedGeometry.headerRowHeight : NotchLayout.headerHeight)
        let inside = windowHost?.contains(point) == true || windowHost?.containsHover(point) == true
        // On the music page the header strip skips tracks sideways too; the
        // stroke's first travel still leaves up and down to closing.
        let blocksHeader = header && !(expanded && selected == .music)
        return inside && !blocksHeader && !interaction.control && !interaction.scroll
    }

    /// A screenshot's native drag has exclusive ownership of the trackpad until
    /// its AppKit session ends. Otherwise indirect touch events continue to
    /// drive the capture-history swipe UI while the file is being dragged.
    func capturePreviewDragChanged(_ active: Bool) {
        guard capturePreviewDragging != active else { return }
        if active { guard selected == .captures, captureContent != nil else { return } }
        capturePreviewDragging = active
        heldDrag = active
        captureTrackpadGesture = NotchCaptureTrackpadGesture()
        if captureHistoryGestureProgress != 0 { captureHistoryGestureProgress = 0 }
    }

    private func handleCaptureTouches(_ event: NSEvent, in view: NSView) -> Bool {
        let interaction = NotchGestureSupport.nativeInteraction(at: panel?.contentView?.hitTest(event.locationInWindow))
        let point = panel?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        let inHeader = NotchSupport.gestureIsOverHeader(
            expanded: expanded, peeking: false,
            fromTop: (panel?.frame.maxY ?? point.y) - point.y,
            safeTop: expanded ? expandedGeometry.headerTopInset : geometry.safeContentTop,
            height: expanded ? expandedGeometry.headerRowHeight : NotchLayout.headerHeight)
        let enabled = running && !suspended && expanded && selected == .captures && captureContent != nil
            && NotchGestureSupport.isEnabled() && !trackingMenu && !heldDrag
            && !showingSections && !showingCommandBar
            && !inHeader && !interaction.control
            && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
        let completed = captureTrackpadGesture.handle(event, in: view, enabled: enabled)
        // One-finger trackpad drags generate frequent touchesMoved events,
        // although this TWO-finger history swipe reports progress 0 for all
        // of them. Re-publishing 0 invalidates the entire Island each frame.
        let progress = captureTrackpadGesture.progress
        if captureHistoryGestureProgress != progress { captureHistoryGestureProgress = progress }
        if completed {
            showCaptureHistory()
            provideHapticFeedback()
        }
        return enabled
    }

    private func handleScroll(_ event: NSEvent) -> Bool {
        handleGesture(event)
    }

    /// Every scroll that reaches the island, then its pull drawn to match.
    private func handleScrollAndPull(_ event: NSEvent) -> Bool {
        let handled = handleScroll(event)
        syncPull(with: event)
        return handled
    }

    /// The island follows a trackpad's vertical pull before it opens or
    /// closes: pulled down from rest it stretches, widens a little and its
    /// content blurs; pulled up while open it shrinks and blurs; pulled down
    /// while open it gives a little, like a rubber band. Lifting the fingers
    /// short of the threshold springs it back.
    private func syncPull(with event: NSEvent) {
        // Opening or closing, momentum carries the pull on into the resize it
        // commits, so the motion stays one throw. The open island's rubber
        // band has nothing to commit: it lets go the moment the fingers lift.
        if !event.phase.intersection([.began, .mayBegin]).isEmpty { pullLifted = false; pullTouchFresh = true }
        if expanded, gesture.pull > 0,
           !event.phase.intersection([.ended, .cancelled]).isEmpty || !event.momentumPhase.isEmpty {
            pullLifted = true
        }
        // A throw that runs out, or a slow lift with no throw after it, lets go.
        if !event.momentumPhase.intersection([.ended, .cancelled]).isEmpty { pullLifted = true }
        pullLiftWork?.cancel(); pullLiftWork = nil
        if event.momentumPhase.isEmpty, !event.phase.intersection([.ended, .cancelled]).isEmpty, pulling {
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.pulling else { return }
                self.pullLifted = true
                self.pulling = false
                self.windowHost?.releasePull()
            }
            pullLiftWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
        }
        let pull = gesture.pull
        guard let host = windowHost, pull != 0, !pullLifted,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            if pulling {
                pulling = false
                windowHost?.releasePull()
            }
            return
        }
        // Only fingers just set down may cut a running resize short: one the
        // pointer's arrival started. Fingers still moving after the pull
        // opened the island must let that opening play out.
        let begins = !pulling && pullTouchFresh
        pullTouchFresh = false
        if !pulling {
            pulling = true
            // The cover's name would widen the strip mid-pull, a resize the
            // pull would wait out and then jump; it waits for the next hover.
            musicNamingWork?.cancel(); musicNamingWork = nil
        }
        let threshold = max(1, gesture.pullThreshold)
        if pull < 0 {
            // Closing: shrinks toward the strip as the fingers rise.
            let progress = min(1, -pull / threshold)
            host.setPull(height: -surfaceSize.height * 0.18 * progress, widthScale: 1 - 0.05 * progress,
                         stretch: 1 - 0.1 * progress, blur: 8 * progress, begins: begins)
        } else if expanded {
            // Already open: a rubber band that gives less the further it goes.
            let give = 40 * (1 - 1 / (pull / 60 + 1))
            host.setPull(height: give, widthScale: 1 + 0.015 * give / 40,
                         stretch: 1 + 0.06 * give / 40, blur: 0, begins: begins)
        } else {
            // Opening: stretches and blurs on the way to the threshold.
            let progress = min(1, pull / threshold)
            let eased = pow(progress, 0.8)
            drawOpeningPull(eased, on: host, begins: begins)
        }
    }

    /// The closed island pulled `eased` of the way to opening.
    private func drawOpeningPull(_ eased: CGFloat, on host: NotchWindowHost, begins: Bool) {
        let resting = surfaceSize
        let beside = geometry.besideSystemIsland != nil
        let depth = (beside ? NotchPullStretch.sideGrowth
                     : geometry.cameraCapsule ? NotchPullStretch.capsuleDepth : NotchPullStretch.depth) * eased
        var widening = resting.width * 0.08 * eased
        if beside {
            widening = NotchHoverEmphasis.grown(resting, by: depth).width - resting.width
        } else if geometry.cameraCapsule {
            // Around a camera capsule it grows toward the open island's
            // proportions, so a bare island opens out rather than down.
            let room = NotchWindowHost.pullRoom.width
            widening = max(widening,
                           NotchPullStretch.widening(from: resting, open: expandedSize, height: depth, limit: room),
                           NotchPullStretch.capsuleWidening(width: resting.width, height: resting.height + depth,
                                                            limit: room) * eased)
        }
        host.setPull(height: depth, widthScale: 1 + widening / max(1, resting.width),
                     stretch: beside ? 1 + depth / max(1, resting.height) : 1 + 0.18 * eased,
                     blur: 5 * eased, begins: begins, drop: beside ? NotchPullStretch.sideDrop * eased : 0)
    }

    private func handleGesture(_ event: NSEvent) -> Bool {
        // Gesture input must never make the Island key over its modal alert.
        guard islandConfirmationDepth == 0 else { return false }
        guard running, !suspended, NotchGestureSupport.isEnabled(), let panel,
              !trackingMenu, !heldDrag,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else {
            gesture = NotchGestureSupport()
            musicSwipe.cancel()
            captureHistoryGestureProgress = 0
            return false
        }
        let screenPoint = event.window != nil ? panel.convertPoint(toScreen: event.locationInWindow) : NSEvent.mouseLocation
        let insideIsland = !openSystemIslandContains(screenPoint)
            && (windowHost?.contains(screenPoint) == true || windowHost?.containsHover(screenPoint) == true)
        // Once a phased swipe begins inside the island, keep tracking its
        // remaining events (including momentum) even if the cursor drifts out
        // of the island window or pull-shrinking moves the edge past the cursor.
        let continuesOutside = !insideIsland && gesture.isTracking
            && (!event.phase.isEmpty || !event.momentumPhase.isEmpty)
            && !event.phase.contains(.began)
            // The fingers may turn back while the island is still closing.
            // Closed, it opens only from the island itself, not from where
            // the open one's edge happened to be.
            && !(gesture.hasClosedIsland && windowHost?.isResizing != true)
        guard insideIsland || continuesOutside else {
            gesture = NotchGestureSupport()
            musicSwipe.cancel()
            captureHistoryGestureProgress = 0
            return false
        }
        if continuesOutside {
            let x = Double(event.scrollingDeltaX) * (event.hasPreciseScrollingDeltas ? 1 : 24)
            let y = NotchGestureSupport.movement(Double(event.scrollingDeltaY), precise: event.hasPreciseScrollingDeltas,
                                                 inverted: event.isDirectionInvertedFromDevice)
            let action = gesture.handle(x: x, y: y, timestamp: event.timestamp,
                                        began: false,
                                        ended: !event.phase.intersection([.ended, .cancelled]).isEmpty,
                                        momentum: !event.momentumPhase.isEmpty,
                                        precise: event.hasPreciseScrollingDeltas,
                                        hasPhase: !event.phase.isEmpty,
                                        allowVertical: true, allowHorizontal: false,
                                        expanded: expanded, deepDismiss: expanded)
            guard let action else { return false }
            switch action {
            case .open:
                provideStrongHapticFeedback()
                open(feedback: false)
            case .close:
                provideStrongHapticFeedback()
                collapse()
            }
            return true
        }
        // Only the open island takes the keyboard for a gesture.
        if expanded, !panel.isKeyWindow { panel.makeKey() }
        let fromTop = panel.frame.maxY - screenPoint.y
        let inHeader = NotchSupport.gestureIsOverHeader(expanded: expanded, peeking: peeking,
                                                       fromTop: fromTop, safeTop: expanded ? expandedGeometry.headerTopInset : geometry.safeContentTop,
                                                       height: expanded ? expandedGeometry.headerRowHeight : NotchLayout.headerHeight)
        let windowPoint = event.window != nil ? event.locationInWindow : panel.convertPoint(fromScreen: screenPoint)
        let interaction = NotchGestureSupport.nativeInteraction(at: panel.contentView?.hitTest(windowPoint))
        let musicSurface = modules.contains(.music)
            && (compactMusicSwipeIsVisible || (expanded && selected == .music && !showingSections
                                          && !showingCommandBar))
        let captureSurface = expanded && selected == .captures && captureContent != nil
            && !showingSections && !showingCommandBar
        // The preview has a distance-checked two-finger gesture for History.
        // The header must use the ordinary vertical scroll gesture so swiping
        // up over the menu-bar strip collapses the Island instead.
        if captureSurface && !inHeader {
            return !interaction.control && event.hasPreciseScrollingDeltas
        }
        let watchSurface = expanded && selected == .watch
            && !showingSections && !showingCommandBar
        if watchSurface && !inHeader {
            gesture = NotchGestureSupport()
            return false
        }
        let isHub = expanded && selected == .hub && !showingSections && !showingCommandBar
        // A utility page keeps its body's scrolling; its header strip still
        // closes the island with a swipe up, as every page's does.
        if isHub && LatticeHubService.shared.activeUtility != nil && !inHeader {
            gesture = NotchGestureSupport()
            return false
        }
        let hubSurface = isHub && LatticeHubService.shared.activeUtility == nil
        let vertical = NotchGestureSupport.allowsVertical(expanded: expanded, inHeader: inHeader,
                                                          musicSurface: musicSurface,
                                                          hubSurface: hubSurface,
                                                          control: interaction.control, scroll: interaction.scroll)
        let horizontal = !interaction.control && !interaction.scroll && !inHeader && musicSurface
        let x = Double(event.scrollingDeltaX) * (event.hasPreciseScrollingDeltas ? 1 : 24)
        // One owner per stroke: a sideways stroke is the music's to the end;
        // anything else stays the island's. At the screen's top edge only this
        // global copy of the scroll arrives, and it drives the same stages.
        if musicSwipe.scroll(dx: Double(event.scrollingDeltaX), dy: Double(event.scrollingDeltaY),
                             phase: event.phase, momentum: !event.momentumPhase.isEmpty,
                             precise: event.hasPreciseScrollingDeltas, timestamp: event.timestamp,
                             enabled: musicSwipeEnabled(event), expanded: expanded,
                             inverted: event.isDirectionInvertedFromDevice) {
            return true
        }
        let y = NotchGestureSupport.movement(Double(event.scrollingDeltaY), precise: event.hasPreciseScrollingDeltas,
                                             inverted: event.isDirectionInvertedFromDevice)
        let deepDismiss = expanded && !inHeader
        let action = gesture.handle(x: x, y: y, timestamp: event.timestamp,
                                    began: event.phase.contains(.began),
                                    ended: !event.phase.intersection([.ended, .cancelled]).isEmpty,
                                    momentum: !event.momentumPhase.isEmpty,
                                    precise: event.hasPreciseScrollingDeltas,
                                    hasPhase: !event.phase.isEmpty,
                                    allowVertical: vertical, allowHorizontal: horizontal,
                                    expanded: expanded, deepDismiss: deepDismiss)
        guard let action else { return false }
        switch action {
        case .open:
            provideStrongHapticFeedback()
            open(feedback: false)
        case .close:
            provideStrongHapticFeedback()
            collapse()
        }
        return true
    }

    private func removeEventMonitors() {
        musicSwipe.cancel()
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors.removeAll()
    }

    func showUpdate() {
        guard running, !suspended, expanded, case .available = UpdateService.shared.state else { return }
        collapse()
        appDelegate()?.showUpdatePreview()
    }

    private func bindEvents() {
        subscriptions.removeAll()
        // Focus / Do Not Disturb toggles briefly widen macOS's own island
        // (including alongside an active Camera indicator); poke immediately
        // so our shifted island moves out of its way without overlapping.
        Publishers.Merge3(
            DoNotDisturbState.shared.$isActive.dropFirst().removeDuplicates().map { _ in () },
            DistributedNotificationCenter.default()
                .publisher(for: Notification.Name("_NSDoNotDisturbEnabledNotification")).map { _ in () },
            DistributedNotificationCenter.default()
                .publisher(for: Notification.Name("_NSDoNotDisturbDisabledNotification")).map { _ in () }
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.systemIslandMonitor.poke() }
        .store(in: &subscriptions)
        if modules.contains(.timer) {
            NotchTimerService.shared.$session.removeDuplicates().receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.syncMenuSpaceMonitoring()
                    self?.objectWillChange.send()
                    self?.refreshPresentation()
                }.store(in: &subscriptions)
        }
        if modules.contains(.watch) {
            // The strip resizes with its reading, and when the area turns
            // out to hold only a picture.
            let watch = NotchWatchService.shared
            Publishers.CombineLatest3(watch.$state.removeDuplicates(), watch.$headline.removeDuplicates(),
                                      watch.$preview.map { $0 != nil }.removeDuplicates())
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.syncMenuSpaceMonitoring()
                    self?.objectWillChange.send()
                    self?.refreshPresentation()
                }.store(in: &subscriptions)
        }
        if modules.contains(.music) {
            let music = NotchMusicService.shared
            music.$playback.combineLatest(music.$artwork, music.$artworkTint)
                .sink { [weak self] playback, artwork, tint in
                    self?.systemIslandMonitor.poke()
                    // @Published sends before storing the new value. Keep the last
                    // visible track and cover before playback disappears.
                    guard playback != nil else { return }
                    self?.rememberPresentedMusic(playback: playback, artwork: artwork, tint: tint)
                    // Keep the active track notice's cover up to date when artwork arrives
                    // after the notice appeared, without letting a newly skipped track's
                    // artwork leak in while `heldMusic` holds the previous song.
                    if let self, self.heldMusic == nil, let notice = self.notice, notice.event == .track,
                       let playback, playback.track.title == notice.title {
                        self.noticedMusic = NotchCompactMusicSnapshot(
                            playback: playback, artwork: artwork, tint: tint,
                            palette: NotchMusicService.shared.artworkGlowPalette,
                            geometry: self.compactActivityGeometry)
                    }
                }.store(in: &subscriptions)
            // Received at once, before the reading that ends the song is
            // published, so the strip leaves as its own song, cover included.
            music.trackEnds
                .sink { [weak self] in self?.holdEndingTrack() }
                .store(in: &subscriptions)
            music.$playback.map { ($0 != nil, $0?.isPlaying == true, $0?.track.appPID, $0?.track.appBundleIdentifier) }
                .removeDuplicates { $0 == $1 }.receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.syncMenuSpaceMonitoring()
                    self?.objectWillChange.send()
                    self?.refreshPresentation()
                }.store(in: &subscriptions)
            // A strip naming its song fits the next song's name in place, or
            // its cover and bars when the next reading names nothing.
            music.$playback.map { [$0?.track.title, $0?.track.artist] }.removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.fitNamedMusicStrip() }
                .store(in: &subscriptions)
            // The strip's button shows what a click asked for until the player
            // says the same, or moves on to another song.
            music.$playback.map { $0?.isPlaying }.removeDuplicates().receive(on: DispatchQueue.main)
                .sink { [weak self] playing in
                    if let self, self.musicStripRequest == playing { self.endMusicStripRequest() }
                }.store(in: &subscriptions)
            // Received once the reading of the song or player taking over is
            // stored, so the island refreshes for that one.
            music.$playback.removeDuplicates(by: NotchPlayback.sameRecording).receive(on: DispatchQueue.main)
                .sink { [weak self] playback in self?.endMusicStripSong(playback) }
                .store(in: &subscriptions)
            // Music starting, not music already playing when the island came up.
            music.$playback.map { $0?.isPlaying == true }
                .removeDuplicates().dropFirst().filter { $0 }.receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.mascotHearsMusic() }
                .store(in: &subscriptions)
            // A capsule names each new song for a moment: the song playing,
            // or the next one once the notice releases the song it held.
            music.$playback.map { $0?.track.title }.removeDuplicates().map { _ in () }
                .merge(with: $heldMusic.map { $0?.playback.track.title }.removeDuplicates().map { _ in () })
                .receive(on: DispatchQueue.main)
                .sink { [weak self] in self?.nameCapsuleSong() }
                .store(in: &subscriptions)
        }
        if NotchSupport.routes(.track) {
            // Received at once, on the main thread, while the strip still
            // shows the previous song.
            NotchMusicService.shared.trackChanges
                .sink { [weak self] in self?.scheduleTrackNotice() }
                .store(in: &subscriptions)
        }
        if modules.contains(.hub) {
            // The hub page is a rail sized by its tiles; editing or a
            // hosted utility turns it into a page.
            let launcher = LatticeHubService.shared
            launcher.$isEditing.map { _ in () }
                .merge(with: launcher.$hiddenItemsRaw.map { _ in () })
                .dropFirst(2).receive(on: DispatchQueue.main)
                .sink { [weak self] in
                    guard let self, self.expanded, [.hub, .controls, .mixer].contains(self.selected), !self.showingSections else { return }
                    self.refreshPresentation()
                }.store(in: &subscriptions)
        }

        DeviceControlsNavigationState.shared.$currentSubpage
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] subpage in
                guard let self else { return }
                // showDeviceControlsSubpage already paged the island; a second
                // .page transition restarts the content fade from zero and
                // blanks the new page for a moment.
                if let paged = self.pagedDeviceControlsSubpage {
                    self.pagedDeviceControlsSubpage = nil
                    if paged == subpage { return }
                }
                guard self.expanded,
                    !self.showingSections,
                    [.hub, .controls, .mixer].contains(self.selected),
                    LatticeHubService.shared.activeUtility == .deviceControls
                else {
                    return
                }

                self.refreshPresentation(transitionContent: .page)
            }
            .store(in: &subscriptions)

        DeviceControlsNavigationState.shared.$contentHeight
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self,
                    self.expanded,
                    !self.showingSections,
                    [.hub, .controls, .mixer].contains(self.selected),
                    LatticeHubService.shared.activeUtility == .deviceControls
                else {
                    return
                }

                self.refreshPresentation()
            }
            .store(in: &subscriptions)

        // The wallpaper page is as tall as what it shows; only a changed
        // height, worked out from its fixed measures, resizes the island.
        let wallpaper = WallpaperService.shared
        Publishers.MergeMany(
            wallpaper.$entries.map { _ in () }.eraseToAnyPublisher(),
            wallpaper.$filter.map { _ in () }.eraseToAnyPublisher(),
            wallpaper.$ownSources.map { _ in () }.eraseToAnyPublisher(),
            wallpaper.$isLoading.map { _ in () }.eraseToAnyPublisher(),
            wallpaper.$isDownloading.map { _ in () }.eraseToAnyPublisher(),
            wallpaper.$lastError.map { _ in () }.eraseToAnyPublisher())
            .receive(on: DispatchQueue.main)
            .map { WallpaperIslandLayout.height(for: wallpaper) }
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self,
                    self.expanded,
                    !self.showingSections,
                    [.hub, .controls].contains(self.selected),
                    LatticeHubService.shared.activeUtility == .wallpaper
                else {
                    return
                }

                self.refreshPresentation()
            }
            .store(in: &subscriptions)

        let urlCleaner = URLCleanerService.shared
        Publishers.Merge(
            urlCleaner.$recent.map { _ in () },
            urlCleaner.$isRunning.map { _ in () }
        )
        .receive(on: DispatchQueue.main)
        .map { URLCleanerIslandLayout.height(for: urlCleaner) }
        .removeDuplicates()
        .sink { [weak self] _ in
            guard let self,
                self.expanded,
                !self.showingSections,
                [.hub, .controls].contains(self.selected),
                LatticeHubService.shared.activeUtility == .urlCleaner
            else {
                return
            }

            self.refreshPresentation()
        }
        .store(in: &subscriptions)

        WindowSnappingNavigationState.shared.$contentHeight
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self,
                    self.expanded,
                    !self.showingSections,
                    [.hub, .controls].contains(self.selected),
                    LatticeHubService.shared.activeUtility == .windowLayout
                else {
                    return
                }

                self.refreshPresentation()
            }
            .store(in: &subscriptions)

        let systemNavigation = SystemNavigationState.shared
        SystemMonitor.shared.$snapshot
            .receive(on: DispatchQueue.main)
            .map { [weak self] snapshot -> CGFloat? in
                guard let self, self.expanded else { return nil }
                return self.systemWidgetHeight(for: snapshot)
            }
            .removeDuplicates()
            .compactMap { $0 }
            .sink { [weak self] _ in self?.refreshPresentation() }
            .store(in: &subscriptions)
        systemNavigation.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.expanded,
                      self.systemWidgetHeight(for: SystemMonitor.shared.snapshot) != nil else { return }
                self.refreshPresentation()
            }.store(in: &subscriptions)
        if NotchSupport.routes(.download) {
            NotchDownloadService.shared.$items.receive(on: DispatchQueue.main).sink { [weak self] _ in
                self?.syncMenuSpaceMonitoring()
                self?.objectWillChange.send()
                self?.refreshPresentation()
            }.store(in: &subscriptions)
            NotchDownloadService.shared.onArrival = { [weak self] item in
                self?.show(NotchNotice(event: .download,
                    title: FeatureStrings.notchFiles(L10n.shared.language).completed,
                    detail: item.name, symbol: "arrow.down.circle.fill", mascot: .celebrate))
                self?.reactMascot(.celebrate)
            }
            NotchDownloadService.shared.onFailure = { [weak self] in self?.reactMascot(.confused) }
        }
        MicMuteService.shared.$isMuted.combineLatest(MicMuteService.shared.$warning)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                self?.syncMenuSpaceMonitoring()
                self?.refreshPresentation()
            }.store(in: &subscriptions)
        // Its page may also be open from the Hub while the island has none of its own.
        if AppFeature.videoDownloader.isAvailable {
            VideoDownloader.shared.isExpandedFocused = { [weak self] in
                self?.showsVideoDownloader == true
            }
            Publishers.MergeMany(
                VideoDownloader.shared.$isDownloading.map { _ in () }.eraseToAnyPublisher(),
                VideoDownloader.shared.$isPaused.map { _ in () }.eraseToAnyPublisher(),
                VideoDownloader.shared.$isCompletedSustaining.map { _ in () }.eraseToAnyPublisher(),
                VideoDownloader.shared.$info.map { _ in () }.eraseToAnyPublisher(),
                VideoDownloader.shared.$error.map { _ in () }.eraseToAnyPublisher(),
                VideoDownloader.shared.$output.map { _ in () }.eraseToAnyPublisher(),
                VideoDownloader.shared.$websiteFailure.map { _ in () }.eraseToAnyPublisher()
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncMenuSpaceMonitoring()
                self?.objectWillChange.send()
                self?.refreshPresentation()
            }.store(in: &subscriptions)
        }
        if modules.contains(.agents) {
            // Only what changes the island's size or strip: a turn starting or
            // ending, the first read landing, which agents have cards, and
            // which are working, since each one's mark widens the strip.
            AgentUsageService.shared.$snapshot
                .map {
                    ($0.loaded, $0.live.isEmpty, $0.seen, $0.cursorProjectsFound,
                     NotchAgentSupport.hasMeteredCursorHistory(in: $0), Set($0.live.map(\.provider)))
                }
                .removeDuplicates(by: ==)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.syncMenuSpaceMonitoring()
                    self?.objectWillChange.send()
                    self?.refreshPresentation()
                }.store(in: &subscriptions)
        }
        if modules.contains(.calendar) {
            NotchCalendarService.shared.$countdown.removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.syncMascotCalendar()
                    self?.syncMenuSpaceMonitoring()
                    self?.objectWillChange.send()
                    self?.refreshPresentation()
                }.store(in: &subscriptions)
        }
        // The companion is wide awake while Keep Awake holds the Mac up, and
        // yawns as it lets go.
        KeepAwakeManager.shared.$isActive.removeDuplicates().dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncMascotKeepAwake() }
            .store(in: &subscriptions)
        if NotchKeepAwakeSupport.showsActivity() {
            // A session starting or ending, or its end moving, which can
            // change the reading and the wings it needs.
            let awake = KeepAwakeManager.shared
            awake.$isActive.combineLatest(awake.$endDate).removeDuplicates { $0 == $1 }
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.syncMenuSpaceMonitoring()
                    self?.objectWillChange.send()
                    self?.refreshPresentation()
                }.store(in: &subscriptions)
        }
        if NotchSupport.routes(.agents) {
            AgentUsageService.shared.events.receive(on: DispatchQueue.main)
                .sink { [weak self] in self?.showAgentEvent($0) }
                .store(in: &subscriptions)
        }
        stopPower()
        stopClipboardMonitoring()
        if NotchSupport.routes(.volume) {
            bindVolumeEvents()
        }
        if NotchSupport.routes(.inputSource) {
            // The layout labels already refresh on every source change and
            // post when they do, including once at launch; the current source
            // is read now so that first post announces nothing.
            ownInputSourceID = nil
            inputSourceID = InputSourceSelection.currentReading()?.id
            NotificationCenter.default.publisher(for: GlobalShortcut.keyboardLayoutDidChange)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.inputSourceChanged() }
                .store(in: &subscriptions)
        }
        if NotchSupport.routes(.capsLock) { bindCapsLock() }
        if NotchSupport.routes(.systemNotification) {
            NotchNotificationService.shared.received.sink { [weak self] item in
                guard let self else { return }
                let shown = self.show(NotchNotice(event: .systemNotification, title: item.content.title,
                                                 detail: item.content.body, symbol: "bell.fill", notification: item.content, notificationID: item.id))
                if shown, !self.expanded, !self.dragPlaceholder {
                    NotchNotificationService.shared.hideNative(item.id)
                }
            }.store(in: &subscriptions)
        }
        if NotchSupport.routes(.clipboard) {
            startClipboardMonitoring()
        }
        // The companion loves being plugged in, so it listens for the charger too.
        if NotchSupport.routes(.battery) || idleContent == .battery || NotchMascotSupport.isEnabled() { startPower() }
    }

    private func showAgentEvent(_ event: AgentUsageEvent) {
        let text = FeatureStrings.notchAgents(L10n.shared.language)
        let locale = L10n.shared.language.formattingLocale()
        func window(_ window: AgentLimitWindow) -> String {
            switch window.kind {
            case .session: return text.session
            case .weekly: return window.scope.map { "\(text.weekly) · \($0)" } ?? text.weekly
            case .other: return window.minutes.map { AgentFormat.duration(TimeInterval($0) * 60, locale: locale, units: 1) }
                ?? text.readoutLimit
            }
        }
        switch event {
        case .finished(let provider, let duration, let cost, _, _):
            show(NotchNotice(event: .agents, title: text.finished(provider.displayName),
                             detail: [AgentFormat.duration(duration, locale: locale), cost > 0 ? AgentFormat.cost(cost) : ""]
                                .filter { !$0.isEmpty }.joined(separator: " · "),
                             symbol: provider.symbol, agent: provider))
            // After the notice, the companion cheers the finished task.
            reactMascot(.celebrate)
        case .limitWarning(let provider, let limit):
            show(NotchNotice(event: .agents, title: "\(provider.displayName) · \(window(limit))",
                             detail: NotchAgentSupport.limitShare(limit, display: NotchAgentSupport.limitDisplay(),
                                                                  text: text),
                             symbol: "exclamationmark.triangle.fill", agent: provider))
        case .limitReset(let provider, let limit):
            // Work can go on: the companion is glad of it.
            show(NotchNotice(event: .agents, title: "\(provider.displayName) · \(window(limit))",
                             detail: text.limitRenewed, symbol: "arrow.clockwise", agent: provider, mascot: .celebrate))
            reactMascot(.celebrate)
        case .budgetReached(let spent, _, let partial):
            let amount = AgentFormat.cost(spent, partial: partial)
            show(NotchNotice(event: .agents, title: text.budgetTitle, detail: amount, symbol: "dollarsign.circle.fill",
                             accessibilityDetail: text.costDescription(amount, partial: partial)))
        }
    }

    /// Shows the output's current level. False when there is no level to show.
    @discardableResult
    func showCurrentVolume() -> Bool {
        pendingNativeVolumeKey = nil
        if ownLevelAdjustmentUntil[.volume] == .infinity { return false }
        let mixer = AppVolumeMixer.shared
        guard let volume = mixer.systemOutputVolume else { return false }
        return showVolume(volume, muted: mixer.systemOutputMuted)
    }

    /// The island's own output controls already show the level they set.
    /// Their changes, and the device's reading that follows, leave the open
    /// header's title in place instead of covering it with the same level.
    func noteOwnVolumeAdjustment() {
        pendingNativeVolumeKey = nil
        ownVolumeAdjustmentUntil = ProcessInfo.processInfo.systemUptime + 1
    }

    private func bindVolumeEvents() {
        pendingNativeVolumeKey = nil
        let mixer = AppVolumeMixer.shared
        volumeDeviceUID = mixer.currentOutputDeviceUID
        volumeBaseline = mixer.systemOutputVolume
        muteBaseline = mixer.systemOutputMuted
        mixer.$systemOutputVolume.combineLatest(mixer.$systemOutputMuted, mixer.$currentOutputDeviceUID)
            .handleEvents(receiveOutput: { [weak self] _, _, deviceUID in
                guard let self, deviceUID != self.volumeDeviceUID else { return }
                self.volumeDeviceUID = deviceUID
                self.volumeBaseline = nil
                self.muteBaseline = nil
                self.pendingNativeVolumeKey = nil
            })
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak mixer] _ in
                guard let mixer else { return }
                // Published fields arrive separately and before assignment. Read
                // the settled device and controls together on the main queue.
                self?.volumeChanged(mixer.systemOutputVolume, muted: mixer.systemOutputMuted)
            }
            .store(in: &subscriptions)
    }

    /// A native press has no level to show yet. Allow its next matching
    /// change to announce even when the hardware reports less than a fine step.
    func noteNativeVolumeKey(_ key: PreciseVolumeMediaKey) {
        pendingNativeVolumeKey = nil
        let mixer = AppVolumeMixer.shared
        guard key != .play, volumeBaseline != nil, let device = volumeDeviceUID,
              device == mixer.currentOutputDeviceUID, let volume = mixer.systemOutputVolume, volume.isFinite else { return }
        pendingNativeVolumeKey = NativeVolumeKey(key: key, volume: volume, muted: mixer.systemOutputMuted,
                                                lifetime: mixer.currentOutputControlLifetime,
                                                generation: mixer.currentOutputKeyGeneration,
                                                expiresAt: ProcessInfo.processInfo.systemUptime + 1)
    }

    private func confirmsNativeVolumeKey(volume: Double, muted: Bool?) -> Bool {
        guard let press = pendingNativeVolumeKey else { return false }
        let mixer = AppVolumeMixer.shared
        guard mixer.currentOutputControlLifetime == press.lifetime,
              mixer.currentOutputKeyGeneration == press.generation,
              ProcessInfo.processInfo.systemUptime < press.expiresAt else {
            pendingNativeVolumeKey = nil
            return false
        }
        // A publication already queued when the key arrived can repeat the
        // starting level. It says nothing about the effect of this press.
        guard volume != press.volume || muted != press.muted else { return false }
        pendingNativeVolumeKey = nil
        let before = press.muted == true ? 0 : press.volume
        let after = muted == true ? 0 : volume
        switch press.key {
        case .volumeUp: return after > before
        case .volumeDown: return after < before
        case .mute: return muted != nil && press.muted != nil && muted != press.muted
        case .play: return false
        }
    }

    private func volumeChanged(_ volume: Double?, muted: Bool?) {
        defer { volumeBaseline = volume; muteBaseline = muted }
        guard volumeDeviceUID != nil, let volume, let baseline = volumeBaseline else {
            pendingNativeVolumeKey = nil
            return
        }
        let nativeKey = confirmsNativeVolumeKey(volume: volume, muted: muted)
        guard nativeKey || volume != baseline || (muteBaseline != nil && muted != muteBaseline) else { return }
        guard nativeKey || !ownsLevelAdjustment(.volume) else { return }
        // A level the output set on its own carries no news: adaptive volume
        // rides the level for as long as the room is noisy, and each step
        // used to reschedule the indicator's dismissal, so it never left the
        // screen. Those steps move the state quietly, the way an automatic
        // brightness change raises no notice of its own. Muting always
        // reports, and so does a key step.
        let muteChanged = muteBaseline != nil && muted != muteBaseline
        if !nativeKey && !muteChanged {
            let origin = NotchSupport.volumeChangeOrigin(
                from: baseline, to: volume,
                sinceRide: ProcessInfo.processInfo.systemUptime - lastVolumeRide)
            guard origin == .announces else {
                lastVolumeRide = ProcessInfo.processInfo.systemUptime
                return
            }
        }
        if !nativeKey { lastVolumeRide = -.infinity }
        showVolume(volume, muted: muted)
    }

    /// Levels set outside the island, like Command Bar's, report here
    /// too. The observer skips a level that matches the current one and a new
    /// output's first reading. False leaves the confirmation to the caller.
    @discardableResult
    func showVolume(_ volume: Double, muted: Bool? = nil) -> Bool {
        if ownLevelAdjustmentUntil[.volume] == .infinity { return true }
        guard volume.isFinite else { return false }
        let value = muted == true ? 0 : min(1, max(0, volume))
        let mixer = AppVolumeMixer.shared
        let output = mixer.outputDevices.first { $0.uid == mixer.currentOutputDeviceUID }
        let symbol: String
        if let output, output.isHeadphones {
            symbol = NotchAccessorySupport.symbol(for: .audio, name: output.name)
        } else {
            symbol = value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
        }
        return show(NotchNotice(event: .volume, title: FeatureStrings.notch(L10n.shared.language).volume,
                                detail: "\(Int((value * 100).rounded()))%",
                                symbol: symbol, level: value))
    }

    private var ownLevelAdjustmentUntil: [NotchEvent: TimeInterval] = [:]

    /// The island's own output and keyboard light controls already show the
    /// level they set. Their changes, and the device's reading or the
    /// keyboard's write that follows a moment later, leave the open island's
    /// top row in view instead of covering it with the same level.
    func noteOwnLevelAdjustment(_ event: NotchEvent) {
        if event == .volume { pendingNativeVolumeKey = nil }
        guard ownLevelAdjustmentUntil[event] != .infinity else { return }
        ownLevelAdjustmentUntil[event] = ProcessInfo.processInfo.systemUptime + 1
    }

    func noteDeviceControlsSuppression(active: Bool) {
        let until: TimeInterval = active ? .infinity : 0
        for event in [NotchEvent.volume, .brightness, .keyboardLight] {
            ownLevelAdjustmentUntil[event] = until
        }
    }

    private func ownsLevelAdjustment(_ event: NotchEvent) -> Bool {
        let until = ownLevelAdjustmentUntil[event, default: 0]
        if until == .infinity { return true }
        return expanded && ProcessInfo.processInfo.systemUptime < until
    }

    /// The Command Bar borrows a Latin layout while it is up and gives it
    /// back on close. Neither switch is news the typist asked for, so each
    /// one marks itself as the app's own.
    func noteOwnInputSourceSwitch(to sourceID: String) {
        ownInputSourceID = sourceID
    }

    /// Caps Lock is a modifier flag: its key posts a flags change, which the
    /// island hears from any app when it may monitor the keyboard. Without
    /// that permission a light poll of the flag stands in.
    private func bindCapsLock() {
        capsLockOn = Self.readCapsLock()
        let changed: (NSEvent) -> Void = { [weak self] _ in self?.capsLockChanged() }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: changed) {
            subscriptions.insert(AnyCancellable { NSEvent.removeMonitor(global) })
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { changed($0); return $0 }) {
            subscriptions.insert(AnyCancellable { NSEvent.removeMonitor(local) })
        }
        if !AXIsProcessTrusted() {
            Timer.publish(every: 0.25, tolerance: 0.1, on: .main, in: .common).autoconnect()
                .sink { [weak self] _ in self?.capsLockChanged() }
                .store(in: &subscriptions)
        }
    }

    private static func readCapsLock() -> Bool {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
    }

    private func capsLockChanged() {
        let on = Self.readCapsLock()
        guard on != capsLockOn else { return }
        capsLockOn = on
        let hub = FeatureStrings.keepAwakeHub(L10n.shared.language)
        let name = FeatureStrings.superKey(L10n.shared.language).capsLockKey
        show(NotchNotice(event: .capsLock, title: "", detail: on ? hub.on : hub.off,
                         symbol: on ? "capslock.fill" : "capslock",
                         accessibilityDetail: "\(name), \(on ? hub.on : hub.off)"))
    }

    private func inputSourceChanged() {
        guard let reading = InputSourceSelection.currentReading(), reading.id != inputSourceID else { return }
        inputSourceID = reading.id
        let isOwnSwitch = reading.id == ownInputSourceID
        ownInputSourceID = nil
        guard !isOwnSwitch else { return }
        // Like the volume reading, the code takes the value's place and the
        // source's own name stands where the meter would.
        show(NotchNotice(event: .inputSource, title: reading.code, detail: reading.name, symbol: "keyboard"))
    }

    private func startPower() {
        guard PowerSampler.hasInternalBattery else { return }
        powerSampler = PowerSampler(smc: nil)
        power = powerSampler?.sample() ?? PowerReading()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let owner = Unmanaged<NotchService>.fromOpaque(context).takeUnretainedValue()
            owner.powerChanged()
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue() {
            powerSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    private func stopPower() {
        if let source = powerSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
        powerSource = nil
        powerSampler = nil
    }

    private func startClipboardMonitoring() {
        stopClipboardMonitoring()
        guard NotchSupport.routes(.clipboard) else { return }
        clipboardBaselinePending = true
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.pollClipboardMonitoring()
        }
        timer.tolerance = 0.15
        RunLoop.main.add(timer, forMode: .common)
        clipboardTimer = timer
        pollClipboardMonitoring()
    }

    /// Both count and source reads can stall in another app's pasteboard provider.
    /// Admit one snapshot at a time and publish only on the main queue.
    private func pollClipboardMonitoring() {
        guard running, clipboardTimer != nil, !clipboardReadInFlight else { return }
        clipboardReadInFlight = true
        let baseline = clipboardBaselinePending
        clipboardBaselinePending = false
        let previousCount = lastClipboardChangeCount
        let generation = clipboardMonitoringGeneration
        let wasSuspended = suspended
        let owner = Bundle.main.bundleIdentifier
        GeneralPasteboardAccess.shared.async({
            let board = NSPasteboard.general
            let count = board.changeCount
            let types = (board.types ?? []).map(\.rawValue)
            let empty = types.isEmpty
            let concealed = ClipboardHistorySensitiveText.isConcealed(types)
            if baseline || wasSuspended || count <= previousCount || empty || concealed {
                return (count, true)
            }
            let own = owner != nil && board.string(forType: .source) == owner
            return (count, own || board.changeCount != count)
        }, then: { [weak self] snapshot in
            guard let self else { return }
            self.clipboardReadInFlight = false
            guard self.clipboardMonitoringGeneration == generation else {
                if self.clipboardBaselinePending { self.pollClipboardMonitoring() }
                return
            }
            let (count, ownOrSuperseded) = snapshot
            guard self.running else { return }
            if count < self.lastClipboardChangeCount {
                self.lastClipboardChangeCount = count
                self.lastOwnClipboardChangeCount = count
                return
            }
            guard count > self.lastClipboardChangeCount else { return }
            self.lastClipboardChangeCount = count
            guard !baseline, !wasSuspended, !self.suspended,
                  count > self.lastOwnClipboardChangeCount, !ownOrSuperseded else { return }
            let text = FeatureStrings.clipboard(L10n.shared.language)
            _ = self.show(NotchNotice(event: .clipboard, title: "",
                                      detail: text.copied, symbol: "doc.on.clipboard"))
        })
    }

    private func stopClipboardMonitoring() {
        clipboardMonitoringGeneration = UUID()
        clipboardBaselinePending = false
        clipboardTimer?.invalidate()
        clipboardTimer = nil
    }

    func noteOwnClipboardChange(upTo count: Int) {
        lastOwnClipboardChangeCount = max(lastOwnClipboardChangeCount, count)
        lastClipboardChangeCount = max(lastClipboardChangeCount, count)
    }

    private func powerChanged() {
        guard running, !suspended, let sampler = powerSampler else { return }
        let before = power
        let next = sampler.sample()
        power = next
        let pluggedIn = !before.externalConnected && next.externalConnected
        let low = !next.externalConnected && (next.chargePercent ?? 100) <= 20 && (before.chargePercent ?? 0) > 20
        guard before.externalConnected != next.externalConnected || low
                || (before.isCharging && !next.isCharging && next.chargePercent == 100) else { return }
        let text = FeatureStrings.notch(L10n.shared.language)
        let statusTitle = low ? text.lowBattery : next.externalConnected
            ? (next.isCharging ? text.charging : next.chargePercent == 100
                ? text.charged : L10n.shared.s.powerPluggedIn) : text.onBattery
        let charged = next.externalConnected && before.isCharging && !next.isCharging && next.chargePercent == 100
        let reaction = NotchMascotSupport.powerReaction(pluggedIn: pluggedIn, charged: charged, low: low)
        let percentText = next.chargePercent.map { "\($0)%" } ?? ""
        let accessibility = percentText.isEmpty ? statusTitle : "\(statusTitle), \(percentText)"
        show(NotchNotice(event: .battery, title: "",
                         detail: percentText,
                         symbol: next.externalConnected ? "battery.100percent.bolt" : "battery.100percent",
                         accessibilityDetail: accessibility,
                         mascot: reaction,
                         batteryPercent: next.chargePercent,
                         batteryCharging: next.externalConnected))
        if let reaction { reactMascot(reaction) }
    }

    private func syncVisibleConsumers() {
        syncMenuSpaceMonitoring()
        guard running, !suspended else { return }
        if fullscreenCompact {
            CameraPreviewService.shared.hideEmbedded()
            // A copy on another display still shows the song playing.
            let copiesShowMusic = showsCopies && NotchSupport.watchesMusicActivity()
            if copiesShowMusic {
                NotchMusicService.shared.start()
                NotchMusicSwipeState.shared.startMonitoringMediaKeys()
            } else {
                NotchMusicService.shared.stop()
                NotchMusicSwipeState.shared.stopMonitoringMediaKeys()
            }
            return
        }
        if !NotchCameraSupport.canPresent(expanded: expanded && !showingSections && !showingCommandBar, selected: selected) {
            CameraPreviewService.shared.hideEmbedded()
        }
        let musicWanted = modules.contains(.music) && ((expanded && (selected == .music || (selected == .controls && NotchSupport.controls().contains(.music)))
            && !showingSections && !showingCommandBar)
            || ((!hiddenUntilHover || NotchSupport.hiddenShowsActivity())
                && (NotchSupport.watchesMusicActivity() || NotchSupport.routes(.track))))
        if musicWanted {
            NotchMusicService.shared.start()
            NotchMusicSwipeState.shared.startMonitoringMediaKeys()
        } else {
            NotchMusicService.shared.stop()
            NotchMusicSwipeState.shared.stopMonitoringMediaKeys()
        }
    }
}

// MARK: - Companion

extension NotchService {
    /// Visits come every few minutes while the island rests. One is set up at
    /// a time, minutes ahead. Nothing ticks in between, and the stroll itself
    /// is Core Animation's to draw.
    fileprivate func syncMascotVisits() {
        let visits = running && NotchMascotSupport.visits()
        let frequency = NotchMascotSupport.visitFrequency()
        defer { mascotVisitsWereOn = visits; mascotFrequencyAtSync = frequency }
        guard visits else {
            nextMascotVisitWork?.cancel(); nextMascotVisitWork = nil
            // Visits turned off only stop coming: what plays now, a stroll, a
            // reaction or an entrance, plays out, and switched off it says
            // goodbye once back in its place. A stopped island ends everything.
            if let visit = mascotVisit, visit.kind != .farewell, !running { endMascotVisit() }
            return
        }
        // Turned on just now: it says hello almost at once. Coming out from
        // behind the camera as it is switched on is that hello already.
        if !mascotVisitsWereOn {
            if mascotVisit?.kind != .arrive {
                scheduleMascotVisit(after: NotchMascotSupport.welcomeDelay, greeting: .wink)
            }
        } else if mascotVisit == nil, nextMascotVisitWork == nil || mascotFrequencyAtSync != frequency {
            // A new pace takes effect now, not after the visit already planned.
            scheduleMascotVisit(after: NotchMascotSupport.nextVisitDelay(frequency))
        }
    }

    fileprivate func scheduleMascotVisit(after delay: TimeInterval, greeting: NotchMascotMood? = nil) {
        nextMascotVisitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.beginMascotVisit(greeting: greeting) }
        nextMascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// `asked` is a hello Settings asked for, which comes whatever the visits.
    private func beginMascotVisit(greeting: NotchMascotMood?, asked: Bool = false) {
        nextMascotVisitWork = nil
        guard asked || NotchMascotSupport.visits() else { return }
        // Busy, hidden or out of room: it tries again on its next visit.
        guard canHostMascotVisit(), mascotVisit == nil else {
            scheduleMascotVisit(after: NotchMascotSupport.nextVisitDelay())
            return
        }
        // Low Power Mode keeps it at rest, and a pending visit simply comes later.
        guard asked || !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            scheduleMascotVisit(after: NotchMascotSupport.nextVisitDelay())
            return
        }
        // Without motion a stroll over an activity hides its strip for
        // seconds: it waits for the island to rest, and a hello asked for
        // plays in its own wing. Hidden in an island with nothing else to
        // show, it covers nothing and comes out all the same.
        let coversNothing = mascotRestsInView || (mascotTucked && idleContent == .none && compactActivity == nil)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !coversNothing {
            if asked { beginMascotCameo(.celebrate) } else { scheduleMascotVisit(after: NotchMascotSupport.nextVisitDelay()) }
            return
        }
        let visit = NotchMascotVisit(id: UUID(), kind: mascotRestsInView ? .lap : .pass,
                                     greeting: greeting ?? NotchMascotSupport.greeting(), start: CACurrentMediaTime())
        setMascotVisit(visit)
        // Every stroll ends out of sight or where it rests, so its last frame
        // hands the strip straight back.
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + visit.duration, execute: work)
    }

    fileprivate func endMascotVisit() {
        mascotVisitWork?.cancel(); mascotVisitWork = nil
        guard let ended = mascotVisit else { return }
        // Gone behind the camera from a reaction over an activity that left
        // meanwhile, it comes back out to its place rather than appear there.
        if ended.kind.reaction != nil, mascotRestsInView, CACurrentMediaTime() >= ended.start + ended.duration - 0.05,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // From the moment it went behind the camera, which a late timer missed.
            let back = NotchMascotVisit(id: UUID(), kind: .arrive, greeting: .idle,
                                        start: max(ended.start + ended.duration, CACurrentMediaTime() - 0.1))
            setMascotVisit(back)
            let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
            mascotVisitWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + back.duration, execute: work)
            return
        }
        // Switched off while it strolled to its place: it says goodbye from
        // there rather than vanish, as it does switched off at rest.
        if running, !NotchMascotSupport.isEnabled(), !ended.kind.endsOutOfSight, ended.kind != .farewell,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, idleContent == .none, compactActivity == nil,
           !mascotInBar, canHostMascotVisit() {
            let farewell = NotchMascotVisit(id: UUID(), kind: .farewell, greeting: .happy, start: CACurrentMediaTime())
            setMascotVisit(farewell)
            let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
            mascotVisitWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + farewell.duration, execute: work)
            return
        }
        setMascotVisit(nil)
        // A side chosen while it was out takes effect now.
        if mascotSideAtSync != NotchMascotSupport.side() {
            syncMascotSide()
            if mascotVisit != nil { return }
        }
        if running, NotchMascotSupport.visits() { scheduleMascotVisit(after: NotchMascotSupport.nextVisitDelay()) }
    }

    /// Back at rest in view while it reacted over an activity that has gone
    /// meanwhile: standing in its place, or on its way there, it stays once
    /// its reaction is over instead of going behind the camera.
    fileprivate func mascotReturnedToRest() {
        guard let visit = mascotVisit, let reaction = visit.kind.reaction else { return }
        let landed = visit.start + (visit.kind == .linger(reaction) ? 0 : NotchMascotMotion.cameoArrival)
        let now = CACurrentMediaTime()
        // Already on its way behind the camera, it comes back out once gone.
        guard now < landed + NotchMascotMotion.cameoHold(reaction) - 0.05 else { return }
        // It ends where it landed, its reaction playing on there.
        let wait = max(0, landed + 0.05 - now)
        mascotVisitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.mascotVisit?.id == visit.id else { return }
            if self.mascotRestsInView { self.endMascotVisit(); return }
            // Something took its place again: it leaves as it came for.
            let leave = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
            self.mascotVisitWork = leave
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, visit.start + visit.duration - CACurrentMediaTime()),
                                          execute: leave)
        }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    /// Turned on while the closed island rests with nothing else to show, it
    /// hops out from behind the camera as its wings open, or into a capsule
    /// at its near end, and so it does when it stops hiding in the island.
    /// Turned off there, it gives a glad hop and goes behind the camera, and
    /// the wings fold once it is gone, since the farewell keeps it drawn
    /// until then. Hidden in the island, it is gone already.
    fileprivate func stageMascotEntrance(arriving: Bool) {
        // A stroll under way when it is turned off finishes first and says
        // goodbye after. One turned back on mid-farewell comes out from where it went.
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, idleContent == .none,
              compactActivity == nil, !mascotInBar, arriving || !mascotTucked, canHostMascotVisit(),
              arriving ? mascotVisit == nil || mascotVisit?.kind == .farewell : mascotVisit == nil else { return }
        let visit = NotchMascotVisit(id: UUID(), kind: arriving ? .arrive : .farewell,
                                     greeting: arriving ? .wink : .happy, start: CACurrentMediaTime())
        mascotVisitWork?.cancel()
        mascotStepBackWork?.cancel(); mascotStepBackWork = nil
        mascotVisit = visit
        mascotStepsAside = false
        // The wings fold the moment a farewell is out of sight.
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + visit.duration, execute: work)
    }

    // MARK: Hiding when idle

    /// Hiding in the island when idle, as Settings has it. At launch it starts
    /// hidden, and switched on it comes out to say hello and hides a quiet
    /// while later. Turned on, it goes in at once, and turned off, it comes
    /// back out to rest. True when that changes what the closed island holds.
    fileprivate func syncMascotHiding(switchedOn: Bool) -> Bool {
        let hides = NotchMascotSupport.hidesWhenIdle()
        let previous = mascotHidesAtSync
        mascotHidesAtSync = hides
        var toggled = false
        if previous == nil {
            mascotTucked = hides
        } else if switchedOn {
            mascotTucked = false
        } else if previous != hides, mascotOn {
            toggled = true
            if !hides { untuckMascot() } else if !stageMascotTuck() {
                scheduleMascotTuck(after: NotchMascotSupport.hideRetry, now: true)
            }
        }
        if !hides {
            mascotTuckWork?.cancel(); mascotTuckWork = nil
        } else if !mascotTucked, mascotTuckWork == nil {
            // Out of the island, a quiet while is always counting.
            scheduleMascotTuck(after: NotchMascotSupport.hideDelay)
        }
        return toggled
    }

    /// Something happened where it is, or it came to rest: hiding when idle,
    /// it waits a whole quiet while from now before it goes into the island.
    fileprivate func noteMascotStirred() {
        mascotStirred = CACurrentMediaTime()
    }

    /// `now` hides it as soon as it is free, without waiting for quiet.
    private func scheduleMascotTuck(after delay: TimeInterval, now: Bool = false) {
        mascotTuckWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.tuckMascotIfQuiet(now: now) }
        mascotTuckWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// A quiet while after it last did anything, it goes into the island,
    /// which takes back its own size. Anything it does meanwhile starts the
    /// while over, and so one check is planned at a time, never a tick.
    private func tuckMascotIfQuiet(now: Bool) {
        mascotTuckWork = nil
        guard running, mascotHidesAtSync == true, !mascotTucked else { return }
        let quiet = CACurrentMediaTime() - mascotStirred
        if !now, quiet < NotchMascotSupport.hideDelay - 0.05 {
            scheduleMascotTuck(after: NotchMascotSupport.hideDelay - quiet)
            return
        }
        // The pointer on it looks at it or pets it, and it stays meanwhile.
        if !now, mascotRestsInView, windowHost?.containsHover(NSEvent.mouseLocation) == true {
            scheduleMascotTuck(after: NotchMascotSupport.hideRetry)
            return
        }
        guard stageMascotTuck() else {
            scheduleMascotTuck(after: NotchMascotSupport.hideRetry, now: now)
            return
        }
        refreshPresentation()
    }

    /// Hides it in the island. Where the closed island shows it at rest, it
    /// yawns and hops in behind the camera, or walks out at a capsule's far
    /// end, and the wings fold once it is gone. Anywhere else it is simply
    /// in there when the island rests again. False while it is busy with a
    /// visit, a reaction, the Command Bar or the island opening around it.
    private func stageMascotTuck() -> Bool {
        // A reaction still waiting to be seen comes first. One past its time never will be.
        let reacting = pendingMascotReaction.map { CACurrentMediaTime() <= $0.deadline } ?? false
        guard mascotVisit == nil, !reacting, !mascotBridging, !mascotInBar else { return false }
        let shown = mascotRestsInView && canHostMascotVisit()
        mascotTucked = true
        mascotTuckWork?.cancel(); mascotTuckWork = nil
        guard shown, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return true }
        let tuck = NotchMascotVisit(id: UUID(), kind: NotchMascotSupport.hideAway, greeting: .idle,
                                    start: CACurrentMediaTime())
        mascotVisitWork?.cancel()
        mascotStepBackWork?.cancel(); mascotStepBackWork = nil
        mascotVisit = tuck
        // An activity arriving as it yawns finds its wing covered, as for any
        // reaction it stays to play, and has it back as the companion goes
        // behind the camera, timed as setMascotVisit times every reaction.
        mascotStepsAside = true
        if let handBack = NotchMascotMotion.handBack(of: tuck.kind, floats: geometry.floats) {
            let back = DispatchWorkItem { [weak self] in
                self?.mascotStepBackWork = nil
                self?.mascotStepsAside = false
            }
            mascotStepBackWork = back
            DispatchQueue.main.asyncAfter(deadline: .now() + handBack, execute: back)
        }
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + tuck.duration, execute: work)
        return true
    }

    /// Hiding turned off: it comes back out to rest, as when switched on.
    private func untuckMascot() {
        guard mascotTucked else { return }
        mascotTucked = false
        if !expanded { stageMascotEntrance(arriving: true) }
    }

    /// Settings asks it to say hello now: a stroll where it rests or over
    /// what the closed island shows, or a glad hop where the open island
    /// keeps it. False when the island has no room for it at the moment.
    @discardableResult
    func greetMascot() -> Bool {
        guard NotchMascotSupport.isEnabled(), mascotVisit == nil else { return false }
        guard canHostMascotVisit() else { return false }
        nextMascotVisitWork?.cancel()
        beginMascotVisit(greeting: .wink, asked: true)
        return mascotVisit != nil
    }

    /// A visit needs the closed island on screen with room for the companion,
    /// whatever it shows. The companion coming back from the bar is not out in it.
    private func canHostMascotVisit(returning: Bool = false) -> Bool {
        showsSystemFeedback && !hiddenUntilHover && (returning || !mascotInBar) && !expanded && !peeking && !dragPlaceholder && notice == nil
            && !showsCompactActivityPicker && !fullscreenCompact
            && panel?.isVisible == true && mascotHasRoom
    }

    /// Whether the closed island has room for the companion: a wing beside
    /// the camera wide enough for it, at rest or in the activity's strip,
    /// or a capsule.
    private var mascotHasRoom: Bool {
        guard let activity = compactActivity else { return geometry.floats || geometry.restingWingWidth > 0 }
        return mascotTrack(overActivityStrip: compactStripSize(for: activity, companion: compactCompanion)) != nil
    }

    /// Where the companion comes out over the activity strip of `size` the
    /// island shows, or nil when that strip has no room for it.
    func mascotTrack(overActivityStrip size: CGSize) -> NotchMascotTrack? {
        // Switched off, a visit under way still plays out over the strip.
        guard mascotOn || mascotVisit != nil else { return nil }
        return NotchMascotSupport.track(overActivity: geometry.floats ? geometry : compactActivityGeometry, size: size,
                                        side: mascotSide)
    }

    /// It rests in the closed island now, rather than only visiting it.
    private var mascotRestsInView: Bool { mascotAtRest && compactActivity == nil }


    // MARK: Command Bar

    /// Where a drop for the Command Bar leaves the closed island: its visible
    /// shape on screen, a capsule without the margins it floats in, or nil
    /// when the island cannot show one. The bar opens on the display the
    /// pointer is on, so the island must be there.
    func commandBarDropSource() -> CGRect? {
        guard acceptsSystemFeedback, !hiddenUntilHover, !fullscreenCompact, !expanded,
              panel?.isVisible == true, let frame = windowHost?.visibleFrame, !frame.isEmpty,
              // The top pixel row is the screen's too, where CGRect.contains says no.
              NSMouseInRect(NSEvent.mouseLocation, geometry.screen, false) else { return nil }
        let gap = geometry.floatingGap ?? 0
        return frame.insetBy(dx: 0, dy: min(gap, frame.height / 2 - 1))
    }

    /// Opens the island around the Command Bar and hands over its panel,
    /// which then holds the keyboard. Nil when the island cannot open here.
    func presentCommandBar() -> NSPanel? {
        guard NotchSupport.isEnabled(), acceptsUserInteraction, !hiddenInFullscreen,
              !heldDrag, NSMouseInRect(NSEvent.mouseLocation, geometry.screen, false), let panel else { return nil }
        // The keyboard first, before the island changes shape, so keys typed
        // right after the shortcut wait here for the bar's field.
        panel.acceptsKeyFocus = true
        panel.makeKey()
        (NSApp.delegate as? AppDelegate)?.closePopover(preservingNotch: true)
        hoverState.open()
        hoverWork?.cancel()
        if !expanded { removeHoverExitMonitors() }
        mutatePresentation(transitionContent: expanded ? .replace : .reveal) {
            showingCommandBar = true
            showingSections = false
            peeking = false
            openedByHover = false
            expanded = true
            if notice?.notificationID != nil { noticeWork?.cancel(); noticeWork = nil; notice = nil; noticeExpanded = false }
        }
        inside = windowHost?.containsHover(NSEvent.mouseLocation) == true
        installEventMonitors()
        syncVisibleConsumers()
        panel.makeKey()
        return panel
    }

    /// The companion leaves the island for the Command Bar's drop, and comes
    /// back to rest once the drop has risen into it again. Back from a drop
    /// it saw rise, it hops out from behind the camera to its place,
    /// wearing `homecoming` until it lands, unless it hides in the island.
    func setMascotInBar(_ away: Bool, homecoming: NotchMascotMood? = nil) {
        guard away != mascotInBar else { return }
        if away, mascotVisit != nil { endMascotVisit() }
        let home = homecoming.flatMap { mood -> NotchMascotVisit? in
            guard !away, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, NotchMascotSupport.isEnabled(),
                  !mascotTucked, idleContent == .none, compactActivity == nil, canHostMascotVisit(returning: true)
            else { return nil }
            return NotchMascotVisit(id: UUID(), kind: .home, greeting: mood, start: CACurrentMediaTime())
        }
        mutatePresentation {
            mascotInBar = away
            if let home { mascotVisit = home }
        }
        guard let home else { return }
        mascotVisitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + home.duration + 0.1, execute: work)
    }

    /// The companion moved to the camera's other side in Settings: from where
    /// it rested it goes behind the camera, across, and out on the new side.

    /// A notice that carries the companion arrives while it rests in view:
    /// it stays in sight and steps into the notice, from beside the camera
    /// to the notice's end, a little smaller, as the notice comes in. Its
    /// centre's offset from the camera's before, nil when it is not there.
    func mascotNoticeBridgeStart(for incoming: NotchNotice) -> CGFloat? {
        // Another notice in place of the one it stepped into ends its step.
        if mascotBridging, notice != nil { endMascotBridgeNow() }
        guard incoming.mascot != nil, notice == nil, noticeCanPresent, mascotVisit == nil,
              NotchMascotSupport.isEnabled(), geometry.isNotched, !geometry.floats,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              mascotRestsInView, canHostMascotVisit() else { return nil }
        endMascotBridgeNow()
        let from = mascotClosedOffset
        showMascotBridge(from: from, to: from, duration: 0)
        mascotBridgeTarget = .notice(incoming)
        mascotBridging = true
        return from
    }

    func bridgeMascotIntoNotice(_ shown: NotchNotice, from: CGFloat) {
        guard notice == shown, let reaction = shown.mascot else { endMascotBridgeNow(); return }
        let scale = mascotNoticeScale
        // As long as the notice takes to come in.
        let duration: TimeInterval = 0.45
        showMascotBridge(from: from, to: shown.mascotOffset(in: geometry), duration: duration, scale: (1, scale),
                         trailsGrowth: true)
        // On the way it plays the notice's reaction, in step with the notice's own.
        if NotchMascotSupport.reacts() {
            windowHost?.reactMascotBridge(NotchMascotReactionEvent(id: UUID(), reaction: reaction,
                                                                   start: CACurrentMediaTime()),
                                          lift: NotchMascotSupport.noticeSize * 0.32 / scale)
        }
        scheduleMascotBridgeEnd(after: duration)
    }

    /// The notice it stood in leaves while it rests in view: it steps back
    /// out to its place beside the camera, growing to its size there. Its
    /// centre's offset in the notice, nil when it was not in one.
    func mascotNoticeBridgeBackStart(from ending: NotchNotice?) -> CGFloat? {
        guard let ending, ending.mascot != nil, NotchMascotSupport.isEnabled(), mascotVisit == nil,
              geometry.isNotched, !geometry.floats, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              mascotRestsInView else { return nil }
        // Where the notice draws it, before the notice starts to leave.
        endMascotBridgeNow()
        let from = ending.mascotOffset(in: geometry)
        let scale = mascotNoticeScale
        showMascotBridge(from: from, to: from, duration: 0, scale: (scale, scale))
        mascotBridgeTarget = .rest
        mascotBridging = true
        return from
    }

    func bridgeMascotHome(from: CGFloat) {
        // Only with nothing over the resting island once the notice is gone.
        guard mascotRestsInView, canHostMascotVisit() else { endMascotBridgeNow(); return }
        // The notice fades out, and the resting island back in, meanwhile.
        let duration: TimeInterval = 0.45
        // A little hop home, over the notice's words as they fade.
        showMascotBridge(from: from, to: mascotClosedOffset, duration: duration, scale: (mascotNoticeScale, 1),
                         hop: mascotClosedTrack.hop(0.22))
        scheduleMascotBridgeEnd(after: duration)
    }

    /// How much smaller a notice draws it than its resting place does.
    private var mascotNoticeScale: CGFloat {
        NotchMascotSupport.noticeSize / NotchMascotSupport.size(stripHeight: geometry.stripHeight, floats: false)
    }

    private func showMascotBridge(from: CGFloat, to: CGFloat, duration: TimeInterval,
                                  scale: (from: CGFloat, to: CGFloat) = (1, 1), trailsGrowth: Bool = false,
                                  hop: CGFloat = 0) {
        windowHost?.bridgeMascot(look: NotchMascotSupport.look(),
                                 size: NotchMascotSupport.size(stripHeight: geometry.stripHeight, floats: false),
                                 mood: mascotRestingMood, from: from, to: to,
                                 baseline: geometry.stripHeight / 2 + 0.5, duration: duration, scale: scale,
                                 trailsGrowth: trailsGrowth, hop: hop)
    }

    /// Once the content it stood in for has come in: the strip, page or
    /// notice beneath shows it again, and a frame later the stand-in goes.
    private func scheduleMascotBridgeEnd(after duration: TimeInterval) {
        mascotBridgeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.mascotBridgeWork = nil
            self.mascotBridging = false
            self.mascotBridgeTarget = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard let self, !self.mascotBridging else { return }
                self.windowHost?.endMascotBridge()
            }
        }
        mascotBridgeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    /// A step under way ends at once, the companion back where it is drawn.
    private func endMascotBridgeNow(fading: Bool = false) {
        mascotBridgeWork?.cancel(); mascotBridgeWork = nil
        mascotBridgeTarget = nil
        if mascotBridging { mascotBridging = false }
        windowHost?.endMascotBridge(fading: fading)
    }

    /// Whether what the stand-in is headed for still draws the companion.
    private var mascotBridgeTargetShows: Bool {
        switch mascotBridgeTarget {
        case .rest: return mascotRestsInView && canHostMascotVisit()
        case .notice(let shown): return notice == shown && !noticeExpanded && noticeCanPresent
        case nil: return true
        }
    }

    /// Where it rests in the closed island.
    private var mascotClosedTrack: NotchMascotTrack {
        NotchMascotSupport.track(stripWidth: geometry.collapsed.width, stripHeight: geometry.stripHeight,
                                 wing: geometry.restingWingWidth, cameraWidth: geometry.stripCameraGap,
                                 floats: false, bodyHeight: geometry.stripBodyHeight, side: mascotSide)
    }

    /// Its centre's offset from the camera's where it rests closed.
    private var mascotClosedOffset: CGFloat { mascotClosedTrack.rest - geometry.collapsed.width / 2 }

    private func syncMascotSide() {
        let side = NotchMascotSupport.side()
        let previous = mascotSideAtSync
        // A visit under way finishes on the side it set out on, or its path
        // would turn around mid-way; the side chosen since follows once it
        // is over.
        guard previous == nil || mascotVisit == nil else { return }
        mascotSideAtSync = side
        // Across, behind the camera, where it rests closed.
        guard let previous, previous != side, !geometry.floats,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              mascotRestsInView, canHostMascotVisit() else { return }
        let cross = NotchMascotVisit(id: UUID(), kind: .cross, greeting: .wink, start: CACurrentMediaTime())
        mutatePresentation { mascotVisit = cross }
        mascotVisitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + cross.duration + 0.1, execute: work)
    }

    /// Keep Awake starting or ending. Checked as the island refreshes too: a
    /// timed session sets its end first, and the refresh for that can draw
    /// the session's strip before word of the session itself arrives, too
    /// late for the companion to stay and react where it rested.
    fileprivate func syncMascotKeepAwake() {
        let active = KeepAwakeManager.shared.isActive
        let saw = mascotSawKeepAwake
        // Noted first: the reaction refreshes the island, which looks again.
        mascotSawKeepAwake = active
        // The value it starts with is no news.
        guard let saw, saw != active, NotchMascotSupport.isEnabled() else { return }
        objectWillChange.send()
        reactMascot(active ? .perk : .yawn)
    }

    /// An AI agent getting to work where the companion rests: it stays in its
    /// wing with a ready face as the agent's strip takes its place, then
    /// goes behind the camera and leaves the agent's mark there. Checked as
    /// the island refreshes, before that strip is drawn, at most once in a
    /// while.
    fileprivate func syncMascotAgents() {
        // Agents already at work when the app opens are no news: their logs
        // are read after the island first shows.
        guard AgentUsageService.shared.snapshot.loaded else { return }
        let working = hasAgentActivity
        let saw = mascotSawAgents
        mascotSawAgents = working
        guard saw == false, working, mascotRestedInView, NotchMascotSupport.reacts() else { return }
        let now = CACurrentMediaTime()
        guard now - lastMascotAgentStart > NotchMascotSupport.agentStartInterval else { return }
        lastMascotAgentStart = now
        reactMascot(.ready, patience: 1)
    }

    /// The event the island counted down to begins: the companion bounces,
    /// beside its time left or where it rests.
    fileprivate func syncMascotCalendar() {
        let countdown = NotchCalendarService.shared.countdown
        defer { mascotSawCountdown = countdown }
        guard NotchMascotSupport.eventBegan(from: mascotSawCountdown, to: countdown, at: Date()) else { return }
        reactMascot(.bounce)
    }

    /// Music started: once the song's strip has settled, the companion comes
    /// out to bob along, if the music still plays, at most once in a while.
    fileprivate func mascotHearsMusic() {
        let now = CACurrentMediaTime()
        guard NotchMascotSupport.reacts(), now - lastMascotGroove > NotchMascotSupport.grooveInterval else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + NotchMascotSupport.grooveDelay) { [weak self] in
            guard NotchMusicService.shared.playback?.isPlaying == true else { return }
            self?.reactMascot(.groove, patience: 3)
        }
    }

    /// Something happened the companion can react to. It plays where it
    /// rests, or out from behind the camera over whatever the closed island
    /// shows, now or as soon as the island closes again, if it does soon
    /// enough, and never twice in a row.
    /// `delay` holds it back a moment, so a reaction asked for right after
    /// takes its place, as a command's own does the Command Bar's cheer.
    func reactMascot(_ reaction: NotchMascotReaction, patience: TimeInterval = NotchMascotReactionGate.patience,
                     after delay: TimeInterval = 0) {
        guard NotchMascotSupport.reacts() else { return }
        // A notice on screen that shows the companion plays it there already.
        if notice?.mascot == reaction, noticeCanPresent {
            _ = mascotReactionGate.admits(reaction, at: CACurrentMediaTime())
            return
        }
        let now = CACurrentMediaTime()
        pendingMascotReaction = (reaction, now + delay + patience, now + delay)
        flushMascotReaction()
    }

    /// Hands a waiting reaction to the companion once the closed island shows
    /// with room for it, and no visit is under way. A countdown it watches
    /// ends once the timer's strip is no longer the one the island shows.
    fileprivate func flushMascotReaction() {
        if mascotVisit?.kind.watchesTimer == true, compactActivity != .timer {
            endMascotCountdown(retreating: false)
        }
        guard let pending = pendingMascotReaction else { return }
        let now = CACurrentMediaTime()
        guard now <= pending.deadline, NotchMascotSupport.reacts() else { pendingMascotReaction = nil; return }
        guard now >= pending.notBefore else {
            mascotReactionFlushWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.mascotReactionFlushWork = nil
                self?.flushMascotReaction()
            }
            mascotReactionFlushWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (pending.notBefore - now), execute: work)
            return
        }
        guard mascotVisit == nil, canHostMascotVisit() else { return }
        // Back at rest as the activity that held its place leaves, it
        // crossfades in there first, and a hop played at once would be half
        // seen over the strip going away: the reaction waits until the island
        // draws it at rest and the crossfade is over.
        if mascotRestsInView, !mascotBridging {
            guard mascotRestedInView else { return }
            let shows = mascotBackAtRest + NotchMascotMotion.restCrossfade
            if now < shows {
                pendingMascotReaction = (pending.reaction, max(pending.deadline, shows + 0.5), shows)
                flushMascotReaction()
                return
            }
        }
        pendingMascotReaction = nil
        guard mascotReactionGate.admits(pending.reaction, at: now) else { return }
        // Its wait for the next song counts from a groove it played, not one
        // that never came, as when music started right after another reaction.
        if pending.reaction == .groove { lastMascotGroove = now }
        // An activity that has just taken its place finds it still there.
        if mascotRestsInView {
            let event = NotchMascotReactionEvent(id: UUID(), reaction: pending.reaction, start: now)
            mascotReaction = event
            // Standing in the window's own layer as it steps into a notice or
            // back out, it plays the reaction there too, in step with the one
            // the strip shows once the island settles.
            if mascotBridging { windowHost?.reactMascotBridge(event, lift: mascotBridgeLift) }
        } else {
            beginMascotCameo(pending.reaction, lingering: mascotJustRested && compactActivity != nil)
        }
    }

    /// The last seconds of a countdown the closed island shows: the companion
    /// comes out over the timer's mark and watches the reading run out. A
    /// capsule has no camera to come from, so it stays as it is.
    func watchMascotCountdown(remaining: TimeInterval) {
        guard NotchMascotSupport.reacts(), remaining > 1, mascotVisit == nil, compactActivity == .timer,
              !geometry.floats, canHostMascotVisit() else { return }
        let watch = NotchMascotVisit(id: UUID(), kind: .countdown(remaining), greeting: .idle,
                                     start: CACurrentMediaTime())
        setMascotVisit(watch)
        mascotVisitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + watch.duration, execute: work)
    }

    /// The countdown it watches ran out, stopped or went away. Paused, with
    /// its strip still there, it goes back behind the camera; otherwise the
    /// strip that held it is gone and so is it.
    func endMascotCountdown(retreating: Bool) {
        guard let visit = mascotVisit, case .countdown = visit.kind else { return }
        guard retreating, compactActivity == .timer, !geometry.floats else { endMascotVisit(); return }
        let retreat = NotchMascotVisit(id: UUID(), kind: .retreat, greeting: .idle, start: CACurrentMediaTime())
        setMascotVisit(retreat)
        mascotVisitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + retreat.duration, execute: work)
    }

    /// Over what the closed island shows, the companion comes out from behind
    /// the camera, plays `reaction` where it would rest, and goes back.
    private func beginMascotCameo(_ reaction: NotchMascotReaction, lingering: Bool = false) {
        let cameo = NotchMascotVisit(id: UUID(), kind: lingering ? .linger(reaction) : .cameo(reaction), greeting: .idle,
                                     start: CACurrentMediaTime())
        setMascotVisit(cameo)
        mascotVisitWork?.cancel()
        // Its last frame puts it behind the camera, and what it covered comes back.
        let work = DispatchWorkItem { [weak self] in self?.endMascotVisit() }
        mascotVisitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + cameo.duration, execute: work)
    }

    /// A visit starting or ending changes no shape, so what it walks over
    /// steps aside and comes back with its strip's short fade.
    private func setMascotVisit(_ visit: NotchMascotVisit?) {
        mascotStepBackWork?.cancel(); mascotStepBackWork = nil
        mascotVisit = visit
        mascotStepsAside = visit != nil
        refreshPresentation()
        // A cameo hands the strip back on its way home, timed from the
        // visit's own start, which its drawing follows.
        guard let visit, let handBack = NotchMascotMotion.handBack(of: visit.kind, floats: geometry.floats) else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.mascotStepBackWork = nil
            self?.mascotStepsAside = false
        }
        mascotStepBackWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, visit.start + handBack - CACurrentMediaTime()),
                                      execute: work)
    }

    /// Puts `window` just under the island's, so what grows out of its edge
    /// comes from behind it, and what rises into it goes behind it.
    func orderBelowIsland(_ window: NSWindow) {
        guard let panel, panel.isVisible else { window.orderFrontRegardless(); return }
        window.order(.below, relativeTo: panel.windowNumber)
    }

    /// The bar closed itself, and the island closes with it.
    func dismissCommandBar() {
        guard showingCommandBar else { return }
        collapse()
    }

    /// The island closed around the bar, from a click away or a page opened
    /// in its place, and the bar closes too.
    fileprivate func commandBarDidClose() {
        commandBarHeight = nil
        measuredCommandBarHeight = nil
        CommandBarService.shared.islandDidClose()
    }

    func updateCommandBarHeight(_ height: CGFloat) {
        guard showingCommandBar, height.isFinite, height > 0 else { return }
        let measured = ceil(height)
        guard (measuredCommandBarHeight ?? commandBarHeight) != measured else { return }
        let waiting = measuredCommandBarHeight != nil
        measuredCommandBarHeight = measured
        guard !waiting else { return }
        // SwiftUI measures the bar while it draws the rows, and a resize asked
        // for here reaches the screen only with them, tens of milliseconds
        // later: the opening island then jumped back to where it had been.
        // On the next turn of the main loop the resize goes out at once.
        DispatchQueue.main.async { [weak self] in
            guard let self, let measured = self.measuredCommandBarHeight else { return }
            self.measuredCommandBarHeight = nil
            guard self.showingCommandBar, self.commandBarHeight != measured else { return }
            self.commandBarHeight = measured
            self.refreshPresentation()
        }
    }
}

extension NSScreen {
    var notchDisplayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Runs one item of the island's activity menu; the item keeps it alive.
private final class NotchActivityMenuAction: NSObject {
    private let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func runItem() { run() }
}
