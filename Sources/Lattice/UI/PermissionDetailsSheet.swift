// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Presentation only: viewing usage never requests or changes a permission.
struct PermissionDetailsSheet: View {
    struct Item: Identifiable {
        var id: String { name }
        let name: String
        let symbolName: String?
    }

    @Environment(\.dismiss) private var dismiss
    let title: String
    let explanation: String
    let items: [Item]
    let isUnused: Bool
    let hub: FeatureCatalogStrings
    let onOpenSystemSettings: (() -> Void)?

    init(title: String,
         explanation: String,
         features: [(name: String, symbolName: String?)],
         isUnused: Bool,
         hub: FeatureCatalogStrings,
         onOpenSystemSettings: (() -> Void)? = nil) {
        self.title = title
        self.explanation = explanation
        self.items = features.map { Item(name: $0.name, symbolName: $0.symbolName) }
        self.isUnused = isUnused
        self.hub = hub
        self.onOpenSystemSettings = onOpenSystemSettings
    }

    init(title: String,
         explanation: String,
         featureNames: [String],
         isUnused: Bool,
         hub: FeatureCatalogStrings,
         onOpenSystemSettings: (() -> Void)? = nil) {
        self.title = title
        self.explanation = explanation
        self.items = featureNames.map { Item(name: $0, symbolName: nil) }
        self.isUnused = isUnused
        self.hub = hub
        self.onOpenSystemSettings = onOpenSystemSettings
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                // Title and explanation read as one block, not two items.
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.bold())
                    Text(explanation)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Text(usedByHeader)
                        .font(.headline)
                    if items.isEmpty {
                        if isUnused {
                            Label(hub.unusedBanner, systemImage: "info.circle")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(12)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                        } else {
                            Text(hub.usedByNone)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(items) { item in
                                    HStack(spacing: 10) {
                                        LatticeSymbol(item.symbolName ?? "app.fill")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.tint)
                                            .frame(width: 24, height: 24)
                                            .background(Color.accentColor.opacity(0.12),
                                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        Text(item.name)
                                            .font(.body)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.secondary.opacity(0.08),
                                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }
                        .frame(maxHeight: 360)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            // A popover closes on a click outside or Escape; it needs no Done.
            if let onOpenSystemSettings {
                Button(hub.openSystemSettings, action: onOpenSystemSettings)
                    .buttonStyle(.link)
                    .accessibilityIdentifier("permission.open-system-settings")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
            }
        }
        .frame(width: 460)
        // No Done button: Escape still closes it where it shows as a sheet.
        .background {
            Button("", action: { dismiss() })
                .keyboardShortcut(.cancelAction)
                .hidden()
                .accessibilityHidden(true)
        }
    }

    private var usedByHeader: String {
        let raw = hub.usedByFormat
            .replacingOccurrences(of: "%@", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.hasSuffix(":") || raw.hasSuffix("：") ? raw : "\(raw):"
    }
}
