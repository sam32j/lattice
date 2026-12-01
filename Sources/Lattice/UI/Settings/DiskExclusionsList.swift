// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The disks "Eject all disks" leaves mounted.
/// Presents an Application Listing Panel (ALP) style row with an "Edit…" button,
/// opening a dedicated sheet with saved exclusions and auto-discovered mounted disks.
struct DiskExclusionsList: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var protection = DiskProtectionService.shared
    @State private var showingSheet = false

    private var strings: DiskExclusionStrings {
        FeatureStrings.diskExclusions(l10n.language)
    }

    var body: some View {
        SettingsRow(symbol: "externaldrive.badge.checkmark", title: strings.rowTitle, caption: strings.caption) {
            Button(SettingsAppListStrings.text(l10n.language).edit) {
                showingSheet = true
            }
        }
        .sheet(isPresented: $showingSheet) {
            exclusionsSheet
        }
    }

    private var exclusionsSheet: some View {
        let candidates = mountedCandidateDrives
        return AppListSheet(
            caption: strings.caption,
            title: strings.rowTitle,
            centersContent: protection.excludedVolumes.isEmpty && candidates.isEmpty,
            onDone: { showingSheet = false }
        ) {
            if protection.excludedVolumes.isEmpty && candidates.isEmpty {
                ContentUnavailableView(strings.emptyTitle, systemImage: "externaldrive.badge.xmark")
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    section(strings.savedSection) {
                        if protection.excludedVolumes.isEmpty {
                            emptyLine(strings.noSavedDisks)
                        } else {
                            ForEach(protection.excludedVolumes, id: \.self) { name in
                                diskRow(name, symbol: "externaldrive.fill") {
                                    Button { protection.removeExcludedVolume(name) } label: {
                                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(strings.removeButton): \(name)")
                                }
                            }
                        }
                    }

                    Divider()

                    section(strings.discoverySection) {
                        if candidates.isEmpty {
                            emptyLine(strings.noDiscoveredDisks)
                        } else {
                            ForEach(candidates, id: \.self) { drive in
                                diskRow(drive, symbol: "externaldrive") {
                                    Button { protection.addExcludedVolume(drive) } label: {
                                        Image(systemName: "plus.circle.fill").foregroundStyle(Color.accentColor)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(strings.addButton): \(drive)")
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        } footer: {
            EmptyView()
        }
    }

    // Styled like the other app list sheets: rows sit on the sheet's own
    // background at body size, under a plain section title.
    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 16) { rows() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diskRow<Accessory: View>(_ name: String, symbol: String,
                                          @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
            Text(name).lineLimit(1)
            Spacer(minLength: 8)
            accessory()
        }
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary)
    }

    private var mountedCandidateDrives: [String] {
        let keys: Set<URLResourceKey> = [
            .volumeIsInternalKey, .volumeIsRemovableKey,
            .volumeIsEjectableKey, .volumeIsLocalKey,
            .volumeIsRootFileSystemKey,
            .volumeNameKey,
            .volumeLocalizedNameKey,
            .volumeUUIDStringKey,
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys),
            options: [.skipHiddenVolumes]) else { return [] }
        let currentExcluded = Set(protection.excludedVolumes.map { $0.lowercased() })
        var results: [String] = []
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: keys) else { continue }
            let isOfferable = QuickTogglesSupport.shouldOfferEject(
                isInternal: values.volumeIsInternal ?? false,
                isRemovable: values.volumeIsRemovable ?? false,
                isEjectable: values.volumeIsEjectable ?? false,
                isLocal: values.volumeIsLocal ?? false,
                isRootFileSystem: values.volumeIsRootFileSystem ?? (url.path == "/")
            )
            guard isOfferable else { continue }
            let name = values.volumeLocalizedName ?? values.volumeName ?? url.lastPathComponent
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let alreadyExcluded = QuickTogglesSupport.isExcluded(
                volumeName: trimmed,
                volumeUUID: values.volumeUUIDString,
                mountPath: url.path,
                excludedVolumes: currentExcluded)
            if !trimmed.isEmpty, !alreadyExcluded, !results.contains(trimmed) {
                results.append(trimmed)
            }
        }
        return results.sorted()
    }
}
