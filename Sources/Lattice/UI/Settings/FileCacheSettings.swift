// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The File Cache page: the main switch in the title bar, then where dragged
/// files are taken in, the floating window, and what happens to the files.
struct FileCacheSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var shelf = FileCacheService.shared
    @AppStorage(DefaultsKey.shelfEnabled) private var enabled = false
    @AppStorage(DefaultsKey.shelfShortcutEnabled) private var shortcutEnabled = true
    @AppStorage(DefaultsKey.shelfShortcutAddsFinderSelection) private var shortcutAddsFinderSelection = false
    @AppStorage(DefaultsKey.shelfShakeToOpen) private var shake = true
    @AppStorage(DefaultsKey.shelfDropZoneEnabled) private var dropZone = true
    @AppStorage(DefaultsKey.shelfDockPlacement) private var dockPlacement = FileCacheDockPlacement.menuBar.rawValue
    @AppStorage(DefaultsKey.shelfEdgeDragEnabled) private var edgeDrag = false
    @AppStorage(DefaultsKey.shelfCloseAfterDrop) private var closeAfterDrop = false
    @AppStorage(DefaultsKey.shelfRemoveAfterDrop) private var removeAfterDrop = true
    @AppStorage(DefaultsKey.shelfClearOnClose) private var clearOnClose = false
    @AppStorage(DefaultsKey.notchEnabled) private var islandEnabled = false
    @AppStorage(DefaultsKey.notchDragReveal) private var dragReveal = true
    // The island's own page switch moves the choice as well.
    @AppStorage(DefaultsKey.notchShelf) private var islandRoute = true
    @AppStorage(DefaultsKey.notchHiddenModules) private var hiddenPages = ""

    private var text: FileCacheStrings { FeatureStrings.fileCache(l10n.language) }
    private var name: String { SettingsOwnershipStrings.text(.fileCache, l10n.language) }
    private var hasIsland: Bool { islandEnabled && features.isAvailable(.notch) }
    /// Whether the island keeps the files too, which its own page switch turns
    /// on and off as well.
    private var onIsland: Bool {
        _ = (islandRoute, hiddenPages)
        return hasIsland && IslandDestination.files.isShown(in: .standard)
    }
    /// Whether anything but the shortcut can open File Cache, which is all the
    /// app list holds back.
    private var opensWhileDragging: Bool { shake || edgeDrag || (onIsland ? dragReveal : dropZone) }

    var body: some View {
        Group {
            if enabled {
                page
            } else {
                SettingsFeatureEmptyState(title: name, symbol: AppFeature.shelf.symbolName,
                                          description: SettingsOwnershipStrings.text(.cacheCaption, l10n.language)) {
                    Button(SettingsOwnershipStrings.enable(name, l10n.language)) { setEnabled(true) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .toolbar {
            SettingsTitleBarItem(id: "feature-activation-shelf") {
                SettingsTitleBarSwitch(title: SettingsOwnershipStrings.enable(name, l10n.language),
                                       isOn: enabled, apply: setEnabled)
                    .padding(.horizontal, 8)
            }
        }
        .settingsSearchAliases(["shelf", "file cache", "file tray"])
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                placeCard
                    .settingsSectionAnchor(.shelfOptions, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.fileCache(l10n.language).islandKeeps,
                                        anchor: .shelfOptions, feature: .shelf,
                                        shownWhen: DefaultsKey.shelfEnabled,
                                        shownIf: .islandEnabled,
                                        aliases: ["dynamic island"])
                    .settingsSearchable(FeatureStrings.fileCache(l10n.language).dropTarget,
                                        anchor: .shelfOptions, feature: .shelf,
                                        shownWhen: DefaultsKey.shelfEnabled,
                                        aliases: [FeatureStrings.mouseExceptions(l10n.language).listTitle, "drop zone",
                                                  "exclusions", "excluded apps", "ignored apps"])
                    .settingsSearchable(l10n.s.shelfDockPlacement,
                                        anchor: .shelfOptions, feature: .shelf,
                                        shownWhen: DefaultsKey.shelfEnabled,
                                        shownIf: .fileCacheFloats,
                                        aliases: ["menu bar"])
                windowCard
                    .settingsSectionAnchor(.shelfGestures, cornerRadius: 16)
                    .settingsSearchable(FeatureStrings.fileCache(l10n.language).shake,
                                        anchor: .shelfGestures, feature: .shelf,
                                        shownWhen: DefaultsKey.shelfEnabled,
                                        aliases: [FeatureStrings.fileCache(l10n.language).edge,
                                                  FeatureStrings.fileCache(l10n.language).shortcut,
                                                  l10n.s.shelfShortcutFinderSelection, l10n.s.shelfClearOnClose,
                                                  "floating window", "shake", "edge drag", "shortcut", "finder selection",
                                                  "clear on close"])
                filesCard
                    .settingsSectionAnchor(.shelfBehavior, cornerRadius: 16)
                    .settingsSearchable(l10n.s.shelfRemoveAfterDrop,
                                        anchor: .shelfBehavior, feature: .shelf,
                                        shownWhen: DefaultsKey.shelfEnabled,
                                        aliases: [l10n.s.shelfCloseAfterDrop,
                                                  "remove after drop", "close after drop"])
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .settingsExpansionAnimation(value: [hasIsland, onIsland, opensWhileDragging, dropZone, shortcutEnabled,
                                            shortcutAddsFinderSelection, shelf.hotkeyRegistrationFailed])
    }

    // MARK: Dragged files

    /// The island and the menu bar are one choice: files are dropped at the
    /// one or below the other.
    private var placeCard: some View {
        SettingsCard {
            if hasIsland {
                SettingsToggleRow(title: text.islandKeeps, isOn: islandKeeps)
                    .transition(.settingsReveal)
            }
            // One row either way, so only its caption goes as the place changes.
            SettingsToggleRow(title: text.dropTarget, caption: onIsland ? nil : text.dropTargetCaption,
                              isOn: onIsland ? $dragReveal : $dropZone)
                .onChange(of: dragReveal) { _, _ in syncDestination() }
                .onChange(of: dropZone) { _, _ in shelf.syncDragMonitor() }
            if !onIsland && dropZone {
                SettingsControlRow(title: l10n.s.shelfDockPlacement) {
                    Picker(l10n.s.shelfDockPlacement, selection: $dockPlacement) {
                        Text(l10n.s.shelfDockMenuBar).tag(FileCacheDockPlacement.menuBar.rawValue)
                        Text(l10n.s.shelfDockTopCenter).tag(FileCacheDockPlacement.topCenter.rawValue)
                    }
                    .pickerStyle(.menu).labelsHidden().fixedSize()
                    .onChange(of: dockPlacement) { _, _ in shelf.syncDockedShelf() }
                }
                .transition(.settingsReveal)
            }
            if opensWhileDragging {
                let list = FeatureStrings.mouseExceptions(l10n.language)
                AppBundleList(title: list.listTitle, caption: text.ignoredCaption, action: .exclude,
                              removeLabel: list.removeButton, bundleIDs: shelf.automaticExclusions,
                              usesSheet: true, sheetTitle: list.listTitle, canRemove: { _ in true },
                              onAdd: shelf.addAutomaticExclusion, onRemove: shelf.removeAutomaticExclusion)
                    .transition(.settingsReveal)
            }
        }
    }

    private var islandKeeps: Binding<Bool> {
        Binding(get: { onIsland }, set: { keeps in
            IslandDestination.files.setShown(keeps, in: .standard)
            syncDestination()
        })
    }

    // MARK: Floating window

    private var windowCard: some View {
        SettingsCard(title: SettingsOwnershipStrings.text(.floatingWindow, l10n.language)) {
            SettingsToggleRow(title: text.shake, caption: text.shakeCaption, isOn: $shake)
                .onChange(of: shake) { _, _ in shelf.syncDragMonitor() }
            SettingsToggleRow(title: text.edge, caption: text.edgeCaption, isOn: $edgeDrag)
                .onChange(of: edgeDrag) { _, _ in shelf.syncDragMonitor() }
            CompactShortcutPreferenceRow(title: text.shortcut,
                                         role: .shelf, enabledKey: DefaultsKey.shelfShortcutEnabled) {
                shelf.syncHotkey()
            }
            if shortcutEnabled {
                if shelf.hotkeyRegistrationFailed {
                    Text(l10n.s.shortcutUnavailable)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .transition(.settingsReveal)
                }
                SettingsToggleRow(title: l10n.s.shelfShortcutFinderSelection,
                                  caption: shortcutAddsFinderSelection ? l10n.s.finderAutomationNote : text.finderCaption,
                                  isOn: $shortcutAddsFinderSelection)
                    .transition(.settingsReveal)
            }
            SettingsToggleRow(title: l10n.s.shelfClearOnClose, caption: text.pinnedStay, isOn: $clearOnClose)
        }
    }

    // MARK: Files

    private var filesCard: some View {
        SettingsCard {
            SettingsToggleRow(title: l10n.s.shelfRemoveAfterDrop, caption: text.pinnedStay, isOn: $removeAfterDrop)
            SettingsToggleRow(title: l10n.s.shelfCloseAfterDrop, isOn: $closeAfterDrop)
        }
    }

    private func syncDestination() {
        NotchService.shared.syncWithPreferences()
        shelf.syncWithPreferences()
    }

    private func setEnabled(_ on: Bool) {
        enabled = on
        FeatureRuntime.shared.sync([.shelf])
        settingsFinishAvailabilityChange()
    }
}
