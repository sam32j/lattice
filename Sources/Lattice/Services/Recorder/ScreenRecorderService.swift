// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AVFoundation
import AppKit
import CoreMedia

/// One recording, from the first frame to the closed file. Everything that
/// only exists while recording lives here and dies with it, so the service
/// itself keeps nothing running between recordings.
private final class RecorderSession: NSObject, RecorderCaptureEngineDelegate {
    let take: RecorderTakeStore.Take
    let region: RecorderSupport.Region
    private let engine = RecorderCaptureEngine()
    private let pauseClock: RecorderPauseClock
    private let microphone: RecorderMicrophoneCapture?
    private let capturesSystemAudio: Bool
    /// The Mac's sound read once per process, when the audio system grants
    /// one. Both it and the stream's audio run whenever the Mac's sound is
    /// wanted; which of the two the file receives is settled in `start()`.
    private var systemAudioTap: RecorderSystemAudioTap?
    private var writesTapAudio = false
    /// Raised when a device or process change costs the tap its reader mid
    /// recording. One way, and read from the audio threads, so it is the flag
    /// type rather than a plain Bool.
    private let tapReaderLost = RecorderAudioFlag()
    /// Whether the stream heard sound at all, and whether it heard sound the
    /// tap was there to hear. They differ only for an app's tap, which can be
    /// built after the stream first hears the app.
    private let streamHeard = RecorderAudioFlag()
    private let streamHeardSinceTap = RecorderAudioFlag()
    private let pointer: RecorderPointerSampler
    private let typing: RecorderTypingSampler
    private let writerQueue = DispatchQueue(label: "io.github.sam32j.lattice.recorder.writer",
                                            qos: .userInitiated)
    private let startGate = RecorderStartGate()
    /// Immutable for the whole session, which is what makes it safe to touch
    /// from the capture queue while the main thread watches the clock.
    private let writer: RecorderWriter
    private let overlayFrames = RecorderOverlayController.shared.frames
    private let overlayCompositor = RecorderOverlayCompositor()
    private let overlayGeneration: Int
    private var compositionFailed = false // writer queue only

    var onUnexpectedStop: ((RecorderFailure) -> Void)?
    var onMicrophoneUnavailable: (() -> Void)?

    init(take: RecorderTakeStore.Take,
          region: RecorderSupport.Region,
          writer: RecorderWriter,
          pauseClock: RecorderPauseClock,
          capturesSystemAudio: Bool,
          capturesMicrophone: Bool) {
        self.take = take
        self.region = region
        self.writer = writer
        self.pauseClock = pauseClock
        self.capturesSystemAudio = capturesSystemAudio
        overlayGeneration = RecorderOverlayController.shared.frames.snapshot.generation
        microphone = capturesMicrophone ? RecorderMicrophoneCapture(
            deviceID: RecorderOverlayController.shared.selectedMicrophoneID) : nil
        pointer = RecorderPointerSampler(region: region, pauseClock: pauseClock)
        typing = RecorderTypingSampler(pauseClock: pauseClock)
        super.init()
        engine.delegate = self
        microphone?.onSample = { [weak self] sampleBuffer in
            self?.append(sampleBuffer, kind: .microphone)
        }
        microphone?.onUnavailable = { [weak self] in self?.onMicrophoneUnavailable?() }
    }

    func start(frameRate: Int,
               capturesSystemAudio: Bool,
               excludedWindowNumbers: [Int]) async -> RecorderFailure? {
        guard startGate.begin() else { return .streamFailed }
        defer { startGate.finish() }
        guard writer.start() else {
            _ = startGate.claimStartFailure()
            return .writerFailed
        }
        if capturesSystemAudio {
            systemAudioTap = await RecorderSystemAudioTap.make(hearing: Self.windowOwner(of: region))
        }
        let tap = systemAudioTap
        // A tap that has not yet heard sound on this Mac may be waiting on a
        // permission, and it answers that with silence, not an error. The
        // stream's sound is written until the tap has proven itself.
        writesTapAudio = tap != nil
            && UserDefaults.standard.bool(forKey: DefaultsKey.recorderSystemAudioTapVerified)
        tap?.onSample = { [weak self] sampleBuffer in
            self?.appendTapSample(sampleBuffer)
        }
        tap?.onReaderLost = { [weak self] in self?.tapReaderLost.raise() }
        if let failure = await engine.start(region: region,
                                            frameRate: frameRate,
                                            capturesSystemAudio: capturesSystemAudio,
                                            excludedWindowNumbers: excludedWindowNumbers,
                                            willStartCapture: { [writerQueue, writer] time in
                                                writerQueue.sync { writer.beginSession(at: time) }
                                            },
                                            isCancelled: { [weak self] in
                                                self?.startGate.isAuthorized != true
                                            }) {
            if startGate.claimStartFailure() { writer.cancel() }
            await tap?.stop()
            return failure
        }
        guard startGate.isAuthorized else {
            await tap?.stop()
            await engine.stop()
            return .streamFailed
        }
        // The tap starts before the microphone so the Mac's sound has the
        // shortest possible gap at the head of the file while it comes up.
        let clock = CMClockGetHostTimeClock()
        if let tap {
            let started = await tap.start(synchronizingTo: clock)
            // A trusted tap that could not build a reader this time (no output
            // device, or a permission just revoked) would otherwise leave the
            // file's sound silent, since the stream's copy is being dropped.
            if writesTapAudio, !started { writesTapAudio = false }
        }
        guard startGate.isAuthorized else {
            await tap?.stop()
            await engine.stop()
            return .streamFailed
        }
        if let microphone {
            if await microphone.start(synchronizingTo: clock) == false {
                await MainActor.run { onMicrophoneUnavailable?() }
            }
            guard startGate.isAuthorized else {
                await tap?.stop()
                await microphone.stop()
                await engine.stop()
                return .streamFailed
            }
        }
        // This method is nonisolated and async, so its body runs on the
        // cooperative pool however main-actor the caller was (SE-0338). The
        // two samplers install AppKit event monitors, which belong to the
        // main thread's dispatch, so they are started and stopped there.
        await MainActor.run {
            guard self.startGate.isAuthorized else { return }
            pointer.start()
            typing.start()
            RecorderOverlayController.shared.startRecording(pauseClock: self.pauseClock)
        }
        return nil
    }

    /// The app whose window is being recorded, so the sound follows the
    /// picture. Nothing for a display, and nothing for a window of our own:
    /// this process plays the volume mixer's re-render of every other app.
    private static func windowOwner(of region: RecorderSupport.Region) -> pid_t? {
        RecorderSupport.systemAudioApp(
            windowOwner: region.windowID.flatMap(WindowServerSupport.ownerProcessID(ofWindowID:)),
            ownProcess: ProcessInfo.processInfo.processIdentifier)
    }

    var isPaused: Bool { pauseClock.isPaused }

    func pause(at time: CFTimeInterval) -> Bool {
        pauseClock.pause(at: time)
    }

    func resume(at time: CFTimeInterval) -> Bool {
        pauseClock.resume(at: time)
    }

    func elapsed(at time: CFTimeInterval) -> Double {
        pauseClock.elapsed(at: time)
    }

    /// Stops the stream first and waits for it, so the file is closed knowing
    /// no further frame can arrive.
    func stop() async -> Bool {
        let end = CMClockGetTime(CMClockGetHostTimeClock())
        let ownsFinalization = startGate.cancelAndClaimStop()
        await startGate.waitUntilFinished()
        guard ownsFinalization else { return false }
        let tap = systemAudioTap
        async let tapStop: Void = { if let tap { await tap.stop() } }()
        if let microphone {
            async let microphoneStop: Void = microphone.stop()
            await engine.stop()
            await microphoneStop
        } else {
            await engine.stop()
        }
        await tapStop
        // A tap that lost its reader was cut short by a device or process
        // change, not by a missing permission, so this recording proves
        // nothing either way.
        if let tap, !tapReaderLost.value {
            UserDefaults.standard.set(
                RecorderSupport.trustsSystemAudioTap(previously: writesTapAudio,
                                                     tapHeardSound: tap.heardSound,
                                                     streamHeardSound: streamHeardSound(against: tap)),
                forKey: DefaultsKey.recorderSystemAudioTapVerified)
        }
        let (track, typingTrack) = await MainActor.run { (pointer.stop(), typing.stop()) }
        writerQueue.sync {}
        let written = await writer.finish(at: end)
        if written, !track.isEmpty {
            try? track.encoded().write(to: take.pointerURL, options: .atomic)
        }
        if written, !typingTrack.isEmpty, let data = typingTrack.encoded() {
            try? data.write(to: take.typingURL, options: .atomic)
        }
        return written
    }

    /// Whether the stream heard sound the tap should have heard too. An app's
    /// tap that never ran through a recording in which the stream heard the
    /// app cannot hear that app at all, so all of the stream's sound counts
    /// against it, as against the whole Mac's tap.
    private func streamHeardSound(against tap: RecorderSystemAudioTap) -> Bool {
        tap.ranPipeline ? streamHeardSinceTap.value : streamHeard.value
    }

    func captureEngine(_ engine: RecorderCaptureEngine,
                       didOutput sampleBuffer: CMSampleBuffer,
                       of kind: RecorderCaptureEngine.Kind) {
        if kind == .systemAudio {
            // The stream keeps listening even when the tap is written: a tap
            // that stays silent through sound the stream heard has lost its
            // permission, and the next recording goes back to the stream.
            if !streamHeardSinceTap.value, RecorderAudioProbe.containsSound(sampleBuffer) {
                streamHeard.raise()
                let tap = systemAudioTap
                let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                if RecorderSupport.streamSoundCountsAgainstTap(at: time,
                                                               hearsOneApp: tap?.hearsOneApp == true,
                                                               pipelineStart: tap?.pipelineStart ?? 0) {
                    streamHeardSinceTap.raise()
                }
            }
            if writesTapAudio, !tapReaderLost.value { return }
        }
        append(sampleBuffer, kind: kind)
    }

    private func appendTapSample(_ sampleBuffer: CMSampleBuffer) {
        guard writesTapAudio, !tapReaderLost.value else { return }
        append(sampleBuffer, kind: .systemAudio)
    }

    func captureEngine(_ engine: RecorderCaptureEngine, didStopWith failure: RecorderFailure) {
        onUnexpectedStop?(failure)
    }

    private func append(_ sampleBuffer: CMSampleBuffer, kind: RecorderCaptureEngine.Kind) {
        if kind == .video, pauseClock.isPaused { return }
        let overlay = kind == .video ? overlayFrames.snapshot : nil
        if let overlay, overlay.generation != overlayGeneration { return }
        writerQueue.async { [weak self, writer, overlayCompositor] in
            guard let self, !self.compositionFailed else { return }
            do {
                let sample = try overlay.map {
                    try overlayCompositor.sample(sampleBuffer, camera: $0.camera, layout: $0.layout, keyImage: $0.keyImage)
                } ?? sampleBuffer
                writer.append(sample, kind: kind)
            } catch {
                self.compositionFailed = true
                DispatchQueue.main.async { [weak self] in self?.onUnexpectedStop?(.writerFailed) }
            }
        }
    }
}

/// The screen recorder: picks an area the same way the screenshot tool does,
/// records it with either optional sound source, and leaves a video file behind.
///
/// At rest it holds no recorder resource; the shared capture service owns the
/// optional global shortcut. The stream, writer, floating indicator and the
/// one timer that draws elapsed time are created only while recording.
final class ScreenRecorderService: ObservableObject {
    static let shared = ScreenRecorderService()

    @Published private(set) var isRecording = false
    @Published private(set) var isPaused = false
    @Published private(set) var elapsedSeconds = 0
    private var session: RecorderSession?
    private var pendingDeliveryTakeIDs = Set<UUID>()
    private var indicator: RecorderIndicator?
    private var editors: [RecorderEditorController] = []
    private var editorCloseActions: [ObjectIdentifier: () -> Void] = [:]
    private var mediaOwnedEditorIDs: Set<ObjectIdentifier> = []
    private var elapsedTimer: Timer?
    private var pendingStartGeneration = 0
    private var isAwaitingMicrophone = false
    private var isPreparingRecording = false
    private var sleepActivity: NSObjectProtocol?
    /// Set while a stop is being finalized, so a second press of the shortcut
    /// cannot start a recording on top of one still closing its file.
    private var isFinishing = false
    /// Set while the disk is being asked how much room is left, so a slow
    /// answer cannot pile the next second's question on top of it.
    private var isCheckingDisk = false

    private var strings: RecorderFeatureStrings {
        FeatureStrings.recorder(L10n.shared.language)
    }

    private init() {}

    // MARK: - Preferences

    func syncWithPreferences() {
        guard AppFeature.screenRecorder.isAvailable else {
            teardownSurfaces()
            return
        }
        sweepTakes()
    }

    /// Uninstalling the feature in the hub has to take everything off the
    /// screen, but a recording in progress still finishes into a file: losing
    /// what was already recorded would be worse than the delay.
    private func teardownSurfaces() {
        invalidatePendingStart()
        let recorderOwnedEditors = editors.filter {
            !mediaOwnedEditorIDs.contains(ObjectIdentifier($0))
        }
        for editor in recorderOwnedEditors {
            editor.close()
        }
        if session != nil {
            stop()
        }
    }

    // MARK: - Editor

    @discardableResult
    func openEditor(with take: RecorderTakeStore.Take,
                    owner: AppFeature = .screenRecorder,
                    preservedRecordingURL: URL? = nil,
                    onClose: (() -> Void)? = nil) -> Bool {
        guard owner.isAvailable else { return false }
        WindowActivationPolicy.retain()
        let editor = RecorderEditorController(take: take, preservedRecordingURL: preservedRecordingURL)
        editors.append(editor)
        if let onClose { editorCloseActions[ObjectIdentifier(editor)] = onClose }
        if owner == .mediaTools { mediaOwnedEditorIDs.insert(ObjectIdentifier(editor)) }
        editor.show()
        return true
    }

    func editorDidClose(_ editor: RecorderEditorController) {
        guard editors.contains(where: { $0 === editor }) else { return }
        editors.removeAll { $0 === editor }
        mediaOwnedEditorIDs.remove(ObjectIdentifier(editor))
        WindowActivationPolicy.release()
        if let onClose = editorCloseActions.removeValue(forKey: ObjectIdentifier(editor)) {
            DispatchQueue.main.async(execute: onClose)
        }
    }

    func closeEditors(ownedBy owner: AppFeature) {
        guard owner == .mediaTools else { return }
        let targets = editors.filter { mediaOwnedEditorIDs.contains(ObjectIdentifier($0)) }
        for editor in targets { editor.close() }
    }

    // MARK: - Entry

    /// The one control the shortcut, the panel tile and the command bar all
    /// use: it starts when nothing is running and stops when something is.
    func toggle() {
        if stopOrCancelActiveCapture() { return }
        ScreenCaptureService.shared.capture(initial: .recording)
    }

    var hasActiveCapture: Bool {
        isRecording || session != nil || isAwaitingMicrophone
            || isPreparingRecording || isFinishing
    }

    func stopOrCancelActiveCapture() -> Bool {
        if isRecording || session != nil {
            stop()
            return true
        }
        if isAwaitingMicrophone || isPreparingRecording {
            invalidatePendingStart()
            return true
        }
        return isFinishing
    }

    func prepareForSelection() -> Bool {
        guard AppFeature.screenRecorder.isAvailable, !isFinishing,
              session == nil, !isAwaitingMicrophone,
              !isPreparingRecording else { return false }
        guard Permissions.shared.screenRecording else {
            Permissions.shared.requestScreenRecording()
            return false
        }
        guard Permissions.shared.accessibility else {
            Permissions.shared.requestAccessibility()
            return false
        }
        guard RecorderSupport.canStart(freeBytes: RecorderTakeStore.shared.freeBytes()) else {
            reportNoSpace()
            return false
        }
        return true
    }

    func record(_ region: RecorderSupport.Region,
                audioOptions: RecorderSelectionAudioOptions) {
        guard prepareForSelection() else { RecorderOverlayController.shared.stop(); return }
        let overlays = RecorderOverlayController.shared
        overlays.onFailure = { [weak self] message in
            self?.stop(reason: message)
            QuickToolHUD.show(icon: "video.slash", message: message)
        }
        let immediate = UserDefaults.standard.object(
            forKey: DefaultsKey.recorderImmediateStartAfterSelection) as? Bool ?? true
        overlays.prepareRecording(anchorRect: region.anchorRect, pixelSize: region.pixelSize, immediate: immediate)
        pendingStartGeneration &+= 1
        let generation = pendingStartGeneration
        let indicator = RecorderIndicator(
            onPause: { [weak self] in self?.togglePause() },
            onStop: { [weak self] in self?.stop() },
            onDiscard: { [weak self] in self?.stopAndDiscard() })
        indicator.showRegionGuide(for: region)
        indicator.show(on: NSScreen.screens.first { $0.displayID == region.displayID },
                       tooltip: strings.indicatorTooltip,
                       pauseTooltip: strings.pauseButton,
                       resumeTooltip: strings.resumeButton,
                       stopTooltip: strings.stopButton,
                       discardTooltip: strings.discardButton)
        self.indicator = indicator

        if UserDefaults.standard.bool(forKey: DefaultsKey.recorderPlaySound) {
            NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/begin_record.caf", byReference: true)?.play()
        }

        // Selection owns the editable waiting state. Reaching this boundary
        // means Start was confirmed or immediate recording was requested.
        prepareToRecord(for: region, wantsMicrophone: audioOptions.microphone, generation: generation)
    }

    private func prepareToRecord(for region: RecorderSupport.Region,
                                  wantsMicrophone: Bool,
                                  generation: Int) {
        guard pendingStartIsAuthorized(generation) else { return }
        let overlays = RecorderOverlayController.shared
        if overlays.cameraEnabled && !overlays.cameraReady {
            isPreparingRecording = true
            Task { @MainActor [weak self] in
                let ready = await overlays.ensureCameraReady()
                guard let self, self.pendingStartIsAuthorized(generation) else { return }
                self.isPreparingRecording = false
                guard ready else {
                    self.invalidatePendingStart()
                    QuickToolHUD.show(icon: "video.slash", message: overlays.errorMessage ?? "The camera is unavailable.")
                    return
                }
                self.prepareToRecord(for: region, wantsMicrophone: wantsMicrophone, generation: generation)
            }
            return
        }
        guard wantsMicrophone else {
            beginRecording(region: region, generation: generation)
            return
        }
        switch Permissions.shared.microphone {
        case .granted:
            beginRecording(region: region, generation: generation)
        case .undetermined:
            isAwaitingMicrophone = true
            Permissions.shared.requestMicrophone { [weak self] granted in
                guard let self, self.pendingStartIsAuthorized(generation) else { return }
                self.isAwaitingMicrophone = false
                if !granted {
                    QuickToolHUD.show(icon: "mic.slash",
                                      message: self.strings.microphoneUnavailableHUD)
                }
                self.beginRecording(region: region, generation: generation)
            }
        case .denied, .unknown:
            QuickToolHUD.show(icon: "mic.slash", message: strings.microphoneUnavailableHUD)
            beginRecording(region: region, generation: generation)
        }
    }

    // MARK: - Recording

    private func beginRecording(region: RecorderSupport.Region, generation: Int) {
        guard pendingStartIsAuthorized(generation), session == nil,
              !isFinishing, let take = RecorderTakeStore.shared.makeTake() else {
            if pendingStartIsAuthorized(generation), session == nil { RecorderOverlayController.shared.stop() }
            indicator?.hide()
            indicator = nil
            QuickToolHUD.show(icon: "record.circle", message: strings.recordFailed)
            return
        }
        let defaults = UserDefaults.standard
        let frameRate = RecorderSupport.sanitizedFrameRate(
            defaults.integer(forKey: DefaultsKey.recorderFrameRate))
        let capturesSystemAudio = defaults.bool(forKey: DefaultsKey.recorderSystemAudio)
        let capturesMicrophone = defaults.bool(forKey: DefaultsKey.recorderMicrophone)
            && Permissions.shared.microphone == .granted
        let pauseClock = RecorderPauseClock()
        isPreparingRecording = true
        RecorderWriter.prepare(url: take.videoURL, pixelSize: region.pixelSize, frameRate: frameRate,
                               capturesSystemAudio: capturesSystemAudio,
                               capturesMicrophone: capturesMicrophone, pauseClock: pauseClock) { [weak self] writer in
            guard let self, self.pendingStartIsAuthorized(generation), self.session == nil,
                  !self.isFinishing else {
                writer?.cancel()
                RecorderTakeStore.shared.delete(take)
                return
            }
            self.isPreparingRecording = false
            guard let writer else {
                RecorderOverlayController.shared.stop()
                self.indicator?.hide()
                self.indicator = nil
                RecorderTakeStore.shared.delete(take)
                QuickToolHUD.show(icon: "record.circle", message: self.strings.recordFailed)
                return
            }
            let session = RecorderSession(take: take, region: region, writer: writer,
                                          pauseClock: pauseClock, capturesSystemAudio: capturesSystemAudio,
                                          capturesMicrophone: capturesMicrophone)
            self.startPreparedRecording(session, frameRate: frameRate,
                                        capturesSystemAudio: capturesSystemAudio, generation: generation)
        }
    }

    private func startPreparedRecording(_ session: RecorderSession, frameRate: Int,
                                        capturesSystemAudio: Bool, generation: Int) {
        let take = session.take
        let region = session.region
        session.onUnexpectedStop = { [weak self] _ in
            // The stream ended without being asked to. Whatever was recorded
            // is still worth keeping, so this closes the file rather than
            // throwing the take away.
            self?.stop()
        }
        session.onMicrophoneUnavailable = { [weak self] in
            guard let self else { return }
            QuickToolHUD.show(icon: "mic.slash", message: self.strings.microphoneUnavailableHUD)
        }
        self.session = session

        // The indicator goes up BEFORE the stream is asked to start, because
        // the capture filter names the windows it leaves out and can only name
        // the ones that already exist. Everything else this app shows stays in
        // the picture.
        let indicator = indicator ?? RecorderIndicator(
            onPause: { [weak self] in self?.togglePause() },
            onStop: { [weak self] in self?.stop() })
        indicator.show(on: NSScreen.screens.first { $0.displayID == region.displayID },
                       tooltip: strings.indicatorTooltip,
                       pauseTooltip: strings.pauseButton,
                       resumeTooltip: strings.resumeButton,
                       stopTooltip: strings.stopButton,
                       discardTooltip: strings.discardButton)
        self.indicator = indicator

        Task { @MainActor [weak self] in
            guard let self else { return }
            // The selection panels have just left the screen; the stream is
            // told to start only once the window server has caught up, so the
            // first frames are of the desktop and not of a fading overlay.
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard self.session === session,
                  self.pendingStartIsAuthorized(generation) else { return }
            // Recording is exempt from the screenshot visibility preference,
            // so editors and pins stay out of the stream either way.
            var chrome = Set(ScreenshotService.shared
                .protectedWindowIDsForCapture(keepingContentOut: true)
                .map(Int.init))
            chrome.formUnion(indicator.excludedWindowNumbers)
            chrome.formUnion(RecorderOverlayController.shared.excludedWindowNumbers)
            if let number = QuickToolHUD.currentWindowNumber { chrome.insert(number) }
            let failure = await session.start(frameRate: frameRate,
                                              capturesSystemAudio: capturesSystemAudio,
                                              excludedWindowNumbers: Array(chrome))
            guard self.session === session, !self.isFinishing,
                  self.pendingStartIsAuthorized(generation) else { return }
            if let failure {
                RecorderOverlayController.shared.stop()
                self.session = nil
                self.indicator?.hide()
                self.indicator = nil
                RecorderTakeStore.shared.delete(take)
                self.report(failure)
                return
            }
            self.recordingDidStart()
        }
    }

    private func pendingStartIsAuthorized(_ generation: Int) -> Bool {
        RecorderSupport.pendingStartIsAuthorized(
            requestGeneration: generation,
            currentGeneration: pendingStartGeneration,
            featureIsAvailable: AppFeature.screenRecorder.isAvailable)
    }

    private func invalidatePendingStart() {
        RecorderOverlayController.shared.stop()
        pendingStartGeneration &+= 1
        isAwaitingMicrophone = false
        isPreparingRecording = false
        indicator?.hide()
        indicator = nil
    }

    private func recordingDidStart() {
        isRecording = true
        isPaused = false
        elapsedSeconds = Int(session?.elapsed(at: CACurrentMediaTime()) ?? 0)
        indicator?.update(elapsed: RecorderSupport.elapsedLabel(seconds: elapsedSeconds))
        sleepActivity = ProcessInfo.processInfo.beginActivity(
            options: .idleSystemSleepDisabled,
            reason: "Recording the screen")

        let timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tickElapsed()
        }
        timer.tolerance = 0.1
        elapsedTimer = timer
    }

    private func tickElapsed() {
        guard isRecording, let session else { return }
        elapsedSeconds = Int(session.elapsed(at: CACurrentMediaTime()))
        indicator?.update(elapsed: RecorderSupport.elapsedLabel(seconds: elapsedSeconds))
        checkDiskSpace()
    }

    func togglePause() {
        guard isRecording, let session else { return }
        let now = CACurrentMediaTime()
        if session.isPaused {
            guard session.resume(at: now) else { return }
            isPaused = false
        } else {
            guard session.pause(at: now) else { return }
            isPaused = true
        }
        elapsedSeconds = Int(session.elapsed(at: now))
        indicator?.update(elapsed: RecorderSupport.elapsedLabel(seconds: elapsedSeconds))
        indicator?.update(paused: isPaused)
        RecorderOverlayController.shared.pauseChanged()
    }

    /// A recording that fills the disk is a much worse failure than one that
    /// stopped early, so the free space is checked while it runs. Asking the
    /// system how much room is left has to account for purgeable files, which
    /// makes it slow enough that it can never ride the main thread: only the
    /// decision to stop comes back.
    private func checkDiskSpace() {
        guard !isCheckingDisk, let asked = session?.take.id else { return }
        isCheckingDisk = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let low = RecorderSupport.shouldStopForDisk(
                freeBytes: RecorderTakeStore.shared.freeBytes())
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCheckingDisk = false
                // The answer belongs to the recording that asked for it: one
                // that lands late says nothing about the one running now.
                guard low, self.isRecording, self.session?.take.id == asked else { return }
                self.stop(reason: self.strings.stoppedNoSpaceHUD)
            }
        }
    }

    // MARK: - Stopping

    func stop(reason: String? = nil) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.stop(reason: reason) }
            return
        }
        guard let session, !isFinishing else {
            if isPreparingRecording || isAwaitingMicrophone {
                invalidatePendingStart()
            }
            return
        }
        isFinishing = true
        invalidatePendingStart()
        endRecordingSurfaces()

        Task { @MainActor [weak self] in
            let written = await session.stop()
            guard let self else { return }
            self.session = nil
            self.isFinishing = false
            if written {
                self.deliver(session.take, reason: reason)
            } else {
                RecorderTakeStore.shared.delete(session.take)
                QuickToolHUD.show(icon: "record.circle", message: self.strings.recordFailed)
            }
            self.sweepTakes()
        }
    }

    func stopAndDiscard() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.stopAndDiscard() }
            return
        }
        guard let session, !isFinishing else {
            invalidatePendingStart()
            return
        }
        isFinishing = true
        invalidatePendingStart()
        endRecordingSurfaces()

        Task { @MainActor [weak self] in
            _ = await session.stop()
            guard let self else { return }
            self.session = nil
            self.isFinishing = false
            RecorderTakeStore.shared.delete(session.take)
            self.sweepTakes()
        }
    }

    private func endRecordingSurfaces() {
        isRecording = false
        isPaused = false
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        if let sleepActivity {
            ProcessInfo.processInfo.endActivity(sleepActivity)
            self.sleepActivity = nil
        }
    }

    // MARK: - Output

    /// Apply independent after-recording actions. Disabling automatic save
    /// must never silently write another movie to Desktop.
    private func deliver(_ take: RecorderTakeStore.Take, reason: String?) {
        pendingDeliveryTakeIDs.insert(take.id)
        // Every finished movie is indexed in Recent Captures, regardless of
        // whether the separate File Cache (Shelf) receives a copy.
        // On low-space stops use a hard link when possible.
        RecentCaptureService.shared.stashRecording(from: take.videoURL,
                                                   preferHardLink: reason != nil) { [weak self] cachedURL in
            self?.finishDelivery(take, cachedURL: cachedURL, reason: reason)
        }
    }

    private func finishDelivery(_ take: RecorderTakeStore.Take, cachedURL: URL?, reason: String?) {
        // A movie may be gigabytes, or the selected destination may be a slow
        // network volume. Keep the finished take owned until the asynchronous
        // copy has finished, without stalling the Island or the editor.
        let saves = UserDefaults.standard.object(forKey: DefaultsKey.recorderSaveAutomatically) as? Bool ?? false
        guard saves else {
            finishPresentation(take, cachedURL: cachedURL, savedURL: nil, reason: reason)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let saved: Result<URL, Error> = Result {
                try CaptureSaveLocation.withFolder { folder in
                    try CaptureSaveNaming.copyFile(from: take.videoURL, in: folder,
                                                   date: take.startedAt, media: .recording, ext: "mov")
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if case .failure(let error) = saved {
                    CaptureSaveLocation.presentSaveError(error)
                }
                self.finishPresentation(take, cachedURL: cachedURL,
                                        savedURL: try? saved.get(), reason: reason)
            }
        }
    }

    private func finishPresentation(_ take: RecorderTakeStore.Take,
                                    cachedURL: URL?, savedURL: URL?, reason: String?) {
        defer { pendingDeliveryTakeIDs.remove(take.id) }
        let defaults = UserDefaults.standard
        let opensEditor = defaults.object(forKey: DefaultsKey.recorderOpenEditor) as? Bool ?? true
        let stableURL = cachedURL ?? savedURL

        // File Cache is separate from Recent Captures. Give Shelf a durable
        // source before deleting the private take; its copy runs on its own
        // worker instead of blocking the Shelf persistence queue.
        if defaults.bool(forKey: DefaultsKey.recorderAddToFileCache),
           AppFeature.shelf.isAvailable,
           defaults.bool(forKey: DefaultsKey.shelfEnabled) {
            ShelfService.shared.shelveRecordingCopy(from: stableURL ?? take.videoURL)
        }
        // A low-space stop is important regardless of the auto-save setting.
        if let reason {
            QuickToolHUD.show(icon: "record.circle", message: reason)
        } else if let savedURL {
            let folder = savedURL.deletingLastPathComponent().lastPathComponent
            QuickToolHUD.show(icon: "record.circle",
                              message: String(format: strings.savedHUDFormat, folder))
        } else if stableURL == nil {
            QuickToolHUD.show(icon: "record.circle", message: strings.exportFailed)
        }

        if defaults.bool(forKey: DefaultsKey.recorderCopyAfterRecording) {
            // An editor owns and deletes its *private* take on close. Never
            // promise a clipboard file URL that the editor can invalidate.
            if let stableURL {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                if pasteboard.writeObjects([stableURL as NSURL]) {
                    pasteboard.declareLatticeSource()
                } else {
                    NSSound.beep()
                    QuickToolHUD.show(icon: "doc.on.doc", message: strings.exportFailed)
                }
            } else {
                NSSound.beep()
            }
        }

        if let cachedURL {
            RecorderTakeStore.shared.saveSidecars(from: take, alongside: cachedURL)
            Self.bakePointerIntoStashedRecordingIfNeeded(at: cachedURL)
        }
        if opensEditor, openEditor(with: take, preservedRecordingURL: stableURL) {
            return  // The editor retains the master until its window closes.
        }
        // The history file is the preview's primary source when present.
        // Keep the private master only when no durable copy was produced.
        RecorderQuickPreviewController.shared.show(url: stableURL ?? take.videoURL)
        if stableURL != nil { RecorderTakeStore.shared.delete(take) }
    }

    /// Renders the raw pointer track into a stashed Recent Captures recording
    /// in the background so Quick Look, drags, copies, and saves show the
    /// cursor immediately, while `<stem>-master.mov` remains untouched for the
    /// Recorder Editor (avoiding a double cursor).
    private static func bakePointerIntoStashedRecordingIfNeeded(at cachedURL: URL) {
        let pointerURL = RecorderTakeStore.sidecarPointerURL(for: cachedURL)
        let masterURL = RecorderTakeStore.sidecarMasterURL(for: cachedURL)
        guard FileManager.default.fileExists(atPath: pointerURL.path),
              FileManager.default.fileExists(atPath: masterURL.path) else { return }
        Task.detached(priority: .userInitiated) {
            guard let renderTake = RecorderTakeStore.shared.importVideo(at: cachedURL) else { return }
            defer { RecorderTakeStore.shared.delete(renderTake) }
            guard FileManager.default.fileExists(atPath: cachedURL.path) else { return }
            let rawDocument = RecorderEditDocument().applying(.raw)
            let exporter = RecorderExporter()
            _ = await exporter.export(take: renderTake, document: rawDocument, output: .video,
                                      to: cachedURL, progress: { _ in })
        }
    }

    /// A suggested location only. Editor exports claim a unique file before
    /// encoding; suggestions must not reserve or create empty files.
    static func saveDestination(strings: RecorderFeatureStrings,
                                fileExtension: String, date: Date = Date()) -> URL {
        let folder = CaptureSaveLocation.resolvedFolder() ?? CaptureSaveLocation.defaultFolder
        return CaptureSaveNaming.proposedDestination(in: folder, date: date,
                                                     media: .recording, ext: fileExtension)
    }

    static func claimExport(fileExtension: String, date: Date) throws -> URL {
        try CaptureSaveLocation.withFolder { folder in
            try CaptureSaveNaming.claim(in: folder, date: date, media: .recording,
                                        ext: fileExtension)
        }
    }

    // MARK: - Failures

    private func report(_ failure: RecorderFailure) {
        switch failure {
        case .permissionDenied:
            Permissions.shared.requestScreenRecording()
        case .diskFull:
            reportNoSpace()
        case .noContent, .streamFailed, .writerFailed:
            QuickToolHUD.show(icon: "record.circle", message: strings.recordFailed)
        }
    }

    private func reportNoSpace() {
        let alert = NSAlert()
        alert.messageText = strings.noSpaceTitle
        alert.informativeText = strings.noSpaceMessage
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: - Retention

    private func sweepTakes() {
        // Read on the main thread, where the editors live, and handed over as
        // a value: a recording with a window on screen is never swept.
        var owned = Set(editors.map(\.takeID)).union(pendingDeliveryTakeIDs)
        if let session { owned.insert(session.take.id) }
        DispatchQueue.global(qos: .utility).async {
            RecorderTakeStore.shared.sweep(keeping: owned)
        }
    }
}
