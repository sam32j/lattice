import SwiftUI
import EventKit

extension NotchSettings {
    /// What the closed island does while nothing is active. Hiding it is one
    /// of the choices, and only where hovering can bring it back.
    var idleCard: some View {
        SettingsCard(title: text.idleContent) {
            HStack(alignment: .top, spacing: 10) {
                if hover {
                    idleChoice(l10n.s.panelHiddenItem, island: .hidden, selected: hidesWhenIdle) { hideUntilHover = true }
                }
                idleChoice(text.idleNone, island: .bare, content: .none)
                if PowerSampler.hasInternalBattery {
                    idleChoice(text.battery, island: .showing(symbol: "battery.75percent", reading: "76%"), content: .battery)
                }
                if agentsEnabled && features.isAvailable(.notchAgents) {
                    idleChoice(FeatureStrings.notchAgents(l10n.language).restingTitle,
                               island: .showing(symbol: "sparkles", reading: "62%"), content: .agents)
                }
            }
        }
    }

    var liveActivitiesCard: some View {
        let liveActivityStrings = FeatureStrings.notchLiveActivitySettings(l10n.language)
        let copy = FeatureStrings.notchModernSettings(l10n.language)
        let agentsMounted = agentsEnabled && features.isAvailable(.notchAgents)
        let stayAwakeMounted = features.isAvailable(.keepAwake)
        return SettingsCard(title: copy.liveActivities) {
            VStack(alignment: .leading, spacing: 13) {
                // Music
                NotchWidgetActivityRow(
                    symbol: "waveform",
                    title: NotchModule.music.title(l10n.language),
                    summary: musicLiveSummary,
                    isOn: Binding(
                        get: { isShown(.music) },
                        set: { on in
                            if !on, activePopover == .music { activePopover = nil }
                            moduleEnableBinding(.music).wrappedValue = on
                        }
                    ),
                    settingsTooltip: copy.settingsTooltip(NotchModule.music.title(l10n.language)),
                    popoverPresented: Binding(
                        get: { activePopover == .music },
                        set: { activePopover = $0 ? .music : (activePopover == .music ? nil : activePopover) }
                    ),
                    popoverContent: { musicPopoverContent }
                )

                // Calendar
                NotchWidgetActivityRow(
                    symbol: "calendar",
                    title: NotchModule.calendar.title(l10n.language),
                    summary: calendarLiveSummary,
                    isOn: calendarActionBinding,
                    permissionWarning: calendarPermissionFailed && !calendarActionBinding.wrappedValue,
                    permissionWarningHelp: copy.calendarPermissionRetry,
                    settingsTooltip: copy.settingsTooltip(NotchModule.calendar.title(l10n.language)),
                    onRetryPermission: requestCalendarPermission,
                    popoverPresented: Binding(
                        get: { activePopover == .calendar },
                        set: { activePopover = $0 ? .calendar : (activePopover == .calendar ? nil : activePopover) }
                    ),
                    popoverContent: { calendarPopoverContent }
                )

                // Timer
                NotchWidgetActivityRow(
                    symbol: "timer",
                    title: NotchModule.timer.title(l10n.language),
                    summary: timerLiveSummary,
                    isOn: Binding(
                        get: { isShown(.timer) },
                        set: { on in
                            if !on, activePopover == .timer { activePopover = nil }
                            moduleEnableBinding(.timer).wrappedValue = on
                        }
                    ),
                    settingsTooltip: copy.settingsTooltip(NotchModule.timer.title(l10n.language)),
                    popoverPresented: Binding(
                        get: { activePopover == .timer },
                        set: { activePopover = $0 ? .timer : (activePopover == .timer ? nil : activePopover) }
                    ),
                    popoverContent: { timerPopoverContent }
                )

                // Downloads — single coupled switch, baked to ~/Downloads, no popover, no subtitle
                NotchWidgetActivityRow(
                    symbol: "arrow.down.circle",
                    title: NotchModule.downloads.title(l10n.language),
                    summary: nil,
                    isOn: downloadsCoupledBinding,
                    hasSettings: false,
                    popoverPresented: .constant(false),
                    popoverContent: { EmptyView() }
                )

                if agentsMounted {
                    // Agent Activities — plain navigation row to Utilities → Agents
                    SettingsSubpageRow(
                        symbol: "sparkles",
                        title: copy.agentActivities,
                        caption: copy.manageInAgents
                    ) {
                        router.request(FeatureSettingsDestination(.agents, sectionAnchor: .agentsLiveActivity))
                    }
                }

                if stayAwakeMounted {
                    // Stay Awake Session — plain navigation row to Utilities → Stay Awake
                    SettingsSubpageRow(
                        symbol: NotchControlItem.keepAwake.symbol,
                        title: copy.stayAwakeSession,
                        caption: copy.manageInStayAwake
                    ) {
                        router.request(FeatureSettingsDestination(.energy, sectionAnchor: .keepAwakeLiveActivity))
                    }
                }
            }

            Divider()

            switchRow("menubar.rectangle",
                      liveActivityStrings.onlyShowActivityWhenRoom,
                      isOn: Binding(get: { !coversMenus }, set: { coversMenus = !$0 }))
            switchRow("arrow.up.left.and.arrow.down.right",
                      liveActivityStrings.showActivityInFullscreen,
                      isOn: $showActivityInFullscreen)
            switchRow("lock.display",
                      liveActivityStrings.showActivityOnLockScreen,
                      isOn: $lockScreen)
        }
    }

    var indicatorsCard: some View {
        let volumeAvailable = AppFeature.mixer.isAvailable
        let brightnessAvailable = AppFeature.brightness.isAvailable && brightnessControlEnabled
        let microphoneAvailable = AppFeature.micMute.isAvailable
        let hasBattery = PowerSampler.hasInternalBattery
        let musicAvailable = NotchSupport.modules().contains(.music)
        let accessoryBinding = islandFeatureBinding(.notchAccessories, value: $accessoriesEnabled)

        return SettingsCard(title: editor.feedback) {
            VStack(spacing: 0) {
                IndicatorListRow(symbol: "speaker.wave.2", title: text.volume,
                                 subtitle: "Require “Audio Output Control”",
                                 available: volumeAvailable, isOn: $volume,
                                 unavailableAction: { AppFeature.mixer.openSettingsPage() })
                Divider()
                IndicatorListRow(symbol: "sun.max", title: text.brightness,
                                 subtitle: "Require “Display Control”",
                                 available: brightnessAvailable, isOn: $brightness,
                                 unavailableAction: {
                                     router.request(FeatureSettingsDestination(.energy, sectionAnchor: .brightness))
                                 })
                Divider()
                IndicatorListRow(symbol: "light.max", title: FeatureStrings.brightness(l10n.language).keyboardLight,
                                 available: true, isOn: $keyboardLight)
                Divider()
                IndicatorListRow(symbol: "mic", title: l10n.language == .enUS ? "Mute Status" : l10n.s.mixerInputTitle,
                                 subtitle: "Require “Audio Input Control”",
                                 available: microphoneAvailable, isOn: $microphone,
                                 unavailableAction: { AppFeature.micMute.openSettingsPage() })
                if hasBattery {
                    Divider()
                    IndicatorListRow(symbol: "battery.75percent", title: text.battery,
                                     note: NotchSupport.systemHasIsland()
                                         ? FeatureStrings.notchModernSettings(l10n.language).chargerShownBySystem : nil,
                                     available: true, isOn: $battery)
                }
                Divider()
                IndicatorListRow(symbol: LatticeSymbol.bluetoothSymbol, title: FeatureStrings.notchActivities(l10n.language).accessories,
                                 available: true, isOn: accessoryBinding)
                Divider()
                IndicatorListRow(
                    symbol: "bell.badge",
                    title: FeatureStrings.notchNotifications(l10n.language).title,
                    available: true,
                    isOn: notificationsActionBinding,
                    permissionWarning: notificationsPermissionFailed && !notificationsActionBinding.wrappedValue,
                    permissionWarningHelp: FeatureStrings.notchModernSettings(l10n.language).accessibilityPermissionRetry,
                    onRetryPermission: requestNotificationsPermission
                )
                Divider()
                IndicatorListRow(symbol: "doc.on.clipboard",
                                 title: SettingsFollowupLabels.text(.clipboardActivity, l10n.language),
                                 available: true, isOn: $clipboard)
                Divider()
                IndicatorListRow(symbol: "waveform", title: text.newTrack,
                                 subtitle: "Require “Music”",
                                 available: musicAvailable, isOn: $trackChange,
                                 unavailableAction: {
                                     moduleEnableBinding(.music).wrappedValue = true
                                     trackChange = true
                                 })
                Divider()
                IndicatorListRow(symbol: "keyboard", title: text.inputSource,
                                 available: true, isOn: $inputSource)
                Divider()
                IndicatorListRow(symbol: "capslock", title: FeatureStrings.superKey(l10n.language).capsLockKey,
                                 available: true, isOn: $capsLock)
            }
            if enabled, (volume || brightness || keyboardLight), !permissions.accessibility { PermissionRow(kind: .accessibility) }
        }
    }

    /// Kept for `NotchSettingsChoiceTests` source extraction.
    @ViewBuilder var clipboardEntrySizeControl: some View {
        let size = FeatureStrings.notchClipboardSize(l10n.language)
        VStack(alignment: .leading, spacing: 6) {
                    SettingsChoiceRow(symbol: "rectangle.compress.vertical", title: size.entrySize,
                                      selection: Binding(get: { NotchClipboardCardSize(stored: clipboardCardSize) },
                                                         set: { clipboardCardSize = $0.rawValue })) {
                        Text(size.compact).tag(NotchClipboardCardSize.compact)
                        Text(size.comfortable).tag(NotchClipboardCardSize.comfortable)
                    }
        }
    }
}

struct NotchWidgetActivityRow<PopoverContent: View>: View {
    let symbol: String
    let title: String
    let summary: String?
    @Binding var isOn: Bool
    var hasSettings: Bool = true
    var permissionWarning: Bool = false
    var permissionWarningHelp: String = ""
    var settingsTooltip: String = ""
    var onRetryPermission: (() -> Void)? = nil
    @Binding var popoverPresented: Bool
    @ViewBuilder let popoverContent: () -> PopoverContent

    var body: some View {
        HStack(spacing: 12) {
            LatticeSymbol(symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
                .frame(width: 26, height: 26)
                .background(
                    isOn ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isOn ? .primary : .secondary)
                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            if isOn && hasSettings {
                Button {
                    popoverPresented.toggle()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(popoverPresented ? Color.accentColor : Color.secondary)
                        .frame(width: 28, height: 28)
                        .background(
                            popoverPresented ? Color.accentColor.opacity(0.14) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(settingsTooltip.isEmpty ? title : settingsTooltip)
                .popover(isPresented: $popoverPresented, arrowEdge: .trailing) {
                    popoverContent()
                }
            } else if !isOn && permissionWarning, let onRetryPermission {
                Button(action: onRetryPermission) {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.orange)
                        .frame(width: 26, height: 26)
                        .background(Color.orange.opacity(0.16), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(permissionWarningHelp)
            }

            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

private struct IndicatorListRow: View {
    let symbol: String
    let title: String
    var subtitle: String? = nil
    /// What the indicator leaves to the system while it is on.
    var note: String? = nil
    let available: Bool
    @Binding var isOn: Bool
    var permissionWarning: Bool = false
    var permissionWarningHelp: String = ""
    var onRetryPermission: (() -> Void)? = nil
    var unavailableAction: (() -> Void)? = nil

    private var amberColor: Color {
        Color.orange
    }

    var body: some View {
        HStack(spacing: 12) {
            LatticeSymbol(symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(available && isOn ? Color.accentColor : Color.secondary)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                if !available, let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(amberColor)
                } else if available, isOn, let note {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer()

            if available {
                HStack(spacing: 8) {
                    if !isOn && permissionWarning, let onRetryPermission {
                        Button(action: onRetryPermission) {
                            Image(systemName: "exclamationmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(amberColor)
                                .frame(width: 26, height: 26)
                                .background(amberColor.opacity(0.16), in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(permissionWarningHelp)
                    }
                    Toggle(title, isOn: $isOn)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            } else if let unavailableAction {
                Button(action: unavailableAction) {
                    Text("Enable")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 9)
    }
}
