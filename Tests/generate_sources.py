#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint

"""Compile selected production methods against test doubles, without an app.

Bodies are read verbatim on every build, never copied into a maintained fixture.
The narrow declaration/indentation contract fails closed if a method moves or
changes shape; the Swift compiler then checks the generated source normally.
"""
from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build/generated-tests"
EMITTED = set()


def module_source(path):
    source = ROOT / path
    return "\n".join(p.read_text() for p in [source, *sorted(source.parent.glob(source.stem + "+*.swift"))])


def declaration(path, prefix, scope=None, *, closing="}"):
    source = ROOT / path
    if source.stem in {"KeepAwakeManager", "AppUpdatesService", "AppUpdatesListView", "RadialMenuSettings", "HomebrewManager", "KillProcessService", "MediaService", "RadialNowPlayingService", "JunkCleaner", "AppUninstaller"}:
        candidates = [source, *sorted(source.parent.glob(source.stem + "+*.swift"))]
        matches = []
        for candidate in candidates:
            if scope is not None:
                type_name = re.search(r"(?:struct|class|enum) (\w+)", scope)
                if type_name and not re.search(r"^(?:struct|class|final class|enum|extension) " + type_name[1] + r"\b", candidate.read_text(), re.M):
                    continue
            for spelling in [prefix, prefix.replace("private ", "").replace("private(set) ", "")]:
                if any(line.startswith(spelling) for line in candidate.read_text().splitlines()):
                    matches.append((candidate, spelling))
                    break
        if len(matches) != 1:
            raise ValueError(f"Expected one declaration {prefix!r} in {path} module")
        source, prefix = matches[0]
        path = str(source.relative_to(ROOT))
        scope = None
    lines = source.read_text().splitlines(keepends=True)
    lower, upper = 0, len(lines)
    if scope is not None:
        scopes = [i for i, line in enumerate(lines) if line.startswith(scope)]
        if len(scopes) != 1:
            raise ValueError(f"Expected one scope {scope!r} in {path}")
        lower = scopes[0] + 1
        upper = next(i for i in range(lower, len(lines)) if lines[i].rstrip() == "}")
    starts = [i for i in range(lower, upper) if lines[i].startswith(prefix)]
    if len(starts) != 1:
        raise ValueError(f"Expected one declaration {prefix!r} in {path}")
    start = starts[0]
    indent = prefix[:len(prefix) - len(prefix.lstrip())]
    end = next(i for i in range(start + 1, len(lines)) if lines[i].rstrip() == indent + closing)
    body = "".join(lines[start:end + 1])
    # Existing lifecycle fixtures replace the native CGEvent boundary. Keep
    # those doubles while exercising the production gate independently.
    body = body.replace("InputEventTap.create(", "CGEvent.tapCreate(") \
        .replace("InputEventTap.enable(", "CGEvent.tapEnable(")
    return f'#sourceLocation(file: {json.dumps(path)}, line: {start + 1})\n{body}\n#sourceLocation()\n'


def write(name, text):
    EMITTED.add(name)
    path = OUTPUT / name
    if not path.exists() or path.read_text() != text:
        path.write_text(text)


def availability_declaration(path, prefix):
    return declaration(path, prefix).replace(".feature.isAvailable", ".feature.isAvailable(in: ReviewDefaults.current)").replace(".isAvailable()", ".isAvailable(in: ReviewDefaults.current)")


def main():
    EMITTED.clear()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    write("SettingsCommandDispatch.swift", "import Foundation\n"
          + "extension SettingsFeatureTests.CommandDispatchHost {\nstatic func run() {\n"
          # Both app entry points are named main.swift. Keep diagnostics in
          # this generated file to avoid ambiguous #fileID source locations.
          + "\n".join(line for line in declaration(
              "Sources/Lattice/main.swift", "if let command = SettingsBackupSupport.command(")
              .splitlines() if not line.startswith("#sourceLocation")) + "\n"
          + "}\n}\n")
    backup = "Sources/Lattice/Services/SettingsBackup.swift"
    write("SettingsFileContract.swift", "import AppKit\nimport CryptoKit\nimport Darwin\n"
          + "extension SettingsFileTests {\nenum Backup {\n"
          + "".join(declaration(backup, prefix) for prefix in [
              "    static func write(to ", "    static func readSettings(at ",
              "    static func settings(in data:", "    static func readFile(at ", "    static func fingerprint(",
              "    static func apply(settings:", "    static var configFileURL:", "    static func writeConfigFile(",
              "    static func applyConfigFileAtLaunch(", "    static func anotherInstanceIsRunning("])
          + "}\n}\n")
    slider_area = "Sources/Lattice/UI/SliderScrollArea.swift"
    slider_control = "Sources/Lattice/UI/Notch/NotchLevelSlider.swift"
    wheel_route = "Sources/Lattice/Services/HorizontalWheelScrolling.swift"
    brightness = "Sources/Lattice/Services/Display/BrightnessService.swift"
    write("SliderScrollRouting.swift", "import AppKit\n"
          + declaration(slider_area, "protocol SliderScrollTarget:")
          + declaration(slider_area, "extension SliderScroll {")
          + declaration(slider_control, "private final class NotchLevelControl:")
              .replace("private final class NotchLevelControl", "final class NotchLevelControl", 1)
          + "extension SliderScrollRoutingTests {\nenum Route {\n"
          + declaration(wheel_route, "    static func sidewaysStrip(")
          + declaration(wheel_route, "    private static func scrolls(")
          + "}\nfinal class Light: LightState {\n"
          + declaration(brightness, "    func keyboardLightDragChanged(")
          + declaration(brightness, "    private func finishKeyboardLightDrag(")
          + declaration(brightness, "    func setKeyboardLightLevel(")
          + "}\n}\n")
    write("HubControlAction.swift", "import Foundation\nextension HubControlActionTests {\n"
          + "enum Action: String {\n"
          + "case micMute, keepAwake, darkMode, keyboardLight, hiddenFiles, desktopIcons\n"
          + "case emptyTrash, ejectDisks, lockScreen, displayOff, screenSaver, cleaningMode\n"
          + "case cameraPreview\n"
          + declaration("Sources/Lattice/UI/LatticeHub/LatticeHubControls.swift", "    func run(onDismiss:")
          + declaration("Sources/Lattice/UI/LatticeHub/LatticeHubControls.swift", "    static func rows(")
          + "}\nfinal class Toggles: ToggleState {\n"
          + declaration("Sources/Lattice/Services/QuickTools/QuickTogglesService.swift", "    func openAutomationSettings(for action:")
          + "}\n}\n")
    write("HubStayAwakeActions.swift", "import Foundation\nextension HubStayAwakeContract {\nfinal class Service: State {\n"
          + declaration("Sources/Lattice/Services/LatticeHub/KeepAwakeHubActions.swift", "    var hubIsTimed:")
          + declaration("Sources/Lattice/Services/LatticeHub/KeepAwakeHubActions.swift", "    func toggleFromHub(")
          + declaration("Sources/Lattice/Services/LatticeHub/KeepAwakeHubActions.swift", "    func addHubDuration(")
          + declaration("Sources/Lattice/Services/LatticeHub/KeepAwakeHubActions.swift", "    func reconcileHubSession(")
          + "}\n}\n")
    controls_support = "Sources/Lattice/Services/LatticeHub/LatticeHubControlsSupport.swift"
    write("HubControlPreferences.swift", "import Foundation\nextension HubControlActionTests {\n"
          + "typealias HubControlAction = Action\nfinal class ControlPreferences: PreferenceState {\n"
          + declaration(controls_support, "    var hiddenControlsSet:").replace("UserDefaults.standard", "defaults")
          + declaration(controls_support, "    func setControlHidden(").replace("UserDefaults.standard", "defaults")
          + "}\n}\n")
    reopening = declaration("Sources/Lattice/UI/Settings/NotchSettingsBehavior.swift", "    var defaultPageBinding:")
    reopening = reopening.split("Binding(get: {", 1)[1].split("}, set:", 1)[0]
    binding_state = ["returnHome", "homeModule", "timerEnabled", "cameraEnabled", "calendarEnabled",
                     "notificationsEnabled", "agentsEnabled", "watchEnabled"]
    write("NotchModuleSettings.swift", "import Foundation\nimport SwiftUI\nextension NotchModuleSettingsTests {\n"
          + "struct Settings {\nlet state: State\nvar defaults: UserDefaults { state.defaults }\n"
          + "var hidden: String { get { defaults.string(forKey: DefaultsKey.notchHiddenModules) ?? \"\" } "
          + "nonmutating set { defaults.set(newValue, forKey: DefaultsKey.notchHiddenModules) } }\n"
          + "\n".join(f"var {name}: {'String' if name == 'homeModule' else 'Bool'} {{ "
                      f"get {{ state.{name} }} nonmutating set {{ state.{name} = newValue }} }}"
                      for name in binding_state) + "\n"
          + declaration("Sources/Lattice/UI/Settings/NotchSettingsBindings.swift", "    func moduleBinding(")
              .replace("UserDefaults.standard", "defaults")
          + "var reopeningSelection: String {\n" + reopening + "\n}\n}\n}\n")
    bluetooth = "Sources/Lattice/Services/Bluetooth/BluetoothSleepService.swift"
    write("BluetoothSleepPreferences.swift", "import Foundation\nextension BluetoothSleepPreferencesTests {\nfinal class Service: State {\n"
          + "".join(declaration(bluetooth, prefix) for prefix in [
              "    func syncWithPreferences()", "    private func restoreIfOwed()"])
              .replace("UserDefaults.standard", "defaults")
              .replace("AppFeature.bluetoothSleep.isAvailable", "AppFeature.bluetoothSleep.isAvailable(in: defaults)")
              .replace("Self.isSupported", "isSupported").replace("Self.isPoweredOn", "isPoweredOn")
              .replace("Self.setPowered(", "setPowered(")
          + "}\n}\n")
    write("MouseShortcutBackup.swift", "import Foundation\nextension MouseShortcutBackupTests {\nfinal class Backup {\n"
          + "".join(declaration("Sources/Lattice/Services/SettingsBackup.swift", prefix)
                    .replace("UserDefaults.standard", "ReviewDefaults.current!")
                    for prefix in ["    static func applyAndRelaunch(", "    static func apply(settings:"])
          + "}\n}\n")
    write("CleaningModePreferences.swift", "import Foundation\nextension CleaningModePreferencesTests {\nfinal class Service: State {\n"
          + declaration("Sources/Lattice/Services/CleaningMode/CleaningModeManager.swift", "    func syncWithPreferences()")
              .replace("AppFeature.cleaningMode.isAvailable", "AppFeature.cleaningMode.isAvailable(in: defaults)")
              .replace("UserDefaults.standard", "defaults")
              .replace("fallback: .cleaningModeDefault)", "fallback: .cleaningModeDefault, in: defaults)")
          + "}\n}\n")
    write("RecorderScreen.swift", "import AppKit\n" + declaration(
        "Sources/Lattice/Services/QuickTools/ScreenshotCaptureEngine.swift", "extension NSScreen {"))
    resolver = "Sources/Lattice/Services/Switcher/AXWindowResolver.swift"
    resolver_lines = (ROOT / resolver).read_text().splitlines()
    resolver_constants = "".join(
        next(line for line in resolver_lines if line.startswith(prefix))
        .replace("private static", "static", 1) + "\n"
        for prefix in ["    private static let remoteElementIDLimit:",
                       "    static let remoteLookupBudget:"])
    write("AXHiddenSpaceLookup.swift", "import ApplicationServices\nimport CoreGraphics\nimport Foundation\n"
          + "extension AXHiddenSpaceLookupTests.Resolver {\n"
          + resolver_constants
          + "".join(declaration(resolver, prefix).replace("private static", "static", 1)
                    for prefix in ["    static func elementsOnHiddenSpace(",
                                   "    static func prepareForRequest("])
          + "}\n")
    recorder = "Sources/Lattice/Services/Recorder/ScreenRecorderService.swift"
    recent_view = "Sources/Lattice/UI/MenuPanel/PanelRecentCapturesView.swift"
    write("RecentCaptureClearConfirmation.swift", "import AppKit\n"
          + "extension RecentCaptureClearConfirmationTests {\nenum Host {\n"
          + "static var islandClearConfirmationPending = false\n"
          + "static var deletionWarning: String { \"warning\" }\n"
          + "static func reportDeletionResult(_ result: RecentCaptureService.CaptureDeletionResult, aboveIsland: Bool) {}\n"
          + "static func runAboveFloatingHUD(_ alert: NSAlert) -> NSApplication.ModalResponse? { nil }\n"
          + "static func confirmDestructiveAboveFloatingHUD(_ panel: NSPanel, title: String, message: String,"
          + " action: String, cancel: String) -> Bool {\n"
          + "NotchIslandAlert.confirmDestructive(title: title, message: message, action: action, cancel: cancel, above: panel)\n}\n"
          + declaration(recent_view, "    static func confirmClearAboveFloatingHUD()")
          + declaration(recent_view, "    static func confirmClearAboveIsland()")
          + "}\n}\n")
    write("CaptureTimestamp.swift", "import Foundation\nextension CaptureTimestampTests {\nenum Formatter {\n"
          + declaration("Sources/Lattice/UI/MenuPanel/PanelRecentCapturesView.swift",
                        "    static func formattedCaptureTime(")
          + "}\n}\n")
    write("RecorderPreviewEdit.swift", "import AppKit\nextension RecorderPreviewEditTests {\nfinal class Controller: State {\n"
          + declaration("Sources/Lattice/Services/Recorder/RecorderQuickPreviewController.swift",
                        "    private func performEdit()").replace("private func", "func", 1)
          + "}\n}\n")
    editor = "Sources/Lattice/Services/Recorder/RecorderEditorController.swift"
    write("RecordingStash.swift", "import Foundation\nextension RecordingStashTests {\n"
          + "final class Service: State {\n"
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift",
                        "    func stashRecording(")
          + "}\n}\n")
    write("CaptureRetention.swift", "import Foundation\nextension CaptureRetentionTests {\nfinal class Service: State {\n"
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift",
                        "    private func pruneMissingEntries()").replace("private func", "func", 1)
              .replace("UserDefaults.standard", "defaults")
          + "}\n}\n")
    homebrew = "Sources/Lattice/Services/Homebrew/HomebrewManager.swift"
    homebrew_methods = "".join(declaration(homebrew, marker) for marker in [
        "    func refreshInstalled(", "    func refreshOutdated(", "    func syncWithFeatures()",
        "    func trustTapAndContinue()", "    func clearUntrustedTap()", "    func presentUntrustedTap(",
        "    func clearOutdatedRead(",
        "    func setOperationDetailsExpanded(", "    func scheduleCompletedOperationCleanup("])
    for expression in ["request.owner", "AppFeature.homebrew", "AppFeature.uninstaller", "$0", "owner"]:
        homebrew_methods = homebrew_methods.replace(expression + ".isAvailable", "HomebrewReadLifecycleTests.isAvailable(" + expression + ")")
    write("HomebrewReadLifecycle.swift", "import Foundation\nextension HomebrewReadLifecycleTests {\nfinal class Service: State {\n"
          + homebrew_methods + "}\n}\n")
    write("RemainingPageLifecycle.swift", "import Foundation\nextension RemainingPageLifecycleTests {\n"
          + "final class Awake: AwakeState {\n"
          + declaration("Sources/Lattice/Services/KeepAwakeManager.swift", "    func syncWithPreferences()")
              .replace("func syncWithPreferences()", "func syncWithPreferences(_ defaults: UserDefaults)")
              .replace("AppFeature.keepAwake.isAvailable", "AppFeature.keepAwake.isAvailable(in: defaults)")
              .replace("UserDefaults.standard", "defaults")
          + "}\nfinal class Updates: UpdatesState {\n"
          + declaration("Sources/Lattice/Services/AppUpdates/AppUpdatesService.swift", "    func cancelChecks()")
          + "}\n}\n")
    write("PageSchedules.swift", "import Foundation\nextension PageScheduleLifecycleTests {\n"
          + "final class Cleaner: CleanerState {\n"
          + declaration("Sources/Lattice/Services/Cleaner/CleanerScheduler.swift", "    private func scheduleNext()")
              .replace("private func", "func", 1).replace("UserDefaults.standard", "self.defaults")
              .replace("AppFeature.cleaner.isAvailable", "AppFeature.cleaner.isAvailable(in: defaults)")
          + "}\nfinal class Updates: UpdatesState {\n"
          + declaration("Sources/Lattice/Services/AppUpdates/AppUpdatesService.swift", "    func scheduleNext()")
              .replace("AppFeature.appUpdates.isAvailable", "AppFeature.appUpdates.isAvailable(in: defaults)")
          + "}\n}\n")
    discovery = "Sources/Lattice/Services/CommandBar/CommandBarCatalog+Settings.swift"
    discovery_source = declaration(discovery, "    static func settingsEntries(").replace("$0.isAvailable", "$0.isAvailable(in: defaults)")
    discovery_source = discovery_source.replace("where: \\.isAvailable", "where: { $0.isAvailable(in: defaults) }")
    discovery_source = discovery_source.replace("SettingsSearchCondition.evaluateLive", "{ _ in true }")
    write("PageCommandDiscovery.swift", "import Foundation\nextension PageCommandDiscoveryTests {\nfinal class Catalog: State {\n"
          + "static let pagesCoveredByActions: Set<SettingsPage> = [.general, .cleaner]\n"
          + discovery_source + "}\n}\n")
    runtime = "Sources/Lattice/App/FeatureRuntime.swift"
    settings_view = (ROOT / "Sources/Lattice/UI/Settings/SettingsSearchKeyMonitor.swift").read_text()
    find_command = re.search(r"                    if (event\.[^\n]+),\n                       (event\.[^\n]+) \{", settings_view)
    if find_command is None:
        raise ValueError("Missing Settings Find command condition")
    write("SettingsSearchKeyboard.swift", "import AppKit\nextension SettingsSearchKeyboardTests {\n"
          + "static func isFindCommand(_ event: NSEvent) -> Bool { "
          + find_command[1] + " && " + find_command[2] + " }\n}\n")
    quick_hotkey = (ROOT / "Sources/Lattice/Services/QuickTools/QuickToolHotkey.swift").read_text()
    queued_press = re.search(r"CFRunLoopPerformBlock\(runLoop, CFRunLoopMode\.commonModes\.rawValue\) \{ (.+) \}", quick_hotkey)[1]
    write("PermissionResetHotkey.swift", "import Foundation\nextension PermissionResetHotkeyTests {\n"
          + "static func deliverQueued(_ instance: Instance, released: Bool, id: (id: UInt32, kind: Int) = (1, 0)) { "
          + queued_press + " }\n"
          + "static func deliverQueuedPress(_ instance: Instance) { deliverQueued(instance, released: false) }\n}\n")
    write("IslandSettingsFocus.swift", "import Foundation\nextension IslandSettingsFocusTests.Service {\n"
          + declaration("Sources/Lattice/Services/Notch/NotchService.swift", "    func prepareForSettings()") + "}\n")
    runtime_methods = "".join(declaration(runtime, prefix).replace("private func", "func", 1)
        for prefix in ["    private func mayFlip(", "    func setAvailable(",
                       "    func setAllAvailable(",
                       "    func sync(", "    func syncAtLaunch()", "    func hardwareDidChange()",
                       "    var needsRestartToUnload:"])
    runtime_methods += declaration("Sources/Lattice/App/FeatureRuntime+PageActivation.swift", "    func setPageEnabled(")
    runtime_methods += declaration("Sources/Lattice/App/FeatureRuntime+Island.swift", "    func setIslandFeature(")
    runtime_methods = runtime_methods.replace("feature.isHardwareSupported", "true").replace("UserDefaults.standard", "defaults").replace("in: .standard", "in: defaults")
    runtime_methods = runtime_methods.replace("$0.isAvailable", "$0.isAvailable(in: defaults)")
    runtime_methods = re.sub(r"(?<![A-Za-z])((?:AppFeature\.)?[A-Za-z]+)\.isAvailable(?![A-Za-z(])",
                             r"\1.isAvailable(in: defaults)", runtime_methods)
    write("FeatureAvailabilityTransition.swift", "import Foundation\nextension FeatureAvailabilityTransitionTests {\nfinal class Runtime: State {\n"
          + runtime_methods + "}\n}\n")
    write("SettingsToggleConsumers.swift", "import Foundation\nextension FeatureAvailabilityTransitionTests.Consumer {\n}\n")
    write("SettingsXDRConsumer.swift", "import Foundation\nextension FeatureAvailabilityTransitionTests.Consumer {\n"
          + "var offersXDR: Bool { AppFeature.extraBrightness.isPresentInControls(in: runtime.defaults) }\n}\n")
    text_model = "Sources/Lattice/Services/QuickTools/ScreenshotEditorController.swift"
    write("ScreenshotReopenedBlur.swift", "import AppKit\nextension ScreenshotReopenedBlurTests {\nfinal class Model {\n"
          + "let baseImage: CGImage\nlet scale: CGFloat\nvar annotations: [ScreenshotSupport.Annotation]\n"
          + "var tool = ScreenshotSupport.Tool.select\nvar color = ScreenshotSupport.ColorID.red\n"
          + "var stroke = ScreenshotSupport.StrokeID.medium\nvar textSize = 18\nvar blurLevel = 3\n"
          + "var blurStyle = ScreenshotSupport.BlurStyleID.pixelate\nvar blurTextOnly = false\n"
          + "var arrowStyle = ScreenshotSupport.ArrowStyleID.filled\nvar sticker = ScreenshotSupport.StickerID.check\n"
          + "var annotationShadowsEnabled = false\nvar cornerRadiusEnabled = false\n"
          + "var backdropStyle = ScreenshotSupport.BackdropStyle()\nvar backdropPresets: [ScreenshotSupport.BackdropStyle] = []\n"
          + "var watermarkStyle = ScreenshotSupport.WatermarkStyle()\nvar watermarkPresets: [ScreenshotSupport.WatermarkStyle] = []\n"
          + "var pixelated: [Int: CGImage] = [:]\nvar softBlurred: [Int: CGImage] = [:]\n"
          + "func reloadBackdropImageIfNeeded() {}\nfunc reloadWatermarkImageIfNeeded() {}\nfunc recordCleanState() {}\n"
          + "".join(declaration(text_model, prefix).replace(
              "    private func ensureBlurSample(", "    @discardableResult private func ensureBlurSample(") for prefix in [
              "    init(image: CGImage, scale: CGFloat, annotations:",
              "    private func ensureBlurSample(", "    private func ensureBlurSamplesForAnnotations()"])
          + "}\n}\n")
    write("ScreenshotCapturePayload.swift", "import AppKit\nextension ScreenshotCapturePresentationTests {\nenum Payload {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotSelectionController.swift", "    struct Capture {")
          + "}\n}\n")
    write("ScreenshotEditorKeys.swift", "import AppKit\nimport Carbon.HIToolbox\nextension ScreenshotEditorKeyTests {\nfinal class Model: ModelState {\n"
          + declaration(text_model, "    func deleteSelected()")
          + "}\nfinal class Controller: State {\n"
          + declaration(text_model, "    private func handleKey(").replace("private func", "func", 1)
          + "}\n}\n")
    watermark_tool = "Sources/Lattice/UI/Screenshot/ScreenshotWatermarkToolAnchor.swift"
    watermark_composer = "Sources/Lattice/UI/Screenshot/ScreenshotWatermarkPopover.swift"
    write("ScreenshotWatermarkPicker.swift", "import AppKit\nimport UniformTypeIdentifiers\nextension ScreenshotWatermarkPickerTests {\nfinal class Chooser: State {\n"
          + declaration(watermark_composer, "    private func chooseImage()").replace("private func", "func", 1)
          + declaration(watermark_composer, "    private func rememberImage()").replace("private func", "func", 1)
          + "}\nfinal class Presenter: PresenterState {\n"
          + declaration(watermark_tool, "        private func setChoosingImage(").replace("private func", "func", 1)
          + declaration(watermark_tool, "        func popoverShouldClose(") + "}\n}\n")
    write("ScreenshotWatermarkCollection.swift", "import AppKit\nextension ScreenshotWatermarkCollectionTests {\nfinal class Model: State {\n"
          + declaration(text_model, "    func removeWatermarkPreset(")
          + declaration(text_model, "    func addWatermarkPreset(") + "}\n}\n")
    write("RecentCaptureThumbnail.swift", "import AppKit\nextension RecentCaptureThumbnailTests {\nfinal class Service: State {\n"
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift", "    static func screenshotDragURL(for entry:")
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift", "    func thumbnail(for entry:")
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift", "    private static func thumbnail(from image:")
              .replace("private static func", "static func", 1)
          + "}\n}\n")
    write("HistoryPreviewContinuity.swift", "import AppKit\nextension HistoryPreviewContinuityTests {\nfinal class Service: State {\n"
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift", "    func open(_ entry:")
          + declaration("Sources/Lattice/Services/QuickTools/RecentCaptureService.swift", "    private func restoreScreenshot(")
          + "}\n}\n")
    write("ScreenshotDoneSave.swift", "import AppKit\nextension ScreenshotDoneSaveTests {\nfinal class Controller: State {\n"
          + declaration(text_model, "    func done()")
          + declaration(text_model, "    func pin()") + "}\n}\n")
    write("RecorderWaitingFlow.swift", "import Foundation\nextension RecorderWaitingFlowTests {\nfinal class Controller: State {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotSelectionController.swift",
                        "    private func startWaitingRecording()").replace("private func", "func", 1)
          + "}\n}\n")
    write("ScreenshotEditorSelection.swift", "import AppKit\nextension ScreenshotEditorSelectionTests {\nfinal class Model: State {\n"
          + "".join(declaration(text_model, prefix).replace("private func", "func", 1)
              for prefix in ["    private func beginSelectDrag(", "    private func continueSelectDrag(",
                             "    private func finishSelectDrag(", "    private func applyCornerRadiusToSelection(",
                             "    private func syncControls(", "    func editText(", "    func hitTest(", "    func deleteSelected()", "    func resizeHandle("])
          + "}\n}\n")
    write("ScreenshotTextDraft.swift", "import AppKit\nextension ScreenshotTextDraftTests {\nfinal class Model: State {\n"
          + "static let undoByteBudget = 256 << 20\nstatic let undoAnnotationBytes = 512\n"
          + "".join(declaration(text_model, prefix).replace("private func", "func", 1)
              for prefix in ["    private func registerUndo()", "    private func trimHistory(",
                             "    private func applyStyleToSelection()",
                             "    func textSizeEditingChanged(",
                             "    func beginDrag(", "    func endDrag(", "    func commitText("])
          + "}\nfinal class Controller: ControllerState {\n"
          + declaration(text_model, "    func windowShouldClose(")
          + "}\n}\n")
    write("RecorderDelivery.swift", "import Foundation\nextension RecorderDeliveryTests {\nfinal class Service: State {\n"
          + "".join(declaration(recorder, prefix).replace("private func", "func", 1)
                .replace("UserDefaults.standard", "self.defaults")
              for prefix in ["    private func deliver(", "    private func finishDelivery(",
                             "    private func finishPresentation(", "    private func sweepTakes()"])
          + "}\nfinal class Preview: PreviewState {\n"
          + "".join(declaration("Sources/Lattice/Services/Recorder/RecorderQuickPreviewController.swift", prefix)
                    .replace("private func", "func", 1)
              for prefix in ["    private func withFinishedRecording(", "    private func performCopy()",
                             "    private func performDownload()"])
          + "}\nenum RecordingFileActions {\n"
          + "".join(declaration("Sources/Lattice/Services/Recorder/RecorderQuickPreviewController.swift", prefix)
              for prefix in ["    static func recordedAt(", "    static func place(",
                             "    static func copy(_ url: URL,", "    static func save(_ url: URL,"])
          + "}\n}\n")
    shortcut = "Sources/Lattice/UI/CompactShortcutRecorder.swift"
    write("BindingRecorderEvents.swift", "import AppKit\nimport Carbon.HIToolbox\nextension BindingRecorderEventTests {\nfinal class Recorder: State {\n"
          + "".join(declaration("Sources/Lattice/UI/CompactShortcutBindingRecorder.swift", prefix)
              .replace("private func", "func", 1)
              for prefix in ["    private func handleKeyEvent(", "    private func handleFlagsChanged("])
          + "}\n}\n")
    write("KeyCaptureBridge.swift", "import AppKit\nimport SwiftUI\nextension KeyCaptureBridgeTests {\n"
          + declaration("Sources/Lattice/UI/KeyCaptureBridgeView.swift", "struct KeyCaptureBridgeView:")
          + "}\n")
    write("CompactShortcutValidation.swift", "import Foundation\nextension CompactShortcutValidationTests {\nfinal class Recorder: State {\n"
          + "".join(declaration(shortcut, prefix, scope="struct CompactShortcutRecorder: View {")
              .replace("private func", "func", 1)
              .replace("GlobalShortcutRole.conflict(\n            for: shortcut, excluding: role,\n            includeInactive: includeInactiveConflicts)", "conflictingRole")
              .replace("shortcut.conflictsWithSystemShortcut(for: role)", "systemConflict")
              for prefix in ["    private func validationDecision(", "    private func resetToDefault()",
                             "    private func clearShortcut()"])
          + "}\n}\n")
    directory = "Sources/Lattice/UI/Settings/SettingsDirectory.swift"
    write("RadialProfileSync.swift", "import Foundation\nextension RadialProfileSyncTests {\nfinal class Editor: State {\n"
          + "".join(declaration("Sources/Lattice/UI/Settings/RadialMenuSettings.swift", prefix)
                    .replace("private func", "func", 1)
                    .replace("UserDefaults.standard", "defaults")
                    for prefix in ["    private func persist()", "    private func refreshProfilesFromDefaults()"])
          + "}\n}\n")
    write("AudioPriorityToggles.swift", "import Foundation\nextension AudioPriorityToggleTests {\nfinal class Service: State {\n"
          + "".join(declaration("Sources/Lattice/Services/Audio/AudioPriorityService.swift", prefix)
                    .replace("UserDefaults.standard", "AudioPriorityToggleTests.defaults!")
                    for prefix in ["    func setOutputPriorityEnabled(", "    func setInputPriorityEnabled("])
          + "}\nfinal class AudioInputDeviceManager: InputState {\nstatic let shared = AudioInputDeviceManager()\n"
          + "".join(declaration("Sources/Lattice/Services/Audio/AudioInputDeviceManager.swift", prefix)
                    .replace("UserDefaults.standard", "AudioPriorityToggleTests.defaults!")
                    .replace("AppFeature.audioPriority.isAvailable", "AppFeature.audioPriority.isAvailable(in: AudioPriorityToggleTests.defaults)")
                    for prefix in ["    func syncWithPreferences("])
          + "func setInputPriorityActive(_ active: Bool) { inputPriorityIsActive = active }\n}\n}\n")
    directory_pages = "Sources/Lattice/UI/Settings/SettingsDirectoryPages.swift"
    tool_only_pages = re.search(r"    private static let toolOnlyPages:[\s\S]*?\n    \]",
                               (ROOT / directory).read_text()).group(0)
    write("SettingsSidebarIdentity.swift", "import Foundation\n" + declaration(directory, "struct SettingsDirectoryItem:")
          + "extension SettingsSidebarIdentityTests {\nfinal class Directory {\n"
          + tool_only_pages + "\n"
          + declaration(directory_pages, "    static func sections(")
              .replace("SuperKeyService.shared.source", ".capsLock")
              .replace("NotchSupport.hasNotchedDisplay", "true")
              .replace("NotchSupport.hasDisplayWithoutNotch", "false")
              .replace("CaptureSettings.title(for: language)", "\"Screen Captures\"")
              .replace("$0.hubTitle(s, hub: FeatureStrings.hub(language))", "$0.rawValue")
          + declaration("Sources/Lattice/UI/Settings/SettingsUtilitiesDirectory.swift", "    static func utilityPages(")
          + declaration(directory, "    static func sidebarSections(")
              .replace("SuperKeyService.shared.source", ".capsLock")
              .replace("BrightnessService.keyboardLightIsSupported", "false")
              .replace("        let hub = FeatureStrings.hub(language)\n", "")
              .replace("feature.hubTitle(s, hub: hub, language: language)", "feature.rawValue")
          + declaration(directory, "    static func searchItems(")
              .replace("SuperKeyService.shared.source", ".capsLock")
          + "}\n}\n")
    annotation_editor = "Sources/Lattice/UI/Screenshot/ScreenshotInlineTextEditor.swift"
    write("ScreenshotTextEditor.swift", "import AppKit\nimport SwiftUI\nextension ScreenshotTextEditorTests {\n"
          + declaration(annotation_editor, "struct ScreenshotAnnotationTextEditor:")
          + declaration(annotation_editor, "private final class EditorTextView:")
          + "}\n")
    write("RecorderSaveState.swift", "import Foundation\nextension RecorderSaveStateTests {\n"
          + "final class Model: ModelState {\n"
          + declaration(editor, "    var isModified:")
          + declaration(editor, "    func markSaved(")
          + declaration(editor, "    func export(")
          + "}\nfinal class Controller: ControllerState {\n"
          + declaration(editor, "    private func run(").replace("private func", "func", 1)
          + "}\n}\n")
    write("RecorderCloseSafety.swift", "import Foundation\nextension RecorderCloseSafetyTests {\n"
          + "final class Controller: State {\n"
          + declaration(editor, "    func discard()")
          + declaration(editor, "    func windowShouldClose(")
          + declaration(editor, "    private var originalIsPreserved:")
          + declaration(editor, "    private var hasPreservedOutput:")
          + declaration(editor, "    private var needsCloseConfirmation:")
          + "}\n}\n")
    write("RecorderPreparation.swift", "import Foundation\nextension RecorderPreparationTests {\n"
          + "final class Service: Fixture {\n"
          + "".join(declaration(recorder, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func beginRecording(", "    private func pendingStartIsAuthorized(",
                                   "    private func invalidatePendingStart()", "    var hasActiveCapture:",
                                   "    func stopOrCancelActiveCapture()", "    func prepareForSelection()",
                                   "    func record(_ region:", "    private func prepareToRecord(",
                                   "    func stop(reason:"])
          + "}\n}\n")
    write("SwitcherFullscreenScope.swift", "import AppKit\nimport ApplicationServices\nimport CoreGraphics\n"
          + "extension SwitcherFullscreenScopeTests.Enumerator {\n"
          + "".join(declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift", prefix)
                    .replace("private ", "", 1) for prefix in [
                        "    struct DisplayScope:", "    struct WindowList {", "    struct AppSnapshot:",
                        "    struct Snapshot:", "    static func enumerateSwitcherWindows(",
                        "    static func rememberSwitcherWindows(",
                        "    static func beginSourcePrefetch(",
                        "    private struct WalkApps {",
                        "    private static func regularBundlePaths(",
                        "    static func appPID(forWindowOwner",
                        "    private static func walkApps(",
                        "    static func listWindowsForCommandBar(",
                        "    private static func listWindows(appRules:",
                        "    private static func listWindows(filterPID:",
                        "    static func selectWindows(",
                        "    private static func orderByUse(",
                        "    private struct AccessibilityWindowSnapshot {",
                        "    private struct AccessibilityWindowSnapshotList {",
                        "    private static func appendAccessibilityOnlyWindows(",
                        "    private static func appendWindowlessApps(",
                        "    private static func switchableFrame(", "    private static func frameIsSwitchable(",
                        "    private static func frameLooksFullscreen("])
          + declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift",
                        "final class WindowServerWindowList {")
              .replace("SpaceWindowBridge.windowIDList()",
                       "SwitcherFullscreenScopeTests.Bridge.windowIDList()")
              .replace("CGWindowListCreateDescriptionFromArray(",
                       "SwitcherFullscreenScopeTests.Enumerator.CGWindowListCreateDescriptionFromArray(")
              .replace("CGWindowListCopyWindowInfo(",
                       "SwitcherFullscreenScopeTests.Enumerator.CGWindowListCopyWindowInfo(")
          + "}\nextension SwitcherFullscreenScopeTests.Bridge {\n"
          + "".join(declaration("Sources/Lattice/Services/Switcher/SpaceWindowBridge.swift", prefix)
                    .replace("private ", "", 1) for prefix in [
                        "    private static func windowTags(of", "    static func isExcludedFromWindowCycle("])
          + "}\n")
    write("SwitcherHistoryReconcile.swift", "import Foundation\nimport CoreGraphics\n"
          + "extension SwitcherQuickCommitTests.HistoryFixture {\n"
          + declaration("Sources/Lattice/Services/Switcher/WindowUseTracker.swift",
                        "    func reconcile(")
          + declaration("Sources/Lattice/Services/Switcher/WindowUseTracker.swift", "    func recordSwitch(")
              .replace("sourceRequest: sourceRequest)", "sourceRequest: sourceRequest, now: Self.now)", 1)
          + declaration("Sources/Lattice/Services/Switcher/WindowUseTracker.swift", "    func confirmSwitchSource(")
          + declaration("Sources/Lattice/Services/Switcher/WindowUseTracker.swift", "    func recordObservedFocus(")
          + declaration("Sources/Lattice/Services/Switcher/WindowUseTracker.swift", "    func recordDestroyedWindow(")
          + declaration("Sources/Lattice/Services/Switcher/WindowUseTracker.swift", "    private func readFocusedWindow(")
              .replace("private func", "func", 1).replace("WindowActivator.focusedWindowID(for: ", "readAXFocus(")
          + "}\n")
    (OUTPUT / "SwitcherWindowTitles.swift").unlink(missing_ok=True)
    write("SwitcherWindowTitlesContract.swift", "import AppKit\nimport ApplicationServices\n"
          + "extension SwitcherWindowTitleTests {\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowTitles.swift",
                        "final class SwitcherWindowTitles {")
          + "}\nextension SwitcherWindowTitleTests.SessionHost {\n"
          + "".join(declaration("Sources/Lattice/Services/Switcher/AppSwitcher.swift", prefix).replace("private ", "", 1)
                    for prefix in ["    private var selectedItemID:",
                                   "    private func sanitizedSearchInput(",
                                   "    private func appendSearchText(",
                                   "    private func applySearchFilter(",
                                   "    private func updateSessionTitles("])
          + "}\n")
    write("SwitcherRememberedSelection.swift", "import AppKit\nimport ApplicationServices\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowInventory.swift",
                        "struct SwitcherInventorySpaces {")
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowEvents.swift",
                        "final class SwitcherNotificationLifetime {")
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowEvents.swift",
                        "struct SwitcherWindowWatch {")
          + "extension SwitcherRememberedSelectionTests.Selection {\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowSelection.swift",
                        "    static func contains(")
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowSelection.swift",
                        "    static func excludesFrontmostApp(")
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowSelection.swift",
                        "    static func select(")
          + "}\nextension SwitcherRememberedSelectionTests.WindowEvents {\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowEvents.swift",
                        "    static func matchesWindowNumber(")
          + "}\nextension SwitcherRememberedSelectionTests.Inventory.WindowEnumerator {\n"
          + declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift",
                        "    static func ownWindowID(")
          + "}\nextension SwitcherRememberedSelectionTests.Inventory {\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowInventory.swift",
                        "    private func observeScreenChanges(").replace("private func", "func", 1)
          + "}\nextension SwitcherRememberedSelectionTests.SessionOpening.Events {\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowEvents.swift", "    enum Event {")
          + "}\nextension SwitcherRememberedSelectionTests.SessionOpening.WindowEnumerator {\n"
          + declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift", "    static func readFrontAppSelection(")
          + declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift", "    private static func frontAppWindowStack(")
          + "}\nextension SwitcherRememberedSelectionTests.SessionOpening {\n"
          + declaration("Sources/Lattice/Services/Switcher/SwitcherWindowInventory.swift",
                        "final class SwitcherWindowInventory {")
              .replace("NSWorkspace.shared", "desktop").replace("NSApp.windows", "desktop.windows")
              .replace("private func remove(pid:", "func remove(pid:")
              .replace("CGWindowListCopyWindowInfo(", "SwitcherRememberedSelectionTests.SessionOpening.windowInfo(")
              .replace("screenObservers = observeScreenChanges()",
                       "screenObservers = observeScreenChanges(in: desktop.notificationCenter)")
              .replace("NotificationCenter.default.removeObserver", "desktop.notificationCenter.removeObserver")
          + "}\n")
    write("RecorderSystemAudioTapLifecycle.swift", "import CoreAudio\nimport Foundation\n"
          + "extension RecorderSystemAudioTapLifecycleTests {\nfinal class Tap: Fixture, @unchecked Sendable {\n"
          + declaration("Sources/Lattice/Services/Recorder/RecorderSystemAudioTap.swift", "    func stop() async")
          + "}\n}\n")
    tap = "Sources/Lattice/Services/Recorder/RecorderSystemAudioTap.swift"
    write("RecorderSystemAudioTrust.swift", "import Accelerate\nimport AVFoundation\nimport Darwin\n"
          + "extension RecorderSystemAudioTrustTests {\n"
          + declaration(tap, "final class RecorderAudioFlag {")
          + declaration(tap, "final class RecorderAudioHostTime {")
          + declaration(tap, "enum RecorderAudioProbe {")
          + "final class Session: Fixture {\n"
          + declaration(recorder, "    private func streamHeardSound(against").replace("private func", "func", 1)
          # The first line alone tells it from the one-line didStopWith callback.
          + declaration(recorder, "    func captureEngine(_ engine: RecorderCaptureEngine,\n")
          + "}\n}\n")
    watch = "Sources/Lattice/Services/Notch/NotchWatchService.swift"
    artwork = "Sources/Lattice/Services/Notch/NotchBrowserArtwork.swift"
    write("NotchBrowserArtworkLifecycle.swift", "import Foundation\n"
          + "extension NotchBrowserArtworkLifecycleTests {\nfinal class Service: Fixture {\n"
          + "".join(declaration(artwork, prefix).replace("    private ", "    ", 1)
                    for prefix in ["    private struct Lookup {", "    func artwork(", "    func request(",
                                   "    func cancel()", "    private func accepts(", "    private func load(",
                                   "    private func attempt(", "    private func retry(",
                                   "    private func store(", "    private func finish(", "    private func download("])
          + "}\n}\n")
    write("NotchWatchChoice.swift", "import AppKit\nimport Foundation\n"
          + "extension NotchWatchChoiceTests {\nfinal class Service: Fixture {\n"
          + declaration(watch, "    func chooseArea(origin:")
          + declaration(watch, "    func watchFromUnifiedSelection(")
          + declaration(watch, "    private func watch(").replace("private func", "@MainActor func", 1)
          + declaration(watch, "    func stop()")
          + "}\n}\n")
    sys_layout = "Sources/Lattice/UI/LatticeHub/SystemWidgetLayout.swift"
    summary_consts = "".join(
        line for line in (ROOT / sys_layout).read_text().splitlines(keepends=True)
        if line.startswith("    static let summary")
    )
    write("SystemWidgetSummaryLayout.swift", "import Foundation\n\nenum SystemWidgetLayout {\n"
          + summary_consts
          + declaration(sys_layout, "    static func summaryHeight(")
          + "}\n")
    write("SwitcherAccessibilitySnapshot.swift", "import ApplicationServices\nimport CoreGraphics\nimport Foundation\n"
          + "extension SwitcherAccessibilitySnapshotTests.Reader {\n"
          + "".join(declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift", prefix)
                    .replace("private ", "", 1) for prefix in [
                        "    private struct AccessibilityWindowSnapshot {",
                        "    private struct AccessibilityWindowSnapshotList {",
                        "    private struct AccessibilityWindowAttributes {",
                        "    private enum WindowReading {",
                        "    private static func accessibilityWindows(for pid: pid_t,",
                        "    private static func userFacingReading(",
                        "    private static func frameLooksFullscreen(",
                        "    private static func hasWorkingMinimizeButton(",
                        "    private static func accessibilityWindowAttribute(",
                        "    private static func boolAttribute(",
                        "    private static func appendUnique(", "    private static func contains("])
          + "}\n")
    write("TransientPasteRuntime.swift", "import AppKit\nimport Carbon.HIToolbox\nimport CoreGraphics\n"
          + "extension TransientPasteTests {\n"
          + declaration("Sources/Lattice/Services/TransientPaste.swift", "final class TransientPaste {")
              .replace("NSPasteboard.general", "TransientPasteTests.pasteboard")
          + "}\n")
    write("TextSnippetExpansion.swift", "import AppKit\nimport Carbon.HIToolbox\nimport CoreGraphics\n"
          + "extension TextSnippetExpansionTests {\n"
          + declaration("Sources/Lattice/Services/Snippets/TextSnippetService.swift",
                        "    static func postExpansion(")
          + "}\n")
    general = "Sources/Lattice/UI/Settings/GeneralSettings.swift"
    write("LaunchAtLoginSettings.swift", "import Foundation\n"
          + "extension LaunchAtLoginSettingsTests.View {\n"
          + "".join(declaration(general, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func refreshLaunchAtLogin()",
                                   "    private func setLaunchAtLogin("])
          + "}\n")
    cleaner_view = "Sources/Lattice/UI/Cleaner/CleanerView.swift"
    (OUTPUT / "FeatureHubLayout.swift").unlink(missing_ok=True)
    write("CleanerLayout.swift", "import SwiftUI\nextension CleanerLayoutTests.Results {\n"
          + "".join(declaration(cleaner_view, prefix).replace("    private ", "    @ViewBuilder\n    ", 1)
                    for prefix in ["    private var resultsState:", "    private var resultsGroups:",
                                   "    private func section("])
          + "}\n")
    write("NotchActivityPicker.swift", "import SwiftUI\n"
          + declaration("Sources/Lattice/UI/Notch/NotchView.swift", "struct NotchShape: Shape {")
          + declaration("Sources/Lattice/UI/Notch/NotchView.swift", "struct NotchActivityPicker: View {"))
    write("NotchModuleTitle.swift", "import Foundation\nextension NotchModule {\n"
          + declaration("Sources/Lattice/UI/Notch/NotchView.swift", "    func title(_ language: AppLanguage)",
                        scope="extension NotchModule: PanelOrderItem {")
          + "}\n")
    write("ScrollingCaptureLoop.swift", "import AppKit\nimport CoreGraphics\nimport Vision\n"
          + "extension ScreenshotScrollingCaptureTests {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotScrollingCapture.swift",
                        "enum ScreenshotScrollingCapture {").replace(
                            "    private static func stitch(", "    static func stitch(")
          + "}\n")
    write("ClipboardHistoryImageEditor.swift", "import AppKit\nimport UniformTypeIdentifiers\n"
          + "extension ClipboardHistoryImageEditorTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/Services/Clipboard/ClipboardHistoryService.swift",
                        "    func editImage(")
          + "}\n}\nextension ClipboardHistoryImageEditorTests.ScreenshotService {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotService.swift",
                        "    static func imageCapture(")
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotService.swift",
                        "    static func clipboardImage(")
          + "}\n")
    panel = "Sources/Lattice/App/AppDelegate.swift"
    write("PostUpdateStatusItemRecovery.swift", "import AppKit\nimport Foundation\n"
          + "extension PostUpdateStatusItemRecoveryTests {\nfinal class Host: Fixture {\n"
          + "".join(declaration(panel, prefix).replace("private ", "") for prefix in [
              "    private func recoverStatusItemAfterUpdate(",
              "    private func verifyPostUpdateStatusItem(",
              "    private func iconIsOnScreen("])
          + "}\n}\n")

    brightness = "Sources/Lattice/Services/Display/BrightnessService.swift"
    write("DisplayRestoration.swift", "import CoreGraphics\nimport Foundation\n"
          + "extension DisplayRestorationTests {\nfinal class BrightnessService: Fixture {\n"
          + declaration(brightness, "    enum DisplayControlFailure:")
          + "".join(declaration(brightness, prefix).replace("private ", "", 1) for prefix in [
              "    private static func restorationDisplayFingerprint(",
              "    private static func rememberDisplaySwitchedOff(",
              "    private static func forgetDisplaySwitchedOff(",
              "    private static func configureDisplay(", "    private func restoreDisplay(",
              "    private func canRestoreDisplay(",
              "    private func syncLidObserver(", "    private func restoreDeferredDisplays(",
              "    private func restoreManagedDisplays(", "    func restoreDisplaysLeftOff(",
              "    private func commitDisplayToggle(", "    private func finishDisplayToggle(",
              "    private func restoreManagedDisplayIfHeadless(",
              "    private func performHeadlessDisplayRestoration(",
              "    private func recordDiscoveredTopology(", "    private func discardReplacedDisplay(",
              "    private func displaysWillSleep(", "    private func displaysWokeUp(",
              "    private func reapplyManagedDisplayDisables(", "    private func observeScreenUnlock(",
              "    private func screensChanged("])
          + "}\n}\n")
    write("BrightnessStep.swift", "import CoreGraphics\nimport Foundation\nimport os\n"
          + "extension BrightnessStepTests {\n"
          + "".join(declaration(brightness, prefix).replace("private ", "", 1) for prefix in [
              "    private struct Route", "    private enum DDCProbe"])
          + "final class Service: Fixture {\n"
          + declaration(brightness, "    private func step(").replace("private ", "", 1)
          + declaration(brightness, "    private func commitStep(").replace("private ", "", 1)
          + declaration(brightness, "    private func forcedSoftwarePaths(")
          + declaration(brightness, "    func setSoftwareDimmingPreferred(")
          + declaration(brightness, "    func setExtendedDimmingPreferred(")
          + declaration(brightness, "    private func writeDDCLuminance(").replace("private ", "", 1)
          + declaration(brightness, "    private func writeExtendedBrightness(").replace("private ", "", 1)
          + declaration(brightness, "    private static func writeSystemBrightness(").replace("private ", "", 1)
          + "}\n}\n")
    write("BrightnessKeyRouting.swift", "import AppKit\nimport os\n"
          + "extension BrightnessKeyRoutingTests {\nfinal class Service: Fixture {\n"
          + "".join(declaration(brightness, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func handleKeyEvent(",
                                   "    private func routeFunctionKey("])
          + "}\n}\n")
    write("BrightnessKeyStepReader.swift", "import Foundation\n"
          + "struct BrightnessKeyStepReader { let defaults: UserDefaults\n"
          + declaration("Sources/Lattice/Services/Display/BrightnessKeyStepPreferences.swift", "    var keyStep:")
              .replace("UserDefaults.standard", "defaults")
          + "}\n")
    activator = "Sources/Lattice/Services/Switcher/WindowActivator.swift"
    resolver = "Sources/Lattice/Services/Switcher/AXWindowResolver.swift"
    (OUTPUT / "AXWindowResolver.swift").unlink(missing_ok=True)
    write("AXWindowResolverContract.swift", "import ApplicationServices\nimport CoreGraphics\nimport Foundation\n"
          + "extension AXWindowResolverTests.Resolver {\n"
          + resolver_constants
          + "".join(declaration(resolver, prefix).replace("private static", "static", 1)
                    for prefix in ["    static func windowID(", "    static func element(",
                                   "    private static func actionElement(",
                                   "    private static func resolveRemoteElement(",
                                   "    static func elementsOnHiddenSpace(",
                                   "    static func prepareForRequest(", "    private static func isWindow("])
          + "}\n")
    write("SwitcherActivationBodies.swift", "import AppKit\nimport ApplicationServices\n"
          + declaration(activator, "final class SwitcherActivationWriteGuard {")
              .replace("NSEvent", "SwitcherActivationTests.InputEvent")
          + "extension SwitcherActivationTests.Activator {\n"
          + "".join(declaration(activator, prefix).replace("private static", "static", 1)
                    for prefix in ["    private static func activateApp(",
                                   "    static func activateAppCooperatively(",
                                   "    private static func activateSource(",
                                   "    static func activationMinimizedState(",
                                   "    static func windowMinimizedState(target:"])
          + "}\nextension SwitcherActivationTests.HiddenSpaceActivator {\n"
          + "".join(declaration(activator, prefix).replace("private static", "static", 1)
                    for prefix in ["    static func raiseWindowOnHiddenSpace(",
                                   "    private static func scheduleSourceStaging(",
                                   "    private static func prepareWindowForActivation(",
                                   "    private static func restoreWindowBeforeFocus(",
                                   "    static func focusWindow(",
                                   "    private static func stageSourceBehindTargetIfNeeded("])
          + "}\nextension SwitcherActivationTests.Bridge {\n"
          + "".join(declaration("Sources/Lattice/Services/Switcher/SpaceWindowBridge.swift", prefix)
                    .replace("private static", "static", 1) for prefix in [
                        "    static func frontWindow(", "    static func focusWithoutRaise(",
                        "    private static func makeKeyWithoutRaise("])
          + declaration("Sources/Lattice/Services/Switcher/SpaceWindowBridge.swift",
                        "    private static func postFocusRecord(")
          .replace("private static", "@discardableResult static", 1)
          + "}\n")
    write("SwitcherWindowClose.swift", "import AppKit\nimport ApplicationServices\n"
          + "extension SwitcherWindowCloseTests.Activator {\n"
          + "".join(declaration(activator, prefix)
                    .replace("fileprivate static", "static", 1)
                    .replace("private static", "static", 1)
                    .replace("    static func finishPendingWindowClose(",
                             "    @discardableResult\n    static func finishPendingWindowClose(", 1)
                    for prefix in ["    static func closeWindow(", "    private static func closableElement(",
                                   "    private static func leaveFullscreenToClose(",
                                   "    static func closeWindowIncludingHiddenState(",
                                   "    fileprivate static func finishPendingWindowClose(",
                                   "    fileprivate static func windowExistsForClose("])
          + "}\nextension SwitcherWindowCloseTests {\n"
          + declaration(activator, "fileprivate final class SwitcherPendingWindowClose")
              .replace("fileprivate final class", "final class", 1)
          + "}\n")
    write("NowPlayingOpen.swift", "import AppKit\n"
          + "extension NowPlayingOpenContract.Application {\n"
          + declaration("Sources/Lattice/Services/RadialMenu/RadialNowPlayingService.swift",
                        "    static func open(", scope="enum RadialNowPlayingApplication {")
          + "}\n")
    preview_provider = "Sources/Lattice/Services/Switcher/WindowPreviewProvider.swift"
    write("WindowServerCapture.swift", "import CoreGraphics\nimport CoreImage\nimport Foundation\nimport ScreenCaptureKit\n"
          + "extension WindowServerCaptureContract.Provider {\n"
          + "".join(declaration(preview_provider, prefix) for prefix in [
              "    func refreshPreviews(", "    static func captureViaWindowServer(", "    func cachedPreview(",
              "    private func store(", "    private static func rectifiedStripCapture(",
              "    private static func bitmapCopy(", "    private struct PreviewTarget {",
              "    private static func bestWindowMatch(", "    private static func titlesMatch(",
              "    private static func frameDistance("])
          + "}\n")
    write("ScreenshotAttachedCapture.swift", "import AppKit\nimport ScreenCaptureKit\n"
          + "extension ScreenshotAttachedCaptureTests {\nenum Engine {\n"
          + "static func onScreenWindows() -> [ScreenshotCapturePolicy.CaptureWindow] {\n"
          + "frames.sorted { $0.key > $1.key }.map { .init(id: $0.key, ownerPID: 1, frame: $0.value) }\n}\n"
          + "static func windowBounds(_ id: CGWindowID) -> CGRect? { frames[id] }\n"
          + "static func captureWindow(_ id: CGWindowID, scale: CGFloat, includeAttachedWindows: Bool = true) async -> (image: CGImage, scale: CGFloat)? {\n"
          + "if WindowPreviewProvider.cancelDuringCapture { withUnsafeCurrentTask { $0?.cancel() }; return nil }\n"
          + "return WindowPreviewProvider.images[id].map { ($0, scale) }\n}\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotCaptureEngine.swift",
                        "    static func captureMultipleWindows(")
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotCaptureEngine.swift",
                        "    private static func composeAttached(").replace("private static", "static", 1)
          + "}\n}\n")
    write("ScratchpadExport.swift", "import AppKit\nimport Foundation\n"
          + "extension ScratchpadExportContract {\nfinal class Service: Fixture {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScratchpadService.swift",
                        "    func exportText(")
          + "}\n}\n")
    write("ScratchpadSave.swift", "import Foundation\n"
          + "extension ScratchpadSaveContract {\nfinal class Service: Fixture {\n"
          + "".join(declaration("Sources/Lattice/Services/QuickTools/ScratchpadService.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    func commitEdits(", "    private func flushSave(", "    private func save(",
                        "    func createPad(", "    func showNotes(", "    func deleteNote("])
          + "}\n}\n")
    write("WallpaperPicker.swift", "import AppKit\nimport Foundation\nimport UniformTypeIdentifiers\n"
          + "extension WallpaperPickerContract {\nfinal class Service: Fixture {\n"
          + "".join(declaration("Sources/Lattice/Services/Wallpaper/WallpaperService.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    func addImages(", "    func addFolder(", "    private func present(",
                        "    private func bringForward("])
          + "}\n}\n")
    write("MusicLaunchBlockerLifecycle.swift", "import AppKit\nimport Foundation\n"
          + "extension MusicLaunchBlockerContract {\nfinal class Service: Fixture {\n"
          + "".join(declaration("Sources/Lattice/Services/Audio/MusicLaunchBlocker.swift", prefix)
                    .replace("private ", "", 1) for prefix in [
                        "    func syncWithPreferences(", "    private func start(", "    func stop(",
                        "    private func handleLaunch(", "    private func handleMediaKeyEvent("])
          + "}\n}\n")
    middle_click_lifecycle = "".join(
        declaration("Sources/Lattice/Services/MiddleClick/MiddleClickService.swift", prefix)
        .replace("private ", "", 1) for prefix in [
            "    private func startMultitouch(", "    private func stopMultitouch(",
            "    private func restartMultitouch(", "    private func installHotplugObserver(",
            "    private func removeObservers(", "    private func stop("])
    for function in ["IONotificationPortCreate", "IONotificationPortSetDispatchQueue",
                     "IOServiceAddMatchingNotification", "IOServiceMatching", "IOIteratorNext",
                     "IOObjectRelease", "IONotificationPortDestroy"]:
        middle_click_lifecycle = middle_click_lifecycle.replace(function + "(", "IO." + function + "(")
    write("MiddleClickTrackpad.swift", "import CoreGraphics\nimport Foundation\nimport IOKit\n"
          + "extension MiddleClickTrackpadContract {\nfinal class Service: Fixture {\n"
          + middle_click_lifecycle
          + "}\n}\n")
    def reset_availability(path, scope):
        source = declaration(path, scope)
        matches = re.findall(r"canReset: ([^\n]+),", source)
        if len(matches) != 1:
            raise ValueError(f"Expected one recorder reset condition in {path}")
        return "var offersReset: Bool { " + matches[0] + " }\n"
    write("SettingsResetAvailability.swift", "import Foundation\nextension SettingsResetAvailabilityTests {\n"
          + "final class Layout: State {\n" + reset_availability("Sources/Lattice/UI/Settings/WindowLayoutActionRow.swift", "struct WindowLayoutActionRow:") + "}\n"
          + "final class Central: State {\n" + reset_availability("Sources/Lattice/UI/Settings/CentralWindowLayoutShortcutRow.swift", "struct CentralWindowLayoutShortcutRow:") + "}\n}\n")
    def shortcut_consumer(path, prefix, scope=None):
        return declaration(path, prefix, scope=scope).replace("private func", "func", 1) \
            .replace("UserDefaults.standard", "defaults") \
            .replace("$0.isAvailable", "$0.isAvailable(in: defaults)") \
            .replace("role.savedShortcut", "GlobalShortcut.saved(for: role.storageKey, fallback: role.defaultShortcut, in: defaults)")
    launcher_footer = declaration("Sources/Lattice/UI/LatticeHub/LatticeHubChrome.swift", "    var footer:")
    launcher_footer = launcher_footer.replace("Text(GlobalShortcutRole.quickLauncher.savedShortcut.displayString)",
                                             "Text(GlobalShortcutRole.quickLauncher.savedShortcut.displayString).background(Marker())")
    launcher_footer = launcher_footer.replace("GlobalShortcutRole.quickLauncher.savedShortcut",
        "GlobalShortcut.saved(for: GlobalShortcutRole.quickLauncher.storageKey, fallback: GlobalShortcutRole.quickLauncher.defaultShortcut, in: defaults)")
    write("SettingsShortcutConsumers.swift", "import AppKit\nimport SwiftUI\nextension SettingsShortcutConsumerTests {\n"
          + "final class Catalog: State {\n" + shortcut_consumer("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift", "        func roleShortcut(") + "}\n"
          + "final class GroupStatus: State {\n" + shortcut_consumer("Sources/Lattice/UI/Settings/ShortcutsSettings.swift", "    private func featureHasActiveShortcut(") + "}\n"
          + "final class Inventory: State {\n" + declaration("Sources/Lattice/UI/Settings/ShortcutSettingsInventory.swift", "    var availableRoles:")
              .replace("feature.isAvailable", "feature.isAvailable(in: defaults)")
              .replace("$0.isAvailable", "$0.isAvailable(in: defaults)")
              .replace("BrightnessService.keyboardLightIsSupported", "true") + "}\n"
          + "struct Launcher: View {\nlet defaults: UserDefaults\nvar body: some View { footer }\n" + launcher_footer + "}\n}\n")

    write("RadialMenuProfileDeletion.swift", "import Foundation\n"
          + "extension RadialMenuProfileDeletionContract {\nfinal class Settings: Fixture {\n"
          + declaration("Sources/Lattice/UI/Settings/RadialMenuSettings.swift",
                        "    private func deleteProfile(").replace("private ", "", 1)
          + "}\n}\n")
    write("RadialFilePicker.swift", "import Foundation\n"
          + "extension RadialFilePickerTests {\nstruct Editor {\n"
          + "let state: ItemState\nvar item: RadialMenuItem {\n"
          + "get { state.item }\nnonmutating set { state.item = newValue }\n}\n"
          + "".join(declaration("Sources/Lattice/UI/Settings/RadialItemEditor.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    func choose(applications:", "    func applyChosen("])
          + "}\n}\n")
    fan_control = "Sources/Lattice/Services/FanControl/FanControlService.swift"
    write("FanControlResume.swift", "import Foundation\n"
          + "extension FanControlResumeContract {\n"
          + declaration("Sources/Lattice/Services/FanControl/FanControlXPC.swift", "enum FanControlIPC {")
          + "final class Service: Fixture {\n"
          + declaration(fan_control, "    func applyConfiguration(_ configuration:")
          .replace("applyConfiguration(configuration, resuming:", "sendConfiguration(configuration, resuming:", 1)
          + declaration(fan_control, "    private func applyConfiguration(_ configuration:")
          .replace("private func applyConfiguration", "func sendConfiguration", 1)
          + "".join(declaration(fan_control, prefix, closing="}()").replace("@Published ", "", 1)
                    for prefix in ["    @Published private(set) var awaitingSystemControl:",
                                   "    @Published private(set) var interruption:"])
          + "".join(declaration(fan_control, prefix)
                    .replace("@objc private func", "func", 1)
                    .replace("private static var", "static var", 1)
                    .replace("private var", "var", 1)
                    .replace("private func", "func", 1) for prefix in [
                        "    static func recoverIfNeeded(", "    func syncWithPreferences(",
                        "    func refresh()", "    func panelDidAppear()", "    func panelDidDisappear()",
                        "    private func replaceRegistrationIfNeeded(",
                        "    private func replaceReservedRegistration(",
                        "    func returnToSystem(", "    func forgetResume(", "    private func dismissStop(",
                        "    func resumePreferenceDidChange(",
                        "    private static var resumableConfiguration:", "    private func resume(",
                        "    private static var helperAwaitsRegistration:",
                        "    private func rememberForResume(", "    private func stopIdleWorkIfPossible(",
                        "    @objc private func workspaceDidWake(", "    @objc private func workspaceWillSleep(",
                        "    private func beginResume(", "    private func cancelResumeRetry(",
                        "    private func resumeDidFail(", "    private func scheduleResumeRetry(",
                        "    private func retryResume(", "    private func applyStatus(", "    private func apply(_ response:",
                        "    private var interruptedStop:", "    private var hadActiveControl:",
                        "    private func restoreAutomatic(supersedingCurrentRequest:",
                        "    private func disconnectForRecovery(",
                        "    static func restoreBeforeTerminationIfNeeded()", "    private func restoreBeforeTermination()",
                        "    private func restoreOwnedBeforeExit()",
                        "    private func restoreThenUnregister()", "    private func checkUnregisterStatus(",
                        "    private func prepareForUnregister(",
                        "    private func finishUnregisterCheck(",
                        "    private func cancelUnregisterCheck(", "    private func releaseUnregisterConnection(",
                        "    private func finishSystemHandoff()", "    private func startTimerIfNeeded()",
                        "    private func recordInterruption(", "    private func observeFailedHandoff(",
                        "    private func poll(", "    private func heartbeat(",
                        "    private func requestStatus(", "    private func connectionLost(",
                        "    private func beginRequest(", "    private func finishRequest("])
          + "}\n}\n")
    visualizer_entry = declaration("Sources/Lattice/Services/Notch/NotchService.swift", "    func syncWithPreferences()")
    visualizer_entry = visualizer_entry.split("        preferenceSyncWork?.cancel()", 1)[0]
    visualizer_entry = visualizer_entry.replace("func syncWithPreferences()", "func synchronizeEntry()")
    write("NotchVisualizerEntry.swift", "import Foundation\nextension NotchVisualizerEntryContract {\nfinal class Service {\n"
          + visualizer_entry + "}\n}\n}\n#sourceLocation()\n")
    write("FanControlRecovery.swift", "import Foundation\n"
          + "extension FanControlRecoveryContract {\ntypealias FanControlIPC = FanControlResumeContract.FanControlIPC\n"
          + "final class Controller: Fixture {\n"
          + declaration("Sources/FanControlHelper/main.swift", "    func connectionClosed(")
          + declaration("Sources/FanControlHelper/main.swift", "    func shutdown(")
          + declaration("Sources/FanControlHelper/main.swift", "    func status(reply:")
          + declaration("Sources/FanControlHelper/main.swift", "    func prepareForUnregister(session")
          + declaration("Sources/FanControlHelper/main.swift", "    func startLegacySession(")
          + declaration("Sources/FanControlHelper/main.swift", "    func heartbeat(session")
          + declaration("Sources/FanControlHelper/main.swift", "    func restore(session")
          + declaration("Sources/FanControlHelper/main.swift", "    private func applyConfiguration(session")
              .replace("private func", "func", 1)
              .replace("let control = FanControlHardware()", "let control = hardware", 1)
          + "".join(declaration("Sources/FanControlHelper/main.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    private func updateActiveConfiguration(", "    private func finishFailedStart(",
                        "    private func requestedLevel(", "    private func performRestore(",
                        "    private func watchdogStopReason()",
                        "    private func watchdogTick()", "    private func stopWatchdogIfIdle()",
                        "    private func statusResponse()", "    private func currentSnapshot()"])
          + "}\n}\n")
    fan_hardware = "Sources/Lattice/Services/FanControl/FanControlHardware.swift"
    write("FanControlHardwareContract.swift", "import Foundation\nextension FanControlHardwareContract {\n"
          + declaration(fan_hardware, "enum FanControlHardwareError:")
          + declaration(fan_hardware, "final class FanControlHardware {")
          + "}\n")
    write("NotchAudioLevelLifecycle.swift", "import Combine\nimport Foundation\n"
          + "extension NotchAudioLevelLifecycleContract {\n"
          + declaration("Sources/Lattice/Services/Notch/NotchAudioLevelService.swift",
                        "final class NotchAudioLevelService:")
          + "}\n")
    clipboard = "Sources/Lattice/Services/Clipboard/ClipboardHistoryService.swift"
    clipboard_lines = (ROOT / clipboard).read_text().splitlines(keepends=True)
    pending_restore = [line for line in clipboard_lines if line.startswith("    private var pendingRestore:")]
    if len(pending_restore) != 1:
        raise ValueError("Expected one pending clipboard restore declaration")
    capture_limits = [line for line in clipboard_lines if line.startswith((
        "    private static let maxCopiedFiles =", "    private static let maxImageBytes =",
        "    private static let maxRawImageBytes ="))]
    if len(capture_limits) != 3:
        raise ValueError("Expected three clipboard capture limits")
    write("ClipboardCaptureRestore.swift", "import AppKit\nimport Foundation\nimport Combine\n"
          + "extension ClipboardCaptureRestoreTests {\nfinal class Service: Fixture {\n"
          + pending_restore[0].replace("private ", "", 1)
          + "".join(capture_limits)
          + "".join(declaration(clipboard, prefix).replace("from pasteboard: NSPasteboard)",
                                                           "from pasteboard: AppKit.NSPasteboard)")
                    for prefix in ["    private static func copiedFilePaths(", "    private static func copiedPNGImage(",
                                   "    private static func webURLString(", "    private static func isWebURL("])
          + declaration(clipboard, "    @Published private(set) var entries:")
          + "".join(declaration(clipboard, prefix).replace("private ", "", 1) for prefix in [
              "    private enum CapturedContent", "    private func captureIfChanged(",
              "    private static func readPasteboard(", "    private func matchingEntry(",
              "    private func stop()", "    private func promote(", "    private func touch(",
              "    private var firstRecentIndex:", "    private func normalizeEntryOrder(",
              "    private func insertPromoted("])
          + "func setEntries(_ values: [ClipboardHistoryEntry]) { entries = values }\n"
          + "}\n}\n")
    write("ClipboardCommandBarUpdates.swift", "import Combine\nimport Foundation\nextension ClipboardPreviewContract {\n"
          + "final class CommandSearch: CommandSearchFixture {\n"
          + "".join(declaration("Sources/Lattice/Services/CommandBar/CommandBarService.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    private func observeClipboardSearch(", "    private func refreshClipboardSearch(",
                        "    private func stopClipboardSearch("])
          + "}\n}\n")
    write("ClipboardPreview.swift", "import Foundation\nimport Combine\n"
          + "extension ClipboardPreviewContract {\nfinal class Service: Fixture {\n"
          + declaration(clipboard, "    @Published private(set) var entries:")
          + declaration(clipboard, "    func updateText(")
          + "".join(declaration(clipboard, prefix).replace("private ", "", 1) for prefix in [
              "    func togglePin(", "    func clearRecent(", "    var recentEntries:", "    var recentEntriesSnapshot:",
              "    func copy(_ entry:", "    func copy(_ selectedEntries:", "    private func touch(",
              "    private var firstRecentIndex:", "    private func normalizeEntryOrder(",
              "    func cancelSearch(", "    func filteredEntries(", "    var filteredQuickEntries:", "    var selectedQuickEntry:",
              "    private func scheduleDeferredSearch(",
              "    func moveQuickSelection(", "    func removeSelectedQuickEntries(",
              "    private var quickBatchEntries:", "    private func quickEntriesForPrimaryAction(",
              "    private func selectedQuickIndex(", "    private func promote(",
              "    private func insertPromoted("])
          + "func setEntries(_ values: [ClipboardHistoryEntry]) { entries = values }\n"
          + "}\n}\n")
    write("CommandBarInputSource.swift", "import Foundation\n"
          + "extension CommandBarInputSourceContract {\nfinal class Service: Fixture {\n"
          + "".join(declaration("Sources/Lattice/Services/CommandBar/CommandBarService.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    private func adoptASCIIInputSource(",
                        "    private func restoreSuspendedInputSource(",
                        "    func restoreBorrowedInputSource(",
                        "    var hasBorrowedInputSource:"])
          + "}\n}\n")
    write("NotchInputSource.swift", "import Foundation\n"
          + "extension CommandBarInputSourceContract {\nfinal class Island {\n"
          + "static var shared = Island()\ntypealias InputSourceSelection = Sources\n"
          + "var inputSourceID: String?\nvar ownInputSourceID: String?\n"
          + "var presented: [NotchNotice] = []\n"
          + "func show(_ notice: NotchNotice) { presented.append(notice) }\n"
          + "".join(declaration("Sources/Lattice/Services/Notch/NotchService.swift", prefix)
                    .replace("    private ", "    ", 1) for prefix in [
                        "    func noteOwnInputSourceSwitch(", "    private func inputSourceChanged("])
          + "}\n}\n")
    write("CommandBarKillProcessOrder.swift", "import Foundation\n"
          + "extension CommandBarKillProcessOrderContract {\nfinal class Service: Fixture {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarService.swift",
                        "    private func loadKillProcessEntries(").replace("private func", "func", 1)
          + "}\n}\nextension CommandBarKillProcessOrderContract.Processes {\n"
          + declaration("Sources/Lattice/Services/KillProcess/KillProcessService.swift",
                        "    var sortedEntries:")
          + "}\n")
    write("CommandBarTermination.swift", "import AppKit\nimport Foundation\n"
          + "extension CommandBarTerminationContract {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/App/AppDelegate.swift", "    func applicationShouldTerminate(")
          + "}\n}\n")
    write("URLCleanerPoll.swift", "import Foundation\n"
          + "extension RepositoryFeatureTests.URLCleanerPollHost {\n"
          + declaration("Sources/Lattice/Services/URLCleanerService.swift",
                        "    private static func pollPasteboard(").replace("private static", "static", 1)
          + declaration("Sources/Lattice/Services/URLCleanerService.swift", "    static func carriedMarkers(")
          + "}\n")
    write("ProcessName.swift", "import Foundation\n"
          + "extension ProcessNameContract {\nfinal class Lookup: Fixture {\n"
          + declaration("Sources/Lattice/Services/ResponsibleProcess.swift", "    static func displayName(")
          + "}\n}\n")
    disk_sampler = "Sources/Lattice/Services/Metrics/DiskSampler.swift"
    disk_alerts = "Sources/Lattice/Services/SystemMonitor/MonitorAlertService.swift"
    evaluate_disk = declaration(disk_alerts, "    private func evaluateDisk(").replace("private func", "func", 1)
    if evaluate_disk.count("now: Date()") != 2:
        raise ValueError("Expected clocks for disk evaluation and notification completion")
    write("DiskCapacity.swift", "import Foundation\nextension DiskCapacityTests {\n"
          + "final class Sampler: Fixture {\n"
          + "".join(declaration(disk_sampler, prefix).replace("    private ", "    ", 1)
                    for prefix in ["    private struct DiskMetadata {", "    private struct MountedVolume {",
                                   "    func sample(", "    private static func bestCounter(",
                                   "    private func metadata(", "    private func sortVolumes(",
                                   "    private static func mountedVolumes(", "    private static func importantFree(",
                                   "    private static func positiveUInt(_ value: Int?)",
                                   "    private static func positiveUInt(_ value: Int64?)"])
          + "}\n}\n"
          + declaration(disk_alerts, "struct DiskAlertGate")
          + "extension DiskCapacityTests.Delivery {\n"
          + evaluate_disk.replace("now: Date()", "now: Self.now") + "}\n")
    write("SystemMonitorCPU.swift", "import Darwin\nimport Foundation\n"
          + "extension SystemMonitorCPUTests {\nfinal class Monitor: Fixture {\n"
          + declaration("Sources/Lattice/Services/SystemMonitor/SystemMonitor.swift",
                        "    private func readCPUUsage(").replace("private func", "func", 1)
          + "}\n}\n")
    monitor = "Sources/Lattice/Services/SystemMonitor/SystemMonitor.swift"
    write("SystemMonitorPlan.swift", "import Foundation\n"
          + "extension SystemMonitorPlanTests {\n"
          + declaration(monitor, "struct SystemMonitorPanelNeeds")
          + "final class Monitor: Fixture {\n"
          + declaration(monitor, "    private struct SamplingPlan").replace("private struct", "struct", 1)
          + declaration(monitor, "    private func currentPlan(").replace("private func", "func", 1)
          + "}\n"
          # What the panel and its details ask the monitor for, as shipped.
          + "enum MetricDetailKind {\n"
          + "\n".join(line for line in declaration("Sources/Lattice/UI/MenuPanel/MetricDetailView.swift",
                                                   "enum MetricDetailKind:").splitlines()
                      if line.startswith("    case "))
          + "\n" + declaration("Sources/Lattice/UI/MenuPanel/MetricDetailView.swift", "    var monitorNeeds:",
                               scope="enum MetricDetailKind:")
          + "}\nfinal class Panel: PanelFixture {\nvar monitorNeeds: SystemMonitorPanelNeeds { if let selectedMetric { return selectedMetric.monitorNeeds }; switch activeSection { case .system: return SystemMonitorPanelNeeds(system: true); case .network: return SystemMonitorPanelNeeds(network: true); case .disk: return SystemMonitorPanelNeeds(disk: true); case .power: return SystemMonitorPanelNeeds(power: true, powerCard: true); default: return .none } }\n}\n}\n")
    uninstall = "Sources/Lattice/Services/Uninstall/AppUninstaller.swift"
    bar = "Sources/Lattice/Services/CommandBar/CommandBarService.swift"
    for host, path in [("Panel", "Sources/Lattice/UI/MenuPanel/PanelURLCleanerView.swift")]:
        write(f"URLCleanerManual{host}.swift", "import Foundation\n"
              + f"extension RepositoryFeatureTests.URLCleanerManual{host} {{\n"
              + "".join(declaration(path, prefix).replace("private ", "", 1)
                        for prefix in ["    private var result:", "    private func copy("])
              + "}\n")
    write("QuickPaste.swift", "import Foundation\n"
          + "extension ClipboardFeatureTests.QuickPasteHost {\n"
          + declaration("Sources/Lattice/Services/Clipboard/ClipboardHistoryService.swift",
                        "    private func pasteIntoPreviousApp(").replace("private func", "func", 1)
          + "}\n")
    write("ClipboardPanelPlacement.swift", "import AppKit\n"
          + "extension ClipboardFeatureTests.PanelPlacementHost {\n"
          + "".join(declaration(clipboard, prefix).replace("private func", "func", 1) for prefix in [
              "    private func observePanelGeometry(", "    private func savePanelPosition(",
              "    private func refreshQuickLayout(", "    private func panelMinimumContentSize(",
              "    private func preferredPanelSize(", "    private func savePanelSize(",
              "    private func position(", "    private func resize("])
          + "}\nextension ClipboardFeatureTests {\n"
          + declaration(clipboard, "private final class ClipboardPanelSizeLimit").replace(
              "private final class", "final class", 1)
          + "}\n")
    paste_plain = "Sources/Lattice/Services/QuickTools/PastePlainService.swift"
    write("PastePlain.swift", "import AppKit\nimport UniformTypeIdentifiers\n"
          + "extension PastePlainTests {\nfinal class Service: Fixture {\n"
          + "".join(declaration(paste_plain, prefix).replace("private func", "func", 1)
                    for prefix in ["    func performPastePlain()", "    private func pastePlain(",
                                   "    static func plainText("])
          + "}\n}\nextension PastePlainTests.OriginalPasteHost {\n"
          + declaration("Sources/Lattice/Services/TransientPaste.swift", "    func pasteCurrentContents(")
          + "}\n")
    write("ClipboardSource.swift", "import Foundation\n"
          + "extension ClipboardFeatureTests.SourceHost {\n"
          + declaration("Sources/Lattice/Services/Clipboard/ClipboardIgnoredApps.swift",
                        "    func sourceSinceLastCheck(")
          + "}\n")
    disk_image = "Sources/Lattice/Services/DiskImageInstaller/DiskImageInstallerService.swift"
    write("DiskImageHomebrew.swift", "import Foundation\nimport Darwin\nextension DiskImageHomebrewTests {\n"
          + "".join(declaration(disk_image, prefix).replace("private struct", "struct", 1)
                    for prefix in ["    private struct FileIdentity:", "    private struct Candidate {",
                                   "    private struct CommandResult {"])
          + "final class Service: Fixture {\n"
          + "".join(declaration(disk_image, prefix).replace("private ", "", 1)
                    for prefix in ["    private func candidate(",
                                   "    private static func isHomebrewImage(",
                                   "    private static func fileIdentity(", "    private static func validBundle("])
          + "}\n}\n")
    cleaner = "Sources/Lattice/Services/URLCleanerService.swift"
    write("URLCleanerRewrite.swift", "import AppKit\n"
          + "extension ClipboardFeatureTests.URLCleanerHost {\n"
          + "".join(declaration(cleaner, prefix).replace("private static", "static", 1) for prefix in [
              "    private static func pollPasteboard(", "    private static func writeToPasteboard(",
              "    static func carriedMarkers("])
          + "}\n")
    write("CommandBarFeatureNames.swift", "import Foundation\nextension AppFeature {\n"
          + declaration("Sources/Lattice/UI/FeaturePresentation.swift", "    func hubTitle(")
          + "}\n")
    write("CommandBarCatalogBuild.swift", "import Foundation\n"
          + "extension CommandBarFeatureTests.CatalogBuildHost {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    static func build(")
          + "}\n")
    catalog_source = "Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift"
    write("CommandBarMicrophone.swift", "import Foundation\nimport Combine\n"
          + "extension CommandBarMicMuteTests.CommandBarCatalog {\n"
          + "static func build(automationDenied: Bool) -> [CommandBarEntry] {\n"
          + "let s = Strings.enUS\nvar entries: [CommandBarEntry] = []\n"
          + declaration(catalog_source, "        if AppFeature.micMute.isAvailable {")
          + "return entries\n}\n}\nextension CommandBarMicMuteTests.Bar {\n"
          + "".join(declaration(bar, prefix).replace("private ", "", 1) for prefix in [
              "    private func rebuildCatalog(", "    private func scheduleAnswerRefresh(",
              "    private func browseGroup("])
          + declaration("Sources/Lattice/UI/CommandBar/CommandBarView.swift", "    private func accessibilityLabel(")
              .replace("private ", "", 1)
          + "}\n")
    write("CommandBarCatalogSearch.swift", "import AppKit\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "struct CommandBarEntry:")
          + "enum CommandBarCatalogSearch {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    static func includingEnglishNames(")
          + "}\n")
    write("CommandBarCopyAnswer.swift", "import AppKit\n"
          + "extension CommandBarFeatureTests.CopyAnswerHost {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    static func answerEntry(")
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    private static func copyAnswer(").replace("private static", "static", 1)
          + "}\nextension CommandBarFeatureTests.CopyAnswerHost.Completion {\n"
          + declaration(bar, "    func completeSelection(")
          + "}\n")
    write("CommandBarRunScript.swift", "import Foundation\n"
          + "extension CommandBarFeatureTests.ScriptRunHost {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    private static func runScript(").replace("private static", "static", 1)
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarScriptRunner.swift",
                        "final class CommandBarScriptRunner {")
          + "}\n")
    write("CommandBarSelection.swift", "import Foundation\nextension CommandBarSelectionTests {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarSupport.swift", "enum CommandBarText {")
          + "final class Catalog: Fixture {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    static func selectionEntries(")
          + "}\n}\n")
    write("CommandBarBrightness.swift", "import AppKit\n"
          + "extension CommandBarFeatureTests.BrightnessHost {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    private static func applyBrightness(").replace("private static", "static", 1)
          + "}\n")
    write("PointerScreen.swift", "import AppKit\n"
          + "extension PointerScreenContract.Screen {\n"
          + declaration("Sources/Lattice/Core/AppKitExtensions.swift", "    static var withMouse:")
          + "}\n")
    write("CommandBarEmojiBodies.swift", "import Foundation\n"
          + "extension CommandBarEmojiContract.Catalog {\n"
          + declaration("Sources/Lattice/Services/CommandBar/CommandBarCatalog.swift",
                        "    static func emojiEntries(")
          + "}\nextension CommandBarEmojiContract.Service {\n"
          + "".join(declaration(bar, prefix).replace("private func", "func", 1)
                    for prefix in ["    struct RowAction:", "    private func skinToneActions(",
                                   "    private func recordUsage(", "    private func finish("])
          + "}\n")
    write("MixedStateCheckbox.swift", "import AppKit\nimport SwiftUI\n"
          + declaration("Sources/Lattice/UI/SharedUI.swift", "struct MixedStateCheckbox:"))
    write("UninstallerFlow.swift", "import AppKit\nimport Carbon.HIToolbox\nimport Combine\n"
          + "extension UninstallerFlowTests {\n"
          + declaration(uninstall, "    enum Phase:")
          + declaration(uninstall, "    enum Category:")
          + declaration(bar, "    enum Mode:")
          + "final class Uninstaller: UninstallerState {\nstatic let shared = Uninstaller()\n"
          + "".join(line + "\n" for line in (ROOT / uninstall).read_text().splitlines()
                    if line.startswith(("    var selectedSize:", "    var totalSize:")))
          + "".join(declaration(uninstall, prefix).replace("AppFeature.uninstaller.isAvailable", "featureAvailable") for prefix in [
              "    var selectedHomebrewPackage:", "    var isRemovingWithHomebrew:",
              "    var isRemoving: Bool", "    var canRemoveSelected: Bool", "    func select(appURL:",
              "    func retryHomebrewCheck()",
              "    func reset()", "    func setInclude(", "    func setAllIncluded(",
              "    var bulkSelection:", "    struct HomebrewRemovalConfirmation",
              "    var homebrewRemovalConfirmation:", "    func removeSelectedWithHomebrew("])
          + "}\nfinal class Service: ServiceState {\n"
          + "".join(declaration(bar, prefix).replace("private func", "func", 1) for prefix in [
              "    @Published var query", "    private func stopClipboardSearch(", "    private func beginUninstallReview(",
              "    private func handleUninstallKey(", "    func stepBack()",
              "    private func confirmUninstallReview(",
              "    private func finishUninstallReview()"])
          + "}\n}\nextension UninstallerFlowTests.Finder {\n"
          + declaration("Sources/Lattice/Services/Finder/FinderBridge.swift", "    static func selectionURLs(")
          + "}\n")
    homebrew = "Sources/Lattice/Services/Homebrew/HomebrewManager.swift"
    write("HomebrewOwnership.swift", "import Foundation\n"
          + "extension HomebrewOwnershipTests.Manager {\n"
          + declaration(homebrew, "    func packageManagingApplication(")
              .replace("{ $0.isAvailable }", "{ _ in true }")
          + declaration(homebrew, "    private func finishOwnershipLoad(")
          + "}\n")
    write("UninstallerCommandBarCleanup.swift", "import Foundation\n"
          + "extension UninstallerCommandBarCleanupTests {\n"
          + declaration(uninstall, "    enum Phase:")
          + "final class Uninstaller: UninstallerState {\n"
          + "".join(declaration(uninstall, prefix).replace("private func", "func", 1)
                    .replace("private static func", "static func", 1) for prefix in [
                        "    var selectedHomebrewPackage:", "    var isRemovingWithHomebrew:",
                        "    var isRemoving: Bool",
                        "    func setInclude(", "    private func finishRemovalAfterHomebrew(",
                        "    private static func removeCommandBarState("])
          + "}\nfinal class Service: ServiceState {\nstatic let shared = Service()\n"
          + "".join(declaration(bar, prefix).replace("private var", "var", 1)
                    .replace("private func", "func", 1) for prefix in [
                        "    var rowShortcuts:", "    private var storedAliases:",
                        "    private var storedPins:", "    private var storedHiddenKeys:",
                        "    private func syncRowHotkeys(", "    private var needsPreparedPanel:",
                        "    func hasStoredApplicationState(",
                        "    func removeApplicationState("])
          + "}\n}\n")
    dock = "Sources/Lattice/Services/DockPreview/DockPreviewService.swift"
    write("DockPreviewScroll.swift", "import AppKit\nimport SwiftUI\n"
          + "extension DockPreviewScrollTests {\n"
          + declaration("Sources/Lattice/UI/Switcher/DockPreviewPanelView.swift",
                        "private struct DockPreviewPanelContent:").replace("private struct", "struct", 1)
          + "}\n")
    write("DockPreviewPosition.swift", "import CoreGraphics\nimport Foundation\n"
          + "extension DockPreviewPositionTests.Service {\n"
          + "".join(declaration(dock, prefix, scope="final class DockPreviewService:")
                    .replace("private func", "func", 1)
                    for prefix in ["    private func handleMouseMoved(",
                                   "    private func currentZone(",
                                   "    private func showPanel(",
                                   "    private func resizePanelForCurrentWindows()",
                                   "    private func clampedPanelFrame("])
          + "}\n")
    write("DockPreviewFrameRetry.swift", "import Foundation\nextension DockPreviewFrameRestorationTests {\n"
          + declaration("Sources/Lattice/Services/DockPreview/DockPreviewFrameRestoration.swift",
                        "    private static func restore(").replace("private static func", "static func", 1)
          + "}\n")
    write("DockPreviewScope.swift", "import Foundation\nextension DockPreviewScopeTests.Service {\n"
          + "".join(declaration(dock, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func syncSpaceObservation()",
                                   "    private func stopSpaceObservation()"])
          + "}\nextension DockPreviewScopeTests.WindowEnumerator {\n"
          + declaration("Sources/Lattice/Services/Switcher/WindowEnumerator.swift",
                        "    static func dockPreviewMayActivate(")
          + "}\n")
    write("DockAutohideInput.swift", "import CoreGraphics\nimport Foundation\nextension DockAutohideHoldTests.Service {\n"
          + "".join(declaration(dock, prefix, scope="final class DockPreviewService:")
                    .replace("private func", "func", 1)
                    for prefix in ["    private func beginDockAutohideHold()",
                                   "    private func releaseDockAutohideHold()",
                                   "    private func handleDockHoldInput(type:",
                                   "    private func handle(type:",
                                   "    func commit("])
          + "}\n")
    # The raw wheel tap runs as shipped: linear scrolling's cap, carry and
    # write-back, then the direction change. Only the services it asks and
    # the defaults it reads are fixtures.
    wheel_tap = declaration("Sources/Lattice/Services/ScrollInverter.swift", "    private func handle(type:",
                            scope="final class ScrollInverter:")
    if wheel_tap.count("AppFeature.linearScroll.isAvailable") != 1:
        raise ValueError("Expected one linear scrolling availability read in ScrollInverter.handle")
    wheel = "Sources/Lattice/Services/ScrollInverter.swift"
    wheel_lifecycle = declaration(wheel, "    func syncWithPreferences()").replace(
        "ScrollDirectionPreferences()", "ScrollDirectionPreferences(defaults: UserDefaults.standard)")
    for setting in ["linearScrollWanted", "scrollSpeedWanted"]:
        wheel_lifecycle += declaration(wheel, f"    private static var {setting}:").replace(
            ".isAvailable\n", ".isAvailable(in: UserDefaults.standard)\n")
    write("LinearScrollTap.swift", "import CoreGraphics\nimport Foundation\nextension LinearScrollTapTests.Inverter {\n"
          + wheel_lifecycle + wheel_tap.replace("private func", "func", 1)
                     .replace("AppFeature.linearScroll.isAvailable", "AppFeature.linearScroll.isAvailable(in: defaults)")
          + declaration("Sources/Lattice/Services/ScrollInverter.swift", "    static func directionApplied(to event:",
                        scope="final class ScrollInverter:")
          + "}\nextension LinearScrollTapTests.SideWheel {\n"
          + declaration("Sources/Lattice/Services/MouseButtons/MouseButtonShortcutService.swift",
                        "    private func sideWheelInput(for event:").replace("private func", "func", 1)
          + "}\n")
    smooth = "Sources/Lattice/Services/SmoothScrollService.swift"
    smooth_handler = declaration(smooth, "    private func handle(type:").replace("private func", "func", 1)
    smooth_handler = smooth_handler.replace("AppFeature.smoothScroll.isAvailable", "AppFeature.smoothScroll.isAvailable(in: UserDefaults.standard)")
    smooth_handler = smooth_handler.replace("AppFeature.linearScroll.isAvailable", "AppFeature.linearScroll.isAvailable(in: defaults)")
    smooth_post = declaration(smooth, "    private func post(vertical:").replace("private func", "func", 1)
    if smooth_post.count("event.postToPid(target.processID)") != 1:
        raise ValueError("Expected one targeted smooth-scroll post")
    write("SmoothScrollRouting.swift", "import AppKit\nimport ApplicationServices\nimport CoreGraphics\n"
          + "extension SmoothScrollRoutingTests.Service {\n"
          + smooth_handler
          + declaration(smooth, "    private func stopGlide()").replace("private func", "func", 1)
          + declaration(smooth, "    private func emitFrame(at timestamp:").replace("private func", "func", 1)
          + declaration(smooth, "    private static func pixelField(").replace("private static", "static", 1)
          + smooth_post.replace("event.postToPid(target.processID)", "SmoothScrollRoutingTests.record(event, to: target.processID)")
          + "}\n")
    write("KeyboardDebounceTap.swift", "import ApplicationServices\nimport CoreGraphics\nimport Foundation\n"
          + "extension KeyboardDebounceTapTests.Service {\n"
          + declaration("Sources/Lattice/Services/KeyboardDebounce/KeyboardDebounceService.swift",
                        "    private func handle(type:").replace("private func", "func", 1)
          + "}\n")
    write("KeyboardPermissionLifecycle.swift", "import Foundation\nextension KeyboardPermissionLifecycleTests {\nfinal class Service: State {\n"
          + availability_declaration("Sources/Lattice/Services/KeyboardDebounce/KeyboardDebounceService.swift",
                                     "    func syncWithPreferences()")
              .replace("UserDefaults.standard", "ReviewDefaults.current!")
              .replace("AXIsProcessTrusted()", "accessibilityGranted")
              .replace("AppFeature.keyboardDebounce.isAvailable", "AppFeature.keyboardDebounce.isAvailable(in: ReviewDefaults.current!)")
          + "}\n}\n")
    # Entire input/mute services retain their production control flow. Only
    write("KeyboardPermissionLifecycle.swift", "import Foundation\nextension KeyboardPermissionLifecycleTests {\nfinal class Service: State {\n"
          + availability_declaration("Sources/Lattice/Services/KeyboardDebounce/KeyboardDebounceService.swift",
                                     "    func syncWithPreferences()")
              .replace("UserDefaults.standard", "ReviewDefaults.current!")
              .replace("AXIsProcessTrusted()", "accessibilityGranted")
              .replace("AppFeature.keyboardDebounce.isAvailable", "AppFeature.keyboardDebounce.isAvailable(in: ReviewDefaults.current!)")
          + "}\n}\n")
    # Entire input/mute services retain their production control flow. Only
    # visibility, scheduling, defaults and HAL transport are replaced by fixtures.
    input_source = "Sources/Lattice/Services/Audio/AudioInputDeviceManager.swift"
    mute_source = "Sources/Lattice/Services/QuickTools/MicMuteService.swift"
    input_bodies = (declaration(input_source, "struct MixerInputDevice:")
                    + declaration(input_source, "final class AudioInputDeviceManager:")
                    + declaration(mute_source, "final class MicMuteService:"))
    input_bodies = (input_bodies.replace("fileprivate ", "")
                   .replace("private(set) ", "").replace("private ", "")
                   .replace("static let shared =", "static var shared ="))
    for operation in ("HasProperty", "IsPropertySettable", "GetPropertyDataSize",
                      "GetPropertyData", "SetPropertyData", "AddPropertyListener",
                      "RemovePropertyListener"):
        input_bodies = input_bodies.replace("AudioObject" + operation + "(", "HAL." + operation + "(")
    write("MixerInputVolume.swift", "import Foundation\nimport Combine\nimport CoreAudio\nimport AudioToolbox\n"
          + "extension MixerInputVolumeContract {\n" + input_bodies + "}\n")
    mixer = "Sources/Lattice/Services/Audio/AppVolumeMixer.swift"
    tap_scope = "private final class TapGainEngine:"
    tap_init = declaration(mixer, "    init?(objects:", scope=tap_scope)
    callback_start = "guard AudioDeviceCreateIOProcIDWithBlock(&ioProc, aggregateID, nil, { now, input, _, output, _ in\n"
    _, callback_found, callback_tail = tap_init.partition(callback_start)
    callback, callback_end, _ = callback_tail.partition("        }) == noErr else {")
    if not callback_found or not callback_end:
        raise ValueError("Expected the device mixer's audio callback")
    write("MixerRenderContinuity.swift", "import CoreAudio\nimport Foundation\n"
          + "extension MixerRenderContinuityTests.Renderer {\n"
          + declaration(mixer, "    private final class LimiterBox", scope=tap_scope)
            .replace("private final class", "final class", 1)
          + "func process(now: UnsafePointer<AudioTimeStamp>, input: UnsafePointer<AudioBufferList>, "
            "output: UnsafeMutablePointer<AudioBufferList>) {\n" + callback + "}\n}\n")
    write("MixerUniversalRouting.swift", "import CoreAudio\nimport Foundation\n"
          + "extension MixerUniversalRoutingContract {\n"
          + declaration(mixer, "struct MixerApp:") + "}\n"
          + "extension MixerUniversalRoutingContract.Mixer {\n"
          + "".join(declaration(mixer, prefix).replace("private ", "", 1) for prefix in [
              "    private var universalOutputDeviceUID:",
              "    private static func processRows(", "    func setVolume(", "    private func persistVolume(",
              "    private static func applyingUniversalOutputRoute(",
              "    private static func coalescingAppsWithDuplicateIDs(",
              "    private static func runningAddress(",
              "    private static func storedVolume(", "    private static func storedRoute(",
              "    private func storedVolume(", "    private func storedRoute(",
              "    private func applyingCurrentVolumes(",
              "    private func appNeedsEngine(", "    private func rowMayBeTapped(",
              "    private func applyOutputRoute(", "    func setOutputDeviceUID(",
              "    func switchToNextSoundOutput(", "    func setUniversalOutputDeviceUID(",
              "    private func setDefaultOutputDeviceUID("])
          + "}\n")
    level_watch = declaration(mixer, "final class LevelCompensationWatch {").replace("private ", "")
    for operation in ("AddPropertyListener", "RemovePropertyListener"):
        level_watch = level_watch.replace("AudioObject" + operation + "(", "HAL." + operation + "(")
    write("MixerLevelCompensation.swift", "import CoreAudio\nimport Foundation\n"
          + "extension MixerLevelCompensationContract {\n" + level_watch + "}\n")
    configuration = declaration(mixer, "private final class MixerTapConfiguration {").replace("private ", "")
    for operation in ("AddPropertyListener", "RemovePropertyListener"):
        configuration = configuration.replace("AudioObject" + operation + "(", "HAL." + operation + "(")
    write("MixerTapConfiguration.swift", "import CoreAudio\nimport Foundation\n"
          + "extension MixerTapConfigurationTests {\n" + configuration + "}\n"
          + "extension MixerTapConfigurationTests.Recovery {\n"
          + declaration(mixer, "    private func retryInvalidatedEngine(for id:")
            .replace("private func", "func", 1)
          + declaration(mixer, "    private func configurationRepairDelay(for id:")
            .replace("private func", "func", 1)
          + "}\n")
    write("NotchAudioRing.swift", "import CoreAudio\nimport Foundation\n"
          + "extension NotchAudioRingContract {\n"
          + declaration("Sources/Lattice/Services/Notch/NotchAudioLevelService.swift",
                        "private final class NotchAudioRing {").replace("private final class", "final class", 1)
          + "}\n")
    write("SoundOutputSwitch.swift", "import Foundation\n"
          + "extension SoundOutputSwitchContract {\nfinal class Mixer {\n"
          + "var outputDevices: [Device] = []\nvar currentOutputDeviceUID: String?\nvar switchedTo: [String] = []\n"
          + "func setUniversalOutputDeviceUID(_ uid: String) -> Bool { switchedTo.append(uid); return true }\n"
          + declaration(mixer, "    func switchToNextSoundOutput(") + "}\n}\n")
    write("MixerOutputAdjustment.swift", "import AudioToolbox\nimport CoreAudio\nimport Foundation\n"
          + "extension MixerOutputAdjustmentContract {\nfinal class Mixer {\n"
          + declaration(mixer, "    enum OutputKeyResult:")
          + declaration(mixer, "    private struct OutputKeyWrite {")
          + declaration(mixer, "    private struct OutputAdjustment {")
          + declaration(mixer, "    private struct OutputStep {")
          + "private var queuedOutputSteps: [OutputStep] = []\nvar outputStepReadInFlight = false\nvar outputStepReadGeneration = 0\n"
          + "static func hasSettableOutputVolume(for device: AudioObjectID) -> Bool { true }\n"
          + "static func outputVolume(for device: AudioObjectID) -> Float32? {\n"
          + "Hardware.volumeReads += 1; if let read = Hardware.readVolume { return read() }; return Hardware.volume\n}\n"
          + "static func outputMuted(for device: AudioObjectID) -> Bool? {\n"
          + "Hardware.muteReads += 1; if let read = Hardware.readMute { return read() }; return Hardware.muted\n}\n"
          + "static func requiresQuantizedOutputKeys(for device: AudioObjectID, ifTransportUnknown: Bool = true) -> Bool { Hardware.requiresQuantizedKeys }\n"
          + "static func hasSettableMainOutputScalar(for device: AudioObjectID) -> Bool { Hardware.supportsScalarConversion }\n"
          + "static func hasSettableScalarOutput(for device: AudioObjectID, matching volume: Double) -> Bool { Hardware.supportsScalarConversion }\n"
          + "static func quantizedOutputVolume(_ volume: Double, for device: AudioObjectID) -> Double? {\n"
          + "let value = Float32(volume); Hardware.queries.append(value)\n"
          + "if let quantizes = Hardware.quantizes { return quantizes(value).map(Double.init) }; return Double(value)\n}\n"
          + "var systemOutputVolume: Double?\nvar systemOutputMuted: Bool?\n"
          + declaration(mixer, "    @Published private(set) var currentOutputDeviceUID:")
            .replace("@Published private(set) var", "var", 1)
          + "private var volumeStepsNeedNativeKeys = false\n"
          + "private var outputControlDeviceID: AudioObjectID?\n"
          + declaration(mixer, "    private var outputControlListenerDevice:").replace("private var", "var", 1)
          + "private var outputPublicationSuppression: (device: AudioObjectID, at: CFAbsoluteTime)?\n"
          + "private static let outputPublicationSuppressionWindow: CFAbsoluteTime = 5\n"
          + "var outputControlListenerAddresses: [AudioObjectPropertyAddress] = []\n"
          + "var outputControlRefreshGeneration = 0\nprivate var nativeKeyReadGeneration: Int?\nprivate var nativeKeyReadIsMute = false\n"
          + "var listenerInstalled = false\nvar acceptsControlListener: (AudioObjectPropertySelector) -> Bool = { _ in true }\n"
          + declaration(mixer, "    private static let outputVolumeSelectors:", closing="]")
          + "func addControlListener(_ device: AudioObjectID, _ address: UnsafePointer<AudioObjectPropertyAddress>,\n"
          + "                        _ callback: AudioObjectPropertyListenerProc, _ client: UnsafeMutableRawPointer?) -> OSStatus {\n"
          + "    acceptsControlListener(address.pointee.mSelector) ? noErr : -1\n}\n"
          + "func removeControlListener(_ device: AudioObjectID, _ address: UnsafePointer<AudioObjectPropertyAddress>,\n"
          + "                           _ callback: AudioObjectPropertyListenerProc, _ client: UnsafeMutableRawPointer?) {}\n"
          + "private var pendingOutputAdjustment: OutputAdjustment?\nprivate var outputWriteInFlight: OutputAdjustment?\n"
          + "let outputControlLock = NSLock()\nvar outputControlLifetime = UUID()\nvar outputKeyGeneration = 0\nvar nativeOutputKeyLifetime: UUID?\nlet halQueue = Queue()\n"
          + "var controlRefreshes: [AudioObjectID] = []\nvar listenerRefreshes = 0\n"
          + "static let outputControlListenerCallback: AudioObjectPropertyListenerProc = { _, _, _, _ in noErr }\n"
          + "var listenerClient: UnsafeMutableRawPointer? { nil }\n"
          + "static func defaultOutputDeviceID() -> AudioObjectID? { Hardware.device }\n"
          + "static func setOutputVolume(_ value: Float, for device: AudioObjectID, permitsFallback: Bool = true) -> Bool {\n"
          + "Hardware.writes.append(.init(device: device, volume: value, muted: nil))\n"
          + "if Hardware.succeeds { Hardware.volume = Hardware.accepts?(value) ?? value }\n"
          + "let after = Hardware.afterVolumeWrite; Hardware.afterVolumeWrite = nil; after?()\nreturn Hardware.succeeds\n}\n"
          + "static func setOutputScalarVolume(_ volume: Double, for device: AudioObjectID) -> Bool { Hardware.scalarWrites += 1; return setOutputVolume(Float32(volume), for: device) }\n"
          + "@discardableResult static func setOutputMuted(_ value: Bool, for device: AudioObjectID) -> Bool {\n"
          + "guard Hardware.muted != nil else { return false }\n"
          + "Hardware.writes.append(.init(device: device, volume: nil, muted: value)); if Hardware.succeeds { Hardware.muted = value }; return Hardware.succeeds\n}\n"
          + "func scheduleListenerRefresh() { listenerRefreshes += 1 }\n"
          + declaration(mixer, "    private func scheduleOutputControlRefresh(")
            .replace("guard listenerInstalled,", "controlRefreshes.append(device)\n        guard listenerInstalled,", 1)
          + declaration(mixer, "    private func subscribeToOutputControls(")
            .replace("guard AudioObjectHasProperty(device, &address) else { continue }", "")
            .replace("AudioObjectAddPropertyListener(", "addControlListener(")
          + declaration(mixer, "    private func removeOutputControlListeners(")
            .replace("AudioObjectRemovePropertyListener(", "removeControlListener(")
          + "func selectOutput(_ device: AudioObjectID?, volume: Double?, muted: Bool?, uid: String = UUID().uuidString) {\n"
          + "currentOutputDeviceUID = device == nil ? nil : uid\n"
          + "applyOutputControlSnapshot(device: device, nativeVolumeSteps: Self.volumeStepsNeedNativeKeys(for: device),\n"
          + "                           volume: volume, muted: muted)\n}\n"
          + "func readSnapshot(volume: Double?, muted: Bool?) { applyOutputControls(volume: volume, muted: muted) }\n"
          + "".join(declaration(mixer, prefix) for prefix in [
              "    func requestOutputAdjustment(", "    func requestOutputLevel(",
              "    private func enqueueOutputAdjustment(",
              "    private func applyOutputControlSnapshot(",
              "    func requestOutputStep(", "    func requestOutputMuteToggle(",
              "    private func enqueueOutputKey(", "    private func readOutputForQueuedKeys(",
              "    private func settleQueuedOutputSteps(",
              "    private func applyQueuedOutputSteps(",
              "    private func isCurrentOutputKey(", "    private func finishOutputAdjustment(",
              "    private func confirmDirectOutputAdjustment(", "    private static func outputAdjustmentIsConfirmed(",
              "    private func beginOutputKeyAdjustment(", "    private func confirmOutputKeyAdjustment(",
              "    private func scheduleOutputKeyConfirmation(", "    private static func outputKeyVolumeTarget(",
              "    private static func volumeStepsNeedNativeKeys(", "    func prefersNativeOutputKey(",
              "    var currentOutputControlLifetime:", "    var currentOutputKeyGeneration:",
              "    func refreshNativeKeyLevelIfUnobserved(", "    private func cancelUnobservedNativeKeyRead(",
              "    private func readOutputControls(",
              "    private func isCurrentOutputAdjustment(", "    private var hasCurrentOutputAdjustment:",
              "    private func applyOutputControls(", "    private func drainOutputAdjustment(",
              "    static func setSystemOutputVolume("])
          + "}\n}\n"
          + "extension MixerOutputAdjustmentContract.Panel {\n"
          + "typealias NotchService = MixerOutputAdjustmentContract.NotchService\n"
          + "var editingOutputVolume: Bool { false }\n"
          + declaration("Sources/Lattice/UI/MenuPanel/MixerSection.swift", "    private func setSystemOutputVolume(")
            .replace("private func", "func", 1)
          + "}\n")
    write("MixerHeadphonesDisconnect.swift", "import CoreAudio\nimport Foundation\n"
          + "extension MixerHeadphonesDisconnectContract.Mixer {\n"
          + "".join(declaration(mixer, prefix).replace("private ", "", 1) for prefix in [
              "    private struct LoweredOutput {", "    private struct LoweredOutputState {",
              "    private static func loweringOutputVolumeIfHeadphonesDisconnected(",
              "    private static func restoringLoweredOutputVolume("])
          + "}\n")
    write("NotchVolumeRouting.swift", "import Foundation\nimport CoreGraphics\n"
          + "extension NotchVolumeRoutingTests {\nfinal class Service: State {\n"
          + "".join(declaration("Sources/Lattice/Services/Audio/PreciseVolumeRollerService.swift", prefix)
                    .replace("private func", "func", 1) for prefix in [
                        "    private func routeVolumeKey(", "    private func routeNativeOutputKey(",
                        "    private func noteNativeVolumeKey(",
                        "    private static func volumePress(",
                        "    private func routeNotchVolume("])
          + "}\n}\n")
    write("AudioSettingsOwnership.swift", "import SwiftUI\nextension AudioSettingsOwnershipTests.InputPage {\n"
          + declaration("Sources/Lattice/UI/Settings/AudioInputSettings.swift", "    var body:", scope="struct AudioInputSettings:")
          + "}\nextension AudioSettingsOwnershipTests.OutputPage {\n"
          + declaration("Sources/Lattice/UI/Settings/AudioOutputSettings.swift", "    var body:", scope="struct AudioOutputSettings:")
          + "}\n")
    cleaner = "Sources/Lattice/Services/Cleaner/JunkCleaner.swift"
    write("CleanerEligibilityBodies.swift", "import Foundation\nextension CleanerEligibilityTests {\n"
          + declaration(cleaner, "    struct Item:")
          + declaration(cleaner, "    private static let leftoverRoots:", closing="]")
          + declaration(cleaner, "    private static func isDirectLeftoverRootChild(")
          + declaration(cleaner, "    private static func usesAppOwnersForLeftovers(")
          + declaration(cleaner, "    private static func hasLivingOwner(")
          + declaration(cleaner, "    private static func hasLivingLeftoverOwner(")
          + declaration(cleaner, "    private static func orphanedLaunchPlistDetail(")
          + "".join(declaration(cleaner, "    private static func " + name)
                    .replace("private static func", "static func", 1)
                    for name in ["scanLeftovers(", "appendLeftovers(", "scanCaches(", "scanLogs(",
                                 "scanOrphanedLaunchPlists(", "directorySize(", "fileSize(", "sorted(",
                                 "scanScreenshots(", "isScreenCapture(", "extendedAttribute(",
                                 "installedAudioPluginBundleIDs(", "cachedAppLookup("])
          + declaration(cleaner, "    private static func mayRemove(")
          + "static func owner(_ url: URL, metadata: Bool = false) -> String? {\n"
          + "CleanerOwnership.owner(at: url, usesContainerMetadata: metadata)\n}\n"
          + "static func canRemove(_ item: Item, installed: @autoclosure () -> Set<String> = [], audioPluginIDs: Set<String> = []) -> Bool {\n"
          + "mayRemove(item, installedApps: installed, audioPluginIDs: audioPluginIDs)\n}\n}\n")
    write("CleanerScanFlow.swift", "import Foundation\nextension CleanerScanFlowTests {\n"
          + declaration(cleaner, "    enum Phase:")
          + "final class Scanner: ScannerState {\ntypealias FileManager = FixtureTrash\nstatic let shared = Scanner()\n"
          + declaration(cleaner, "    private static func cachedAppLookup(")
          + declaration(cleaner, "    private static func removalCheck(")
          + "".join(declaration(cleaner, prefix).replace("AppFeature.cleaner.isAvailable", "featureAvailable") for prefix in [
              "    func reset()", "    func scan(", "    func cleanSelected("])
          + "}\n}\n")

    super_key = "Sources/Lattice/Services/SuperKey/SuperKeyService.swift"
    write("SuperKeyTap.swift", "import AppKit\nimport Carbon.HIToolbox\nimport CoreGraphics\nimport Foundation\n"
          + declaration(super_key, "enum SuperKeyMappingResult:")
          + "extension SuperKeyTapContract.State {\n"
          + declaration(super_key, "    var keyboardTapForRecording:")
            .replace("CGEvent.tapIsEnabled(tap: keyboard)", "CFMachPortIsValid(keyboard)")
          + "}\nextension SuperKeyTapContract {\nfinal class SuperKeyService: State {\n"
          + declaration(super_key, "    private func stop(synchronously:")
            .replace("private func", "func", 1).replace("CGEvent.tapEnable(", "Tap.enable(")
          + declaration(super_key, "    private func applyMapping(")
            .replace("private func", "func", 1).replace("UserDefaults.standard", "self.defaults")
          + declaration(super_key, "    private func performMapping(")
            .replace("private func", "func", 1).replace("Shell.run(", "runHidutil(")
            .replace("UserDefaults.standard", "defaults").replace("SuperKeyMappingGuard.start(", "MappingGuard.start(")
          + "".join(declaration(super_key, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func runEventTap()", "    private func tapDidStart(",
                                   "    private func setMappingFailure(",
                                   "    private func confirmMapping(", "    private func mappingDidFinish(",
                                   "    private func waitForKeyboard(", "    private func cancelKeyboardWait()",
                                   "    private func handle(", "    private static func classify(",
                                   "    private func repairMappingIfStale(", "    private func clearUnmappedCapsLock(",
                                   "    private func performSoloAction(", "    private func toggleCapsLock(",
                                   "    private func finishStart()"])
            .replace("CGEvent.tapCreate(", "Tap.create(")
          + "}\nfinal class ShortcutRecordingTap: RecordingState {\n"
          + "".join(declaration("Sources/Lattice/Services/ShortcutRecordingTap.swift", prefix)
                    .replace("private static func", "static func", 1)
                    for prefix in ["    static func begin(", "    static func resetSuperKey()", "    private static func handle("])
            .replace("CGEvent.tapCreate(", "Tap.create(")
          + "}\n}\n")

    write("CleanerLastRun.swift", "import Foundation\nextension CleanerLastRunContract {\n"
          + "final class Scheduler: SchedulerState {\n"
          + declaration("Sources/Lattice/Services/Cleaner/CleanerScheduler.swift", "    private func finishRun(")
            .replace("private func", "func", 1).replace("AppFeature.cleaner.isAvailable", "featureAvailable")
          + "}\nfinal class Card: CardState {\n"
          + declaration("Sources/Lattice/UI/Cleaner/CleanerView.swift", "    private var lastRunLine:")
            .replace("private var", "var", 1)
          + "}\n}\n")

    updates = "Sources/Lattice/Services/AppUpdates/AppUpdatesService.swift"
    write("AppUpdateHandoff.swift", "import Foundation\nextension AppUpdateHandoffTests {\n"
          + "final class Service: State {\n"
          + "".join(declaration(updates, prefix).replace("private func", "func", 1).replace("AppFeature.appUpdates.isAvailable", "featureAvailable")
                    for prefix in ["    var updateHandoffPending:", "    private func handOff(",
                                   "    func applicationBecameActive()", "    func consumeUpdateHandoffReturn()"])
          + "}\n}\n")
    loader = "Sources/Lattice/Services/AppUpdates/AppUpdateFeedLoader.swift"
    # Only the network configuration, clock and declaration visibility change.
    # The loader, batch loop, catalog matching and fallback resolution stay verbatim.
    write("AppUpdates.swift", "import Foundation\nimport Darwin\nextension AppUpdatesContract {\n"
          + declaration(loader, "final class AppUpdateFeedLoader:")
          + "final class Service {\nlet workQueue = DispatchQueue(label: \"app-updates.contract\")\n"
          + "let clock = Clock()\nstatic let ownPackageTokens: Set<String> = [\"lattice\", \"lattice@beta\", \"lattice-beta\"]\n"
          + "static let onlineCatalogCacheLifetime: TimeInterval = 60 * 60\n"
          + "var onlineCatalogCache: (loadedAt: Foundation.Date, entries: [AppUpdatesSupport.CatalogEntry])?\n"
          + "lazy var catalogSession = URLSession(configuration: URLSessionConfiguration.ephemeral)\n"
          + declaration(updates, "    private struct SourceResult {").replace("private struct", "struct", 1)
          + declaration(updates, "    private func publisherFindings(").replace("private func", "func", 1).replace("Date()", "self.clock.now()")
          + declaration(updates, "    private func onlineCatalogFindings(").replace("private func", "func", 1).replace("Date()", "self.clock.now()")
          + declaration(updates, "    private func onlineResult(").replace("private func", "func", 1)
          + "}\n}\n")
    write("AppUpdateScanProgress.swift", "import Foundation\nextension AppUpdateScanProgressTests {\n"
          + "final class Service: State {\n"
          + declaration(updates, "    struct PackageResult {")
          + declaration(updates, "    struct SourceResult {")
          + declaration(updates, "    func check(")
          + "}\n}\n")
    write("AppUpdatePresentation.swift", "import Foundation\nextension AppUpdatePresentationTests {\n"
          + "final class Presentation: State {\n"
          + "".join(declaration("Sources/Lattice/UI/AppUpdates/AppUpdatesListView.swift", prefix)
                    .replace("private var", "var", 1)
                    for prefix in ["    private var totalAppsCount:", "    private var statusHeadline:", "    private var statusDetail:", "    var successfulEmptyCheck:"])
          + "}\n}\n")
    # Rule mutations and completion stay verbatim; only declaration visibility changes.
    write("AppUpdateRules.swift", "import CoreServices\nimport Foundation\nextension AppUpdateRulesContract {\n"
          + "final class Service: State {\n"
          + "".join(declaration(updates, prefix).replace("private func", "func", 1)
                    .replace("private static func scannedApp(", "static func scannedApp(", 1)
                    for prefix in ["    func skipVersion(", "    func excludeApp(", "    func addExclusion(",
                                   "    private func setRule(", "    private func storeRule(",
                                   "    func removeRule(",
                                   "    private func saveRules(", "    private func reloadRules(",
                                   "    private func applyRules(", "    private func finishCheck(",
                                   "    private static func announcedIDs(", "    private static func saveAnnouncedIDs(",
                                   "    private static func scannedApp(", "    private static func isOwnBundle("])
          + "}\n}\n")
    playback_adapter = "Sources/NowPlayingAdapter/NowPlayingSelection.swift"
    adapter_entry = "Sources/NowPlayingAdapter/NowPlayingAdapter.swift"
    # Only the clock changes, so tests drive the wait for a chosen source's track.
    write("NotchPlaybackRouting.swift", "import Foundation\nimport ObjectiveC\nextension NotchPlaybackRoutingContract {\n"
          + declaration(playback_adapter, "    private struct Identity:").replace("private struct", "struct", 1)
          + declaration(playback_adapter, "    private static func playPauseCommand(")
          + declaration(playback_adapter, "    static var target:")
          + declaration(playback_adapter, "    static var sourceReply:")
          + declaration(playback_adapter, "    static func choose(")
          + declaration(playback_adapter, "    static func select()")
            .replace("ProcessInfo.processInfo.systemUptime", "uptime")
          + declaration(playback_adapter, "    static func publish(").replace("    static func", "    @discardableResult\n    static func", 1)
          + declaration(playback_adapter, "    static func updatePlayPauseCommand(")
          + declaration(playback_adapter, "    static func validatedTarget(")
          + declaration(playback_adapter, "    static func readInfo(")
          + declaration(playback_adapter, "    static func supportedCommands(")
          + declaration(playback_adapter, "    static func readPlaybackState(")
          + declaration(playback_adapter, "    private static func currentPlayerPID(").replace("private static", "static", 1)
          + declaration(playback_adapter, "    static func send(")
          + declaration(playback_adapter, "    private static func resolvedBundleIdentifier(").replace("private static", "static", 1)
          + declaration(playback_adapter, "    private static func makeTarget(").replace("private static", "static", 1)
          + declaration(adapter_entry, "private func sendPlaybackCommand(").replace("private func", "static func", 1)
          + declaration(adapter_entry, "func encodedReply(").replace("func encodedReply", "static func encodedReply", 1)
          + declaration(adapter_entry, "func playbackPosition(").replace("func playbackPosition", "static func playbackPosition", 1)
          + declaration(adapter_entry, "func settlePosition(").replace("func settlePosition", "static func settlePosition", 1)
          + "}\n")
    usage = "Sources/Lattice/Services/SystemMonitor/ProcessUsageService.swift"
    write("ProcessForceQuit.swift", "import Darwin\nimport Foundation\n"
          + "extension ProcessForceQuitTests {\n"
          + declaration(usage, "struct ProcessUsage:")
          + "final class Service {\nprivate let maximumCachedRows = 60\n"
          + declaration(usage, "    func canForceQuit(")
          + declaration(usage, "    private static func executableName(")
          + declaration(usage, "    private func withForceQuitIdentity(").replace("private func", "func", 1)
          + declaration(usage, "    private static func processExisted(")
          + declaration(usage, "    private func groupedByApp(").replace("private func", "func", 1)
          + declaration(usage, "    private func groupedNetworkByApp(").replace("private func", "func", 1)
          + "}\n}\n")
    write("NotchActivationButton.swift", "import AppKit\n"
          + declaration("Sources/Lattice/Services/Notch/NotchWindowHost.swift", "final class NotchActivationButton:"))
    write("NotchPanel.swift", "import AppKit\n"
          + declaration("Sources/Lattice/Services/Notch/NotchWindowHost.swift", "final class NotchPanel:"))
    write("QuickTogglesAlert.swift", "import AppKit\nextension QuickTogglesAlertTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/Services/QuickTools/QuickTogglesService.swift", "    func emptyTrash(fromNotch:")
              .replace("QuickToggleAction.emptyTrash.isAvailable", "available")
              .replace("NotchIslandAlert.confirmDestructive(", "QuickTogglesAlertTests.confirmDestructiveFixture(")
          + declaration("Sources/Lattice/Services/QuickTools/QuickTogglesService.swift", "    private func presentTrashConfirmation(")
              .replace("NotchIslandAlert.confirmDestructive(", "QuickTogglesAlertTests.confirmDestructiveFixture(")
          + "}\n}\n")
    write("OverlayPanelDeclaration.swift", "import AppKit\n"
          + declaration("Sources/Lattice/UI/OverlayPanel.swift", "class OverlayPanel:"))
    shelf = "Sources/Lattice/Services/Shelf/ShelfService.swift"
    shelf_tiles = "Sources/Lattice/UI/Shelf/ShelfTilesView.swift"
    write("ShelfDragCompletion.swift", "import AppKit\n\nextension ShelfDragCompletionContract {\n"
          + "final class Service {\nstatic var shared = Service()\n"
          + declaration(shelf, "    struct Item:")
          + "var items: [Item] = []\nvar selection: Set<UUID> = []\n"
          + "var caches = ShelfCaches()\nvar selectionAnchor: UUID?\nvar expandedBatches = Set<UUID>(), pinnedIDs = Set<UUID>()\n"
          + "var promiseTransfers: [UUID: (cache: UUID, target: UUID?)] = [:]\nfunc noteInteraction() {}\n"
          + "func cancelRemovedPromiseTargets() {}\nfunc batchItem(id: UUID, children: [Item]) -> Item { fatalError() }\n"
          + "var activeInternalDragIDs: [UUID] = []\nvar internalDragHoldsPackageContent = false\n"
          + "static let dragFileQueue = DispatchQueue(label: \"shelf-drag-test\")\n"
          + "weak var internalDragWindow: NSWindow?\nvar internalDragWasMerged = false\n"
          + "var panel: NSWindow?\nvar dockedPanel: NSWindow?\n"
          + "var isPinned = false\nvar isVisible = false\nvar dockedVisible = false\n"
          + "var removed: [UUID] = []\nvar protectedIDs: Set<UUID> = []\n"
          + "var floatingClosures = 0\nvar dockedClosures = 0\n"
          + "func beginInteraction() {}\nfunc endInteraction() {}\n"
          + "func toggleBatchExpansion(_ id: UUID) { preconditionFailure() }\n"
          + "func extendSelection(to id: UUID) { preconditionFailure() }\n"
          + "func toggleSelection(_ id: UUID) { preconditionFailure() }\n"
          + "func removeItems(_ ids: [UUID]) { removed += ids }\n"
          + "var replacements: [Item] = []\nfunc replaceItem(_ item: Item) { replacements.append(item) }\n"
          + "func hide() { floatingClosures += 1; isVisible = false }\n"
          + "func collapseDocked() { dockedClosures += 1; dockedVisible = false }\n"
          + "".join(line + "\n" for line in (ROOT / shelf).read_text().splitlines()
                    if line.startswith(("    var currentItems:", "    private var receivingCaches:", "    func items(in cache:", "    func openCache(")))
          + "".join(declaration(shelf, prefix) for prefix in [
              "    func leaveEmptyCache(",
              "    func clearSelection()", "    private func showCache(", "    private func allIDs(",
              "    private func batchIDs(", "    private func leafIDs(", "    private func canMoveInternalDrag(",
              "    private func removeItems(_ ids: Set<UUID>, from", "    private func cleanSelectionState(",
              "    func selectedItems()", "    private func selectedItems(in",
              "    func dragItems(for items:", "    private func appendDragLeaves(",
              "    private func item(withID id: UUID)", "    private func item(withID id: UUID,",
              "    func dragItemsForTile(", "    struct PreparedDrag", "    func prepareDrag(",
              "    private static func readDragFiles(", "    func finishPreparingDrag(",
              "    private static func resolvedBookmarkPath(",
              "    private static func rebookedItem(", "    func pasteboardWriter(",
              "    func sourceOperationMask("])
          + declaration(shelf, "    private func moveInternalDrag(").replace("private func", "func", 1)
          + declaration(shelf, "    func beginInternalDrag(")
          + declaration(shelf, "    func internalDragMoved(")
          + declaration(shelf, "    func finishInternalDrag(")
          + declaration(shelf, "    func completeInternalDrag(")
          + "}\n" + declaration(shelf_tiles, "struct ShelfTilesScroll:")
          + "enum ShelfTilesView {\n"
          + "static let tileSize = NSSize(width: 78, height: 88), spacing: CGFloat = 10, inset: CGFloat = 4\n"
          + "final class FlippedView: NSView { var sideways = false; var footerRoom: CGFloat = 0 }\n"
          + declaration(shelf_tiles, "    final class Coordinator")
          + declaration(shelf_tiles, "    private static func revealIfNeeded(")
          + declaration(shelf_tiles, "    static func rebuildTiles(")
          + "}\nfinal class Tile: TileState {\n"
          + declaration(shelf_tiles, "    fileprivate func updateContent(")
          + declaration(shelf_tiles, "    override func mouseDragged(").replace("override func", "func", 1)
          + declaration(shelf_tiles, "    override func mouseUp(").replace("override func", "func", 1)
          + declaration(shelf_tiles, "    private func cancelDragPreparation(")
              .replace("private func", "func", 1)
          + declaration(shelf_tiles, "    private func beginItemDrag(")
              .replace("private func", "func", 1)
          + "}\n}\nextension ShelfDragCompletionContract.TileState {\n"
          + declaration(shelf_tiles, "    private func buildSubviews(").replace("private func", "func", 1)
              .replace("ShelfFileDetails.", "ShelfDragCompletionContract.ShelfFileDetails.")
          + declaration(shelf_tiles, "    private func updateIcon(").replace("private func", "func", 1)
          + declaration(shelf_tiles, "    private func addStackBackplates(")
          + "}\n")
    notch = "Sources/Lattice/Services/Notch/NotchService.swift"
    write("NotchFullscreen.swift", "import CoreGraphics\nimport Foundation\nextension NotchFullscreenTests {\n"
          + declaration("Sources/Lattice/Services/Switcher/SpaceWindowBridge.swift", "    struct Topology {")
          + "final class Service: State {\n"
          + declaration(notch, "    var acceptsUserInteraction: Bool {")
          + declaration(notch, "    var acceptsSystemFeedback: Bool {")
          + declaration(notch, "    var acceptsIndicators: Bool {")
          + declaration(notch, "    private func updateFullscreenVisibility(").replace("private func", "func", 1)
          + declaration(notch, "    private func readCoveredDisplays()").replace("private func", "func", 1)
          + declaration(notch, "    private func readAppFullscreen()").replace("private func", "func", 1)
          + declaration(notch, "    private func appFullscreenWasRead(").replace("private func", "func", 1)
          + declaration(notch, "    private func fullscreenEnvironmentDidChange()").replace("private func", "func", 1)
          + "}\nfinal class PreciseVolumeRollerService: VolumeState {\n"
          + "static let shared = PreciseVolumeRollerService()\n"
          + declaration("Sources/Lattice/Services/Audio/PreciseVolumeRollerService.swift", "    func syncWithPreferences()")
          + declaration("Sources/Lattice/Services/Audio/PreciseVolumeRollerService.swift", "    private func renewNativeKeyDrain(")
              .replace("private func", "func", 1)
          + "}\n}\n")
    write("VideoDownloaderSurface.swift", "import Foundation\nextension VideoDownloaderSurfaceTests {\nfinal class Island: IslandState {\n"
          + "".join(declaration(notch, prefix).replace("private var", "var", 1)
                    for prefix in ["    private var showsVideoDownloader:", "    private var holdsVideoDownloader:",
                                   "    func videoDownloadBegan()"])
          + "}\nfinal class Hub: HubState {\n"
          + "".join(declaration("Sources/Lattice/Services/LatticeHub/LatticeHubPresentation.swift", prefix)
                    for prefix in ["    var keepsSurfaceOpenOnOutsideClick:", "    var effectivelyPinned:"])
          + "}\n}\n")
    write("NotchNotice.swift", "import AppKit\n" + declaration(notch, "struct NotchNotice:"))
    agent_view = "Sources/Lattice/UI/Notch/NotchAgentsView.swift"
    write("NotchAgentLimitReading.swift", "import SwiftUI\nextension NotchAgentLimitReadingTests {\n"
          # Seed chart selection in the offscreen host without sending pointer events.
          + "".join(declaration(agent_view, "private struct " + name + ":").replace("private struct", "struct", 1)
                    .replace("@State private var hovered: Date?", "@State var hovered: Date? = nil")
                    for name in ["NotchAgentLimitReading", "NotchAgentTrendCard", "NotchAgentActivityCard",
                                 "NotchAgentShareCard"])
          + declaration(agent_view, "private struct NotchAgentInlineLabel:")
          + "}\n")
    recorder = "Sources/Lattice/Services/Recorder/RecorderEditorController.swift"
    write("RecorderZoomAiming.swift", "import Foundation\nimport Combine\n"
          + "extension RecorderZoomAimingTests {\nfinal class Model: State {\n"
          + declaration(recorder, "    @Published var document:").replace("@Published var", "override var", 1)
          + declaration(recorder, "    @Published var selectedZoomID:")
          + "".join(declaration(recorder, prefix) for prefix in [
              "    private func documentDidChange(", "    func undo()", "    func redo()",
              "    private func apply(_ next:", "    func zoom(_ id:",
              "    func beginAiming(", "    func endAiming(", "    func aim(",
              "    func setSelectedZoomFocus(", "    private func applyDuringInteraction(",
              "    func beginPickingBlurArea(", "    func endPickingBlurArea("])
          + "}\n}\n")
    write("NotchVolumeFeedback.swift", "import Foundation\nimport Combine\n"
          + "extension NotchVolumeFeedbackTests {\nfinal class Service: State {\n"
          + declaration(notch, "    private struct NativeVolumeKey {")
          + "private var pendingNativeVolumeKey: NativeVolumeKey?\n"
          + "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
              "    private func bindVolumeEvents(", "    private func volumeChanged(",
              "    func noteNativeVolumeKey(", "    private func confirmsNativeVolumeKey(",
              "    func noteOwnLevelAdjustment(", "    private func ownsLevelAdjustment(",
              "    func showBrightness(", "    func showKeyboardLight("])
          + declaration(notch, "    func showCurrentVolume(").replace("    func", "    @discardableResult func", 1)
          + declaration(notch, "    func showVolume(").replace("    func", "    @discardableResult func", 1)
          + "}\n}\n")
    scratchpad_service = "Sources/Lattice/Services/QuickTools/ScratchpadService.swift"
    scratchpad_view = "Sources/Lattice/UI/Notch/NotchScratchpadView.swift"
    scratchpad_reading = "Sources/Lattice/UI/Scratchpad/MarkdownPreview.swift"
    write("NotchCompact.swift", "import AppKit\nimport Carbon.HIToolbox\nimport SwiftUI\nextension NotchCompactTests {\n"
          + declaration("Sources/Lattice/UI/Notch/NotchCameraView.swift", "struct NotchCameraView:")
          + declaration("Sources/Lattice/UI/Notch/NotchCalendarView.swift", "private struct NotchCalendarEventRow:")
              .replace("private struct", "struct", 1)
          + declaration("Sources/Lattice/UI/Notch/NotchCalendarView.swift", "private struct NotchCountdownChoice:")
              .replace("private struct", "struct", 1)
          + declaration("Sources/Lattice/UI/Notch/NotchCalendarView.swift", "private struct NotchCalendarMetaLabelStyle:")
              .replace("private struct", "struct", 1)
          + declaration("Sources/Lattice/UI/PlainTextEditor.swift", "struct PlainTextEditor:")
              .replace("        private func moveLine(", "        func moveLine(", 1)
          + declaration("Sources/Lattice/UI/PlainTextEditor.swift", "class OverlaidTextView:")
          + declaration(scratchpad_view, "struct NotchScratchpadView:")
          + "".join(declaration(scratchpad_reading, prefix) for prefix in [
              "struct MarkdownPreview:", "final class TaskBoxAttachment:", "final class TaskPreviewTextView:"])
          + declaration("Sources/Lattice/UI/Scratchpad/ScratchpadExport.swift", "enum ScratchpadExport")
          + declaration("Sources/Lattice/UI/Scratchpad/ScratchpadControls.swift", "enum ScratchpadHost")
          + declaration("Sources/Lattice/UI/Scratchpad/ScratchpadControls.swift", "enum ScratchpadMotion")
          + "}\n"
          + declaration("Sources/Lattice/UI/Notch/NotchCalendarView.swift", "extension NotchCalendarColor {")
          + declaration("Sources/Lattice/UI/PlainTextLineMover.swift", "enum PlainTextLineMover")
          + "extension NotchCompactTests.ScratchpadService {\n"
          + declaration(scratchpad_service, "    func toggleTask(")
          + "}\nextension NotchCompactTests.Floating {\n"
          + declaration(scratchpad_service, "    private func focusText(").replace("private func", "func", 1)
          + "}\nextension NotchCompactTests.Embedded {\n"
          + declaration(scratchpad_view, "    private func focusEditor(").replace("private func", "func", 1)
          + "}\nextension NotchCompactTests.Page {\n"
          + declaration("Sources/Lattice/UI/Notch/NotchView.swift", "    private var pageSize:")
              .replace("private var", "var", 1).replace("NotchSupport.controls()", "controls")
              .replace("NotchTimerService.shared", "NotchCompactTests.NotchTimerService.shared")
              .replace("NotchTimerSupport.savedMode()", "timerMode")
          + declaration("Sources/Lattice/UI/Notch/NotchView.swift", "    private var headerFeedback:")
              .replace("private var", "var", 1).replace("NotchSupport.controls()", "controls")
              .replace("BrightnessService.shared.islandSliderShowsFocusedDisplay", "brightnessSlider")
          + "}\n")
    write("ReviewShortcutFeedback.swift", "import Foundation\nextension WindowLayoutFeedbackTests {\n"
          + "".join("final class " + name + ": State {\n"
                    + declaration("Sources/Lattice/UI/Settings/" + source, "    private func apply(")
                        .replace("private func", "func", 1)
                    + "}\n" for name, source in [
                        ("CentralRow", "CentralWindowLayoutShortcutRow.swift"),
                        ("ActionRow", "WindowLayoutActionRow.swift")])
          + "}\n")
    write("ReviewTiming.swift", "import SwiftUI\n"
          + declaration("Sources/Lattice/UI/Settings/KeyboardQuitProtectionSettings.swift", "enum QuitProtectionHoldPreset:")
          + declaration("Sources/Lattice/UI/Settings/KeyboardQuitProtectionSettings.swift", "enum QuitProtectionDoublePressPreset:")
          + "extension ReviewTimingTests {\nfinal class Dock {\nvar dockPreviewOpenDelay: Int\ninit(dockPreviewOpenDelay: Int) { self.dockPreviewOpenDelay = dockPreviewOpenDelay }\n"
          + declaration("Sources/Lattice/UI/Settings/DockSettings.swift", "    private var dockPreviewHoverDelayBinding:")
              .replace("private var", "var", 1)
          + "}\n}\n")
    update = "Sources/Lattice/Services/Update/UpdateService.swift"
    write("UpdateInitialization.swift", "import Foundation\nextension UpdateInitializationTests {\n"
          + "final class Service {\nvar state: AppUpdateState = .idle\nvar lastChecked: Date?\n"
          + declaration(update, "    private init()").replace("private init", "init", 1)
          + "}\n}\n")
    write("NotchUpdate.swift", "import AppKit\nimport SwiftUI\nimport Combine\nextension NotchUpdateTests {\n"
          + "final class UpdateService: ObservableObject {\nstatic let shared = UpdateService()\n"
          + "typealias State = AppUpdateState\n"
          + "@Published var state: State = .idle\n}\n"
          + "final class L10n: ObservableObject {\nstatic let shared = L10n()\n@Published var language = AppLanguage.enUS\n"
          + declaration("Sources/Lattice/Core/Localization.swift", "    var s: Strings")
          + "}\nfinal class Service: State {\n"
          + declaration(notch, "    func showUpdate()")
          + "}\n"
          + "}\n")
    write("UpdateAdminInstall.swift", "import Foundation\n\nextension UpdateAdminInstallContract {\n"
          + "final class Service: Fixture {\n"
          + declaration("Sources/Lattice/Services/Update/UpdateInstallation.swift", "    func launchAdminInstaller(")
          + "}\n}\n")
    canvas = "Sources/Lattice/Services/Notch/NotchWindowHost.swift"
    write("NotchMissionControlPolling.swift", "import Foundation\n"
          + "extension NotchMissionControlPollingTests {\nfinal class Host: State {\n"
          + "".join(declaration(canvas, prefix).replace("    private ", "    ", 1) for prefix in [
              "    private func syncMissionControlMonitoring()", "    private var missionControlCheckInterval:",
              "    private func updateMissionControlTimer()", "    private func pollMissionControlState()",
              "    private func overviewWasRead(", "    private func refreshMissionControlState(",
              "    private func noteOverview(",
              "    private func followSystemIslandInOverview()", "    private func mergeInOverview()"])
          + "}\n}\n")
    # Exercise the capsule's production music branch with the hover fixture.
    # Other activity services are unrelated to this sizing contract.
    capsule_music = declaration(notch, "    private func capsuleStripSize(").replace("    private ", "    ", 1)
    prefix, separator, cases = capsule_music.partition("        switch activity {\n")
    music_case, next_case, _ = cases.partition("        case .timer:")
    if not separator or not next_case or not music_case.startswith("        case .music:\n"):
        raise ValueError("Expected the music branch first in capsuleStripSize")
    for line in ["        let download = NotchDownloadService.shared.items.first { $0.active && !$0.completed }\n",
                 "        let working = Set(AgentUsageService.shared.snapshot.live.map(\\.provider)).count\n"]:
        if line not in prefix:
            raise ValueError("Expected the non-music activity readings in capsuleStripSize")
        prefix = prefix.replace(line, "")
    prefix = prefix.replace("        let layout = NotchCapsuleLayout.self\n", "")
    capsule_music = (prefix + "        switch activity {\n" + music_case
                     + '        default: preconditionFailure("Only music is measured by this fixture")\n'
                     + "        }\n    }\n#sourceLocation()\n")
    write("NotchHover.swift", "import AppKit\nextension NotchHoverTests {\nfinal class Service: State {\n"
          + "let deferredCapturePresentation = CapturePresentationDeferral()\nvar panel: Bool? { windowHost == nil ? nil : true }\nfunc fullscreenEnvironmentDidChange() {}\n"
          + declaration(notch, "    var acceptsUserInteraction:")
          + declaration(notch, "    func show(_ incoming:").replace("NotchSupport.routes(incoming.event)", "true")
            .replace("    func", "    @discardableResult\n    func", 1)
          + "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
              "    private var hiddenUntilHover:", "    private var hiddenAtRestInFullscreen:",
              "    private var watchesHiddenHover:", "    func hover(",
              "    func shelfDragMoved(", "    private func comeBack(", "    private func followFileDrag(",
              "    private var fileDragArea:", "    private func holdsFileDrag(",
              "    private func syncHoverExitMonitoring(", "    private func removeHoverExitMonitors(",
              "    var showsCompactActivityPicker:",
              "    private func missionControlDidRestore()",
              "    func resumeDeferredCaptureIfReady()",
              "    private var holdsNotification:", "    private func holdNotification(",
              "    private func syncNoticeWithPreferences(",
              "    private func releaseNotification(", "    private func scheduleNoticeDismissal(",
              "    private func dismissNotice(", "    private func endDeparture(", "    private var noticeCanPresent:",
              "    private func syncHiddenHoverMonitoring(", "    private func removeHiddenHoverMonitors(",
              "    private func scheduleTrackNotice(", "    private func releaseTrackHold(",
              "    private func holdEndingTrack(", "    private var compactMusicSwipeIsVisible:", "    func musicStripAnswers(", "    func hoverMusicStrip(",
              "    private func endMusicStripHover(", "    var musicStripShowsControl:",
              "    private var musicStripCanToggle:", "    func activateMusicStrip(", "    private func endMusicStripRequest(",
              "    var musicStripNamesSong:", "    private func fitNamedMusicStrip(", "    private func nameCapsuleSong(",
              "    private func endMusicStripSong(", "    private func musicStripHolds(",
              "    func musicStripStandIn("])
          .replace("musicLeadsAcrossTrackChange || ", "")
          .replace("NotchSupport.routes(notice.event)", "routesNotices")
          .replace("NotchSupport.hiddenShowsActivity()", "hiddenShowsActivity")
          .replace("NotchSupport.closeDelay()", "NotchSupport.sanitizedCloseDelay(UserDefaults.standard.closeDelay)")
          + capsule_music
          + declaration(notch, "    func toggleMusicStripSong(")
              .replace("    func toggleMusicStripSong", "    @discardableResult\n    func toggleMusicStripSong", 1)
          + "}\n}\n")
    music_visibility = "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
        "    private var hiddenUntilHover:", "    var fullscreenCompact:", "    var idleContent:", "    var hasMusicActivity:",
        "    private func musicStripHolds(", "    var compactActivity:",
        "    var compactActivityGeometry:", "    private func compactGeometry(", "    private func activityGeometry(", "    var compactActivities:",
        "    private func measuring<", "    private func readCompactActivities()", "    var compactCompanion:",
        "    var surfaceSize:", "    private var hoverRestingSurface:", "    private var besideHoverRestingSize:", "    private var hoverLeanShift:", "    var noticeGeometry:", "    private var closedRestingSurface:", "    var restingStripGeometry:", "    var surfaceShift:", "    func collapse(",
        "    private func detachCaptureIfClosingOnCollapse(",
        "    private func syncVisibleConsumers("])
    for call in ["NotchSupport.controls", "NotchSupport.watchesMusicActivity", "NotchSupport.idleContent",
                 "NotchSupport.hiddenShowsActivity"]:
        music_visibility = music_visibility.replace(call + "()", call + "(in: ReviewDefaults.current)")
    music_visibility = music_visibility.replace("NotchSupport.routes(.track)",
                                                "NotchSupport.routes(.track, in: ReviewDefaults.current)")

    music_visibility = music_visibility.replace(
        "NotchTimerService.shared.session.cycleFinished",
        "false"
    )

    # The Hub restore after a menu bar reading reaches the shared Hub, which
    # this island fixture does not model.
    music_visibility = music_visibility.replace("        restoreHubAfterMenuBarReading()\n", "")
    music_visibility = music_visibility.replace("UserDefaults.standard", "ReviewDefaults.current!")
    music_visibility = music_visibility.replace("calendar: hasCalendarActivity", "calendar: false")
    music_visibility = music_visibility.replace("videoDownloader: hasVideoDownloadActivity", "videoDownloader: false")
    music_visibility = music_visibility.replace("calendarArrived: calendarHasArrived, timerLeadsCalendar: timerLeadsCalendar",
                                                "calendarArrived: false, timerLeadsCalendar: true")
    music_visibility = music_visibility.replace("playback?.isPlaying == true)",
                                                "playback?.isPlaying == true, in: ReviewDefaults.current)")
    music_visibility = music_visibility.replace("hasPausedMusicApp: pausedMusicApp)",
                                                "hasPausedMusicApp: pausedMusicApp, in: ReviewDefaults.current)")
    music_visibility = music_visibility.replace(
        "NotchDownloadService.shared.items.first { $0.active && !$0.completed }?.name", "downloadName")
    write("NotchMusicVisibility.swift", "import Foundation\nextension NotchMusicVisibilityTests {\n"
          + "final class Service: State {\nfunc resignPanelKey() { panel?.resignKey() }\n"
          + music_visibility + "}\n}\n")
    write("NotchMicMute.swift", "import Foundation\nextension NotchMicMuteTests {\nfinal class Service: State {\n"
          + "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
              "    var showsPersistentMicMuteIndicator:", "    var persistentMicMuteGlyphSize:", "    var persistentMicMuteBoxWidth:",
              "    var persistentMicMuteSymmetric:", "    var persistentMicMuteSlot:", "    var persistentMicMuteExtraWidth:",
              "    var persistentMicMuteShift:", "    var persistentMicMuteCentreFromCamera:",
              "    private var persistentMicMuteStripRight:", "    private var closedRestingSurface:",
              "    var restingStripGeometry:", "    private func measuring<"])
          + "}\n}\n")
    write("NotchScreenEdgeClicks.swift", "import AppKit\nextension NotchScreenEdgeClickTests.State {\n"
          + declaration(notch, "    func capsuleNoticeSurface(")
          + declaration(notch, "    private func capsuleNoticeSize(").replace("private func", "func", 1)
          + "}\nextension NotchScreenEdgeClickTests {\nfinal class Service: State {\n"
          + "func open(_ module: NotchModule? = nil) { openings += 1; opened = module; expanded = true; syncScreenEdgeClicks() }\n"
          + "func openAccessoryNotice() { open(.hub) }\n"
          + "func refreshPresentation(animated: Bool) { syncScreenEdgeClicks() }\n"
          + "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
              "    var stripNotice:", "    private var noticeCanPresent:", "    var acceptsUserInteraction:",
              "    var acceptsSystemFeedback:", "    func activateNotice(",
              "    private func applyMenuSpace(",
              "    private var screenEdgeClickArea:", "    private func syncScreenEdgeClicks(",
              "    private func handleScreenEdgeEvent(", "    private var screenEdgeTakesWholeIsland:",
              "    private func handleScreenEdgeClick(",
              "    private func removeScreenEdgeClickMonitors("])
          .replace("NotchSupport.routes(selectedNotice.event)", "self.routesNotices")
          + "}\n}\n")
    write("NotchScreenRefresh.swift", "import Foundation\n\nextension NotchScreenRefreshContract {\nfinal class Service: State {\n"
          + declaration(notch, "    func schedulePreferenceSync()")
          + declaration(notch, "    private func screenParametersDidChange()").replace("private func", "func", 1)
          + declaration(notch, "    private func invalidateMenuSpace(").replace("private func", "func", 1)
          + declaration(notch, "    private func applicationDidActivate()").replace("private func", "func", 1)
          + declaration(notch, "    private func stopMenuSpaceMonitoring()")
          + declaration(notch, "    private func syncMenuSpaceMonitoring()").replace("private func", "func", 1)
              .replace("AXIsProcessTrusted()", "accessibilityGranted")
              .replace("NotchSupport.coversMenus()", "coversMenus")
              .replace("NotchSupport.hiddenShowsActivity()", "hiddenShowsActivity")
          + declaration(notch, "    private func syncPointerFollowing()").replace("private func", "func", 1)
          + declaration(notch, "    private func removePointerMonitors()").replace("private func", "func", 1)
          + declaration(notch, "    private var canFollowPointer:").replace("private var", "var", 1)
          + declaration(notch, "    private func schedulePointerFollow()").replace("private func", "func", 1)
          + declaration(notch, "    private func followPointer()").replace("private func", "func", 1)
          + declaration(notch, "    private func move(to screen:").replace("private func", "func", 1)
          + declaration(notch, "    private func cancelRelocation()").replace("private func", "func", 1)
          + "}\n}\n")
    write("NotchMirrors.swift", "import AppKit\nextension NotchMirrorContract {\nfinal class Service: State {\n"
          + "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
              "    private func syncMirrors()", "    private func mirrorSurface(", "    private func mirrorSideRoom(",
              "    private func closeMirrors()", "    private func updateFullscreenDisplays()", "    private func readCoveredDisplays()",
              "    private func bringIsland("])
          .replace("NotchSupport.hidesUntilHover()", "hidesUntilHover")
          .replace("NotchSupport.hiddenShowsActivity()", "hiddenShowsActivity")
          .replace("NotchSupport.coversMenus()", "coversMenus")
          .replace("NotchSupport.showsInCaptures()", "showsInCaptures")
          .replace("UserDefaults.standard.bool(forKey: DefaultsKey.notchOutlineEnabled)", "outlineEnabled")
          .replace("!UserDefaults.standard.bool(forKey: DefaultsKey.notchShowActivityInFullscreen)", "hidesInFullscreen")
          .replace("FeatureStrings.notch(L10n.shared.language).open", "openTitle")
          + "}\n}\n")
    # Scroll events now flow through handleGesture; handleSectionScroll was removed.
    # Keep this fixture bound to the current production forwarding method.
    write("NotchSectionScrollRoute.swift", "import AppKit\nextension NotchSectionPagingTests {\nfinal class Service: State {\n"
          + declaration(notch, "    private func handleScroll(").replace("    private ", "    ", 1)
          + "}\n}\n")
    write("NotchClipboardNotice.swift", "import Foundation\nextension NotchClipboardNoticeTests {\nfinal class Service: State {\n"
          + declaration(notch, "    private func startClipboardMonitoring()").replace("private func", "func", 1)
          + declaration(notch, "    private func pollClipboardMonitoring(").replace("private func", "func", 1)
          + declaration(notch, "    private func stopClipboardMonitoring()").replace("private func", "func", 1)
          + declaration(notch, "    func noteOwnClipboardChange(")
          + "}\n}\n")
    write("NotchMascotHiding.swift", "import CoreGraphics\nimport Foundation\n"
          + "extension NotchMascotHidingContract {\nfinal class Service: State {\n"
          + "".join(declaration(notch, prefix).replace("    fileprivate ", "    ", 1).replace("    private ", "    ", 1)
                    for prefix in ["    fileprivate func syncMascotHiding(", "    fileprivate func noteMascotStirred()",
                                   "    private func scheduleMascotTuck(", "    private func tuckMascotIfQuiet(",
                                   "    private func stageMascotTuck()", "    private func untuckMascot()"])
              .replace("    func noteMascotStirred()", "    override func noteMascotStirred()")
              .replace("NotchMascotSupport.hidesWhenIdle()", "hidesWhenIdle")
              .replace("CACurrentMediaTime()", "mediaTime()")
          + "}\n}\n")
    write("NotchKeyMonitor.swift", "import Foundation\nextension NotchKeyMonitorTests {\nfinal class Service: State {\n"
          + declaration(notch, "    private func installEventMonitors()").replace("private func", "func", 1)
          + declaration(notch, "    private func dismissForOutsideClick()").replace("private func", "func", 1)
          + declaration(notch, "    private var quickLookStandsBeside: Bool {").replace("private var", "var", 1)
          + declaration(notch, "    private func pointerOverQuickLook(").replace("private func", "func", 1)
          + declaration(notch, "    func windowForQuickLook()").replace("NSWindow?", "Panel?", 1)
          + "}\n}\n")
    write("NotchCommandBarHeight.swift", "import Foundation\nextension NotchCommandBarHeightTests {\nfinal class Service: State {\n"
          + declaration(notch, "    fileprivate func commandBarDidClose()").replace("fileprivate func", "func", 1)
          + declaration(notch, "    func updateCommandBarHeight(")
          + "}\n}\n")
    write("NotchPresentationRefresh.swift", "import AppKit\nimport Foundation\nimport Combine\nimport SwiftUI\n"
          + "extension NotchPresentationRefreshContract {\nfinal class Service: State {\n"
          + "let deferredCapturePresentation = CapturePresentationDeferral()\nfunc fullscreenEnvironmentDidChange() {}\n"
          + "func resignPanelKey() { panel?.resignKey() }\n"
          + "func openDefault(takeFocus: Bool = true) { open(takeFocus: takeFocus) }\n"
          + "func hover(_ entered: Bool) {\n"
          + "inside = windowHost?.containsHover(NSEvent.mouseLocation) == true\n"
          + "hoverState.update(pointerInside: inside)\n}\n"
          + "".join(declaration(notch, prefix).replace("    private ", "    ", 1) for prefix in [
              "    private func missionControlDidRestore()",
              "    func deferCaptureUntilMissionControlRestores(", "    func cancelDeferredCapturePresentation(",
              "    func resumeDeferredCaptureIfReady()"])
          + declaration(notch, "    private var hiddenUntilHover:").replace("private var", "var", 1)
              .replace("NotchSupport.hiddenShowsActivity()", "hiddenShowsActivity")
          + declaration(notch, "    private var hiddenAtRestInFullscreen:").replace("private var", "var", 1)
          + declaration(notch, "    var acceptsUserInteraction:")
          + declaration(notch, "    var acceptsSystemFeedback:")
          + declaration(notch, "    var acceptsCapturePresentation:")
          + declaration(notch, "    var showsSystemFeedback:")
              .replace("NotchSupport.hiddenShowsActivity()", "hiddenShowsActivity")
          + declaration(notch, "    var acceptsIndicators:")
          + declaration(notch, "    var showsIndicators:")
              .replace("NotchSupport.hiddenShowsActivity()", "hiddenShowsActivity")
          + declaration(notch, "    private func canHostMascotVisit(").replace("private func", "func", 1)
          + declaration(notch, "    var usesGlassSurface:")
          + declaration(notch, "    var lingeringMusic:")
          + declaration(notch, "    var expandedGeometry:").replace("var expandedGeometry", "override var expandedGeometry", 1)
          + declaration(notch, "    private var playerToggleCount:")
          + "var pendingFullscreenTransition: Bool?\n"
          + declaration(notch, "    private func compactMusicTransition(").replace("private func", "func", 1)
          + declaration(notch, "    private func rememberPresentedMusic(").replace("private func", "func", 1)
          + declaration(notch, "    private func switchCompactSelection(").replace("private func", "func", 1)
          + declaration(notch, "    func refreshPresentation(")
              .replace("NotchSupport.coversMenus()", "UserDefaults.standard.coversMenus")
              .replace("        noteTimerActivityStart()\n", "")
          + declaration(notch, "    private func applyMenuSpace(").replace("private func", "func", 1)
          + declaration(notch, "    func presentCapture(")
              .replace("content: AnyView, actions: AnyView? = nil", "content: Bool, actions: Bool? = nil")
              .replace("NotchSupport.routesCapturePreviews()", "routesCaptures")
              .replace("selected == .hub\n                && LatticeHubService.shared.activeUtility == .recentCaptures", "opensCaptureFromHubHistory")
          + declaration(notch, "    func updateCaptureHeight(")
          + declaration(notch, "    func removeCapture(")
          + declaration(notch, "    func showCaptureHistory()")
          + declaration(notch, "    private func clearCapture(")
          + declaration(notch, "    private func detachCaptureIfClosingOnCollapse(")
          + "}\n}\nextension NotchPresentationRefreshContract.Host {\n"
          + "typealias NotchContentTransition = NotchPresentationRefreshContract.NotchContentTransition\n"
          + "typealias NSWorkspace = NotchPresentationRefreshContract.NSWorkspace\n"
          + declaration(canvas, "    private func recordMissionControlRequest(").replace("private func", "func", 1)
          + declaration(canvas, "    func hide(animated:").replace("        guard isPresented", "        hideAnimations.append(animated)\n        guard isPresented", 1)
          + declaration(canvas, "    func present(size:").split("        // Choosing the capsule")[0]
          + "        performNativePresent(size: size, geometry: geometry, animated: animated, transitionContent: transitionContent, "
          + "quickAccess: quickAccess, revealFromHidden: revealFromHidden, hideWhenSettled: hideWhenSettled, usesGlass: usesGlass, steady: steady)\n    }\n#sourceLocation()\n"
          + declaration(canvas, "    func setMouseEventsIgnored(")
          + declaration(canvas, "    private func restoreFromMissionControl(").replace("private func", "func", 1)
          + declaration(canvas, "    private func completeMissionControlConcealment(").replace("private func", "func", 1)
          + "}\n")
    metric_view = "Sources/Lattice/UI/MenuPanel/MetricDetailView.swift"
    renderer = "Sources/Lattice/App/MenuBarRenderer.swift"
    # Keep the battery branch and its real drawing path intact; unrelated
    # monitor readings are outside this isolated warning-color contract.
    battery_segments = declaration(renderer, "    private static func blockSegments(")
    prefix, switch, cases = battery_segments.partition("            switch metric {\n")
    _, battery_case, rest = cases.partition("            case .battery, .batteryTemperature:\n")
    battery_body, next_case, _ = rest.partition("            case .batteryTime:\n")
    if not switch or not battery_case or not next_case:
        raise ValueError("Expected the battery branch in blockSegments")
    for line in ["        let usesBars = appearance == .bars\n",
                 "        let combinesCPU = appearance.allowsCombinedTemperatures\n"
                 "            && UserDefaults.standard.bool(forKey: DefaultsKey.menuBarCombineCPU)\n",
                 "        let combinesGPU = appearance.allowsCombinedTemperatures\n"
                 "            && UserDefaults.standard.bool(forKey: DefaultsKey.menuBarCombineGPU)\n",
                 "        var renderedCPU = false\n", "        var renderedGPU = false\n"]:
        if line not in prefix:
            raise ValueError("Expected the unrelated activity state in blockSegments")
        prefix = prefix.replace(line, "")
    battery_segments = (prefix + switch + battery_case + battery_body
                        + "            }\n        }\n        return blockJoined(groups, style: style)\n    }\n#sourceLocation()\n")
    battery_warning = declaration(renderer, "    private static func batteryWarning(")
    connection = "externalConnected: power?.externalConnected ?? false)"
    if connection not in battery_warning:
        raise ValueError("Expected the battery warning's power connection")
    battery_warning = battery_warning.replace(connection, connection[:-1] + ", in: ReviewDefaults.current)")
    spacing = "Sources/Lattice/App/MenuBarSpacingSupport.swift"
    write("MenuBarBatteryWarning.swift", "import AppKit\nextension MenuBarBatteryWarningTests {\n"
          + declaration("Sources/Lattice/Services/SystemMonitor/SystemMonitor.swift", "enum MemoryPressure {")
          + declaration("Sources/Lattice/Services/Metrics/MonitorLevel.swift", "enum MonitorLevel:")
          + declaration("Sources/Lattice/Services/Metrics/PowerSampler.swift", "struct PowerReading {")
          + declaration(renderer, "enum MenuBarSegment {")
          + declaration(renderer, "enum MenuBarBlockStyle {")
          + "".join(declaration(spacing, prefix).replace("UserDefaults.standard", "ReviewDefaults.current!")
                    for prefix in ["enum MenuBarMetricSpacing:", "enum MenuBarMetricAppearance:"])
          + "}\nextension MenuBarBatteryWarningTests.Renderer {\n"
          + (battery_segments + battery_warning).replace("private static", "static")
              .replace("UserDefaults.standard", "ReviewDefaults.current!")
          + "".join(declaration(renderer, prefix).replace("private static", "static")
                    .replace("UserDefaults.standard", "ReviewDefaults.current!") for prefix in [
                        "    static func attributed(", "    private static func metricBlockAttachment(",
                        "    private static func metricBlockImage(", "    private static func batteryBlockAttachment(",
                        "    private static func batteryBlockImage(", "    private static func blockImageCost(",
                        "    private static func dynamicTextAttributes(", "    static func nsColor(for warning:",
                        "    static func nsColor(for pressure:", "    private static func temperatureCompact(",
                        "    private static func temperatureLabel(", "    private static func combinedComponentValue("])
          + "}\n")
    metric_cases = "\n".join(line for line in declaration(metric_view, "enum MetricDetailKind:").splitlines()
                             if line.startswith("    case "))
    menu_metric_cases = "\n".join(line for line in declaration(renderer, "enum MenuBarMetric:").splitlines()
                                  if line.startswith("    case "))
    # toggle() fits on one line, which declaration() cannot bound.
    toggle = [line for line in (ROOT / notch).read_text().splitlines(keepends=True)
              if line.startswith("    func toggle() {")]
    if len(toggle) != 1 or not toggle[0].rstrip().endswith("}"):
        raise ValueError("Expected a one-line toggle() in NotchService")
    write("NotchDestinations.swift", "import SwiftUI\n\nextension NotchDestinationContract {\n"
          + "enum MetricDetailKind: String {\n" + metric_cases + "\n}\n"
          + "enum MenuBarMetric: String, CaseIterable {\n" + menu_metric_cases + "\n"
          + declaration(renderer, "    var feature: AppFeature")
          + declaration(metric_view, "    var detailKind:") + "}\n"
          + "final class Service: State {\n"
          + "func syncWithPreferences() { presentationSyncs += 1; refreshModules(); syncVisibleConsumers(); NotchTimerService.shared.syncWithPreferences() }\n"
          + availability_declaration(notch, "    private func metricIsAvailable(")
          + declaration(notch, "    private func refreshModules(")
              .replace("NotchSupport.modules()", "NotchSupport.modules(in: ReviewDefaults.current)")
          + declaration(notch, "    func open(_ module:")
              .replace("NotchSupport.isEnabled()", "NotchSupport.isEnabled(in: ReviewDefaults.current)")
          + declaration(notch, "    private func bringInPage(")
          + "func removeHoverExitMonitors() {}\n"
          + "func takeSystemPillBeforeOpening() {}\n"
          + "func clearHoverForOpening() {}\n"
          + declaration(notch, "    func showScratchpad(")
              .replace("NotchSupport.routesScratchpad()", "NotchSupport.routesScratchpad(in: ReviewDefaults.current)")
          + declaration(notch, "    func showClipboard(")
              .replace("NotchSupport.routesClipboardWindow()", "NotchSupport.routesClipboardWindow(in: ReviewDefaults.current)")
          + declaration(notch, "    func showSnippets(")
              .replace("NotchSupport.routesSnippetsWindow()", "NotchSupport.routesSnippetsWindow(in: ReviewDefaults.current)")
          + declaration(notch, "    func openQuickPanel(")
              .replace("NotchSupport.routesQuickPanel()", "NotchSupport.routesQuickPanel(in: ReviewDefaults.current)")
          + declaration(notch, "    func openShelf(")
              .replace("NotchSupport.routesShelf()", "NotchSupport.routesShelf(in: ReviewDefaults.current)")
          + declaration(notch, "    func resignPanelKey()")
          # Explore gallery was retired; no toggleSections production method.
          + declaration(notch, "    private func stepBack()").replace("private func", "func", 1)
          + declaration(notch, "    func setPageLayer(")
          + declaration(notch, "    var defaultDestination:")
              .replace("UserDefaults.standard", "ReviewDefaults.current!")
          + declaration(notch, "    var reopeningDestination:")
              .replace("UserDefaults.standard", "ReviewDefaults.current!")
          + declaration(notch, "    func applyHubOpeningDestination()")
          + declaration(notch, "    func openDefault(")
          + declaration(notch, "    func openActivity(")
              .replace("UserDefaults.standard", "ReviewDefaults.current!")
          + declaration(notch, "    func openCountdownEvent()")
          + declaration(notch, "    var reopeningModule:")
          + declaration(notch, "    private func updateSession(").replace("private func", "func", 1)
              .replace("AppFeature.mixer.isAvailable", "AppFeature.mixer.isAvailable(in: ReviewDefaults.current)")
          # The press handler the initializer installs, run on demand.
          + declaration(notch, "    private init() {").replace("    private init()", "    func installHotkey()", 1)
          + declaration(notch, "    func toggleFromShortcut()") + toggle[0]
          + declaration(notch, "    private func syncShortcut()").replace("private func", "func", 1)
              .replace("NotchSupport.holdsShortcut()", "NotchSupport.holdsShortcut(in: ReviewDefaults.current)")
          + "}\n}\n")
    write("ShelfDropRouting.swift", "import AppKit\nimport SwiftUI\n\nextension ShelfDropRoutingContract {\n"
          + declaration(canvas, "struct NotchFileDropActions {")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "struct NotchMediaSession:")
          + declaration("Sources/Lattice/Services/Notch/NotchAppDrop.swift", "enum NotchAppDrop:")
          + "final class ShelfService: ShelfState {\nstatic var shared = ShelfService()\n"
          + declaration(shelf, "    func acceptDrop(pasteboard:")
          + declaration(shelf, "    func accept(draggingInfo:")
          + declaration(shelf, "    private func noteAcceptedDrop(")
          + declaration(shelf, "    func fileURLs(from")
          + declaration(shelf, "    private func unique(")
          + "}\nfinal class NotchFileToolsService: FileToolsState {\nstatic var shared = NotchFileToolsService()\n"
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    var offersMediaDrop:")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    var canAcceptMediaDrop:")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    func mediaDropContent(")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    func openMediaDrop(")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    func updateMediaHeight(")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    func hideMedia(")
          + declaration("Sources/Lattice/Services/Notch/NotchFileToolsService.swift", "    func showMedia(")
          + "}\nfinal class Notch: NotchState {\n"
          + declaration(notch, "    func canAcceptFileDrop(")
          + declaration(notch, "    var canDropOnShelf:")
          + declaration(notch, "    func beginFileDrop(")
          + declaration(notch, "    func updateFileDrop(")
          + declaration(notch, "    func endFileDrop(")
          + declaration(notch, "    private func clearFileDrop(")
          + declaration(notch, "    private func scheduleFileDrop(").replace("private func", "func", 1)
          + declaration(notch, "    private func beginPendingFileDrop(").replace("private func", "func", 1)
          + declaration(notch, "    private func inOnePass<T>(")
          + declaration(notch, "    func accept(_ pasteboard:")
          + "}\nfinal class Canvas {\nvar acceptingDrag = false\n"
          + "var dropActions: NotchFileDropActions?\n"
          + "var visibleRect = CGRect(x: 0, y: 0, width: 440, height: 400)\n"
          + "func convert(_ point: CGPoint, from: Int?) -> CGPoint { point }\n"
          + "func containsVisiblePoint(_ point: CGPoint) -> Bool { visibleRect.contains(point) }\n"
          + declaration(canvas, "    func beginDrop(")
          + declaration(canvas, "    func finishDrop(")
          + declaration(canvas, "    override func draggingUpdated(").replace("override func", "func", 1)
          + declaration(canvas, "    override func draggingExited(").replace("override func", "func", 1)
          + declaration(canvas, "    override func performDragOperation(").replace("override func", "func", 1)
          + "}\nfinal class DragHold: DragHoldState {\n"
          + declaration(notch, "    private var heldDrag = false {").replace("private var", "var", 1)
          + "}\nfinal class GlassHost: GlassHostState {\n"
          + declaration(canvas, "    private func prepareGlass(").replace("private func", "func", 1)
              .replace(".now() + 1)", ".now() + 0.01)").replace(".now() + 0.3)", ".now() + 0.01)")
          + "}\n}\n")
    write("ShortcutsExpansion.swift", "import SwiftUI\n\nextension FeatureCatalogTests {\n"
          + "final class Expansion { var features: [String: Set<AppFeature>] = [:] }\n"
          + "struct ShortcutsPage {\nlet state: Expansion\n"
          + "var expandedFeatures: [String: Set<AppFeature>] { get { state.features } nonmutating set { state.features = newValue } }\n"
          + declaration("Sources/Lattice/UI/Settings/ShortcutsSettings.swift", "    private func expansionBinding(").replace("private func", "func", 1)
          + "}\n}\n")
    settings_card = "Sources/Lattice/UI/Settings/SettingsCard.swift"
    input_slider = "Sources/Lattice/UI/Settings/SettingsValueSlider.swift"
    status_dot = "Sources/Lattice/UI/Settings/SettingsStatusDot.swift"
    write("InputSettingsControls.swift", "import AppKit\nimport SwiftUI\n\nextension InputSettingsControlTests {\n"
          + "struct SheetCaption { let caption: String\nstruct Language { let language: AppLanguage }\nlet l10n: Language\n"
          + declaration("Sources/Lattice/UI/Settings/AppListSheet.swift", "    private var punctuatedCaption:").replace("private var", "var", 1)
          + "}\n"
          + declaration(status_dot, "struct SettingsFeatureStatus")
          + declaration(status_dot, "final class HoverHintView:")
          + declaration(status_dot, "struct StatusTooltip:")
          + declaration(status_dot, "struct SettingsStatusDot:")
          + "struct SuperKeyOptions { let superKeyEnabled: Bool; let superKeyStatus: SettingsFeatureStatus\n"
          + declaration("Sources/Lattice/UI/Settings/KeyboardSuperKeySettings.swift", "    var superKeyOptionsDisabled:")
          + "}\n"
          + "final class Capture {\nvar isCapturing = false\nstatic var isCaptureActive = false\nvar lastInputSeen: Int64?\nvar syncCount = 0\nfunc syncWithPreferences() { syncCount += 1 }\n"
          + declaration("Sources/Lattice/Services/MouseButtons/MouseButtonShortcutService.swift", "    func setCapturing(")
          + "}\n"
          + declaration(input_slider, "struct SettingsValueSlider:")
          + declaration(settings_card, "struct SettingsControlRow<")
          + "final class LightState { var keyboardLightLevel: Float? = 0; var keyboardLightEnabled: Bool? = false; var keyboardLightSaturated: Bool = false\n"
          + "func setKeyboardLightLevel(_ value: Float) { keyboardLightLevel = value; keyboardLightEnabled = value > 0 }\n"
          + "func setKeyboardLightEnabled(_ value: Bool) { keyboardLightEnabled = value; keyboardLightLevel = value ? 1.0 : 0.0 }\n"
          + "func keyboardLightDragChanged(_ editing: Bool) {}\n}\n"
          + "struct LightControl: View { let brightness: LightState\nstruct Language { var language: AppLanguage = .enUS }; let l10n = Language()\n"
          + "var body: some View { keyboardLightSlider }\n"
          + declaration("Sources/Lattice/UI/Settings/KeyboardLightSettings.swift", "    var keyboardLightSlider:")
          + "}\n"
          + declaration(input_slider, "private struct NativeSettingsSlider:")
          + declaration(input_slider, "private final class TrackingSettingsSlider:")
          + "}\n")
    text_inset = next(line for line in (ROOT / settings_card).read_text().splitlines()
                      if line.startswith("let settingsRowTextInset:"))
    # The Features page's wording and route live outside the tests, so the
    # row's copy speaks the feature's name and goes nowhere.
    feature_row = declaration(settings_card, "struct SettingsFeatureSwitchRow")
    for call, stand_in in [("feature.enableReason(l10n)", "feature.rawValue"), ("feature.showInFeatures()", "_ = feature")]:
        if call not in feature_row:
            raise ValueError(f"Expected {call!r} in SettingsFeatureSwitchRow")
        feature_row = feature_row.replace(call, stand_in)
    write("NotchSettingsChoice.swift", "import SwiftUI\n" + text_inset + "\n\nextension NotchSettingsChoiceTests {\n"
          + "struct MenuBarGlyph: View { var body: some View { EmptyView() } }\n"
          + "final class FeatureRuntime: ObservableObject {\nstatic let shared = FeatureRuntime()\nvar installed = true\n"
          + "func isAvailable(_ feature: AppFeature) -> Bool { installed }\n}\n"
          + declaration(settings_card, "struct SettingsCard<")
          + declaration("Sources/Lattice/UI/Settings/ExperimentalBadge.swift", "struct ExperimentalBadge:")
          + declaration("Sources/Lattice/UI/Settings/SettingsStatusDot.swift", "struct SettingsFeatureStatus")
          + declaration("Sources/Lattice/UI/Settings/SettingsStatusDot.swift", "final class HoverHintView:")
          + declaration("Sources/Lattice/UI/Settings/SettingsStatusDot.swift", "struct StatusTooltip:")
          + declaration("Sources/Lattice/UI/Settings/SettingsStatusDot.swift", "struct SettingsStatusDot")
          + declaration(settings_card, "struct SettingsRow<")
          + feature_row
          + declaration(settings_card, "struct SettingsChoiceRow<")
          + declaration(settings_card, "struct SettingsMenuRow<")
          + "struct Destination: View {\nlet language: AppLanguage\nlet title: String\n"
          + "var text: NotchStrings { FeatureStrings.notch(language) }\n"
          + "var editor: NotchEditorStrings { FeatureStrings.notchEditor(language) }\n"
          + 'var body: some View { destination(title, symbol: "tray.full", value: .constant(true)) }\n'
          + declaration("Sources/Lattice/UI/Settings/NotchSettingsBindings.swift", "    func destination(")
          # The clipboard's entry size, its value as Settings stored it.
          + "}\nstruct ClipboardEntrySize: View {\nlet language: AppLanguage\n"
          + "@State var clipboardCardSize = NotchClipboardCardSize.comfortable.rawValue\n"
          + "var size: NotchClipboardSizeStrings { FeatureStrings.notchClipboardSize(language) }\n"
          + "var body: some View {\n"
          + declaration("Sources/Lattice/UI/Settings/NotchSettingsModuleOptions.swift",
                        '                    SettingsChoiceRow(symbol: "rectangle.compress.vertical"')
          + "}\n}\n}\n")
    # The clipboard page's size, keys, pointer and highlight handling, on a page that only keeps their state.
    clipboard_view = "Sources/Lattice/UI/Notch/NotchClipboardView.swift"
    write("NotchClipboardPage.swift", "import SwiftUI\nextension NotchClipboardPageTests {\n"
          + "@MainActor final class Page {\nstruct ClipboardHistoryEntry {\nlet id: UUID\nvar text = \"\"\nvar isPinned = false\n"
          + "var cardPreview: String { HistoryEntry(text: text).cardPreview }\n}\n"
          + "var preview = false\nvar reduceMotion = true\nvar cardSize = NotchClipboardCardSize.compact.rawValue\n"
          + "var hoveredID: UUID?\nvar expandedID: UUID?\n"
          + "var dwell: (id: UUID, task: Task<Void, Never>)?\nvar closing: (id: UUID, task: Task<Void, Never>)?\n"
          + "var entries: [ClipboardHistoryEntry] = []\nvar highlightedID: UUID?\nvar keysMoved = false\n"
          + "var query = \"\"\nvar searchOpen = false\nvar searching = false\nvar activated: [UUID] = []\n"
          + "func activate(_ entry: ClipboardHistoryEntry) { activated.append(entry.id) }\n"
          # The list the page scrolls, which only records where it was asked to go.
          + "var size = CGSize(width: 504, height: 180)\n"
          + "final class ScrollViewProxy {\nvar scrolls: [(id: UUID, anchor: UnitPoint?)] = []\n"
          + "func scrollTo(_ id: UUID, anchor: UnitPoint? = nil) { scrolls.append((id, anchor)) }\n}\n"
          + "".join(declaration(clipboard_view, prefix).replace("    private ", "    ", 1) for prefix in [
              "    private func appeared()", "    private func queryChanged(",
              "    private var comfortable: Bool {", "    private var rowHeight: CGFloat {", "    private func hover(",
              "    private func openSearch()", "    private func closeSearch()", "    private func handleKey(",
              "    private func openText(", "    private func searchHighlight(", "    private func follow(",
              "    private func thumbnail<"])
          + "}\n}\n")
    media_workspace = "Sources/Lattice/UI/Media/MediaWorkspaceView.swift"
    write("MediaWorkspaceLayout.swift", "import AppKit\nimport SwiftUI\nimport UniformTypeIdentifiers\n"
          + "extension MediaWorkspaceLayoutTests {\n"
          + "struct Workspace: View {\nlet compact = true\n@ObservedObject var fixture: Fixture\n"
          + "let onContentHeightChange: ((CGFloat) -> Void)?\n"
          + "var scrollsContent = true\n"
          + "var header: some View { Color.clear.frame(height: 22) }\n"
          + "var toolPicker: some View { Color.clear.frame(height: 24) }\n"
          + "var content: some View { Color.clear.frame(height: fixture.height) }\n"
          + "var body: some View { layout }\n"
          + declaration(media_workspace, "    @ViewBuilder private var layout:")
          + declaration(media_workspace, "    private var workspaceContent:")
          + "}\nstruct Input: View {\nlet acceptsDirectDrops: Bool\nvar fixture = DropFixture()\n@State var isDropTargeted = false\n"
          + "var inputSelector: some View { Color.clear.frame(width: 300, height: 70) }\n"
          + "var workspace: DropFixture { fixture }\nvar media: DropFixture { fixture }\n"
          + "var selectedTool: MediaTool { fixture.tool }\nvar isRunning: Bool { fixture.running }\n"
          + "func setInputs(_ urls: [URL]) { fixture.inputs = urls }\n"
          + "typealias AppFeature = ShelfDropRoutingContract.AppFeature\n"
          + declaration(media_workspace, "    private var inputTypes:")
          + declaration(media_workspace, "    private func acceptDrop(").replace("private func", "func", 1)
          + "var body: some View { inputDropTarget }\n"
          + declaration(media_workspace, "    @ViewBuilder private var inputDropTarget:")
          + "}\nstruct ToolPicker {\nlet fixture: Selection\nlet onToolChange: (() -> Void)?\n"
          + "var selectedTool: MediaTool { get { fixture.tool } nonmutating set { fixture.tool = newValue } }\n"
          + declaration(media_workspace, "    private var selectedToolBinding:").replace("private var", "var", 1)
          + "}\nfinal class FileView: HeightState {\n"
          + declaration("Sources/Lattice/UI/Notch/NotchFilesView.swift", "    private func mediaHeightChanged(").replace("private func", "func", 1)
          + "}\n}\n")
    write("MediaDialogHost.swift", "import AppKit\n\nextension MediaDialogHostContract {\nenum Dialogs {\n"
          + "static var panelModalActive = false\n"
          + declaration(media_workspace, "    private static func runPanelModal(").replace("private static", "static", 1)
          + "}\n}\n")
    write("RecorderExportChip.swift", "import AppKit\nimport SwiftUI\n\nextension RecorderExportChipTests {\n"
          + "struct Chip: View {\n@ObservedObject var model: Model\nlet strings = Strings()\n"
          + "var exportProgressLabel: String { strings.exportingLabel }\n"
          + "var body: some View { exportProgressChip }\n"
          + declaration("Sources/Lattice/UI/Recorder/RecorderEditorView.swift", "    private var exportProgressChip:")
          + "}\n}\n")
    switcher = "Sources/Lattice/UI/Switcher/SwitcherView.swift"
    switcher_service = "Sources/Lattice/Services/Switcher/AppSwitcher.swift"
    write("SwitcherScroll.swift", "import AppKit\nimport SwiftUI\n"
          + "extension SwitcherScrollContract {\nstruct Strip: View {\n"
          + "@ObservedObject var switcher: Model\n"
          + "var instantSelection = false\n"
          + "var suppressesAnimation: Bool { instantSelection }\n"
          + "var body: some View {\nif selectedWindow != nil {\nlet appWindows = selectedAppWindows\n"
          + declaration(switcher, "                    ScrollViewReader { proxy in")
          + "}\n}\n"
          + declaration(switcher, "    private var selectedWindow:")
          + declaration(switcher, "    private var selectedAppWindows:")
          + declaration(switcher, "    private func revealSelection(")
          + "}\n}\nextension SwitcherScrollContract.Model {\n"
          + "func search(_ query: String) { searchQuery = query; applySearchFilter(preferredItemID: selectedItemID) }\n"
          + declaration(switcher_service, "    private var selectedItemID:")
          + declaration(switcher_service, "    private func applySearchFilter(")
          + "}\n")
    write("SwitcherSearchLayout.swift", "import AppKit\nimport SwiftUI\n"
          + "extension SwitcherSearchLayoutTests {\n"
          + declaration(switcher_service, "struct SwitcherGrid:")
          + declaration(switcher, "private enum SwitcherIconStyle {").replace("private enum", "enum", 1)
          + "}\nextension SwitcherSearchLayoutTests.Model {\n"
          + "typealias SwitcherGrid = SwitcherSearchLayoutTests.SwitcherGrid\n"
          + "".join(declaration(switcher_service, prefix).replace("private ", "", 1)
                    for prefix in ["    private var currentPanelSize:", "    var searchTopInset:"])
          + "}\nextension SwitcherSearchLayoutTests.Host {\n"
          + "".join(f"typealias {name} = SwitcherSearchLayoutTests.{name}\n"
                    for name in ["SwitcherGrid", "HUDBackdrop", "SwitcherGlassBackdrop", "SwitcherIconStyle",
                                 "SwitcherIconRowSurface", "SwitcherSearchCaret"])
          + declaration(switcher, "    var body: some View {", scope="struct SwitcherView: View {")
              .replace("    var body:", "    @ViewBuilder var body:", 1)
          + "".join(declaration(switcher, prefix).replace("private ", "", 1)
                    for prefix in ["    private var standardPanel:", "    private var iconRowPanel:",
                                   "    private var iconRowPanelSize:"])
          + declaration(switcher, "    private var searchChip:").replace("    private var", "    @ViewBuilder var", 1)
          + "}\n")
    service = "Sources/Lattice/Services/LatticeHub/LatticeHubService.swift"
    item_file = "Sources/Lattice/Services/LatticeHub/LatticeHubItem.swift"
    monitors_file = "Sources/Lattice/Services/LatticeHub/LatticeHubMonitors.swift"
    view = "Sources/Lattice/UI/LatticeHub/LatticeHubMetadata.swift"
    panel_layout = (ROOT / "Sources/Lattice/UI/MenuPanel/PanelLayout.swift").read_text()
    protocol = next(line for line in panel_layout.splitlines() if line.startswith("protocol PanelOrderItem:"))
    write("LatticeHubBodies.swift", "import AppKit\nimport Foundation\nimport SwiftUI\nimport Carbon.HIToolbox\n" + protocol + "\n\nextension LatticeHubContract {\n"
          + declaration(item_file, "enum LatticeHubItem:")
          + "final class RecentCaptureService {\nstatic let shared = RecentCaptureService()\nfunc showHistoryWindow(origin: CapturePresentationRouting.Origin = .floatingWindow) { events.append(\"recentCaptures.showHistoryWindow\") }\n}\n"
          + "final class Launcher {\nvar isEditing = false\nvar activeUtility: LatticeHubItem?\nvar recentUtility: LatticeHubItem? { nil }\nvar isPinned = false\nvar keepsSurfaceOpenOnOutsideClick = false\nvar effectivelyPinned: Bool { isPinned || keepsSurfaceOpenOnOutsideClick }\nvar isVisible = false\n"
          + "var hubIslandPage = 0\nvar opensUtilityDirectly = false\n"
          + "var stayAwakeOptionsPresented = false\nvar editingOptionsItem: LatticeHubItem?\nvar selectedIndex: Int?\nvar keyboardIndex: Int?\nvar navigationToken = UUID()\nvar lastKeyboardActionTimestamp: TimeInterval = 0\nvar presentationID = UUID()\nvar typeaheadBuffer = \"\"\nvar typeaheadTimestamp: TimeInterval = 0\nstatic let typeaheadCooldown: TimeInterval = 0.8\n"
          + "var candidates: [LatticeHubItem] = LatticeHubItem.allCases\n"
          + "var visibleItems: [LatticeHubItem] { candidates.filter { $0.isAvailable(in: ReviewDefaults.current) } }\n"
          + 'func hide() { events.append("hide") }\nfunc openSettings() { events.append("openSettings") }\nfunc closeUtility() { activeUtility = nil }\n'
          + availability_declaration(service, "    func run(_ item: LatticeHubItem)")
          + availability_declaration(service, "    private func hideThenOpen(")
          + declaration("Sources/Lattice/Services/LatticeHub/LatticeHubPresentation.swift", "    func prepareForPresentation()")
          + availability_declaration("Sources/Lattice/Services/LatticeHub/LatticeHubPresentation.swift", "    func refreshAvailability()")
          + declaration(service, "    func clampSelection()")
          + declaration(service, "    func activateSelection()")
          + declaration(service, "    func activate(at index:")
          + declaration(service, "    func moveSelection(")
          + declaration(service, "    func advanceSelection(")
          + declaration(service, "    func clearTypeahead()")
          + declaration(service, "    func handleTypeahead(")
          + declaration(service, "    func select(")
          + declaration(monitors_file, "    func handlePanelKey(")
          + declaration(monitors_file, "    static func digitIndex(")
          + "}\nstruct Tile {\nvar recorder = State()\n"
          + declaration(view, "    func icon(for item: LatticeHubItem)")
          + "}\n}\n")
    def page_service_body(path, prefix):
        return declaration(path, prefix).replace("UserDefaults.standard", "ReviewDefaults.current!").replace(
            "AppFeature.textSnippets.isAvailable", "AppFeature.textSnippets.isAvailable(in: ReviewDefaults.current!)").replace(
            "AppFeature.quickLauncher.isAvailable", "AppFeature.quickLauncher.isAvailable(in: ReviewDefaults.current!)").replace(
            "AppFeature.clipboardHistory.isAvailable", "AppFeature.clipboardHistory.isAvailable(in: ReviewDefaults.current!)")
    write("PermissionPortalRefresh.swift", "import Foundation\nextension PermissionPortalRefreshTests {\nfinal class Portal: State {\n"
          + declaration("Sources/Lattice/UI/PermissionsPortalSections.swift", "    private func refreshAutomation()")
              .replace("private func", "func", 1) + "}\n}\n")
    write("PermissionResetDialog.swift", "import Foundation\nextension PermissionResetStateTests {\nfinal class DialogPresenter: DialogState {\n"
          + declaration("Sources/Lattice/UI/Settings/PermissionResetSettingsRow.swift", "    private func makePermissionAlert(")
              .replace("private func", "func", 1).replace("NSAlert", "Alert")
          + declaration("Sources/Lattice/UI/Settings/PermissionResetSettingsRow.swift", "    private func confirmReset()")
              .replace("private func", "func", 1)
          + declaration("Sources/Lattice/UI/Settings/PermissionResetSettingsRow.swift", "    private func presentRestartIfNeeded()")
              .replace("private func", "func", 1).replace("NSAlert()", "Alert()")
              .replace("            showingRestartDialog = false", "            self.showingRestartDialog = false")
              .replace("            restartAttemptReturned = true", "            self.restartAttemptReturned = true")
              .replace("            presentRestartIfNeeded()", "            self.presentRestartIfNeeded()") + "}\n}\n")
    native_request = declaration("Sources/Lattice/UI/Settings/SettingsPermissionAccess.swift", "    static func request(")
    native_request = native_request.replace("Permissions.shared", "PermissionPortalDispatchTests.Permissions.shared").split("        case .camera, .microphone:")[0] + "        default: completion(.denied)\n        }\n    }\n"
    write("NativePermissionRequest.swift", "import Foundation\nextension PermissionPortalDispatchTests.NativeRequestAdapter {\n"
          + native_request
          + declaration("Sources/Lattice/UI/Settings/SettingsPermissionAccess.swift", "    static func requestWithRecovery(")
          + "}\n")
    permission_row = "Sources/Lattice/UI/PermissionPortalRow.swift"
    portal_methods = declaration(permission_row, "    private func request()", None).replace("private func", "func", 1).replace("_ in requestingMicrophone =", "_ in self.requestingMicrophone =")
    if "    private func finishRequest()" in (ROOT / permission_row).read_text():
        portal_methods += declaration(permission_row, "    private func finishRequest()").replace("private func", "func", 1)
    portal_methods += declaration(permission_row, "    private func openSystemSettings()").replace("private func", "func", 1)
    write("PermissionPortalDispatch.swift", "import Foundation\nextension PermissionPortalDispatchTests {\nfinal class Row: State {\n"
          + portal_methods + "}\n}\n")
    write("PermissionRevocationObserver.swift", "import Foundation\nimport Combine\nimport CoreBluetooth\nextension PermissionRevocationRuntimeTests {\nenum Observer {\n"
          + declaration("Sources/Lattice/App/PermissionRevocationRuntime.swift", "    static func observe()")
              .replace("in: .standard", "in: defaults").replace("defaults: .standard", "defaults: defaults")
          + "}\n}\n")
    snippet_service = "Sources/Lattice/Services/Snippets/SnippetLibraryService.swift"
    write("SnippetDelayedInsertion.swift", "import Foundation\nimport CoreGraphics\nextension SnippetDelayedInsertionTests {\nfinal class Service {\n"
          + page_service_body(snippet_service, "    private func postWhenModifiersReleased(").replace("private func", "func", 1)
          + "}\n}\n")
    clipboard_clear = "Sources/Lattice/Services/Clipboard/ClipboardAutoClearService.swift"
    write("PageOwnedServiceLifecycle.swift", "import Foundation\nextension PageOwnedServiceLifecycleTests {\n"
          + "final class Snippets: PresentationState {\n"
          + page_service_body(snippet_service, "    func syncWithPreferences()")
          + declaration(snippet_service, "    func hide()")
          + page_service_body(snippet_service, "    func show(").split("        reloadSnippets()")[0]
          + "        panel?.isVisible = true\n}\n"
          + page_service_body(snippet_service, "    func insert(_ snippet:").split("        hide()")[0]
          + "        inserted = true\n}\n"
          + "}\nfinal class Clipboard: ClipboardState {\n"
          + page_service_body(clipboard_clear, "    func syncWithPreferences()")
          + declaration(clipboard_clear, "    private func syncObserver(")
          + "}\n}\n")
    write("UtilityActionOwners.swift", "import Foundation\nextension UtilitySettingsTests {\n"
          + declaration("Sources/Lattice/Services/QuickTools/QuickTogglesService.swift", "enum QuickToggleAction:")
              .replace("enum QuickToggleAction:", "enum Action:", 1)
          + "}\n")

    write("PanelMetricColor.swift", "import SwiftUI\n"
          + declaration("Sources/Lattice/UI/Theme.swift", "enum PanelMetricColor {"))

    preview = "Sources/Lattice/Services/QuickTools/ScreenshotQuickPreviewController.swift"
    screen_text = "Sources/Lattice/Services/QuickTools/ScreenTextService.swift"
    write("ScreenTextOutcome.swift", "import Foundation\nimport Vision\n"
          + "extension ScreenTextOutcomeTests {\nenum Service {\n"
          + "".join(declaration(screen_text, prefix) for prefix in
                    ["    enum Outcome:", "    static func outcome(", "    private static func recognizedLines("])
          + "}\n}\n")
    write("ScreenshotOCRControl.swift", "import AppKit\nimport SwiftUI\n"
          + "class NotchService { static let shared = NotchService(); func capturePreviewDragChanged(_ dragging: Bool) {} }\n"
          + "struct CaptureDeleteConfirmationButton: View {\n"
          + "    enum Presentation { case floating, island, history, control }\n"
          + "    let presentation: Presentation\n"
          + "    let title: String\n"
          + "    let action: () -> Void\n"
          + "    var body: some View { Button(title, action: action) }\n"
          + "}\n"
          + "struct FloatingCapturePreviewDragBorder: View { var body: some View { EmptyView() } }\n"
          + declaration(preview, "@objc final class ScreenshotQuickPreviewMenuHelper:")
          + declaration(preview, "private struct ScreenshotIslandDragSurface:").replace("private struct", "struct", 1)
          + declaration("Sources/Lattice/UI/SharedUI.swift", "struct HUDBackdrop:")
          + declaration("Sources/Lattice/UI/SharedUI.swift", "private struct HUDBackdropMaterial:").replace("private struct", "struct", 1)
          + "extension ScreenshotOCRControlTests {\n"
          + declaration(preview, "final class ScreenshotQuickPreviewModel:")
          + declaration(preview, "private struct ScreenshotQuickPreviewView:").replace("private struct", "struct", 1)
          + declaration(preview, "private struct QuickPreviewCenterActions:").replace("private struct", "struct", 1)
          + declaration(preview, "private struct ScreenshotPreviewActionStyle:").replace("private struct", "struct", 1)
          + declaration("Sources/Lattice/UI/Notch/NotchComponents.swift", "struct NotchButtonStyle:")
              # The preview is never in the island's top row.
              .replace("@Environment(\\.notchRoundControls) private var roundControls", "private let roundControls = false")
              .replace("@Environment(\\.notchForeground) private var foreground", "private let foreground = Color.white")
          + "enum ScreenshotQuickPreviewController {\n"
          + declaration(preview, "    enum Action {")
          + declaration(preview, "    fileprivate static func size(").replace("fileprivate", "", 1)
          + "}\n}\n")
    write("ScreenshotExitOrdering.swift", "import Foundation\n\nextension ScreenshotExitOrderingContract {\nfinal class Controller {\n"
          + "enum Tool { case area, recording }\nenum Outcome { case cancelled, region }\n"
          + "var waitingControls: Waiting?\nvar waitingRecordingPanel: Int?\nvar activeTool = Tool.area\n"
          + "var finished = false\nvar selectedWindows: [Int] = []\nvar multiWindowShiftMonitor = Monitor()\n"
          + "var screenCaptureOptions: Options?\nvar keyMonitor: Int?\nvar globalKeyMonitor: Int?\n"
          + "var captureFocus: Focus?\nvar panels = [Window()]\nvar completed = false\n"
          + "func markCapturePending() {}\nfunc completeFinish(_ outcome: Outcome) { completed = true }\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotSelectionController.swift", "    private func retirePanels()").replace("private func", "func", 1)
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotSelectionController.swift", "    private func finish(_ outcome:").replace("private func", "func", 1)
          + "}\n}\n")
    write("ScreenTextCompletion.swift", "import Foundation\n"
          + "extension ScreenTextCompletionTests {\nfinal class ScreenTextService: State {\n"
          + "".join(declaration(screen_text, prefix).replace("private func", "func", 1)
                    for prefix in ["    func copyText(", "    func receiveUnifiedCapture(",
                                   "    private func recognize(", "    func syncWithPreferences()",
                                   "    func suspend()", "    private func cancelSession()",
                                   "    enum Outcome:"])
          + "}\n}\n")
    write("ScreenshotShareCompletion.swift", "import Foundation\n"
          + "extension ScreenshotShareCompletionTests {\nfinal class Controller: State {\n"
          + "".join(declaration(preview, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func performShare(",
                                   "    private func copySharedLink()",
                                   "    private func copyText()"])
          + "}\nfinal class Editor: EditorState {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotEditorController.swift",
                        "    func share(duration:")
          + "}\n@MainActor final class CreationGate: CreationState {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotShareService.swift",
                        "    func createLink(pngData:")
          + "}\n}\n")
    screenshot_service = "Sources/Lattice/Services/QuickTools/ScreenshotService.swift"
    write("ScreenshotShortcutCompletion.swift", "import Foundation\n"
          + "extension ScreenshotShareCompletionTests {\n@MainActor final class LatestCapture: LatestState {\n"
          + "".join(declaration(screenshot_service, prefix).replace("private func", "func", 1)
                    .replace("retainsLatestCapture()", "retainsLatestCapture(in: defaults)")
                    for prefix in ["    private func beginLatestCapture(",
                                   "    private func discardLatestCapture(",
                                   "    private func withholdLatestCapture()", "    private func syncLatestCapture(",
                                   "    func afterAutoCopy("])
          + "}\n}\n")
    write("ScreenshotAutoShelf.swift", "import Foundation\n"
          + "extension ScreenshotAutoShelfTests {\n@MainActor final class Service: State {\n"
          + "".join(declaration(screenshot_service, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func autoShelve(", "    private func unshelve(",
                                   "    private func cancelAutoShelf()"])
          + "}\n}\n")
    write("ScreenshotPreviewHover.swift", "import Foundation\n"
          + "extension ScreenshotPreviewHoverTests {\nfinal class Controller: State {\n"
          + "".join(declaration(preview, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func hoverChanged(", "    private func scheduleAutoDismiss(",
                                   "    private func perform("])
          + "}\nstruct Preview {\nlet embedded: Bool\nlet hoverChanged: (Bool) -> Void\n"
          + declaration(preview, "    private func previewHoverChanged(").replace("private func", "func", 1)
          + "}\n}\n")
    selection = "Sources/Lattice/Services/QuickTools/ScreenshotSelectionController.swift"
    refresh_methods = [
        "    private func screenCaptureToolDidChange()",
        "    private func adoptCapturePolicy(",
        "    private func applySource(",
        "    private func loadLiveLoupeImages()",
        "    private func markCapturePending()",
        "    private func confirmSelectionWithKeyboard()",
        "    private func captureFullDisplayUnderMouse()",
        "    fileprivate func captureFullScreenFromControl(",
        "    private func captureFullDisplay(",
        "    private func repeatLastRegion()",
        "    fileprivate func confirmSelectedWindows()",
        "    fileprivate func toggleSelectedWindow(",
        "    private nonisolated static func runOnMainCommonModes(_ block:",
        "    fileprivate func confirmWindow(",
        "    fileprivate func confirmRegion(",
        "    fileprivate func confirmColor(",
    ]
    write("ScreenshotSelectionRefresh.swift", "import Foundation\nimport AppKit\nimport SwiftUI\n"
          + "extension ScreenshotSelectionRefreshContract.Chooser {\n"
          + declaration(selection, "    fileprivate func setSelectionInProgress(").replace("fileprivate func", "func", 1)
          + declaration(selection, "    fileprivate var acceptsCaptureInput:").replace("fileprivate var", "var", 1)
          + declaration(selection, "    fileprivate var offersFullScreenCapture:").replace("fileprivate var", "var", 1)
          + declaration(selection, "    fileprivate var acceptsWindowClick:").replace("fileprivate var", "var", 1)
          + declaration(selection, "    private var repeatTargetPanel:").replace("private var", "var", 1)
          + declaration(selection, "    fileprivate var offersRepeatLastRegion:").replace("fileprivate var", "var", 1)
          + "".join(declaration(selection, prefix).replace("fileprivate func", "func", 1)
                    .replace("private func", "func", 1).replace("UserDefaults.standard", "ReviewDefaults.current")
                    for prefix in refresh_methods)
          + "}\nextension ScreenshotSelectionRefreshContract.View {\n"
          + declaration(selection, "    func captureToolDidChange()")
          + declaration(selection, "    func refreshFullScreenControlVisibility()")
          + declaration(selection, "    private func pointerIsOverFullScreenControl(").replace("private func", "func", 1)
          + declaration(selection, "    private func pointerIsOverTab(").replace("private func", "func", 1)
          + declaration(selection, "    private func updatePointerHover(").replace("private func", "func", 1)
          + declaration(selection, "    private func fullScreenControlHoverChanged(").replace("private func", "func", 1)
          + declaration(selection, "    private func resetFullScreenControlHover(").replace("private func", "func", 1)
          + "}\n"
          + declaration("Sources/Lattice/UI/Screenshot/PassThroughHostingView.swift",
                        "final class PassThroughHostingView<"))
    write("RecorderCaptureKeyboard.swift", "import Foundation\nimport Carbon.HIToolbox\n\nextension RecorderCaptureKeyboardContract {\n"
          + declaration("Sources/Lattice/Services/Recorder/RecorderPreviewShortcut.swift", "enum RecorderPreviewShortcut {")
          + "final class Preview {\nvar keyMonitor: Any?\nvar closed = false\nvar shownInNotch = true\nlet presentationID = UUID()\n"
          + "var copies = 0\nfunc performCopy() { copies += 1 }\nfunc performDownload() {}\nfunc performSaveAs() {}\n"
          + "func close() { closed = true }\nfunc performQuickLook() {}\nfunc performEdit() {}\n"
          + "func attach(_ panel: NSPanel) { installKeyMonitor(for: panel) }\n"
          + declaration("Sources/Lattice/Services/Recorder/RecorderQuickPreviewController.swift", "    private func installKeyMonitor(for panel:")
          + "}\n}\n")
    write("NotchCaptureKeyboard.swift", "import Foundation\nimport CoreGraphics\nimport Carbon.HIToolbox\n\nextension NotchCaptureKeyboardContract {\n"
          + "final class NotchService {\nstatic var shared = NotchService()\n"
          + "var presentationWindow: NSPanel? = NSPanel()\nvar acceptsSystemFeedback = true\nvar acceptsCapturePresentation = true\n"
          + "var expanded = true\nvar selected = NotchModule.captures\n"
          + "var showingSections = false\nvar showingCommandBar = false\n"
          + "var captureID: UUID?\nvar captureContent: Bool? = true\n"
          + "var panel: NSPanel? { presentationWindow }\nvar islandWindowIDs: Set<CGWindowID> = [1, 2]\n"
          + declaration("Sources/Lattice/Services/Notch/NotchService.swift", "    var protectedWindowIDs:")
          + declaration("Sources/Lattice/Services/Notch/NotchService.swift", "    var captureVisibleWindowIDs:")
          + declaration("Sources/Lattice/Services/Notch/NotchService.swift", "    func isCaptureVisible(")
          + "}\nfinal class Preview {\n"
          + declaration(preview, "    enum Action {")
          + "var keyMonitor: Any?\nvar closed = false\nvar shownInNotch = true\nlet presentationID = UUID()\n"
          + "var actions: [Action] = []\nfunc perform(_ action: Action) { actions.append(action) }\n"
          + "var keyboardDeleteRequests = 0\nfunc confirmDeleteFromKeyboard() { keyboardDeleteRequests += 1 }\n"
          + "func close() { closed = true }\nfunc attach(_ panel: NSPanel) { installKeyMonitor(for: panel) }\n"
          + "func copyText() {}\n"
          + "var quickLookRequests = 0\nfunc showQuickLook() { quickLookRequests += 1 }\n"
          + "var menuRequests: [ScreenshotPreviewMenuAction] = []\nfunc performMenu(_ action: ScreenshotPreviewMenuAction) { menuRequests.append(action) }\n"
          + declaration(preview, "    private func installKeyMonitor(for panel:")
          + "}\nfinal class Selection {\n"
          + "enum ScreenCaptureTool { case area, recording, window, fullScreen }\n"
          + "final class AudioToggle { var enabled = false; func toggle() { enabled.toggle() } }\n"
          + "final class AudioSelection { var systemAudio = AudioToggle(); var microphone = AudioToggle() }\n"
          + "final class Options { var recorderAudio = AudioSelection() }\n"
          + "enum Outcome { case cancelled }\nvar screenCaptureOptions: Options? = Options()\n"
          + "var activeTool = ScreenCaptureTool.area\n"
          + "final class WaitingControls { var panel: NSPanel? }\nvar waitingControls: WaitingControls?\n"
          + "var waitingRecordingPanel: ScreenshotOverlayPanel?\n"
          + 'func startWaitingRecording() { actions.append("start") }\n'
          + "var keyMonitor: Any?\nvar globalKeyMonitor: Any?\nvar spaceIsDown = false\n"
          + "var acceptsWindowClick = true\nvar loupeAcceptsKeyboardActions = false\n"
          + "var actions: [String] = []\nvar draggingPanel: ScreenshotOverlayPanel?\n"
          + "var isPickingColor = false\nvar acceptsCaptureInput = true\nvar hasSelectedWindows = false\nvar offersFullScreenCapture = true\nfunc clearSelectedWindows() {}\nfunc confirmSelectedWindows() {}\n"
          + "var panels: [ScreenshotOverlayPanel] = []\nvar currentPointerLocation: CGPoint?\n"
          + 'func finish(_ outcome: Outcome) { actions.append("cancel") }\n'
          + 'func captureFullDisplayUnderMouse() { actions.append("fullDisplay") }\n'
          + 'func confirmColor(at point: CGPoint, on panel: ScreenshotOverlayPanel) { actions.append("color") }\n'
          + "func panelUnderMouse() -> ScreenshotOverlayPanel? { draggingPanel }\n"
          + 'func repeatLastRegion() { actions.append("repeat") }\n'
          + "func selectCaptureTool(for event: NSEvent) -> Bool { false }\n"
          + "static func isScrollingCaptureKey(_ event: NSEvent) -> Bool { event.keyCode == UInt16(kVK_ANSI_S) }\n"
          + "static func isScreenWatcherKey(_ event: NSEvent) -> Bool { event.keyCode == UInt16(kVK_ANSI_W) }\n"
          + "static func isMicrophoneKey(_ event: NSEvent) -> Bool { event.keyCode == UInt16(kVK_ANSI_M) }\n"
          + "static func isLoupeKey(_ event: NSEvent) -> Bool { false }\n"
          + "static func isCopyColorKey(_ event: NSEvent) -> Bool { false }\n"
          + "static func isNudgeKey(_ event: NSEvent) -> Bool { false }\n"
          + "func toggleScrollingCapture() {}\nfunc toggleScreenWatcher() {}\nfunc toggleLoupe() {}\nfunc copyLoupeColor() {}\n"
          + "func nudgePointer(keyCode: Int, fast: Bool) {}\nfunc attach() { installKeyMonitor() }\n"
          + declaration(selection, "    private static func isRepeatRegionKey(")
          + declaration(selection, "    private static func matchesShortcutKey(")
          + declaration(selection, "    private func confirmSelectionWithKeyboard()")
          + declaration(selection, "    private func installKeyMonitor()")
          + "}\n}\n")
    hop = "Sources/Lattice/Services/Switcher/SpaceHop.swift"
    write("PointerOnDisplay.swift", "import AppKit\n"
          + "extension PointerOnDisplayContract.Bridge {\n"
          + declaration("Sources/Lattice/Services/Switcher/SpaceWindowBridge.swift", "    struct Topology {")
          + "}\nextension PointerOnDisplayContract.Hop {\n"
          + "".join(declaration(hop, prefix).replace("private ", "", 1)
                    for prefix in ["    private enum TravelOutcome {", "    private func start() {",
                                   "    private func stepWithSpaceShortcut()"])
          + "}\nextension PointerOnDisplayContract.Overlay {\n"
          + declaration(selection, "    func refreshGuideVisibility()")
          + "}\nextension PointerOnDisplayContract.Dock {\n"
          + declaration(dock, "    private func isNearDock(").replace("private func", "func", 1)
          + "}\n")

    lyrics = "Sources/Lattice/Services/Notch/NotchLyricsService.swift"
    write("NotchLyricsLifecycle.swift", "import Foundation\nimport UniformTypeIdentifiers\n\nextension NotchLyricsContract {\n"
          + "final class Service {\nvar memory = NotchLyricsMemory()\n"
          + "var lyrics: NotchLyrics? { memory.lyrics }\nvar track: NotchMusicIdentity? { memory.track }\n"
          + "var visible = false\nvar online = false\nvar generation = UUID()\nvar state: State = .idle\n"
          + "var settledAttempt: (track: NotchMusicIdentity, failed: Bool, expires: Date)?\n"
          + "var artistCache: [String: (identity: NotchLyricsSupport.ArtistIdentity?, failed: Bool, expires: Date)] = [:]\n"
          + "var aliasWork: DispatchWorkItem?\nvar lastAliasRequest: TimeInterval = 0\n"
          + "var session: Session?\nvar loads: [NotchMusicIdentity] = []\n"
          + "func load(_ track: NotchMusicIdentity) { loads.append(track); state = .loading; session = Session() }\n"
          + declaration(lyrics, "    func update(playback:")
          + declaration(lyrics, "    func playbackChanged(")
          + declaration(lyrics, "    func hide()")
          + declaration(lyrics, "    func stop()")
          + declaration(lyrics, "    private func cancel()")
          + "}\n}\n")

    write("NotchLyricsLookup.swift", "import Foundation\n\nextension NotchLyricsContract {\n"
          + "final class LookupService {\nvar memory = NotchLyricsMemory()\n"
          + "var lyrics: NotchLyrics? { memory.lyrics }\nvar track: NotchMusicIdentity? { memory.track }\n"
          + "var visible = false\nvar online = false\nvar generation = UUID()\nvar state: State = .idle\n"
          + "var settledAttempt: (track: NotchMusicIdentity, failed: Bool, expires: Date)?\n"
          + "var artistCache: [String: (identity: NotchLyricsSupport.ArtistIdentity?, failed: Bool, expires: Date)] = [:]\n"
          + "var aliasWork: DispatchWorkItem?\nvar lastAliasRequest: TimeInterval = 0\n"
          + "var session: Session?\n"
          + declaration(lyrics, "    func update(playback:")
          + declaration(lyrics, "    func playbackChanged(")
          + declaration(lyrics, "    func retry()")
          + declaration(lyrics, "    func hide()")
          + declaration(lyrics, "    func stop()")
          + declaration(lyrics, "    private func cancel()")
          + declaration(lyrics, "    private func load(")
          + declaration(lyrics, "    private func acceptsResult(")
          + declaration(lyrics, "    private func finish(")
          + declaration(lyrics, "    private func search(")
          + declaration(lyrics, "    private func resolveArtist(")
          + declaration(lyrics, "    private func requestArtistMetadata(")
          + declaration(lyrics, "    private func cacheArtist(")
          + declaration(lyrics, "    private func searchArtist(")
          + "}\n}\n")

    music = "Sources/Lattice/Services/Notch/NotchMusicService.swift"
    write("NotchMusicArtworkReply.swift", "import AppKit\n"
          + "extension NotchMusicArtworkReplyTests {\nfinal class Service: Fixture {\n"
          + "static func artworkPalette(of image: NSImage) -> [NotchArtworkTint] { [] }\n"
          + declaration(music, "    private struct Reading {").replace("private struct", "struct", 1)
          + "func makeReader() -> NotchMusicPipeReader {\nlet requested = generation\n"
          + "var playerArtwork: Data?\nvar cachedArtwork: Data?\nvar cachedImage: NSImage?\n"
          + "var cachedTint: NotchArtworkTint?\nvar cachedPalette: [NotchArtworkTint] = []\n"
          + declaration(music, "        let reader = NotchMusicPipeReader {")
              .replace("NotchMusicService.artworkPalette", "Service.artworkPalette")
          + "return reader\n}\n}\n}\n")
    write("NotchMusicControls.swift", "import AppKit\n\nextension NotchMusicCommandContract {\n"
          + "final class Service {\ntypealias Command = NotchPlaybackCommand\n"
          + "var playback: NotchPlayback?\nvar generation = UUID()\nvar queueRequest: UUID?\n"
          + "var sources: [NotchPlaybackSource] = []\nvar sourceIsAutomatic = true\n"
          + "var artwork: NSObject?\nvar artworkTint: NotchArtworkTint?\nvar artworkGlowPalette: [NotchArtworkTint] = []\n"
          + "func updateArtwork(_ image: NSImage?, tint: NotchArtworkTint?, palette: [NotchArtworkTint] = [], playback: NotchPlayback?) { artwork = image; artworkTint = tint; artworkGlowPalette = palette }\n"
          + "let trackChanges = TrackChanges()\nlet trackEnds = TrackChanges()\nvar gapReading: Reading?\nvar gapWork: DispatchWorkItem?\nfunc updateQueue() {}\n"
          + "func updateAutomation(for playback: NotchPlayback?) {}\nfunc setQueueVisible(_ visible: Bool) { queueVisible = visible }\n"
          + "var queueVisible = true\nvar queueLoading = false\nvar queueActionPending = false\n"
          + "var commandFailed = false\nvar queueActionFailed = false\nvar commandPending = false\n"
          + "var canSeek: Bool { playback?.canSeek == true }\n"
          + "func beginAutomation(_ command: Command, playback: NotchPlayback) -> Bool { false }\nfunc cancelAutomationAction() {}\n"
          + "var process: Process?\nvar input: Pipe?\nlet queue = Scheduler()\n"
          + "lazy var commandWriter = NotchMusicCommandWriter { [queue = self.queue] in queue.async(execute: $0) }\n"
          + "enum UserDefaults { static let standard = Preferences()\n"
          + "final class Preferences { var includeOtherPlayers = false\n"
          + "func bool(forKey key: String) -> Bool { includeOtherPlayers } } }\n"
          + "var wantsPlayback = false\nvar includeOtherPlayers = false\nvar awaitingPlayback = false\nvar restartCount = 0\nvar restartWork: DispatchWorkItem?\nvar launches = 0\n"
          + "var selectedSourcePID: Int32?\nvar chosenSource: NotchPlaybackSource.Selection?\nvar restoringSource = false\n"
          + "var launchedAt: TimeInterval?\nvar uptime: TimeInterval = 0\nvar trackChange = NotchTrackChange()\n"
          + "func launch() { guard wantsPlayback, process == nil else { return }; launches += 1; process = Process(); input = Pipe(); commandWriter.start(); launchedAt = uptime; restoreSource() }\n"
          + "func disconnect() { endPlaybackGap(); generation = UUID(); commandWriter.stop(); process = nil; input = nil; playback = nil }\n"
          + "var holders: Set<String> = []\nvar wantedByIsland = false\n"
          + declaration(music, "    func start()")
          + declaration(music, "    func hold(for holder:")
          + declaration(music, "    func release(for holder:")
          + declaration(music, "    private func begin()").replace("private func", "func", 1)
          + declaration(music, "    private func end()").replace("private func", "func", 1)
          + declaration(music, "    func stop()")
          + declaration(music, "    private func connectionEnded()").replace("private func", "func", 1)
            .replace("ProcessInfo.processInfo.systemUptime", "uptime")
          + declaration(music, "    private func restoreSource()").replace("private func", "func", 1)
          + declaration(music, "    private func acceptsSourceReply(").replace("private func", "func", 1)
          + declaration(music, "    private struct Reading {").replace("private struct", "struct", 1)
          + declaration(music, "    private func receive(").replace("private func", "func", 1)
          + declaration(music, "    private func endPlaybackGap()").replace("private func", "func", 1)
          + declaration(music, "    private func apply(").replace("private func", "func", 1)
          + declaration(music, "    func seek(")
          + declaration(music, "    func selectSource(")
          + declaration(music, "    func send(_ command: Command)").replace("    func", "    @discardableResult\n    func", 1)
          + declaration(music, "    func send(_ command: Command, context:").replace("    func", "    @discardableResult\n    func", 1)
          + "}\n}\n")
    write("NotchQueueSelection.swift", "import Foundation\n\nextension NotchQueueContract {\n"
          + "final class Service {\nvar queueVisible = true\nvar queueRequest: UUID?\n"
          + "var upcoming: NotchQueueSnapshot?\nvar playback: NotchPlayback?\n"
          + "var queueActionFailed = false\nvar queueActionPending = false\nvar sendAllowed = true\n"
          + "var commands: [NotchPlaybackCommand] = []\n"
          + "func send(_ command: NotchPlaybackCommand) -> Bool { commands.append(command); return sendAllowed && command.message != nil }\n"
          + declaration(music, "    func playQueued(")
          + "}\n}\n")
    write("NotchQueueHold.swift", "import Foundation\n\nextension NotchQueueHoldContract {\n"
          + "final class Service {\nvar queueEnabled = true\nvar queueRequest: UUID?\nvar queueReply: [String: Any]?\n"
          + "var playback: NotchPlayback?\nvar queueCovers = NotchQueueCovers<Data>()\nvar upcomingArtwork: [String: Data] = [:]\n"
          + declaration(music, "    @Published private(set) var upcoming:")
            .replace("@Published private(set) ", "", 1).replace("@Published ", "", 1).replace("NSImage.init(data:)", "{ $0 }", 1)
          + declaration(music, "    var upcomingIsHeld:")
          + declaration(music, "    var upcomingRows:")
          + declaration(music, "    private func updateQueue()").replace("private func", "func", 1)
            .replace("NotchQueueSupport.isEnabled()", "queueEnabled", 1)
          + "}\n}\n")
    write("NotchMusicAutomationBodies.swift", "import Foundation\n\nextension NotchMusicAutomationFlowContract {\n"
          + "final class Service {\ntypealias Command = NotchPlaybackCommand\nvar playback: NotchPlayback?\n"
          + "var automationAvailability: NotchMusicAutomation.Availability?\nvar automationTarget: NotchMusicAutomation.Target?\n"
          + "var generation = UUID()\nvar commandPending = false\nvar commandFailed = false\nvar requestingAutomation = false\n"
          + "var automationCancellation = DispatchWorkItem {}\nvar automationConsentCancellation = DispatchWorkItem {}\n"
          + "var automationTimeout: DispatchWorkItem?\nvar automationAction: AutomationAction?\nvar awaitingAutomationValidation = false\n"
          + "let queue = Scheduler()\nvar refreshes = 0\nfunc refreshAutomation() { refreshes += 1 }\n"
          + "var validationRequests: [Command] = []\nfunc send(_ command: Command) -> Bool { validationRequests.append(command); return true }\n"
          + declaration(music, "    private struct AutomationAction {").replace("private struct", "struct", 1)
          + declaration(music, "    var canSeek:")
          + declaration(music, "    func canPerform(")
          + declaration(music, "    func lacksTrackSkipping(")
          + declaration(music, "    func requestAutomationAccess()")
          + declaration(music, "    private func beginAutomation(").replace("private func", "func", 1)
          + declaration(music, "    private func receiveValidation(").replace("private func", "func", 1)
          + declaration(music, "    private func cancelAutomationAction()").replace("private func", "func", 1)
          + "}\n}\nextension NotchMusicAutomationFlowContract.NotchMusicAutomation {\n"
          + declaration("Sources/Lattice/Services/Notch/NotchMusicAutomation.swift", "    static func send(") + "}\n")
    write("NotchMusicAutomationRefresh.swift", "import Foundation\n\nextension NotchMusicAutomationFlowContract {\n"
          + "final class RefreshService {\nstruct AutomationAction { let playback: NotchPlayback }\n"
          + "var playback: NotchPlayback?\nvar automationAction: AutomationAction?\n"
          + "var automationAvailability: NotchMusicAutomation.Availability?\nvar automationTarget: NotchMusicAutomation.Target?\n"
          + "var automationDiscovery = DispatchWorkItem {}\nvar automationConsentCancellation = DispatchWorkItem {}\n"
          + "var generation = UUID()\nlet queue = Scheduler()\nfunc cancelAutomationAction() { automationAction = nil }\n"
          + declaration(music, "    func refreshAutomation()")
          + declaration(music, "    private func updateAutomation(").replace("private func", "func", 1)
          + "}\n}\n")
    shuffle = "Sources/Lattice/Services/Notch/NotchShuffleService.swift"
    write("NotchShuffleFlow.swift", "import Foundation\n\nextension NotchMusicAutomationFlowContract {\n"
          + "final class ShuffleService {\nvar availability: NotchMusicAutomation.Availability?\nvar enabled: Bool?\n"
          + "var allowed = true\nvar pending = false\nvar requestingAccess = false\nlet queue = ShuffleQueue()\n"
          + "var generation = UUID()\nvar switchID = UUID()\nvar open = false\n"
          + declaration(shuffle, "    var isOffered:")
          + declaration(shuffle, "    func refresh(for playback:")
          + declaration(shuffle, "    func toggle()")
          + declaration(shuffle, "    func stop()")
          + declaration(shuffle, "    private func requestAccess(").replace("private func", "func", 1)
          + "}\n}\n")

    brightness_row = "Sources/Lattice/UI/Settings/SoftwareDimmingButton.swift"
    write("SoftwareDimmingRow.swift", "import CoreGraphics\nimport Foundation\n\n"
          + "extension SoftwareDimmingRouteContract {\n"
          + "final class Row {\nvar display = Display()\nvar chosen = false\nvar compact = false\n"
          + declaration(brightness_row, "    private var offered:").replace("private var", "var", 1)
          + declaration(brightness_row, "    private var pictureDimmingOffered:").replace("private var", "var", 1)
          + "}\n}\n")

    brightness = "Sources/Lattice/Services/Display/BrightnessService.swift"
    write("SoftwareDimmingRoute.swift", "import CoreGraphics\nimport Foundation\n\n"
          + "extension SoftwareDimmingRouteContract {\n"
          + "final class Service {\nlet stateLock = NSLock()\nlet workQueue = Queue()\n"
          + "static let log = Log()\n"
          + "var routes: [CGDirectDisplayID: Route] = [:]\n"
          + "var lastApplied: [CGDirectDisplayID: Double] = [:]\n"
          + "var levelKnownAt: [CGDirectDisplayID: Foundation.Date] = [:]\n"
          + "var pendingLevels: [CGDirectDisplayID: Double] = [:]\n"
          + "var ddcPendingSteps: [CGDirectDisplayID: (request: UUID, delta: Double)] = [:]\n"
          + "var softwareDims: [(id: CGDirectDisplayID, value: Double)] = []\n"
          + "struct GammaTable { var red: [CGGammaValue] = [1]; var green: [CGGammaValue] = [1]; "
          + "var blue: [CGGammaValue] = [1]; var count: UInt32 = 1; var fingerprint: String }\n"
          + "var gammaBaselines: [CGDirectDisplayID: GammaTable] = [:]\n"
          + "var dimmedDisplays = Set<CGDirectDisplayID>()\n"
          + "var softwareSucceeds = true\nvar ddcSucceeds = true\nvar events: [String] = []\n"
          + "var forgottenWriteOnlyPaths: [String] = []\nvar refreshes = 0\n"
          + "static func displayFingerprint(_ id: CGDirectDisplayID) -> String { \"display-\\(id)\" }\n"
          + "func CGSetDisplayTransferByTable(_ id: CGDirectDisplayID, _ count: UInt32, "
          + "_ red: [CGGammaValue], _ green: [CGGammaValue], _ blue: [CGGammaValue]) { "
          + "events.append(\"restore:\\(id)\") }\n"
          + "func forgetWriteOnlyDDCPath(_ path: String?) { forgottenWriteOnlyPaths.append(path ?? \"\") }\n"
          + "@discardableResult func applySoftwareDim(_ id: CGDirectDisplayID, value: Double) -> Bool {\n"
          + "softwareDims.append((id, value)); events.append(\"picture:\\(value)\")\n"
          + "if softwareSucceeds { if value >= 0.999 { dimmedDisplays.remove(id) } else { dimmedDisplays.insert(id) } }\n"
          + "return softwareSucceeds\n}\n"
          + "func ddcSend(to id: CGDirectDisplayID, service: CFTypeRef, chip: UInt32, packet: [UInt8], "
          + "whileCurrent: () -> Bool) -> Bool {\n"
          + "guard whileCurrent() else { return false }\n"
          + "let value = UInt16(packet[3]) << 8 | UInt16(packet[4])\n"
          + "events.append(\"ddc:\\(value)\"); return ddcSucceeds\n}\n"
          + "func refresh(force: Bool = false) { refreshes += 1 }\n"
          + declaration(brightness, "    func setSoftwareDimmingPreferred(")
          + declaration(brightness, "    func setExtendedDimmingPreferred(")
          + declaration(brightness, "    private func restoreAllGamma(").replace("private func", "func", 1)
          + declaration(brightness, "    private func forcedSoftwarePaths(")
          + declaration(brightness, "    private func writeDDCLuminance(")
          + declaration(brightness, "    private func writeExtendedBrightness(").replace("private func", "func", 1)
          + "}\n}\n")

    keep_awake = "Sources/Lattice/Services/KeepAwakeManager.swift"
    pointer_activity = "Sources/Lattice/Services/KeepAwakePointerActivity.swift"
    write("KeepAwakePointerPermission.swift", "import AppKit\nextension KeepAwakePointerPermissionTests {\n"
          + "final class Service {\nstatic var permissionGranted = true\nstatic var posted: [CGPoint] = []\n"
          + "var isActive = true\nvar sessionPausedForScreenLock = false\nvar mouseJiggleTimer: Timer?\nvar pendingMouseReturn: DispatchWorkItem?\n"
          + "static func currentMouseLocation() -> CGPoint? { posted.last ?? .zero }\n"
          + "static func mouseJiggleTarget(from point: CGPoint) -> CGPoint? { CGPoint(x: point.x + 1, y: point.y) }\n"
          + "static func postMouseMove(to point: CGPoint) -> Bool { posted.append(point); return true }\n"
          + "".join(declaration(pointer_activity, marker).replace("private func", "func", 1)
                    .replace("UserDefaults.standard", "ReviewDefaults.current")
                    .replace("AXIsProcessTrusted()", "Self.permissionGranted") for marker in [
                        "    func syncMouseJiggleTimer(", "    func stopMouseJiggleTimer(", "    private func jiggleMousePointer("])
          + "}\n}\n")
    keep_awake_methods = [
        "    func prepareForFeatureDisable()",
        "    func refreshPasswordlessStatus(",
        "    func toggle()",
        "    func activate(minutes:",
        "    func activate(until date:",
        "    func startDefault(",
        "    func resumeAfterSystemTeardown(",
        "    private func activate(end:",
        "    func saveManualSession(",
        "    func restoreSessionIfNeeded(",
        "    func deactivate(reason:",
        "    func syncWithPreferences(",
        "    private func screenLockStateDidChange(",
        "    private func syncSessionWithScreenLock(",
        "    private func setPowerMonitoringEnabled(",
        "    private func scheduleAutomationEvaluation(",
        "    private func evaluateAutomation(",
        "    private var powerDisconnectDelay:",
        "    private func activeAutomationMatches(",
        "    private func clearPowerDisconnectGrace(",
        "    private func automationConditionsHold(",
        "    private func automaticSessionAllowedByBatteryProtection(",
        "    private func batteryProtectionPercent(",
        "    private func applyClamshellPreference(",
        "    private func prepareClamshellPreference(",
        "    private func finishClamshellSetup(",
        "    private func markClamshellSetupFailed(",
        "    private func enableClamshell(",
        "    private func disableClamshell(",
        "    private func sleepIfLidAlreadyClosed(",
        "    func recoverIfNeeded(",
        "    private func finishRecovery(",
        "    private var clamshellNeedsRestore:",
        "    private func finishClamshellRestore(",
        "    private func recoverDimmedDisplayIfNeeded(",
        "    private func syncLidDimmingObserver(",
        "    private func lidStateMayHaveChangedForDimming(",
        "    private func applyDimmingAction(",
        "    private func attemptDisplayRestore(",
    ]
    # Supply only the native samples. The production matcher still decides
    # whether an incomplete source description counts as connected power.
    keep_awake_matches = declaration(keep_awake, "    private func currentMatchingAutomationConditions(")
    keep_awake_matches = (keep_awake_matches.replace("private func", "func", 1)
                          .replace("Self.hasExternalDisplay()", "Optional(matchingConditions.contains(.externalDisplay))")
                          .replace("SystemInfo.batterySnapshot()", "powerSample")
                          .replace(r"NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)",
                                   "matchingConditions.contains(.runningApps) ? runningAppBundleIDs : []"))
    write("KeepAwakeLidSleep.swift", "import Foundation\nimport os\n\nextension KeepAwakeLidSleepContract {\n"
          # The extracted dimming bodies unwrap `Unmanaged<KeepAwakeManager>`
          # for the IOKit callback's context; this makes that name resolve to
          # the fixture's own class instead of leaving it undefined.
          + "typealias KeepAwakeManager = Service\n"
          + "final class Service {\n"
          + "static let log = Logger(subsystem: \"lattice.tests\", category: \"keep-awake\")\n"
          + "var assertionFailed = false\nvar assertionsSucceed = true\nvar releasesSucceed = true\nvar stoppingSession = false\nvar isActive = false\nvar sessionPausedForScreenLock = false\n"
          + "var isTerminating = false\nvar clamshellEnablePending = false\nvar clamshellRestorePending = false\n"
          + "var clamshellOperationGeneration = 0\nvar clamshellSetupID: UUID?\n"
          + "var lidSleepGeneration = 0\nvar lidSleepAttemptsRemaining = 0\n"
          + "var clamshellSetupInProgress = false\nvar clamshellSetupFailed = false\n"
          + "var clamshellSetupRetried = false\nvar passwordlessClamshell = true\n"
          + "var recoveryCompleted = false\nvar screenLocked = false\nvar assertionsHeld = false\n"
          + "var assertionReleases = 0\n"
          + "var defaultsObserver: Int?\nvar preferenceSyncScheduled = false\nfunc startPreferenceObservation() { defaultsObserver = 1 }\nfunc stopPreferenceObservation() { defaultsObserver = nil; preferenceSyncScheduled = false }\n"
          + "var automationSuppressedUntilConditionsClear = false\n"
          + "var powerDisconnectGrace = KeepAwakePowerDisconnectGrace()\n"
          + "var powerDisconnectEvaluation: (deadline: ContinuousClock.Instant, task: Task<Void, Never>)?\n"
          + "var endTimer: Timer?\nvar endDate: Date?\nvar sessionTrigger: SessionTrigger?\nvar sessionMinutes: Int?\nvar sessionStartDate: Date?\n"
          + "var activeAutomationConditions = Set<KeepAwakeAutomationCondition>()\n"
          + "var liveAutomationConditions = Set<KeepAwakeAutomationCondition>()\n"
          + "var waitingForPower = false\nvar powerSourceRunLoopSource: PowerNotificationSource?\n"
          + "var automationEvaluationWorkItem: DispatchWorkItem?\nvar lastExternalDisplayConnected: Bool?\n"
          + "let runningAppBundleIDs = [\"com.example.selected\"]\n"
          + "var powerSample: (isOnBattery: Bool, isOnExternalPower: Bool)?\n"
          + "var matchingConditions = Set<KeepAwakeAutomationCondition>() { didSet {\n"
          + "let powered = matchingConditions.contains(.power)\npowerSample = (!powered, powered)\n} }\n"
          + "var enabledConditions: Set<KeepAwakeAutomationCondition> = [.power]\nvar requireAll = false\n"
          + keep_awake_matches
          + "func currentEnabledAutomationConditions() -> Set<KeepAwakeAutomationCondition> { enabledConditions }\n"
          + "func automationRequiresAllConditions() -> Bool { requireAll }\n"
          + "var onSessionEnded: ((EndReason) -> Void)?\n"
          + "var lidDimmingNotificationPort: IONotificationPortRef?\nvar lidDimmingNotification: io_object_t = 0\n"
          + "var lidClosedForDimming: Bool?\nvar savedDisplayBrightness: Double?\n"
          + declaration(keep_awake, "    @Published private(set) var clamshellActive = false {")
                .replace("@Published private(set) ", "", 1).replace("@Published ", "", 1)
          + declaration(keep_awake, "    @Published var clamshellPreferred:").replace("@Published ", "", 1)
          + "init() { clamshellPreferred = true }\n"
          + "func syncScreenLockMonitoring() {}\nfunc applyAssertions() -> Bool { assertionsHeld = assertionsSucceed; assertionFailed = !assertionsSucceed; return assertionsSucceed }\n"
          + "func releaseAssertions() -> Bool { if releasesSucceed { if assertionsHeld { assertionReleases += 1 }; assertionsHeld = false }; return releasesSucceed }\nfunc scheduleEnd(at date: Date) {}\n"
          + "func startBatteryWatch() {}\nfunc stopBatteryWatch() {}\nfunc syncMouseJiggleTimer() {}\n"
          + "func continueAutomaticallyAfterTimerIfNeeded() -> Bool { false }\n"
          + "func stopMouseJiggleTimer() {}\nfunc stopAutomationMonitoring() {}\nfunc syncAutomationMonitoring() {}\n"
          + "static func lidSleepIsAllowed() -> Bool { KeepAwakeAutomationSupport.lidSleepIsAllowed("
          + "systemAllowsSleep: policy, externalDisplayConnected: externalDisplay, "
          + "connectedToPower: connectedToPower, assertions: assertions) }\n"
          + "".join(declaration(keep_awake, prefix).replace("private ", "", 1) for prefix in keep_awake_methods)
          + "}\n}\n"
          + "extension KeepAwakeLidSleepContract.Sudoers {\n"
          + declaration("Sources/Lattice/Services/ShellSupport.swift", "    static func isConfigured()")
          + declaration("Sources/Lattice/Services/ShellSupport.swift", "    static func restoreSleepWithAuthorization(")
          + "}\n")
    write("KeepAwakeTimerHandoff.swift", "import Foundation\n\nextension KeepAwakeTimerHandoffContract {\n"
          + "final class Service {\nvar sessionTrigger = SessionTrigger.manual\n"
          + "var automationSuppressedUntilConditionsClear = false\n"
          + "var activeAutomationConditions: Set<KeepAwakeAutomationCondition> = []\n"
          + "var enabled: Set<KeepAwakeAutomationCondition> = []\n"
          + "var matching: Set<KeepAwakeAutomationCondition> = []\n"
          + "var requireAll = false\nvar batteryAllows = true\n"
          + "var activations: [(end: Date?, trigger: SessionTrigger)] = []\n"
          + "func automaticSessionAllowedByBatteryProtection() -> Bool { batteryAllows }\n"
          + "func currentMatchingAutomationConditions(enabled: Set<KeepAwakeAutomationCondition>) -> Set<KeepAwakeAutomationCondition> { matching }\n"
          + "func currentEnabledAutomationConditions() -> Set<KeepAwakeAutomationCondition> { enabled }\n"
          + "func automationRequiresAllConditions() -> Bool { requireAll }\n"
          + "func activate(end: Date?, trigger: SessionTrigger) { activations.append((end, trigger)) }\n"
          + declaration(keep_awake, "    private func continueAutomaticallyAfterTimerIfNeeded()")
            .replace("private func", "func", 1)
          + "}\n}\n")

    write("NotchReviewInteraction.swift", "import AppKit\nimport Carbon.HIToolbox\nimport SwiftUI\nextension NotchReviewInteractionContract {\n"
          + "final class SnippetPage: SnippetState {\n"
          + "".join(declaration("Sources/Lattice/UI/Notch/NotchSnippetsView.swift", prefix).replace("private func", "func", 1)
                    for prefix in ["    private func appeared()", "    private func openSearch()",
                                   "    private func closeSearch()", "    private func handleKey(",
                                   "    private func moveHighlight("])
          + "}\nfinal class Insertion: InsertionState {\n"
          + declaration("Sources/Lattice/Services/Snippets/SnippetLibraryService.swift", "    func insert(_ snippet:").split("        if let target")[0]
          + "}\n}\nfinal class MusicStrip: MusicState {\n"
          + declaration("Sources/Lattice/UI/Notch/NotchMusicStrip.swift", "    private func activateStrip()").replace("private func", "func", 1)
          + "}\n"
          + declaration("Sources/Lattice/UI/Notch/NotchView.swift", "enum NotchRestingBattery {")
          + "}\n")

    spaces_order = "Sources/Lattice/Services/SpacesOrder/SpacesOrderHold.swift"
    write("SpacesOrderRequests.swift", "import Foundation\nimport os\n"
          + "extension SpacesOrderRequestContract {\nfinal class Host: Fixture {\n"
          + "".join(declaration(spaces_order, prefix).replace("private ", "", 1)
                    .replace(", privacy: .public", "")
                    .replace("    func saveJournal(", "    @discardableResult\n    func saveJournal(", 1)
                    for prefix in [
              "    private func newRequest()", "    private func currentRequest()",
              "    private func awaitingLetGoPersistence()", "    private static func isOwed(",
              "    private var journal:", "    private func heldJournal(",
              "    func syncWithPreferences()", "    func letGoIfRearrangingReturned()",
              "    private func letGoIfRearrangingReturnedOnQueue(", "    func restoreForRemoval()",
              "    func reconcile(wanted:", "    private func reconcileOnQueue(",
              "    private func letGo(generation:", "    private func apply(",
              "    private func saveMarker(", "    private func clearMarker()",
              "    private func saveJournal("])
          + "}\n}\n")

    self_uninstall = "Sources/Lattice/Services/SelfUninstall.swift"
    write("PermissionResetLogin.swift", "import Foundation\nextension PermissionResetLoginTests.Host {\n"
          + declaration(self_uninstall, "    private static func detachLoginItem()")
              .replace("private static", "static", 1).replace("UserDefaults.standard", "defaults")
              .replace("SMAppService", "PermissionResetLoginTests.SMAppService")
              .replace("NotificationCenter", "PermissionResetLoginTests.NotificationCenter")
              .replace("DispatchQueue", "PermissionResetLoginTests.DispatchQueue")
          + "}\n")
    write("SelfUninstallRemoval.swift", "import Foundation\n\nextension SelfUninstallContract {\nenum Host {\n"
          + "static let bundleID = \"test\"\n"
          + "static func suspendInputInterceptors() -> Bool { events.append(\"suspend\"); return suspensionAllowed }\n"
          + "static func restoreSleepBeforeRemoval() -> Bool { events.append(\"sleep\"); return sleepRestoreAllowed }\n"
          + "static func detachFanControl() -> Bool { events.append(\"fan\"); return detachAllowed }\n"
          + "@discardableResult static func detachLoginItem() -> Bool { events.append(\"login\"); return loginRemovalAllowed }\n"
          + "static func removePreferences() { events.append(\"preferences\") }\n"
          + "static func trashOwnBundleAndQuit() { events.append(\"trash\") }\n"
          + declaration(self_uninstall, "    static func clearPermissions(")
          + declaration(self_uninstall, "    static func uninstallCompletely(")
          + declaration(self_uninstall, "    private static func removeSudoersRuleIfPresent(")
          + declaration(self_uninstall, "    private static func resetTCC(")
            .replace("private static", "@discardableResult static", 1)
          + "}\n}\n")

    downloads = "Sources/Lattice/Services/Notch/NotchDownloadService.swift"
    write("NotchDownloadScan.swift", "import Foundation\n\nextension NotchDownloadScanTests {\n"
          + "final class Service: Fixture {\n"
          + declaration(downloads, "    private func scan()").replace("private func", "func", 1)
          + declaration(downloads, "    private func recordCompletion(").replace("private func", "func", 1)
          + "}\n}\n")
    write("NotchDownloadFolderChoice.swift", "import Foundation\n\nextension NotchDownloadFolderChoiceContract {\n"
          + "final class Service {\nvar chooser: NSOpenPanel?\nvar chooserID = UUID()\nvar chooserInNotch = false\n"
          + "var folderUnavailable = false\nvar syncs = 0\nvar stops = 0\nvar resets = 0\n"
          + "func syncWithPreferences() { syncs += 1 }\n"
          + "func resetListChoices() { resets += 1 }\n"
          + "func stop() { stops += 1; cancelFolderChoice() }\n"
          + declaration(downloads, "    func chooseFolder()")
          + declaration(downloads, "    private func folderPickerParent()")
          + declaration(downloads, "    private func canReturnToDownloads(")
          + declaration(downloads, "    private func cancelFolderChoice()")
          + declaration(downloads, "    func cancelNotchFolderChoice()")
          + "}\n}\n")

    window_directional = "Sources/Lattice/Services/WindowLayout/WindowLayoutService.swift"
    window_maximizer = "Sources/Lattice/Services/WindowMaximizer.swift"
    write("WindowStageManagerMaximizer.swift", "import AppKit\nimport CoreGraphics\n"
          + "extension WindowStageManagerMaximizerTests {\n"
          + declaration(window_maximizer, "private struct AXFrame:").replace("private ", "", 1)
          + "final class Host: Fixture {\n"
          + declaration(window_maximizer, "    private func toggle(").replace("private ", "", 1)
          + declaration(window_maximizer, "    private func axFrame(")
          + "}\n}\n")
    window_gesture = "Sources/Lattice/Services/WindowLayout/WindowGestureSupport.swift"
    write("WindowEdgeSnapRuntime.swift", "import AppKit\nimport CoreGraphics\nimport Foundation\n"
          + "extension WindowEdgeSnapRuntimeTests {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    for prefix in ["private final class WindowGestureApplyContext {", "private enum WindowEdgeSnapPointerInput {",
                                   "private struct WindowEdgeSnapDrag {",
                                   "private struct WindowLayoutTarget {",
                                   "private struct WindowPointerGesture {",
                                   "private struct PendingWindowGesture {",
                                   "private struct WindowGestureTarget {"])
          + "final class Host: Fixture {\n"
          + "let gestureApplyQueue = DispatchQueue(label: \"test gesture preparation\", qos: .userInteractive)\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    .replace("AXIsProcessTrusted()", "WindowEdgeSnapRuntimeTests.accessibilityGranted")
                    for prefix in [
              "    private func observeEdgeSnapEvent(",
              "    private func handlePointerTapEvent(",
              "    private static func seconds(of event: CGEvent)",
              "    private func handleEdgeSnapInput(",
              "    private func applyDelayedEdgeSnapIfMoved(",
              "    private func finishEdgeSnapRelease(",
              "    private func edgeSnapWindowFollowed(",
              "    private func edgeSnapConflictsWithWindowGesture(",
              "    private func beginEdgeSnapResolve(",
              "    private func resolveEdgeSnapWindow(",
              "    private func makeEdgeSnapDrag(",
              "    private func updateEdgeSnapDrag(",
              "    private func restoreSnappedWindowIfNeeded(",
              "    private func canRestoreSnappedWindow(",
              "    private func edgeSnapWindowIsEligible(",
              "    private func finishSnappedWindowRestore(",
              "    private func isSnapped(",
              "    private func cancelSettle(",
              "    private func edgeSnapTarget(",
              "    private var edgeSnapLayout:",
              "    private func scheduleEdgeSnapStillCheck()",
              "    private func armEdgeSnapStillCheck(",
              "    private func resetEdgeSnapTrail()",
              "    private func applyEdgeSnap(",
              "    private func cancelEdgeSnapTracking()",
              "    private var edgeSnapCanTrack:",
              "    private func forwardToEdgeSnap(",
              "    private var gestureState:",
              "    private var trackedGestureButton:",
              "    private func handleGestureEvent(",
              "    private func gestureChord(",
              "    private func arm(",
              "    private func promote(", "    private func makeGestureApplySession()",
              "    private func enqueueGestureApply(", "    private func endGestureAssistiveMode("])
          + "}\n}\n")
    write("ScreenshotPinHoverFocus.swift", "import Foundation\nextension ScreenshotPinHoverFocusTests {\n"
          + "final class ScreenshotPinWindow: PinState {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotPinWindow.swift", "    static func hoverTarget(")
          + "}\nfinal class Controller: State {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotPinController.swift", "    private func updateHover(").replace("private func", "func", 1)
          + "}\n}\n")
    write("WindowGestureFrontingRuntime.swift", "import AppKit\nimport CoreGraphics\nimport Foundation\n"
          + "extension WindowGestureFrontingRuntimeTests {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    for prefix in ["private final class WindowGestureApplyContext {", "private struct WindowPointerGesture {",
                                   "private struct PendingWindowGesture {",
                                   "private struct WindowGestureTarget {",
                                   "private enum WindowEdgeSnapPointerInput {"])
          + "final class Host: Fixture {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    for prefix in ["    private var gestureState:", "    private var trackedGestureButton:",
                                   "    private func handleGestureEvent(", "    private func gestureChord(",
                                   "    private func arm(", "    private func promote(",
                                   "    private func enqueueGestureApply(", "    private func makeGestureApplySession()",
                                   "    private func flushGestureApplies()", "    private func endGestureAssistiveMode(",
                                   "    private func apply(_ gesture: WindowPointerGesture,", "    private func forwardToEdgeSnap("])
          + declaration(window_directional, "    private func stopGestureTracking()").replace("private func", "func", 1)
          + "}\n}\n")
    write("WindowGestureTargetRuntime.swift", "import AppKit\nimport ApplicationServices\nimport CoreGraphics\nimport Foundation\n"
          + "extension WindowGestureTargetRuntimeTests {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    for prefix in ["private final class WindowGestureApplyContext {",
                                   "private struct WindowPointerGesture {",
                                   "private struct PendingWindowGesture {",
                                   "private struct WindowGestureTarget {"])
          + "final class Host: Fixture {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    for prefix in ["    private func arm(", "    private func gestureTarget("])
          + "}\n}\nextension WindowGestureTargetRuntimeTests.AXWindowResolver {\n"
          + "".join(declaration(resolver, prefix)
                    for prefix in ["    static func publishedElement(", "    static func prepareForRequest("])
          + "}\n")
    write("WindowGestureApplyRuntime.swift", "import AppKit\nimport CoreGraphics\nimport Foundation\n"
          + "extension WindowGestureApplyRuntimeTests {\n"
          + declaration(window_directional, "private final class WindowGestureApplyContext {").replace("private ", "", 1)
          + declaration(window_directional, "private struct WindowPointerGesture {").replace("private ", "", 1)
          + "final class Host: Fixture {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    for prefix in [
              "    private func enqueueGestureApply(",
              "    private func makeGestureApplySession()",
              "    private func flushGestureApplies()"])
          + "}\n}\n")
    write("WindowDirectionalModifierRuntime.swift", "import AppKit\nimport CoreGraphics\nimport Foundation\n"
          + "extension WindowDirectionalModifierRuntimeTests {\n"
          + "".join(declaration(window_gesture, prefix) for prefix in [
              "struct WindowDirectionalModifierButtons {",
              "struct WindowDirectionalModifierPointerSnapshot:",
              "enum WindowDirectionalModifierStartupOutcome<Value> {",
              "enum WindowDirectionalModifierStartupGuard {"])
          + declaration(window_directional, "private struct WindowDirectionalSession {").replace("private ", "", 1)
          + "final class Host: Fixture {\n"
          + "".join(declaration(window_directional, prefix).replace("private ", "", 1)
                    .replace("AXIsProcessTrusted()", "WindowDirectionalModifierRuntimeTests.accessibilityGranted")
                    .replace("CGEvent.tapEnable(", "tapEnable(")
                    .replace("CGEvent.tapCreate(", "createTap(")
                    .replace("Unmanaged<WindowLayoutService>", "Unmanaged<Host>")
                    for prefix in [
              "    private func observeDirectionalModifierEvent(",
              "    private func beginDirectionalGesture(",
              "    private func syncPointerTap(for demand:",
              "    private func stopPointerTap()",
              "    private func startDirectionalTap()",
              "    private func stopDirectionalTap()",
              "    private func observeDirectionalEvent(",
              "    private func updateDirectionalGesture(",
              "    private func finishDirectionalGesture()",
              "    private func cancelDirectionalGesture("])
          + "}\n}\n")

    factories = []
    pattern = r"static\s+func\s+(\w+)\s*\(\s*_\s+\w+:\s*AppLanguage\s*\)\s*->\s*(?!String\b)\w+"
    for path in sorted((ROOT / "Sources/Lattice/Core").glob("*Strings.swift")):
        source = path.read_text()
        if "extension FeatureStrings" in source or "enum FeatureStrings" in source:
            scopes = re.findall(r"(?:extension|enum) FeatureStrings \{(.*?)^\}", source, re.S | re.M)
            names = [name for scope in scopes for name in re.findall(pattern, scope)]
            if not names:
                raise ValueError(f"No language factory found in {path}")
            factories.extend(names)
    if not factories or len(factories) != len(set(factories)):
        raise ValueError("Missing or duplicate localization factories")
    write("LocalizationCatalog.swift", "extension LocalizationTests {\n"
          + "static let factories: [(String, (AppLanguage) -> Any)] = [\n"
          + "".join(f'("{name}", {{ FeatureStrings.{name}($0) }}),\n' for name in factories)
          + "]\n}\n")

    screens = "Sources/Lattice/Core/AppKitExtensions.swift"
    bridge = "Sources/Lattice/Services/Switcher/SpaceWindowBridge.swift"
    write("PointerDisplayLookups.swift", "import AppKit\nimport Carbon.HIToolbox\nimport QuartzCore\n"
          + "extension PointerDisplayLookupContract.Screen {\n"
          + declaration(screens, "    static var withMouse:")
          + declaration(screens, "    static var withMenuBar:")
          + "}\nextension PointerDisplayLookupContract.Capturer {\n"
          + declaration("Sources/Lattice/Services/QuickTools/ScreenshotService.swift",
                        "    private func beginFullScreenCapture()").replace("private func", "func", 1)
          + "}\nextension PointerDisplayLookupContract.Bridge {\n"
          + declaration(bridge, "    struct Topology {")
          + declaration(bridge, "    static func visibleSpace(near")
          + "}\nextension PointerDisplayLookupContract.Layout {\n"
          + declaration("Sources/Lattice/Services/WindowLayout/WindowLayoutService.swift",
                        "    private func showDirectionalIndicator(").replace("private func", "func", 1)
          + "}\nextension PointerDisplayLookupContract.HUD {\n"
          + declaration("Sources/Lattice/UI/QuitProtection/QuitProtectionHUD.swift",
                        "    private func positionPanel(").replace("private func", "func", 1)
          + "}\nextension PointerDisplayLookupContract.Chooser {\n"
          + "".join(declaration(selection, prefix).replace("private func", "func", 1)
                    for prefix in ["    private func nudgePointer(", "    private func panelUnderMouse()"])
          + "}\nextension PointerDisplayLookupContract.Dock {\n"
          + declaration(dock, "    func endWindowDrag(")
          + "}\n")

    write("AgentUsageEventDelivery.swift", "import Foundation\n"
          + "extension AgentUsageEventDeliveryTests {\nfinal class Host: Fixture {\n"
          + "".join(declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift", prefix)
                    .replace("private func", "func", 1) for prefix in ["    private func report(", "    private func checkBudget("])
          + "}\n}\n")

    write("ScrollingTitleMotion.swift", "import Foundation\n"
          + "extension ScrollingTitleMotionTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/UI/Switcher/ScrollingTitle.swift",
                        "    private var shouldScroll:").replace("private var", "var", 1)
          + "}\n}\n")

    write("AgentUsageArchiveSave.swift", "import Foundation\n"
          + "extension AgentUsageArchiveSaveTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift",
                        "    private var progressMark:").replace("private var", "var", 1)
          + declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift",
                        "    private func saveProgress(").replace("private func", "func", 1)
          + "}\n}\n")

    write("AgentUsageArchiveSettle.swift", "import Foundation\n"
          + "extension AgentUsageArchiveSettleTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift",
                        "    private func settleArchive(").replace("private func", "func", 1)
          + "}\n}\n")

    write("AgentUsageRead.swift", "import Foundation\n"
          + "extension AgentUsageReadTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift",
                        "    private var progressMark:").replace("private var", "var", 1)
          + "".join(declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift", prefix)
                    .replace("private func", "func", 1)
                    .replace("func read(", "@discardableResult func read(", 1)
                    for prefix in ["    private func start(", "    private func read(", "    private func filesChanged(",
                                   "    private func pollOpenLogs("])
          + "}\n}\n")

    write("AgentClaudeServerService.swift", "import Foundation\n"
          + "extension AgentClaudeServerTests {\nfinal class Host: Fixture {\n"
          + "".join(declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift", prefix)
                    .replace("private func", "func", 1)
                    for prefix in ["    private func readClaudePlan(", "    private func readsUsualClaudeLogin(", "    private func readClaudeApp(",
                                   "    private func checkLimits(",
                                   "    private func reportRenewals(", "    private func claudeLimitsDue(",
                                   "    private func noteClaudeCheck(", "    private func networkChanged("])
          + "}\n}\n")

    write("AgentUsagePolling.swift", "import Foundation\n"
          + "extension AgentUsagePollingTests {\nfinal class Host: Fixture {\n"
          + declaration("Sources/Lattice/Services/AgentUsage/AgentUsageService.swift",
                        "    private func syncPolling(").replace("private func", "func", 1)
          + "}\n}\n")

    recorder = "Sources/Lattice/Services/Recorder/RecorderEditorController.swift"
    write("RecorderExportControls.swift", "import Foundation\nimport CoreGraphics\nimport UniformTypeIdentifiers\n"
          + declaration(recorder, "struct RecorderEditorExportSelection")
          + declaration(recorder, "final class RecorderClipboardPublication:")
          + "final class RecorderExportControlsFixture {\nvar document = RecorderEditDocument()\nvar initialDocument: RecorderEditDocument? = RecorderEditDocument()\nvar isModified: Bool { document != initialDocument }\nfunc markSaved(_ savedDocument: RecorderEditDocument) { initialDocument = savedDocument }\nvar isExporting = false\nvar sourceSize = CGSize(width: 1920, height: 1080)\n"
          + "struct Take { let startedAt = Date(timeIntervalSinceReferenceDate: 0) }\nlet take = Take()\n"
          + "".join(declaration(recorder, prefix) for prefix in [
              "    var exportSize:", "    var exportCanvasSize:", "    func exportSize(for",
              "    func setExportFormat(", "    func setGIFScalePercent(", "    func setGIFFrameRate(",
              "    func beginClipboardPublication()", "    func completeClipboardPublication(", "    func cancelExport()"])
          + "var clipboardPublication: RecorderClipboardPublication?\nvar exporter: RecorderExporter?\nvar shareTask: Task<Void, Never>?\n"
          + "var request: (RecorderExporter.Output, URL)?\nvar lastMarksSaved = true\nvar completion: ((RecorderExporter.Failure?) -> Void)?\n"
          + "func export(_ output: RecorderExporter.Output, to destination: URL, rememberDestination: Bool, marksSaved: Bool = true, completion: @escaping (RecorderExporter.Failure?) -> Void) { request = (output, destination); lastMarksSaved = marksSaved; self.completion = completion }\n"
          + "}\nfinal class RecorderExportActionFixture {\n"
          + "let model = RecorderExportControlsFixture()\nvar preservedExportURL: URL?\nvar confirmedClose = false\n"
          + "final class Window { var closes = 0; func close() { closes += 1 } }\nvar window: Window? = Window()\n"
          + "let strings = FeatureStrings.recorder(.enUS)\nvar saved: (RecorderExporter.Output, URL)? { model.request }\nvar copied: (RecorderSupport.ExportFormat, Bool)?\n"
          + "enum NSSound { static func beep() {} }\nenum QuickToolHUD { static func show(icon: String, message: String) {} }\n"
          + "enum ScreenRecorderService { static func claimExport(fileExtension: String, date: Date) throws -> URL { URL(fileURLWithPath: \"/tmp/recording.\" + fileExtension) } }\n"
          + "enum CaptureSaveLocation { static func presentSaveError(_ error: Error) {} }\n"
          + "struct RecentCaptureService { static let shared = RecentCaptureService(); func recordRecording(at url: URL) {} }\n"
          + "struct RecorderGIFClipboard { static var publications = 0; static func publish(fileURL: URL, shouldPublish: () -> Bool) -> Bool { guard shouldPublish() else { return false }; publications += 1; return true } }\n"
          + "final class GeneralPasteboardAccess { static let shared = GeneralPasteboardAccess(); var pending: [(work: () -> Bool, completion: (Bool) -> Void)] = []; func async(_ work: @escaping () -> Bool, then completion: @escaping (Bool) -> Void) { pending.append((work, completion)) } }\n"
          + "func copyDestination(fileExtension: String) -> URL? { URL(fileURLWithPath: \"/tmp/copy.\" + fileExtension) }\n"
          + declaration(recorder, "    private func copyGIFAndDelete(").replace("private func copyGIFAndDelete", "func startGIFCopy", 1)
          + "func copyVideoAndDelete(_ deletes: Bool) { copied = (.video, deletes) }\nfunc copyGIFAndDelete(_ deletes: Bool) { copied = (.gif, deletes) }\n"
          + "".join(declaration(recorder, prefix).replace("private var", "var", 1).replace("private func", "func", 1) for prefix in [
              "    private var selectedExport:", "    func save()", "    private func saveWithDefaultName(", "    func copySelected()",
              "    private func copySelectedAndDelete(", "    func copyAndDelete()",
              "    private func finishClipboardPublication(", "    private func run(_ output:"])
          + "}\n")

    # Same-file extensions exercise private routing and AppKit content without
    # widening production interfaces or presenting an application window.
    service = "Sources/Lattice/Services/QuitProtection/QuitProtectionService.swift"
    checks = "Tests/Fixtures/QuitProtectionRoutingChecks.swift"
    write("QuitProtectionRouting.swift", "import AppKit\nimport ApplicationServices\nimport Combine\n"
          + "extension QuitProtectionRoutingContract {\n"
          + declaration(service, "final class QuitProtectionService:").rsplit("}", 1)[0]
          + "".join(declaration("Sources/Lattice/Services/QuitProtection/" + name, "extension QuitProtectionService {")
                    .split("{", 1)[1].rsplit("}", 1)[0]
                    for name in ["QuitProtectionRouting.swift", "QuitProtectionPending.swift"])
          + "}\n}\n"
          + f'#sourceLocation(file: {json.dumps(checks)}, line: 1)\n'
          + (ROOT / checks).read_text() + "\n#sourceLocation()\n")
    hud = "Sources/Lattice/UI/QuitProtection/QuitProtectionHUD.swift"
    checks = "Tests/Fixtures/QuitProtectionHUDChecks.swift"
    write("QuitProtectionHUDBodies.swift",
          f'#sourceLocation(file: {json.dumps(hud)}, line: 1)\n'
          + (ROOT / hud).read_text() + "\n"
          + f'#sourceLocation(file: {json.dumps(checks)}, line: 1)\n'
          + (ROOT / checks).read_text() + "\n#sourceLocation()\n")

    
    timer_service = "Sources/Lattice/Services/Notch/NotchTimerService.swift"

    write(
        "NotchTimerAnnouncements.swift",
        "import AppKit\nimport Foundation\n"
        "extension NotchTimerAnnouncementContract {\n"
        "final class Service {\n"
        "var session = NotchTimerSession()\n"
        "var now: TimeInterval = 100\n"
        "var suspended = true\n"
        "var completionTask: Task<Void, Never>?\n"
        "var countdownTask: Task<Void, Never>?\n"
        "var pomodoroCompletedAt: TimeInterval?\n"
        "var pomodoroAutoDismissTask: Task<Void, Never>?\n"
        "func schedulePomodoroAutoDismiss() {}\n"
        "let glassSound: NSSound? = nil\n"
        "let pingSound: NSSound? = nil\n"
        "func playPhaseSound(_ sound: NSSound?) {}\n"
        "let alert = Alert()\n"
        "func scheduleCompletion() {}\n"

        + "".join(
            declaration(timer_service, prefix)
            .replace("NotchTimerCache.", "Cache.")
            .replace("NotchTimerSupport.", "Support.")
            .replace("NotchService.shared.", "UI.shared.")
            for prefix in [
                "    func syncWithPreferences()",
                "    func suspend()",
                "    func stop()",
                "    func startNext()",
                "    private func finishIfDue()",
                "    private func handleCompletedPhase(",
                "    private func silenceAlert()",
                "    private func persistSessionToCache()",
                "    private func restoreSessionFromCache()",
            ]
        )
        + "}\n}\n"
    )

    write("KeepAwakePreferenceObserverContract.swift", "import AppKit\nimport Combine\nextension KeepAwakePreferenceObserverTests.Service {\n"
          + "".join(declaration("Sources/Lattice/Services/KeepAwakePreferences.swift", marker)
                    .replace("NotificationCenter.default", "Self.preferenceCenter")
                    .replace("NSWorkspace.", "KeepAwakePreferenceObserverTests.NSWorkspace.") for marker in [
                        "    func startPreferenceObservation()", "    func stopPreferenceObservation()"])
          + "}\n")

    write("KeepAwakeAppearanceContract.swift", "import AppKit\nextension KeepAwakeAppearanceContract {\n"
          + declaration("Sources/Lattice/App/StatusItemController.swift", "enum BlackHoleGlyph {")
              .replace("UserDefaults.standard", "KeepAwakeAppearanceContract.defaults")
          + "}\n")

    for path in OUTPUT.glob("*.swift"):
        if path.name not in EMITTED:
            path.unlink()


if __name__ == "__main__":
    main()
