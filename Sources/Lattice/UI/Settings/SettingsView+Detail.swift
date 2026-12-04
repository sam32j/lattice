import SwiftUI

extension SettingsView {
    @ViewBuilder
    var detail: some View {
        switch router.page {
        case .general: GeneralSettings()
        case .features: GeneralSettings()
        case .textSnippets: TextSnippetsSettings()
        case .cameraPreview: DedicatedUtilitySettings(feature: .cameraPreview)
        case .appManager: AppManagerSettings()
        case .launcherGrid: GeneralSettings()
        case .notch: NotchSettings().id("notch")
        case .notchWidget(let module): NotchSettings(initialContent: .module(module)).id(module)
        case .notchCompanion: NotchSettings(initialContent: .companion).id("companion")
        case .notchMascot: NotchMascotSettings()
        case .radialMenu: RadialMenuSettings()
        case .commandBar: FeatureConfigurationPage(feature: .commandBar) { CommandBarSettings() }
        case .energy:
            if router.destination.sectionAnchor?.isKeepAwakeSection == true {
                FeatureActivationPage(feature: .keepAwake, options: { AnyView(StayAwakeSettingsMenu()) }) {
                    StayAwakeSettings()
                }
            } else {
                DisplaySettings(focus: router.destination.sectionAnchor)
            }
        case .monitor: MonitorSettings()
        case .monitorMenuBar: MonitorMenuBarSettings()
        case .quickStatus: QuickStatusSettings()
        case .agents: AgentsSettings()
        case .agentsDashboard: AgentsDashboardSettings()
        case .notchAgentsLiveActivity: NotchAgentsLiveActivitySettings()
        case .mouse: MouseSettings()
        case .dock: DockSettings()
        case .keyboard: KeyboardSettings()
        case .wallpaper: DisplaySettings(focus: .wallpaper)
        case .killProcess:
            FeatureActivationPage(feature: .killProcess,
                                  accessory: { AnyView(KillProcessRefreshButton()) }) {
                KillProcessView(surface: .settings)
            }
        case .urlCleaner: URLSanitizerSettings()
        case .cleaner: FeatureActivationPage(feature: .cleaner) { CleanerView() }
        case .media: FeatureActivationPage(feature: .mediaTools) { MediaSettings() }
        case .videoDownloader: VideoDownloaderSettings()
        case .clipboard: ClipboardSettings()
        case .audio: AudioSettings()
        case .scratchpad: ScratchpadSettings()
        case .screenshot: CaptureSettings()
        case .captureScreenshotOptions: ScreenshotSettings()
        case .screenRecorder: ScreenRecorderSettings()
        case .windowLayout: WindowLayoutSettings()
        case .windowLayoutShortcuts: WindowLayoutShortcutsSettings()
        case .shelf: ShelfSettings()
        case .shortcuts: ShortcutsSettings()
        case .dataPermissions: DataPermissionsSettings()
        case .about: AboutSettings()
        }
    }
}
