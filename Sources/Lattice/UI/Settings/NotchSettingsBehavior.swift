import SwiftUI
import EventKit

extension NotchSettings {
    var openingCard: some View {
        let opening = FeatureStrings.notchOpening(l10n.language)
        return SettingsCard(title: opening.opening) {
            HStack(spacing: 8) {
                choice(opening.clickToOpen, symbol: "cursorarrow", selected: !hover) {
                    hideUntilHover = false
                    hover = false
                }
                choice(opening.hoverToOpen, symbol: "cursorarrow.motionlines", selected: hover) {
                    hover = true
                }
            }
            if hover {
                VStack(alignment: .leading, spacing: 13) {
                    SettingsControlRow(title: opening.actionOnHover) {
                        Picker(opening.actionOnHover, selection: $hoverExpand) {
                            Text(opening.preview).tag(false)
                            Text(opening.expand).tag(true)
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                    hoverDelayPicker(opening)
                    if hoverExpand {
                        VStack(alignment: .leading, spacing: 13) {
                            closeDelayPicker(opening)
                            SettingsToggleRow(title: opening.openVisibleActivity,
                                              caption: opening.openVisibleActivityHint,
                                              isOn: $opensActivity)
                        }
                        .transition(.settingsReveal)
                    }
                    SettingsToggleRow(title: opening.hiddenUntilHover,
                                      caption: opening.hiddenUntilHoverHint,
                                      isOn: $hideUntilHover)
                    if hideUntilHover {
                        SettingsToggleRow(title: opening.showLiveActivity,
                                          isOn: $hiddenShowsActivity)
                                              .transition(.settingsReveal)
                    }
                }
                .transition(.settingsReveal)
            }
        }
    }

    var defaultPageBinding: Binding<String> {
        Binding(get: {
            guard returnHome else { return "" }
            if homeModule == NotchModule.controls.rawValue || homeModule == NotchModule.mixer.rawValue
                || homeModule == NotchReopeningDestination.explore.rawValue
                || homeModule == "system" {
                return NotchModule.hub.rawValue
            }
            return NotchModule(rawValue: homeModule)?.rawValue
                ?? NotchModule.hub.rawValue
        }, set: { value in
            returnHome = !value.isEmpty
            if returnHome { homeModule = value }
        })
    }

    var defaultPageModules: [NotchModule] {
        var modules = NotchSupport.modules().filter { $0 != .controls && $0 != .mixer }
        if let saved = NotchModule(rawValue: homeModule), saved != .controls, saved != .mixer, !modules.contains(saved) {
            modules.append(saved)
        }
        return modules.filter { $0 != .hub && $0 != .controls && $0 != .mixer }.sorted {
            $0.title(l10n.language).compare($1.title(l10n.language), options: [.caseInsensitive, .numeric],
                                          locale: Locale(identifier: l10n.language.rawValue)) == .orderedAscending
        }
    }
}

struct NotchDefaultPagePicker: View {
    let title: String
    @Binding var selection: String
    let lastPageTitle: String
    let hubTitle: String
    let modules: [(id: String, title: String)]

    var body: some View {
        Picker(title, selection: $selection) {
            Text(lastPageTitle).tag("")
            Text(hubTitle).tag(NotchModule.hub.rawValue)
            ForEach(modules, id: \.id) { module in
                Text(module.title).tag(module.id)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
    }
}

extension NotchSettings {

    func hoverDelayPicker(_ strings: NotchOpeningStrings) -> some View {
        let binding = Binding<NotchDelayPreset>(
            get: { NotchDelayPreset.closestHoverPreset(for: hoverDelay) },
            set: { hoverDelay = $0.hoverDelay }
        )
        return SettingsControlRow(title: strings.hoverDelay, caption: strings.hoverDelayHint) {
            Picker(strings.hoverDelay, selection: binding) {
                ForEach(NotchDelayPreset.allCases) { preset in
                    Text(preset.title(l10n.language)).tag(preset)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
    }

    func closeDelayPicker(_ strings: NotchOpeningStrings) -> some View {
        let binding = Binding<NotchDelayPreset>(
            get: { NotchDelayPreset.closestClosePreset(for: closeDelay) },
            set: { closeDelay = $0.closeDelay }
        )
        return SettingsControlRow(title: strings.closeDelay, caption: strings.closeDelayHint) {
            Picker(strings.closeDelay, selection: binding) {
                ForEach(NotchDelayPreset.allCases) { preset in
                    Text(preset.title(l10n.language)).tag(preset)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
    }

    func choice(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                Text(title).font(.system(size: 11, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity, minHeight: 68).padding(8)
                .foregroundStyle(selected ? Color.accentColor : .primary)
                .background(selected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor.opacity(0.7) : .clear, lineWidth: 1) }
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    func showModule(_ module: NotchModule) {
        if module == .hub {
            router.request(FeatureSettingsDestination(.general))
        } else {
            router.request(FeatureSettingsDestination(.notchWidget(module)))
        }
    }

    /// The one feature a page needs; Captures accepts any of several.
    func moduleFeature(_ module: NotchModule) -> AppFeature? {
        switch module {
        case .controls, .music, .captures, .videoDownloader: return nil
        case .mixer: return .mixer
        case .clipboard: return .clipboardHistory
        case .files: return .shelf
        case .hub: return .quickLauncher
        case .calendar: return .notchCalendar
        case .notifications: return .notchNotifications
        case .timer: return .notchTimer
        case .camera: return .cameraPreview
        case .downloads: return .notchDownloads
        case .scratchpad: return .scratchpad
        case .agents: return .notchAgents
        case .watch: return .notchWatch
        case .snippets: return .textSnippets
        }
    }

    /// Dedicated controls remain on Content even when uninstalled; other
    /// features lead to their installation row in Features.
    func pageAction(_ module: NotchModule, feature: AppFeature?) -> () -> Void {
        {
            if let feature, !feature.isAvailable, !feature.isManagedOnDedicatedPage { feature.showInFeatures() }
            else { showModule(module) }
        }
    }

    /// What the closed island rests with while it is on, by its own rule. The
    /// island switch stands apart, so with the island off this still shows
    /// what it would rest with. A saved battery reading on a Mac without a
    /// battery rests with nothing.
    var restingChoice: NotchIdleContent {
        let choice = NotchSupport.idleContent()
        return choice == .battery && !PowerSampler.hasInternalBattery ? .none : choice
    }


}
