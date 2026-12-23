// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var launcher = LatticeHubService.shared
    @ObservedObject private var updates = UpdateService.shared
    @ObservedObject private var micMute = MicMuteService.shared
    private let glass = LiquidGlassSupport.isSupported
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var text: NotchStrings { FeatureStrings.notch(l10n.language) }

    /// How far the island stands left of the display's centre beside the
    /// system's island; zero over the camera.
    private var besideOffset: CGFloat {
        service.geometry.besideAnchor != nil ? service.surfaceShift : 0
    }

    // The body is split in steps: as one chain it took the release
    // compiler longer than it allows to type-check.
    var body: some View {
        placedSurface
            .onChange(of: reduceTransparency) {
                DispatchQueue.main.async { service.refreshPresentation(animated: false) }
            }
            .onChange(of: contrast) {
                DispatchQueue.main.async { service.refreshPresentation(animated: false) }
            }
            .onChange(of: launcher.isEditing) { _, _ in
                NotchLiveQuickActionsEditorController.shared.updateLiveBackdrop()
            }
            .onChange(of: service.expanded) { _, _ in
                NotchLiveQuickActionsEditorController.shared.updateLiveBackdrop()
            }
            .onChange(of: service.selected) { _, _ in
                NotchLiveQuickActionsEditorController.shared.updateLiveBackdrop()
            }
            .onAppear {
                NotchLiveQuickActionsEditorController.shared.updateLiveBackdrop()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .environment(\.notchPresentation, true)
            .environment(\.notchGlassSurface, usesGlassSurface)
            .tint(.white)
            .focusEffectDisabled()
            .accessibilityIdentifier("notch.surface")
    }

    /// The surface at its size, with the companion's crossfade.
    private var sizedSurface: some View {
        surface
            // An activity arriving over the resting companion fades in as the
            // companion fades out, and one ending fades back into it, instead
            // of cutting from one to the other in a frame. A song leaving has its
            // own departure. A companion that stays to react is drawn over the
            // new strip where it stood, so the swap under it is left
            // unanimated: two of it crossfading in one place would dim it.
            .transaction(value: service.compactActivity) { transaction in
                guard !reduceMotion, !service.mascotLingers else { return }
                let arrives = service.compactActivity != nil && service.mascotJustRested
                let leaves = service.compactActivity == nil && service.mascotAtRest
                    && service.departingMusic == nil && service.lingeringMusic == nil
                guard arrives || leaves else { return }
                transaction.animation = .easeInOut(duration: NotchMascotMotion.restCrossfade)
            }
            .frame(width: service.surfaceSize.width, height: service.surfaceSize.height, alignment: .top)
    }

    /// The sized surface taking its clicks and standing where the island does.
    private var placedSurface: some View {
        sizedSurface
            .foregroundStyle(.white)
            // The window server leaves SwiftUI content that ignores hit tests
            // out of its own hit test unless it is fully opaque. The backdrop
            // ignores them (allowsHitTesting(false) in NotchSurfaceBackground),
            // and open glass has no opaque black beneath it, so a click or a
            // wheel over empty glass would reach the window behind: the page
            // stops scrolling between cards and the island loses focus. A fill
            // too faint to see takes hit tests and keeps the surface in this
            // window, as the opaque black of a black island does.
            .background(shape.offset(x: service.surfaceShift - besideOffset).fill(Color.black.opacity(0.01)))
            .contentShape(Rectangle())
            // The backdrop is a separate, non-interactive hosting view. Claim
            // empty space here so SwiftUI keeps the taps that land on it. This
            // draws nothing, so it does not hold a click in this window at the
            // window server; the fill above does.
            .onTapGesture { }
            // Beside the system's island the whole island stands off the
            // display's centre. Shifting via asymmetric padding moves the
            // actual layout frame so buttons, menus, popovers, and drag views
            // stay interactive at their visible coordinates, while NotchCanvas
            // carries `host.layer` smoothly in lockstep with the silhouette.
            .padding(.leading, max(0, besideOffset * 2))
            .padding(.trailing, max(0, -besideOffset * 2))
    }

    private var usesGlassSurface: Bool {
#if compiler(>=6.2)
        if #available(macOS 26, *), glass, !reduceTransparency {
            // Resting wings, compact activities and small status notices keep
            // blending into the physical camera cutout.
            return service.usesGlassSurface
        }
#endif
        return false
    }

    private var shape: NotchShape {
        NotchShape.island(height: service.surfaceSize.height, geometry: service.geometry)
    }

    @ViewBuilder private var surface: some View {
        if service.fullscreenCompact {
            Color.clear.accessibilityHidden(true)
        } else if service.expanded {
            if service.showingCommandBar {
                commandBarPage
            } else {
                expanded
            }
        } else if service.dragPlaceholder {
            Group {
                if service.mascotOn {
                    // The companion stands by the hint and watches the file come.
                    HStack(spacing: 8) {
                        NotchMascotView(look: NotchMascotSupport.look(), size: 20, followsDrag: true)
                            .frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                        Text(text.dropHint)
                    }
                } else {
                    Label(text.dropHint, systemImage: "tray.full")
                }
            }
                .font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(.white.opacity(0.24),
                                      style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, 18)
                .padding(.top, service.geometry.safeContentTop)
        } else if let notice = service.stripNotice,
                   !NotchMusicNoticeLayout.isHandledBySelectedMusicStrip(
                       event: notice.event, selected: service.compactActivity) {
            if notice.event == .track {
                // A different live activity must not revive the legacy generic
                // waveform/text banner. Show the same music-specific track notice
                // used by the compact Now Playing strip.
                NotchMusicNoticeView(service: service, notice: notice, displayGeometry: service.noticeGeometry)
                    // Hovered, its sides slide out of the system pill's reach
                    // with the island's own spring, as an activity strip's do.
                    .animation(pillStepAnimation, value: service.noticeGeometry.pillClearance)
                    .transition(.opacity)
            } else if service.noticeExpanded, let content = notice.notification {
                NotchNotificationPreviewView(notice: notice, content: content, service: service)
                    .padding(.horizontal, NotchLayout.horizontalInset)
                    .padding(.top, service.geometry.safeContentTop)
                    .padding(.bottom, NotchLayout.bottomInset)
                    .frame(width: service.surfaceSize.width, height: service.surfaceSize.height, alignment: .top)
            } else {
                Button {
                    service.activateNotice(notice)
                } label: {
                    Group {
                        if floats {
                            // A departing notice keeps its own row while the capsule closes.
                            NotchCapsuleNoticeView(notice: notice, geometry: service.geometry,
                                                   size: service.notice == nil ? service.capsuleNoticeSurface(notice)
                                                       : service.surfaceSize)
                        } else {
                            NotchNoticeView(notice: notice, geometry: service.noticeGeometry, hidesMascot: service.mascotBridging)
                        }
                    }
                    // Beside a camera the notice reaches further toward its
                    // wider side, and takes clicks all the way to its end.
                    .contentShape(Rectangle().offset(x: floats ? 0
                        : service.noticeGeometry.noticeShift(notice.wings(in: service.noticeGeometry))))
                }
                // A floating capsule lights up under the pointer. Beside a
                // camera the wash would outline the housing, so the notch keeps
                // its notices plain, as its other strips are.
                .buttonStyle(NotchButtonStyle(cornerRadius: 14, lifts: false, highlights: floats))
                // On the button, not inside its label: there the style's own
                // press animation took the hover's step over, and the notice's
                // sides jumped to their new places as the island eased to its.
                .animation(pillStepAnimation, value: service.noticeGeometry.pillClearance)
                .animation(floats ? capsuleHoverAnimation : nil, value: service.surfaceSize.width)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(notice.accessibilityText)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { service.activateNotice(notice) }
                .accessibilityHint(text.open)
                .transition(.opacity)
            }
        } else if service.showsCompactActivityPicker, let activity = service.compactActivity {
            let layout = service.compactActivityPickerLayout
            VStack(spacing: 0) {
                let strip = service.compactStripSize(for: activity, companion: service.compactCompanion)
                ZStack(alignment: .top) {
                    activityStrip(activity, size: strip)
                        .frame(width: strip.width, height: layout.headerHeight, alignment: .top)
                        .id(NotchPickedStrip(activity: activity, companion: service.compactCompanion))
                        .transition(.blurReplace)
                }
                .frame(height: layout.headerHeight, alignment: .top)
                NotchActivityPicker(activities: service.compactActivities, selected: activity,
                                    combinations: service.compactActivityCombinations,
                                    combination: service.compactCompanion.map {
                                        NotchActivityCombination(primary: activity, companion: $0)
                                    },
                                    columns: layout.columns, language: l10n.language,
                                    select: service.selectCompactActivity, combine: service.selectCompactCombination)
                    .padding(.horizontal, NotchActivityPickerLayout.horizontalInset)
                    .padding(.vertical, NotchActivityPickerLayout.verticalInset)
            }
        } else {
            ZStack(alignment: .top) {
                if service.peeking {
                    peekNavigationRow
                        .zIndex(1)
                        .transition(.opacity)
                }

                Group {
                    if let activity = service.compactActivity {
                        let strip = hoverFilled(service.compactStripSize(for: activity, companion: service.compactCompanion))
                        let trackNotice = service.notice?.event == .track ? service.notice : nil
                        activityStrip(activity, size: strip, trackNotice: trackNotice)
                            // A capsule's row fills it as it grows on hover,
                            // keeping the cover and the reading by its ends.
                            // Only the hover eases it: a new name is laid out
                            // at once at its own width, and the island grows
                            // over it from the far side while the cover and
                            // bars by the other end stay put. Eased around the
                            // centre, the row carried them off by half the
                            // change and cut the name short on the way.
                            .animation(capsuleHoverAnimation, value: service.hoverEmphasized)
                            .modifier(NotchMascotActivityVisit(service: service,
                                                               track: service.mascotTrack(overActivityStrip: strip),
                                                               ownStrip: true))
                            .transition(companionSwap)
                    } else if let departingMusic = service.departingMusic ?? service.lingeringMusic {
                        Group {
                            if floats { NotchCapsuleMusicStrip(service: service, snapshot: departingMusic) }
                            else { NotchMusicStrip(service: service, snapshot: departingMusic) }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    } else if floats {
                        NotchCapsuleRestingView(service: service, size: service.surfaceSize)
                            .transition(companionSwap)
                    } else {
                        compact
                            .allowsHitTesting(!service.peeking)
                            .transition(companionSwap)
                    }
                }
                // The island grows to the right for the indicator while the
                // strip keeps its own width and place around the camera:
                // stretched over the added room, or shifted left, its
                // leading wing ran past the island's edge.
                .frame(width: max(0, service.surfaceSize.width - service.persistentMicMuteExtraWidth))

                if service.showsPersistentMicMuteIndicator {
                    let isWarning = micMute.warning != nil
                    let helpText = micMute.warning?.message ?? l10n.s.micUnmuteName
                    NotchPersistentMicMuteButton(
                        height: service.geometry.stripHeight,
                        width: service.persistentMicMuteBoxWidth,
                        glyphSize: service.persistentMicMuteGlyphSize,
                        isWarning: isWarning,
                        helpText: helpText
                    )
                    // Hovered, it steps aside with the strip's wings, on their spring.
                    .offset(x: service.persistentMicMuteCentreFromCamera)
                    .animation(pillStepAnimation, value: service.persistentMicMuteCentreFromCamera)
                    .transition(.opacity)
                }
            }
        }
    }

    private var peekNavigationRow: some View {
        HStack {
            navigation
            Spacer(minLength: 8)
            NotchIconButton(symbol: "house", title: SettingsFollowupStrings.text(.allTools, l10n.language)) {
                service.select(.hub)
            }
        }
        .padding(.horizontal, NotchLayout.horizontalInset)
        .padding(.top, service.geometry.safeContentTop)
    }

    /// The island floats as a capsule, whose strips run end to end.
    private var floats: Bool { service.geometry.floats }

    /// A strip and the companion at rest swap through black, where a
    /// crossfade would show it half faded over the strip's text.
    private var companionSwap: AnyTransition { service.mascotAtRest ? .notchFadeThrough : .opacity }

    /// `size` is the capsule's; a hanging strip keeps the camera's geometry.
    @ViewBuilder private func activityStrip(_ activity: NotchCompactActivity, size: CGSize, trackNotice: NotchNotice? = nil) -> some View {
        if floats {
            switch activity {
            case .timer: NotchCapsuleTimerStrip(service: service, size: size)
            case .watch: NotchCapsuleWatchStrip(service: service, size: size)
            case .downloads: NotchCapsuleDownloadStrip(service: service, size: size)
            case .agents: NotchCapsuleAgentStrip(service: service, size: size)
            case .calendar: NotchCapsuleCalendarStrip(service: service, size: size)
            case .music: NotchCapsuleMusicStrip(service: service, size: size, interactive: true, trackNotice: trackNotice)
            case .keepAwake: NotchCapsuleKeepAwakeStrip(service: service, size: size)
            case .videoDownloader: NotchCapsuleVideoDownloaderStrip(service: service, size: size)
            }
        } else {
            // Handed down, the wings stay as they were drawn while a strip
            // whose activity just ended leaves, instead of following the
            // service to an island with no activity, where they are empty.
            let geometry = service.compactActivityGeometry
            Group {
                switch activity {
                case .timer: NotchTimerStrip(service: service, displayGeometry: geometry)
                case .watch: NotchWatchStrip(service: service, displayGeometry: geometry)
                case .downloads: NotchDownloadStrip(service: service, displayGeometry: geometry)
                case .agents: NotchAgentStrip(service: service, displayGeometry: geometry)
                case .calendar: NotchCalendarStrip(service: service, displayGeometry: geometry)
                case .music: NotchMusicStrip(service: service, displayGeometry: geometry, interactive: true, trackNotice: trackNotice)
                case .keepAwake: NotchKeepAwakeStrip(service: service, displayGeometry: geometry)
                case .videoDownloader: NotchVideoDownloaderStrip(service: service, displayGeometry: geometry)
                }
            }
            // Hovered beside a camera capsule, the wings slide out of the
            // system pill's reach with the island's own spring, not at once.
            .animation(pillStepAnimation, value: geometry.pillClearance)
        }
    }

    /// A capsule's strip, as wide as the hovered capsule: laid out at its
    /// resting width, its cover and reading sat apart from the ends that
    /// grew away from them.
    private func hoverFilled(_ strip: CGSize) -> CGSize {
        let inlineTrackNotice = service.notice?.event == .track && service.compactActivity == .music
        guard floats, service.hoverEmphasized, service.notice == nil || inlineTrackNotice else { return strip }
        return CGSize(width: max(strip.width, service.surfaceSize.width), height: strip.height)
    }

    /// The capsule's own spring for the hover, so its row keeps to its ends.
    private var capsuleHoverAnimation: Animation? {
        guard floats, !reduceMotion else { return nil }
        let spring = service.hoverEmphasized ? NotchMotion.growingWidth : NotchMotion.shrinkingWidth
        return .spring(duration: spring.duration, bounce: spring.bounce)
    }

    private var pillStepAnimation: Animation? {
        guard !reduceMotion else { return nil }
        let spring = service.hoverEmphasized ? NotchMotion.growingWidth : NotchMotion.shrinkingWidth
        return .spring(duration: spring.duration, bounce: spring.bounce)
    }

    private var compact: some View {
        NotchRestingStrip(service: service)
            .animation(pillStepAnimation, value: service.restingStripGeometry.pillClearance)
    }

    /// The Command Bar in the open island: its field below the camera, its
    /// list below the field, and the island as tall as the two.
    private var commandBarPage: some View {
        CommandBarView(presentation: .island)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { service.updateCommandBarHeight($0) }
            .padding(.top, service.geometry.safeContentTop)
            .frame(width: service.surfaceSize.width, height: service.surfaceSize.height, alignment: .top)
    }

    /// The open island names no page. Its top row holds the page's own
    /// controls, beside the camera where they fit, as a phone's island wraps
    /// its camera, and the page takes the rest; the player wraps the camera
    /// itself. Pin, Settings and Close live in the island's menu, a secondary
    /// click away anywhere on it, and Settings on Command-Comma too.
    private var expanded: some View {
        let geometry = service.expandedGeometry
        let band = NotchBand(geometry: geometry, contentWidth: service.contentSize.width)
        let wraps = geometry.pageTop == .wrapsCamera
        return page
            .frame(width: service.contentSize.width, height: service.contentSize.height, alignment: .top)
            .clipShape(NotchPageClip(top: geometry.pageTopInset, bottomOverflow: service.pageClipOverflow))
            // With no title on screen, VoiceOver still names the page.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(pageName)
            // The island's own actions sit in its secondary-click menu, with
            // no button of their own in the row; VoiceOver lists them here.
            .accessibilityAction(named: service.pinned ? text.unpin : text.pin) { service.pinned.toggle() }
            .accessibilityAction(named: l10n.s.menuSettings) { service.openSettings() }
            .accessibilityAction(named: text.collapse) { service.collapse() }
            .padding(.top, geometry.pageTopInset - geometry.headerTopInset)
            .environment(\.notchBand, band)
            .padding(.horizontal, NotchLayout.horizontalInset)
            .padding(.top, geometry.headerTopInset)
            .padding(.bottom, NotchLayout.bottomInset)
            .frame(width: service.expandedSize.width, height: service.expandedSize.height, alignment: .top)
            // Image previews reuse the EXISTING panel dimensions. Paint the
            // screenshot over the otherwise empty capture-toolbar row and the
            // content area, rather than reserving a second row for actions.
            // The navigation and Island pin remain beside the camera above it.
            .overlay(alignment: .topLeading) {
                if service.selected == .captures, service.captureUsesImageOverlay,
                   !service.choosingFileDropDestination,
                   let capture = service.captureContent {
                    capture
                        .frame(width: service.contentSize.width,
                               height: service.contentSize.height + geometry.pageTopInset - geometry.headerTopInset)
                        .overlay {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 26, weight: .medium))
                                .padding(16)
                                .background(.ultraThinMaterial, in: Circle())
                                .opacity(service.captureHistoryGestureProgress)
                                .offset(y: 12 * (1 - service.captureHistoryGestureProgress))
                                .animation(.easeOut(duration: 0.12), value: service.captureHistoryGestureProgress)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                        .padding(.leading, NotchLayout.horizontalInset)
                        .padding(.top, geometry.headerTopInset)
                }
            }
            // Keep navigation above the capture's full-image drag overlay.
            // Floating islands put Back/Close/History in this header row.
            .overlayPreferenceValue(NotchBandKey.self, alignment: .top) { items in
                if geometry.headerRowHeight > 0 {
                    // This overlay stays above the capture drag surface, but
                    // must use the same horizontal content inset as the page.
                    // Without a width budget it can position the top controls
                    // against (or outside) the silhouette rather than the page.
                    bandRow(items, band: band, wraps: wraps)
                        .frame(width: service.contentSize.width)
                        .padding(.horizontal, NotchLayout.horizontalInset)
                        .environment(\.notchRoundControls, geometry.roundsEnds)
                } else if let feedback = headerFeedback {
                    // With no row, the reading covers the page's top corner on
                    // the side a row would give it, for the moment it shows.
                    NotchExpandedLevelView(notice: feedback)
                        .padding(.horizontal, 10)
                        .frame(width: 170, height: 28)
                        .background(.black, in: Capsule())
                        .frame(maxWidth: .infinity, alignment: wraps ? .trailing : .leading)
                }
            }
            // Capture previews use two distinct rows without changing the
            // island width: navigation beside the camera, and the unchanged
            // capture-action band immediately above the image. Neither upper
            // control participates in the toolbar's width measurement.
            .overlay(alignment: .topLeading) {
                if service.selected == .captures && service.captureContent != nil
                    && geometry.isNotched && !geometry.floats {
                    capturePreviewNavigation
                        .frame(width: max(0, (service.expandedSize.width - geometry.cameraWidth) / 2
                                          - NotchLayout.horizontalInset - NotchBand.cameraClearance),
                               alignment: .leading)
                        .padding(.top, max(0, (geometry.cameraHeight - 28) / 2))
                        .padding(.leading, NotchLayout.horizontalInset)
                        .environment(\.notchRoundControls, geometry.roundsEnds)
                }
            }
            .overlay(alignment: .topTrailing) {
                if service.selected == .captures && service.captureContent != nil {
                    pinMark
                        .padding(.top, max(0, (geometry.cameraHeight - 28) / 2))
                        .padding(.trailing, NotchLayout.horizontalInset)
                        .environment(\.notchRoundControls, geometry.roundsEnds)
                }
            }
            .contentShape(Rectangle())
            .contextMenu { islandMenu }
            .focusEffectDisabled()
            .onAppear { UpdateService.shared.checkIfStale() }
    }

    private var pageName: String {
        if service.modules.isEmpty { return FeatureStrings.notch(l10n.language).title }
        return service.selected.title(l10n.language)
    }

    @ViewBuilder private var page: some View {
        if service.choosingFileDropDestination {
            NotchMediaDropTargets(service: service)
                .frame(width: service.contentSize.width, height: service.contentSize.height)
        } else if scrollsVertically {
            ScrollView {
                content
                    .frame(height: contentOverflows ? pageSize.height : nil)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.bottom, 4)
                    .contentShape(Rectangle())
            }
            .scrollIndicators(.automatic)
            .notchScrollEdgeFade()
        } else {
            content
        }
    }

    /// The row: the island's way back or to the sections leads it, and an
    /// update or the pin ends it, around what the page puts there. A page
    /// that wraps the camera lays out the leading side itself.
    private func bandRow(_ items: NotchBandItems, band: NotchBand, wraps: Bool) -> some View {
        let feedback = headerFeedback
        // Across a full row the home page's levels fill the leading side, so
        // a reading takes the trailing end and they make room for it.
        let homeRow = !band.besideCamera && service.selected == .controls
            && !service.showingSections && !service.modules.isEmpty
        let homeReading = homeRow
            ? NotchLayout.homeReadingWidth(levels: NotchSupport.controls().filter(\.isLevel).count, side: band.leadingRoom) : nil
        // The music page keeps its playback-app chooser on the trailing side.
        // A temporary volume/brightness/keyboard-light reading instead covers
        // the leading side, as it does on the other non-home pages.
        let side: HorizontalEdge = (wraps && service.selected != .music) || homeReading != nil
            ? .trailing : .leading
        let readingWidth = homeReading ?? (band.besideCamera ? band.side : min(band.side, 220))
        let makesRoom = homeReading != nil && feedback != nil
        let previewPinAtEdge = service.selected == .captures && service.captureContent != nil
        // A level reading covers its side for the moment it shows; the
        // controls there stay mounted, so a search keeps its focus.
        return NotchBandRow(band: band, covered: feedback == nil ? nil : side) {
            if !wraps || service.selected == .music {
                // Music no longer draws its artwork in the camera row; give
                // the left side back to the inherited Home/back control.
                bandLeading(band)
                items.leading
            }
        } trailing: {
            if makesRoom {
                Color.clear.frame(width: readingWidth)
            } else {
                // The island's own marks follow the page's controls while they
                // fit their side, never pushing them under the camera; the menu
                // offers the same actions either way.
                // The capture preview's Island pin sits above, beside the
                // camera. All of its original toolbar actions stay here.
                HStack(spacing: 6) {
                    items.trailing
                    if !previewPinAtEdge { pinMark }
                }
            }
        }
        // The levels ease aside for the reading and back.
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: makesRoom)
        .overlay(alignment: side == .leading ? .leading : .trailing) {
            if let feedback {
                NotchExpandedLevelView(notice: feedback, showsDetail: readingWidth >= NotchLayout.levelReadingDetailWidth)
                    .frame(width: readingWidth)
            }
        }
        // Drawn here rather than in the page, the row's controls read the
        // island's language for their dates and numbers, as the page does.
        .environment(\.locale, l10n.language.formattingLocale())
    }

    /// A kept-open island says so, and one click lets it go.
    @ViewBuilder private var pinMark: some View {
        if service.selected != .hub {
            NotchIconButton(
                symbol: service.pinned ? "pin.fill" : "pin",
                title: service.pinned ? text.unpin : text.pin,
                selected: service.pinned,
                hasBackdrop: false
            ) {
                service.pinned.toggle()
                LatticeHubService.shared.isPinned = service.pinned
            }
        }
    }

    @ViewBuilder private func bandLeading(_ band: NotchBand) -> some View {
        if service.selected == .captures {
            if service.captureContent != nil {
                // A physical camera gets preview navigation in the upper-left
                // wing. On other displays keep it in the regular header row.
                if !service.expandedGeometry.isNotched || service.expandedGeometry.floats {
                    capturePreviewNavigation
                }
            } else {
                NotchBandBackButton(title: SettingsFollowupStrings.text(.allTools, l10n.language)) {
                    service.select(.hub)
                }
            }
        } else if service.selected == .scratchpad {
            NotchScratchpadBackButton { service.select(.hub) }
        } else if service.selected != .hub {
            NotchBandBackButton(title: SettingsFollowupStrings.text(.allTools, l10n.language)) {
                service.select(.hub)
            }
        }
    }

    @ViewBuilder private var capturePreviewNavigation: some View {
        let labels = FeatureStrings.recentCaptures(l10n.language)
        let compactWidth = service.expandedGeometry.layout == .compact
        if service.captureOpenedFromHistory {
            // Both labels use the same history destination. Shorten only
            // the compact English title; keep translations as provided.
            let backTitle = compactWidth && l10n.language == .enUS ? "Recent" : labels.title
            NotchBandBackButton(title: backTitle, action: service.showCaptureHistory)
        } else {
            // Fresh capture: X closes the Island; the clock opens history.
            // Keep the X accessible as "Close" even when its text is hidden.
            HStack(spacing: 6) {
                captureCloseButton(title: labels.close, showsTitle: !compactWidth)
                NotchIconButton(symbol: "clock.arrow.circlepath", title: labels.title,
                                action: service.showCaptureHistory)
            }
        }
    }

    /// Compact width shows only X; the regular width shows X Close.
    /// Both use the same collapse action and accessible Close label.
    private func captureCloseButton(title: String, showsTitle: Bool) -> some View {
        let pill = showsTitle && service.expandedGeometry.roundsEnds
        return Button(action: service.collapse) {
            HStack(spacing: 4) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                if showsTitle {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .padding(.leading, pill ? 9 : (showsTitle ? 7 : 8))
            .padding(.trailing, pill ? 11 : (showsTitle ? 7 : 8))
            .frame(height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .help(title)
        .accessibilityLabel(title)
    }

    /// The island's own actions, on a secondary click anywhere a page has no
    /// menu of its own. The floating buttons and the keys reach them too.
    @ViewBuilder private var islandMenu: some View {
        let isAlreadyOnHub = (service.selected == .hub || service.selected == .controls || service.selected == .mixer)
            && LatticeHubService.shared.activeUtility == nil
        if !isAlreadyOnHub {
            Button {
                SystemNavigationState.shared.reset()
                service.select(.hub)
            } label: {
                Label(text.showAllTools, systemImage: "square.grid.2x2")
            }
        } else if !LatticeHubService.shared.isEditing {
            Button(NotchQuickActionsCopy.editToolsMenu(l10n.language)) {
                withAnimation(.easeInOut(duration: 0.22)) { LatticeHubService.shared.isEditing = true }
            }
        }
        Button {
            service.pinned.toggle()
        } label: {
            Label(service.pinned ? text.unpinIsland : text.pinIsland,
                  systemImage: service.pinned ? "pin.slash" : "pin")
        }
        Button(action: service.collapse) {
            Label(text.closeIsland, systemImage: "xmark")
        }
        Divider()
        Button {
            NSApp.terminate(nil)
        } label: {
            Label(text.quitLattice, systemImage: "power")
        }
    }

    /// Keep each page's minimum usable layout reachable on smaller displays.
    /// The outer silhouette stays unchanged.
    private var pageSize: CGSize {
        var size = service.contentSize
        switch service.selected {
        case .controls, .mixer:
            break
        case .timer:
            let session = NotchTimerService.shared.session
            size.height = max(size.height, NotchLayout.timer(
                mode: session.hasSession ? session.mode : NotchTimerSupport.savedMode(),
                hasSession: session.hasSession, height: size.height))
        case .calendar:
            size.height = max(size.height, NotchLayout.calendarMonthMinimumHeight)
        case .clipboard:
            // A complete card with its action row; the search is in the top row.
            size.height = max(size.height, NotchLayout.clipboardCardHeight)
        case .camera, .snippets:
            // Inherit root HUB island dimension.
            break
        case .music:
            size.height = max(size.height, NotchLayout.musicPlayerHeight(band: service.expandedGeometry.musicBandHeight,
                                                                         playing: music.playback != nil))
        case .files:
            // One shelf tile and its vertical insets; the actions are in the top row.
            size.height = max(size.height, 88 + 8)
        case .videoDownloader:
            let dl = VideoDownloader.shared
            if dl.output != nil || dl.isCompletedSustaining || (dl.info != nil && dl.error != nil) {
                size.height = max(size.height, 172)
            } else if dl.info != nil || dl.isDownloading || dl.isPaused {
                size.height = max(size.height, 146)
            } else if dl.error != nil {
                size.height = max(size.height, dl.websiteFailure != nil ? 144 : 124)
            } else {
                size.height = max(size.height, 48)
            }
        default: break
        }
        return size
    }

    private var contentOverflows: Bool {
        pageSize.height > service.contentSize.height
    }

    private var scrollsVertically: Bool {
        contentOverflows
            || (service.selected == .captures && service.captureContent != nil
                && !service.captureUsesImageOverlay)
    }

    private var headerFeedback: NotchNotice? {
        guard let notice = service.notice, notice.level != nil,
              [.volume, .brightness, .keyboardLight].contains(notice.event) else { return nil }
        // The home page shows its levels in the top row, or just below it,
        // where they already move with the key; a reading over one would only
        // repeat it. A level key's event shares its name with the level it moves.
        // Brightness moves there only while its slider shows the display the
        // key moved.
        if service.selected == .controls, !service.showingSections, !service.modules.isEmpty,
           let level = NotchControlItem(rawValue: notice.event.rawValue),
           NotchSupport.controls().contains(level),
           level != .brightness || BrightnessService.shared.islandSliderShowsFocusedDisplay {
            return nil
        }
        return notice
    }

    private var navigationTitle: String {
        let destination = service.reopeningDestination
        return destination.module.title(l10n.language)
    }

    private var navigationSymbol: String {
        let destination = service.reopeningDestination
        return destination.module.symbol
    }

    private var navigation: some View {
        Button(action: { service.open() }) {
            HStack(spacing: 9) {
                LatticeSymbol(navigationSymbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text(navigationTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(height: NotchLayout.navigationHeight)
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12, lifts: false))
        .accessibilityLabel(text.open)
        .accessibilityValue(navigationTitle)
        .accessibilityIdentifier("notch.navigation")
    }

    @ViewBuilder private var content: some View {
        if service.modules.isEmpty {
            NotchEmptyView(symbol: "slider.horizontal.3", message: text.empty) {
                NotchPillButton(title: l10n.s.menuSettings, prominent: true, action: service.openSettings)
            }
        } else {
            switch service.selected {
            case .timer: NotchTimerView(size: pageSize)
            case .camera:
                NotchCameraView(size: pageSize)
            case .notifications:
                NotchNotificationsView(size: pageSize)
            case .downloads:
                NotchDownloadsView(size: pageSize)
            case .calendar: NotchCalendarView(size: pageSize)
            case .controls, .mixer: LatticeHubView(notchSize: pageSize)
            case .music: NotchMusicView(size: pageSize, extrasHeight: service.geometry.musicExtrasHeight)
            case .clipboard: NotchClipboardView(service: service, size: pageSize)
            case .snippets: NotchSnippetsView(service: service, size: pageSize)
            case .captures:
                if let capture = service.captureContent {
                    if service.captureUsesImageOverlay {
                        // Rendered in the expanded surface overlay above, to
                        // reclaim the otherwise unused capture-action row.
                        Color.clear
                    } else {
                        // Recordings keep their existing header actions.
                        capture.frame(maxWidth: .infinity)
                            .notchBand(trailing: { service.captureActions?.fixedSize() })
                    }
                } else {
                    RecentCapturesView(onClose: nil, notchSize: pageSize)
                        .notchBand(trailing: { NotchClearCapturesButton() })
                }
            case .files: NotchFilesView(service: service)
            // The launcher hands the row its own controls, which a row set
            // here would replace.
            case .hub: LatticeHubView(notchSize: pageSize)
            case .scratchpad: NotchScratchpadView(service: service)
            case .agents: NotchAgentsView(size: pageSize)
            case .watch: NotchWatchView(size: pageSize)
            case .videoDownloader: NotchVideoDownloaderView(size: pageSize)
            }
        }
    }
}

/// Observes the history on its own, so a new capture does not redraw the island.
struct NotchClearCapturesButton: View {
    @ObservedObject private var history = RecentCaptureService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchIconButton(symbol: "trash", title: FeatureStrings.recentCaptures(l10n.language).clear,
                        action: RecentCapturesView.confirmClearAboveIsland)
            .disabled(history.entries.isEmpty)
    }
}


/// The charge the closed island rests with, beside a camera or in the capsule.
enum NotchRestingBattery {
    /// Both halves of the charge turn amber, then red, together as it runs low.
    static func tint(for power: PowerReading,
                     tint: Bool = true,
                     threshold: Int = NotchSupport.defaultLowBatteryThreshold,
                     early: Bool = true,
                     earlyThreshold: Int = NotchSupport.defaultEarlyBatteryThreshold) -> Color {
        switch NotchSupport.batteryWarning(percent: power.chargePercent,
                                           externalConnected: power.externalConnected,
                                           tint: tint, threshold: threshold,
                                           early: early, earlyThreshold: earlyThreshold) {
        case .low: return .red
        case .early: return .orange
        case .none: return .white.opacity(0.9)
        }
    }

    /// The icon empties with the charge, as the menu bar's does.
    static func symbol(for power: PowerReading) -> String {
        BatteryPowerSupport.menuBarSymbol(percent: power.chargePercent ?? 100,
                                          isCharging: power.isCharging,
                                          externalConnected: power.externalConnected)
    }
}

/// The closed island at rest beside a camera: the wings with the charge,
/// the song or the AI allowance the person chose, when the menus leave room.
/// The companion rests in a wing when nothing else is there, and walks
/// through on its visits.
struct NotchRestingStrip: View {
    @ObservedObject var service: NotchService
    /// Another display's strip, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var music = NotchMusicService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    private var geometry: NotchGeometry { displayGeometry ?? service.restingStripGeometry }

    private var batteryTint: Color {
        NotchRestingBattery.tint(for: service.power)
    }

    private var batterySymbol: String { NotchRestingBattery.symbol(for: service.power) }

    /// Centre battery content inside the wing's visible area, past its curved shoulder.
    private var restingBatteryInset: CGFloat {
        // Leave enough of the 44-point wing for the full 100% label at every height.
        min(16, NotchLayout.shoulder(height: geometry.stripHeight) + NotchLayout.compactEdgeGap)
    }

    /// A visit walks over what the island rests with, which steps aside
    /// meanwhile. Reacting in its own wing, it takes only that one, as over
    /// an activity, and the other side stays in view.
    private func wingStepsAside(_ side: NotchMascotSide) -> Bool {
        guard service.mascotStepsAside, !service.mascotAtRest else { return false }
        return service.mascotVisit?.kind.takesOnlyItsWing != true || side == service.mascotSide
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if service.idleContent != .none, geometry.restingWingWidth > 0 {
                    // Each wing keeps its width even when it has nothing to
                    // show, or the other one slides toward the camera.
                    ZStack(alignment: .trailing) {
                        Color.clear
                        switch service.idleContent {
                        case .music:
                            if let artwork = music.artwork {
                                Image(nsImage: artwork).resizable().scaledToFill()
                                    .frame(width: min(22, geometry.stripHeight - 6), height: min(22, geometry.stripHeight - 6))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                        case .battery:
                            Image(systemName: batterySymbol).font(.system(size: 12))
                                .foregroundStyle(batteryTint)
                                .padding(.leading, restingBatteryInset)
                        case .agents:
                            NotchAgentRestingWing(leading: true, height: geometry.stripBodyHeight)
                                .padding(.leading, restingBatteryInset)
                                .offset(x: -3 / max(1, displayScale))
                        case .none: EmptyView()
                        }
                    }
                    .frame(width: geometry.restingWingWidth)
                    .opacity(wingStepsAside(.left) ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: wingStepsAside(.left))
                    Color.clear.frame(width: geometry.stripCameraGap)
                    ZStack(alignment: .leading) {
                        Color.clear
                        switch service.idleContent {
                        case .music:
                            if music.playback?.isPlaying == true {
                                NotchLiveEqualizerBars(bars: 3, barWidth: 2, height: 11,
                                                       tint: music.artworkTint?.color ?? .white,
                                                       palette: music.artworkGlowPalette.map(\.color))
                            }
                        case .battery:
                            if let percent = service.power.chargePercent {
                                Text("\(percent)%").font(.system(size: min(12, max(9, geometry.stripBodyHeight * 0.4)), weight: .medium)).monospacedDigit()
                                    .foregroundStyle(batteryTint)
                                    .lineLimit(1)
                                    .padding(.trailing, min(8, restingBatteryInset))
                            }
                        case .agents:
                            NotchAgentRestingWing(leading: false, height: geometry.stripBodyHeight)
                                .padding(.trailing, min(8, restingBatteryInset))
                        case .none: EmptyView()
                        }
                    }
                    .frame(width: geometry.restingWingWidth)
                    .opacity(wingStepsAside(.right) ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: wingStepsAside(.right))
                } else { Color.clear }
            }
            if service.mascotShows(on: geometry) {
                NotchMascotTrackView(look: NotchMascotSupport.look(),
                                     track: NotchMascotSupport.track(stripWidth: geometry.collapsed.width,
                                                                     stripHeight: geometry.stripHeight,
                                                                     wing: geometry.restingWingWidth,
                                                                     cameraWidth: geometry.stripCameraGap, floats: false,
                                                                     bodyHeight: geometry.stripBodyHeight,
                                                                     side: service.mascotSide),
                                     rests: service.mascotAtRest, visit: service.mascotVisit,
                                     mood: service.mascotRestingMood, reaction: service.mascotReaction,
                                     yieldsToActivities: true)
                    .frame(width: geometry.collapsed.width, height: geometry.stripHeight)
                    // The window's own layer shows it while the island closes around it.
                    .opacity(service.mascotBridging && displayGeometry == nil ? 0 : 1)
                    .animation(nil, value: service.mascotBridging)
                    .allowsHitTesting(false)
            }
        }
        .foregroundStyle(.white.opacity(0.9))
        // The strip stays in its band at the top: hover grows the island
        // around it, and centring it in the taller shape dropped it half
        // the growth in one frame.
        .frame(height: geometry.stripHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }
}

struct NotchShape: Shape {
    var attached: Bool
    var radius: CGFloat
    /// A capsule floating this far inside the top and bottom of the rect,
    /// with its own corners, instead of the outline hanging from the edge.
    var floatingGap: CGFloat? = nil
    var cutoutWidth: CGFloat = 0
    /// A capsule around a camera capsule ends in true half circles.
    var roundEnds = false
    /// Around a camera capsule: how far above the camera a widened island
    /// reaches, and the camera's width, at which it keeps to the camera.
    var cameraLift: CGFloat = 0
    var liftCameraWidth: CGFloat = 0
    /// Optional interpolated top inset during an animation so the vertical
    /// lift progresses evenly with the horizontal expansion/collapse instead
    /// of popping across the first 20 points of width.
    var topInsetOverride: CGFloat? = nil
    /// Open, a round island's top corners.
    var openTopRadius: CGFloat = 24
    /// Opening or closing, how tall a round island is open.
    var openHeight: CGFloat = 0
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    /// The island's outline at a surface of `height`, as its display draws it.
    static func island(height: CGFloat, geometry: NotchGeometry) -> NotchShape {
        NotchShape(attached: true, radius: NotchLayout.surfaceRadius(height: height),
                   floatingGap: geometry.silhouetteGap,
                   cutoutWidth: geometry.floats ? 0 : geometry.cameraWidth, roundEnds: geometry.roundsEnds,
                   cameraLift: geometry.cameraLift, liftCameraWidth: geometry.cameraWidth,
                   openTopRadius: geometry.openTopRadius)
    }

    func path(in rect: CGRect) -> Path {
        let safeRect = CGRect(x: rect.minX.isFinite ? rect.minX : 0,
                              y: rect.minY.isFinite ? rect.minY : 0,
                              width: max(0, rect.width.isFinite ? rect.width : 0),
                              height: max(0, rect.height.isFinite ? rect.height : 0))
        guard safeRect.width > 0, safeRect.height > 0 else { return Path(safeRect) }
        guard attached else { return Path(roundedRect: safeRect, cornerRadius: radius, style: .continuous) }
        if roundEnds {
            let topInset = topInsetOverride
                ?? NotchLayout.cameraLiftInset(width: safeRect.width, cameraWidth: liftCameraWidth, lift: cameraLift)
            return Path(NotchLayout.roundIslandPath(in: safeRect, topInset: topInset, openTop: openTopRadius,
                                                    openHeight: openHeight))
        }
        if let floatingGap { return Path(NotchLayout.capsulePath(in: safeRect, gap: floatingGap)) }
        let maxShoulder = NotchLayout.shoulder(height: safeRect.height)
        let wing = cutoutWidth > 0 ? max(0, (safeRect.width - cutoutWidth) / 2) : safeRect.width / 2
        let shoulder = cutoutWidth > 0 ? min(maxShoulder, wing * 0.3) : maxShoulder
        let bottom = min(radius, safeRect.height / 2, (safeRect.width - shoulder * 2) / 2)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: safeRect.width, y: 0))
        NotchLayout.addSquircleCorner(to: path,
                                      corner: CGPoint(x: safeRect.width - shoulder, y: 0),
                                      start: CGPoint(x: safeRect.width, y: 0),
                                      end: CGPoint(x: safeRect.width - shoulder, y: shoulder),
                                      span: shoulder)
        path.addLine(to: CGPoint(x: safeRect.width - shoulder, y: safeRect.height - bottom))
        NotchLayout.addSquircleCorner(to: path,
                                      corner: CGPoint(x: safeRect.width - shoulder, y: safeRect.height),
                                      start: CGPoint(x: safeRect.width - shoulder, y: safeRect.height - bottom),
                                      end: CGPoint(x: safeRect.width - shoulder - bottom, y: safeRect.height),
                                      span: bottom)
        path.addLine(to: CGPoint(x: shoulder + bottom, y: safeRect.height))
        NotchLayout.addSquircleCorner(to: path,
                                      corner: CGPoint(x: shoulder, y: safeRect.height),
                                      start: CGPoint(x: shoulder + bottom, y: safeRect.height),
                                      end: CGPoint(x: shoulder, y: safeRect.height - bottom),
                                      span: bottom)
        path.addLine(to: CGPoint(x: shoulder, y: shoulder))
        NotchLayout.addSquircleCorner(to: path,
                                      corner: CGPoint(x: shoulder, y: 0),
                                      start: CGPoint(x: shoulder, y: shoulder),
                                      end: .zero,
                                      span: shoulder)
        path.closeSubpath()
        return Path(path)
    }
}

extension NotchModule: PanelOrderItem {
    func title(_ language: AppLanguage) -> String {
        switch self {
        case .timer: return FeatureStrings.notchActivities(language).timer
        case .camera: return FeatureStrings.cameraPreview(language).pageTitle
        case .notifications: return FeatureStrings.notchNotifications(language).title
        case .downloads: return FeatureStrings.notchFiles(language).downloadsTitle
        case .calendar: return FeatureStrings.notchCalendar(language).title
        case .controls: return FeatureStrings.notch(language).controls
        case .mixer: return Strings.localized(language).mixerSection
        case .music: return FeatureStrings.radialMenu(language).mediaNowPlaying
        case .clipboard: return FeatureStrings.clipboard(language).title
        case .captures: return FeatureStrings.recentCaptures(language).title
        case .files: return FeatureStrings.notch(language).files
        case .hub: return SettingsFollowupStrings.text(.allTools, language)
        case .scratchpad: return FeatureStrings.scratchpad(language).pageTitle
        case .agents: return FeatureStrings.notchAgents(language).title
        case .watch: return FeatureStrings.notchWatch(language).title
        case .videoDownloader: return VideoDownloaderStrings.pageTitle
        case .snippets: return FeatureStrings.snippets(language).pageTitle
        }
    }
}

/// A page may draw into the island's own margins and behind its header, which
/// the silhouette already bounds: the artwork's halo and hover growth fade out
/// there instead of ending at a hard edge. The header stays above the page.
private struct NotchPageClip: Shape {
    /// From the top of the page to the top of the island.
    let top: CGFloat
    /// Room past the page's bottom while it shrinks with the island; see
    /// `NotchService.pageClipOverflow`.
    var bottomOverflow: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - NotchLayout.horizontalInset, y: rect.minY - top,
                    width: rect.width + NotchLayout.horizontalInset * 2,
                    height: rect.height + top + NotchLayout.bottomInset + bottomOverflow))
    }
}

/// The strip the picker shows, a new one for each choice.
private struct NotchPickedStrip: Hashable {
    let activity: NotchCompactActivity
    let companion: NotchCompactActivity?
}

/// Named choices appear below the camera, with the current activity highlighted.
struct NotchActivityPicker: View {
    @Namespace private var choice
    let activities: [NotchCompactActivity]
    let selected: NotchCompactActivity
    let combinations: [NotchActivityCombination]
    let combination: NotchActivityCombination?
    let columns: Int
    let language: AppLanguage
    let select: (NotchCompactActivity) -> Void
    let combine: (NotchActivityCombination) -> Void

    var body: some View {
        VStack(spacing: NotchActivityPickerLayout.spacing) {
            individualChoices
            if !combinations.isEmpty {
                Menu {
                    ForEach(combinations) { pair in
                        Button { combine(pair) } label: {
                            Label(pair.title(language),
                                  systemImage: combination == pair ? "checkmark" : pair.companion.symbol)
                        }
                    }
                } label: {
                    Label(combination?.title(language) ?? FeatureStrings.notch(language).combineActivities,
                          systemImage: combination == nil ? "plus" : "checkmark")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(combination == nil ? 0.75 : 1))
                        .frame(height: NotchActivityPickerLayout.combinationHeight)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityIdentifier("notch.activity.combine")
            }
        }
    }

    private var individualChoices: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: NotchActivityPickerLayout.spacing),
                                 count: columns), spacing: NotchActivityPickerLayout.spacing) {
            ForEach(activities) { activity in
                let chosen = activity == selected && combination == nil
                Button { select(activity) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: activity.symbol)
                        Text(activity.title(language)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .frame(height: NotchActivityPickerLayout.rowHeight)
                    .foregroundStyle(chosen ? Color.black : Color.white)
                    .background {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12))
                            if chosen {
                                RoundedRectangle(cornerRadius: 8).fill(Color.white)
                                    .matchedGeometryEffect(id: "choice", in: choice)
                            }
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(activity.title(language))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("notch.activity.\(activity.rawValue)")
            }
        }
    }
}

private struct NotchPersistentMicMuteButton: View {
    let height: CGFloat
    let width: CGFloat
    let glyphSize: CGFloat
    let isWarning: Bool
    let helpText: String

    var body: some View {
        Button {
            MicMuteService.shared.toggle()
        } label: {
            Image(systemName: isWarning ? "mic.badge.xmark" : "mic.slash.fill")
                .font(.system(size: glyphSize, weight: .semibold))
                .foregroundStyle(isWarning ? Color.orange : Color.red)
                .frame(width: width, height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}
