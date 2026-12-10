// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Fixed island height for Detrack URL so the Dynamic Island wraps its active
/// state tightly (compact when idle, expanding smoothly as cleaned links arrive).
enum URLCleanerIslandLayout {
    static func height(for service: URLCleanerService) -> CGFloat {
        let enabled = UserDefaults.standard.bool(forKey: DefaultsKey.urlCleanerEnabled)
        let auto = UserDefaults.standard.object(forKey: DefaultsKey.urlSanitizerAutoRemove) as? Bool ?? true
        if enabled && auto && service.isRunning {
            guard !service.recent.isEmpty else { return 112 }
            let rows = min(3, service.recent.count)
            return 24 + CGFloat(rows) * 52 + CGFloat(max(0, rows - 1)) * 6 + 4
        }
        return 136
    }
}

struct PanelURLCleanerView: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var cleaner = URLCleanerService.shared
    @AppStorage(DefaultsKey.urlSanitizerAutoRemove) private var autoClean = true
    /// The main switch: auto-clean only runs while it is on.
    @AppStorage(DefaultsKey.urlCleanerEnabled) private var sanitizerEnabled = false
    // The service reads the rules itself. `result` reads them too, so a rule
    // changed in Settings while the panel sits beside it redraws the result.
    @AppStorage(DefaultsKey.urlSanitizerSites) private var storedSites = ""
    @Environment(\.notchPresentation) private var inNotch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var input = ""
    @State private var copied: String?
    @State private var copiedRecentID: UUID?
    @State private var hoveringClear = false

    var showHeader: Bool = true
    var onClose: () -> Void = {}

    /// Worked out from the field on every render, so Copy always takes the
    /// link that is in the field now under the rules in force now.
    private var result: URLCleaning.Result? {
        _ = storedSites
        return cleaner.clean(input)
    }

    private var isAutoMode: Bool {
        sanitizerEnabled && autoClean && cleaner.isRunning
    }

    private var isCopiedCurrent: Bool {
        if let copied, let url = result?.url { return copied == url }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showHeader { header }
            if isAutoMode {
                autoCleanModeView
            } else {
                manualModeView
            }
        }
        .padding(.horizontal, inNotch ? 2 : 0)
        .onAppear { PanelInteractionState.shared.viewKeepsPopoverOpen = true }
        .onDisappear { PanelInteractionState.shared.viewKeepsPopoverOpen = false }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Label(l10n.s.urlCleanerName, systemImage: "link")
                .font(.system(size: 12, weight: .semibold))
            Spacer()
            Button {
                SettingsRouter.shared.request(FeatureSettingsDestination(.urlCleaner))
                (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(FeatureStrings.hubCustomization(l10n.language).openSettings)
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(l10n.s.uninstallerCancel)
        }
    }

    // MARK: - Mode A: Automatic Clipboard Detracking (Empty & History States)

    @ViewBuilder
    private var autoCleanModeView: some View {
        if cleaner.recent.isEmpty {
            autoReadyEmptyState
        } else {
            autoCleanHistoryView
        }
    }

    private var autoReadyEmptyState: some View {
        let strings = FeatureStrings.urlSanitizer(l10n.language)
        return VStack(spacing: 10) {
            Image(systemName: "link")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.green)
                .frame(width: 38, height: 38)
                .background(Color.green.opacity(inNotch ? 0.14 : 0.12),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.green.opacity(0.22), lineWidth: 0.75)
                )
                .accessibilityHidden(true)

            VStack(spacing: 3) {
                Text(strings.autoReadyTitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(strings.recentEmptyHint)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(NotchHubTileSurface(enabled: inNotch, cornerRadius: inNotch ? 20 : 14, interactive: false))
    }

    private var autoCleanHistoryView: some View {
        let strings = FeatureStrings.urlSanitizer(l10n.language)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(strings.recentTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        cleaner.clearRecent()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "trash")
                            .font(.system(size: 9.5, weight: .medium))
                        Text(strings.clearRecent)
                            .font(.system(size: 10.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(hoveringClear ? Color.primary : Color.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Color.primary.opacity(hoveringClear ? (inNotch ? 0.12 : 0.08) : 0),
                        in: Capsule()
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { hoveringClear = $0 }
                .accessibilityLabel(strings.clearRecent)
            }
            .padding(.horizontal, 4)

            TimelineView(.periodic(from: .now, by: 30)) { context in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(cleaner.recent) { entry in
                            URLCleanerHistoryRow(
                                entry: entry,
                                now: context.date,
                                language: l10n.language,
                                inNotch: inNotch,
                                reduceMotion: reduceMotion,
                                isCopied: copiedRecentID == entry.id,
                                onCopyCleaned: { copyRecent(entry.cleaned, id: entry.id) },
                                onCopyOriginal: { copyRecent(entry.original, id: entry.id) }
                            )
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func copyRecent(_ url: String, id: UUID) {
        cleaner.copy(url)
        copiedRecentID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if copiedRecentID == id { copiedRecentID = nil }
        }
    }

    // MARK: - Mode B: Manual URL Detracking

    private var manualModeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            inputRow
            resultSection
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var inputRow: some View {
        let canCopy = result != nil
        let actionTitle = canCopy
            ? (isCopiedCurrent ? l10n.s.urlCleanerCopied : l10n.s.urlCleanerCopyButton)
            : l10n.s.urlCleanerPasteButton
        let actionSymbol = canCopy
            ? (isCopiedCurrent ? "checkmark" : "doc.on.doc")
            : "doc.on.clipboard"

        return HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "link")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                TextField(l10n.s.urlCleanerInputPlaceholder, text: $input)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit {
                        if result != nil { copy() }
                    }
                    .onChange(of: input) { _, _ in
                        if copied != nil, copied != result?.url { copied = nil }
                    }

                if !input.isEmpty {
                    Button {
                        clearInput()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(l10n.s.urlCleanerClearButton)
                    .accessibilityLabel(l10n.s.urlCleanerClearButton)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .modifier(NotchHubTileSurface(enabled: inNotch, cornerRadius: 12,
                                          selected: !input.isEmpty, interactive: false))

            Button {
                if canCopy { copy() } else { paste() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: actionSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isCopiedCurrent ? Color.green : Color.primary)
                    Text(actionTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(minWidth: 74, minHeight: 36, maxHeight: 36)
                .modifier(NotchHubTileSurface(enabled: inNotch, cornerRadius: 12,
                                              selected: canCopy, interactive: !inNotch))
            }
            .buttonStyle(HubControlPressStyle(reduceMotion: reduceMotion, pressedScale: 0.94))
            .fixedSize(horizontal: true, vertical: false)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: canCopy)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isCopiedCurrent)
    }

    @ViewBuilder
    private var resultSection: some View {
        if let output = result?.url {
            let outcome = URLCleaning.outcome(for: result, input: input)
            let changed: Bool = {
                switch outcome {
                case .rewritten, .removed: return true
                case .notAURL, .unchanged: return false
                }
            }()
            VStack(alignment: .leading, spacing: 5) {
                Text(output)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 5) {
                    Image(systemName: isCopiedCurrent || changed ? "checkmark" : "minus")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isCopiedCurrent || changed ? Color.green : Color.secondary)
                    Text(message)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .modifier(NotchHubTileSurface(enabled: inNotch, cornerRadius: inNotch ? 16 : 12,
                                          interactive: false))
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
        } else if !input.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.orange)
                Text(message)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.orange.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 4)
            .transition(.opacity)
        }
    }

    private var message: String {
        if let copied, copied == result?.url { return l10n.s.urlCleanerCopied }
        switch URLCleaning.outcome(for: result, input: input) {
        case .notAURL: return l10n.s.urlCleanerNoURL
        case .unchanged: return l10n.s.urlCleanerNoChange
        case .rewritten: return l10n.s.urlCleanerCleaned
        case .removed(let names):
            return String(format: l10n.s.urlCleanerRemovedFormat, names.joined(separator: ", "))
        }
    }

    /// Through the shared lane: a direct read here would both race the
    /// clipboard services on AppKit's pasteboard cache and hang the button
    /// (and with it the app) on a promised flavour nobody renders any more.
    private func paste() {
        GeneralPasteboardAccess.shared.async({
            NSPasteboard.general.string(forType: .string) ?? ""
        }, then: { pasted in
            self.input = pasted
        })
    }

    private func copy() {
        guard let result else { return }
        cleaner.copy(result.url)
        cleaner.record(original: input.trimmingCharacters(in: .whitespacesAndNewlines), result: result)
        copied = result.url
    }

    private func clearInput() {
        input = ""
        copied = nil
    }
}

private struct URLCleanerHistoryRow: View {
    let entry: URLCleanerService.RecentClean
    let now: Date
    let language: AppLanguage
    let inNotch: Bool
    let reduceMotion: Bool
    let isCopied: Bool
    let onCopyCleaned: () -> Void
    let onCopyOriginal: () -> Void

    @State private var hovered = false

    private var domainInitial: String? {
        let trimmed = entry.host.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() }
    }

    private var relativeTime: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: language.rawValue)
        formatter.unitsStyle = .abbreviated
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: min(entry.date, now), relativeTo: now)
    }

    var body: some View {
        let strings = FeatureStrings.urlSanitizer(language)
        let cornerRadius: CGFloat = inNotch ? 14 : 11
        HStack(spacing: 10) {
            Button(action: onCopyCleaned) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(inNotch ? 0.08 : 0.06))
                        if let initial = domainInitial {
                            Text(initial)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary.opacity(0.8))
                        } else {
                            Image(systemName: "link")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(entry.host.isEmpty ? entry.cleaned : entry.host)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("·")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                            Text(relativeTime)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        Text(entry.cleaned)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                if hovered, !isCopied, entry.original != entry.cleaned {
                    Button(action: onCopyOriginal) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(inNotch ? 0.1 : 0.07), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(strings.copyOriginal)
                    .accessibilityLabel(strings.copyOriginal)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }

                if isCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.green)
                        .frame(minWidth: 22)
                        .transition(.scale.combined(with: .opacity))
                } else if entry.trackerCount > 0 {
                    Text("-\(entry.trackerCount)")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Color.green.opacity(0.95))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.green.opacity(inNotch ? 0.14 : 0.11), in: Capsule())
                        .fixedSize()
                } else {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
        .modifier(NotchHubTileSurface(enabled: inNotch, cornerRadius: cornerRadius,
                                      selected: isCopied, interactive: false))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: isCopied)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: hovered)
    }
}
