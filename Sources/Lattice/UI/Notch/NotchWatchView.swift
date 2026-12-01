// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchWatchSettingsControls: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchWatchEnabled) private var enabled = true
    @AppStorage(DefaultsKey.notchWatchSound) private var sound = true
    private var text: NotchWatchStrings { FeatureStrings.notchWatch(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(text.title, isOn: $enabled.animation(reduceMotion ? nil : .settingsExpansion))
                .disabled(!AppFeature.notchWatch.isAvailable)
            Text(text.description).font(.caption).foregroundStyle(.secondary)
            if enabled {
                Toggle(text.sound, isOn: $sound)
                PermissionRow(kind: .screenRecording)
            }
        }
        .onChange(of: enabled) { NotchService.shared.syncWithPreferences() }
    }
}

/// The page: full-bleed live viewport with floating HUD controls and a docked
/// rule footer, keeping the island's top band clear.
struct NotchWatchView: View {
    let size: CGSize
    var isFloatingCapsule: Bool = false
    @ObservedObject private var watch = NotchWatchService.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchWatchEnabled) private var enabled = true
    @Environment(\.notchSettingsPreview) private var preview

    private var isCompactWidth: Bool { size.width < 460 }

    var body: some View {
        Group {
            if !enabled || watch.target == nil || preview {
                NotchWatchSetupView(isFloatingCapsule: isFloatingCapsule)
            } else {
                VStack(alignment: .leading, spacing: NotchLayout.rowSpacing) {
                    NotchWatchViewport(isFloatingCapsule: isFloatingCapsule)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    NotchWatchFooter(isCompactWidth: isCompactWidth)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { if !preview { watch.setPageVisible(true, isFloatingCapsule: isFloatingCapsule) } }
        .onDisappear { if !preview { watch.setPageVisible(false, isFloatingCapsule: isFloatingCapsule) } }
    }
}

/// Full-bleed live preview card with floating top/bottom HUD overlays and a
/// scrollable/pannable viewport at fill scale.
private struct NotchWatchViewport: View {
    let isFloatingCapsule: Bool
    @ObservedObject private var watch = NotchWatchService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var panOffset: CGSize = .zero
    @State private var viewportSize: CGSize = .zero
    private var text: NotchWatchStrings { FeatureStrings.notchWatch(l10n.language) }

    private var lines: [String] { NotchWatchSupport.lines(in: watch.text) }

    private var isFinished: Bool {
        if case .finished = watch.state { return true }
        return false
    }

    private var imageSize: CGSize {
        guard let image = watch.preview else { return .zero }
        return CGSize(width: CGFloat(image.width), height: CGFloat(image.height))
    }

    var body: some View {
        ZStack {
            previewSurface
            NotchWatchPanOverlay(
                allowsDragPan: !isFloatingCapsule,
                movesWindowOnDrag: isFloatingCapsule,
                hasImage: watch.preview != nil,
                onPan: { delta in
                    panOffset = clampedOffset(
                        CGSize(width: panOffset.width + delta.width, height: panOffset.height + delta.height),
                        imageSize: imageSize,
                        viewportSize: viewportSize
                    )
                }
            )
            scrims
            centerOverlay
            VStack(spacing: 0) {
                topHUD
                Spacer(minLength: 0)
                bottomHUD
            }
            .padding(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .onChange(of: watch.target) { _, _ in panOffset = .zero }
        .onChange(of: imageSize) { _, next in
            panOffset = clampedOffset(panOffset, imageSize: next, viewportSize: viewportSize)
        }
    }

    private var previewSurface: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                if let image = watch.preview {
                    let displayed = fillDisplayedSize(
                        imageSize: CGSize(width: CGFloat(image.width), height: CGFloat(image.height)),
                        viewportSize: size
                    )
                    Image(decorative: image, scale: 2)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: displayed.width, height: displayed.height)
                        .offset(panOffset)
                        .opacity(watch.state == .hidden ? 0.35 : isFinished ? 0.55 : 1)
                        .blur(radius: watch.state == .hidden ? 6 : isFinished ? 1.5 : 0)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .onAppear { viewportSize = size }
            .onChange(of: size) { _, next in
                viewportSize = next
                panOffset = clampedOffset(panOffset, imageSize: imageSize, viewportSize: next)
            }
        }
        .allowsHitTesting(false)
    }

    private func fillDisplayedSize(imageSize: CGSize, viewportSize: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0,
              viewportSize.width > 0, viewportSize.height > 0 else { return viewportSize }
        let ratio = max(viewportSize.width / imageSize.width, viewportSize.height / imageSize.height)
        return CGSize(width: imageSize.width * ratio, height: imageSize.height * ratio)
    }

    private func clampedOffset(_ raw: CGSize, imageSize: CGSize, viewportSize: CGSize) -> CGSize {
        let displayed = fillDisplayedSize(imageSize: imageSize, viewportSize: viewportSize)
        let maxX = max(0, (displayed.width - viewportSize.width) / 2)
        let maxY = max(0, (displayed.height - viewportSize.height) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, raw.width)),
            height: min(maxY, max(-maxY, raw.height))
        )
    }

    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.58), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 46)
            Spacer(minLength: 0)
            LinearGradient(colors: [.clear, .black.opacity(0.64)], startPoint: .top, endPoint: .bottom)
                .frame(height: 54)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var centerOverlay: some View {
        if watch.state == .hidden {
            VStack(spacing: 8) {
                Label(watch.permissionMissing ? text.permissionHint : text.hidden,
                      systemImage: watch.permissionMissing ? "lock" : "eye.slash")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                if watch.permissionMissing {
                    NotchPillButton(title: text.allowAccess, prominent: true) {
                        Permissions.shared.requestScreenRecording()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 320)
            .background(.black.opacity(0.66), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
            }
        } else if watch.preview == nil && watch.state == .watching {
            ProgressView()
                .controlSize(.small)
                .tint(.white.opacity(0.8))
        }
    }

    private var topHUD: some View {
        HStack(spacing: 8) {
            NotchWatchIdentityPill()
            Spacer(minLength: 6)
            NotchWatchActionsPill(isFloatingCapsule: isFloatingCapsule)
        }
    }

    @ViewBuilder private var bottomHUD: some View {
        if case .finished(let outcome) = watch.state {
            outcomeBanner(outcome)
        } else {
            HStack(spacing: 8) {
                if lines.isEmpty {
                    noTextPill
                } else {
                    headlineMenuPill
                }
                Spacer(minLength: 4)
                if watch.alertsEnabled, watch.condition == .settles,
                   watch.state == .watching, let elapsed = watch.settleElapsed {
                    settlingPill(elapsed: elapsed)
                }
            }
        }
    }

    private var showsSettlingPill: Bool {
        watch.alertsEnabled && watch.condition == .settles
            && watch.state == .watching && watch.settleElapsed != nil
    }

    private var maxHeadlineTextWidth: CGFloat {
        let base = viewportSize.width > 0 ? viewportSize.width : 360
        let reserved: CGFloat = showsSettlingPill ? 176 : 56
        return max(88, base - reserved)
    }

    private var headlineMenuPill: some View {
        Menu {
            Section(text.inIsland) {
                menuChoice(text.automatic, selected: watch.headlineLine == nil) { watch.setHeadlineLine(nil) }
                ForEach(Array(lines.prefix(12).enumerated()), id: \.offset) { index, line in
                    menuChoice(line, selected: watch.headlineLine == index) { watch.setHeadlineLine(index) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(watch.headline.isEmpty ? text.noText : watch.headline)
                    .font(.system(size: 12.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: maxHeadlineTextWidth, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize()
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(.black.opacity(0.58), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 1) }
        .layoutPriority(-1)
        .help(text.inIsland)
        .accessibilityLabel(text.inIsland)
        .accessibilityValue(watch.headline)
    }

    private var noTextPill: some View {
        Text(text.noText)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.62))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(.black.opacity(0.48), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1) }
    }

    private func settlingPill(elapsed: TimeInterval) -> some View {
        let total = NotchWatchTracker.settleInterval
        let fraction = max(0, min(1, elapsed / total))
        return HStack(spacing: 6) {
            Image(systemName: "hourglass")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.orange)
            Text(text.still(Int(elapsed.rounded()), Int(total)))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(Color.orange).frame(width: 34 * fraction)
            }
            .frame(width: 34, height: 3.5)
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(.black.opacity(0.58), in: Capsule())
        .overlay { Capsule().strokeBorder(.orange.opacity(0.32), lineWidth: 1) }
        .help(text.settlesHint)
    }

    private func outcomeBanner(_ outcome: NotchWatchOutcome) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                outcomeLabel(outcome)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 8)
                outcomeActions
            }
            VStack(alignment: .leading, spacing: 8) {
                outcomeLabel(outcome)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    outcomeActions
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder((outcome == .closed ? Color.white : Color.green).opacity(0.24), lineWidth: 1)
        }
    }

    private func outcomeLabel(_ outcome: NotchWatchOutcome) -> some View {
        HStack(spacing: 7) {
            Image(systemName: outcome == .closed ? "xmark.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(outcome == .closed ? Color.white.opacity(0.55) : Color.green)
            Text(text.outcome(outcome))
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var outcomeActions: some View {
        if watch.canWatchAgain {
            NotchPillButton(title: text.watchAgain, prominent: false) { watch.watchAgain() }
                .fixedSize(horizontal: true, vertical: false)
        }
        NotchPillButton(title: text.chooseAgain, prominent: true) {
            if isFloatingCapsule {
                NotchWatchService.shared.chooseAreaFromFloatingCapsule()
            } else {
                NotchService.shared.perform { NotchWatchService.shared.chooseAreaFromIsland() }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func menuChoice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if selected { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }
}

/// Top-left HUD pill: breathing live indicator + watched app icon/name/title.
private struct NotchWatchIdentityPill: View {
    @ObservedObject private var watch = NotchWatchService.shared
    @ObservedObject private var l10n = L10n.shared
    private var text: NotchWatchStrings { FeatureStrings.notchWatch(l10n.language) }

    private var watchedTitle: String {
        guard let target = watch.target else { return text.title }
        guard let title = target.windowTitle, title != target.appName else { return target.appName }
        return "\(target.appName) · \(title)"
    }

    private var dotMode: NotchWatchLiveDot.Mode {
        switch watch.state {
        case .watching:
            if watch.alertsEnabled, watch.condition == .settles, watch.settleElapsed != nil {
                return .settling
            }
            return .live
        case .hidden, .idle:
            return .muted
        case .finished(let outcome):
            return outcome == .closed ? .muted : .completed
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            NotchWatchLiveDot(mode: dotMode)
            if let icon = watch.target?.appIcon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 14, height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: NotchModule.watch.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            Group {
                if let target = watch.target, let window = target.windowTitle, window != target.appName {
                    Text("\(Text(target.appName).fontWeight(.semibold).foregroundStyle(.white.opacity(0.95))) \(Text("· " + window).foregroundStyle(.white.opacity(0.58)))")
                } else {
                    Text(watchedTitle)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white.opacity(0.95))
                }
            }
            .font(.system(size: 11.5))
            .lineLimit(1)
            .truncationMode(.middle)
        }
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(.black.opacity(0.58), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1) }
        .help(watchedTitle)
    }
}

/// Smooth breathing red live indicator dot (no expanding beacon ring).
private struct NotchWatchLiveDot: View {
    enum Mode: Equatable {
        case live
        case settling
        case completed
        case muted
    }

    let mode: Mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    private var color: Color {
        switch mode {
        case .live: return Color(nsColor: .systemRed)
        case .settling: return .orange
        case .completed: return .green
        case .muted: return .white.opacity(0.42)
        }
    }

    private var shouldBreathe: Bool {
        !reduceMotion && (mode == .live || mode == .settling)
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .scaleEffect(shouldBreathe && breathing ? 0.84 : 1.0)
            .opacity(shouldBreathe && breathing ? 0.36 : 1.0)
            .animation(
                shouldBreathe ? .easeInOut(duration: 1.45).repeatForever(autoreverses: true) : .default,
                value: breathing
            )
            .onAppear { updateBreathing() }
            .onChange(of: mode) { updateBreathing() }
            .onChange(of: reduceMotion) { updateBreathing() }
            .accessibilityHidden(true)
    }

    private func updateBreathing() {
        breathing = shouldBreathe
    }
}

/// Top-right HUD pill: Reselect Area and Stop Watching only.
private struct NotchWatchActionsPill: View {
    let isFloatingCapsule: Bool
    @ObservedObject private var watch = NotchWatchService.shared
    @ObservedObject private var l10n = L10n.shared
    private var text: NotchWatchStrings { FeatureStrings.notchWatch(l10n.language) }

    var body: some View {
        HStack(spacing: 0) {
            NotchWatchHUDButton(symbol: "viewfinder", title: text.chooseAgain) {
                if isFloatingCapsule {
                    NotchWatchService.shared.chooseAreaFromFloatingCapsule()
                } else {
                    NotchService.shared.perform { NotchWatchService.shared.chooseAreaFromIsland() }
                }
            }
            Rectangle()
                .fill(.white.opacity(0.14))
                .frame(width: 1, height: 13)
            NotchWatchHUDButton(symbol: "xmark", title: text.stop) {
                watch.stop()
            }
        }
        .padding(.horizontal, 2)
        .frame(height: 26)
        .background(.black.opacity(0.58), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1) }
    }
}

private struct NotchWatchHUDButton: View {
    let symbol: String
    let title: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(hovered ? 1 : 0.82))
                .frame(width: 26, height: 22)
                .background(hovered ? .white.opacity(0.14) : .clear, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Docked footer below the viewport: bell toggle grouped directly with the
/// alert condition (which hides when alerts are off), plus a quiet timestamp.
private struct NotchWatchFooter: View {
    let isCompactWidth: Bool
    @ObservedObject private var watch = NotchWatchService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var draftText = ""
    @State private var draftNumber = ""
    @FocusState private var focused: Bool
    private var text: NotchWatchStrings { FeatureStrings.notchWatch(l10n.language) }

    private var showsInputField: Bool {
        watch.alertsEnabled && (watch.condition == .contains || watch.condition == .reaches)
    }

    private var isFinished: Bool {
        if case .finished = watch.state { return true }
        return false
    }

    var body: some View {
        HStack(spacing: 6) {
            alertGroup
            Spacer(minLength: 4)
            if isFinished, let finished = watch.finishedAt {
                Text(text.finishedAt(finished.formatted(Date.FormatStyle(date: .omitted, time: .shortened)
                    .locale(l10n.language.formattingLocale()))))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .layoutPriority(-1)
            } else if !isFinished, let started = watch.startedAt {
                Text(text.since(started.formatted(Date.FormatStyle(date: .omitted, time: .shortened)
                    .locale(l10n.language.formattingLocale()))))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .layoutPriority(-1)
            }
        }
        .frame(height: 26)
        .onAppear { syncDrafts() }
        .onChange(of: watch.condition) { syncDrafts() }
        .onChange(of: watch.matchText) { _, next in
            if !(focused && watch.condition == .contains) {
                draftText = next
            }
        }
        .onChange(of: watch.matchNumber) { _, next in
            if !(focused && watch.condition == .reaches) {
                draftNumber = next.map {
                    NotchWatchSupport.formatted($0, locale: l10n.language.formattingLocale())
                } ?? ""
            }
        }
    }

    @ViewBuilder private var alertGroup: some View {
        if watch.alertsEnabled {
            HStack(spacing: 6) {
                bellButton(active: true)
                conditionMenu
                if showsInputField {
                    inputField
                } else if watch.condition == .settles {
                    Text(text.settlesShort)
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.62))
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(.white.opacity(0.08), in: Capsule())
                        .help(text.settlesHint)
                }
            }
        } else {
            bellButton(active: false)
        }
    }

    private func bellButton(active: Bool) -> some View {
        Button {
            watch.setAlertsEnabled(!watch.alertsEnabled)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: active ? "bell.fill" : "bell.slash")
                    .font(.system(size: 11, weight: .semibold))
                if !active {
                    Text(text.alertsOff)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.white.opacity(active ? 0.92 : 0.56))
            .padding(.horizontal, active ? 8 : 10)
            .frame(height: 24)
            .background(.white.opacity(active ? 0.14 : 0.07), in: Capsule())
            .overlay {
                Capsule().strokeBorder(.white.opacity(active ? 0.16 : 0.08), lineWidth: 1)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(active ? text.alertsOn : text.alertsOff)
        .accessibilityLabel(text.toggleAlerts)
        .accessibilityValue(active ? text.alertsOn : text.alertsOff)
    }

    private var conditionMenu: some View {
        let useCompactLabel = isCompactWidth && showsInputField
        return Menu {
            ForEach(NotchWatchCondition.allCases) { condition in
                Button { watch.setCondition(condition) } label: {
                    if watch.condition == condition {
                        Label(text.condition(condition), systemImage: "checkmark")
                    } else {
                        Label(text.condition(condition), systemImage: condition.symbol)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: watch.condition.symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Text(text.condition(watch.condition, compact: useCompactLabel))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(.white.opacity(0.09), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 1) }
        .help(text.condition(watch.condition))
    }

    private var inputField: some View {
        let number = watch.condition == .reaches
        return TextField(number ? text.numberPlaceholder : text.textPlaceholder,
                         text: number ? $draftNumber : $draftText)
            .textFieldStyle(.plain)
            .font(.system(size: 11.5))
            .focused($focused)
            .onSubmit(apply)
            .onChange(of: focused) { _, isFocused in if !isFocused { apply() } }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .frame(minWidth: 72, maxWidth: isCompactWidth ? 118 : 156)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(.white.opacity(focused ? 0.36 : 0.1), lineWidth: 1)
            }
            .accessibilityLabel(text.condition(watch.condition))
    }

    private func syncDrafts() {
        draftText = watch.matchText
        draftNumber = watch.matchNumber.map {
            NotchWatchSupport.formatted($0, locale: l10n.language.formattingLocale())
        } ?? ""
    }

    private func apply() {
        if watch.condition == .reaches {
            watch.setMatchNumber(draftNumber)
        } else {
            watch.setMatchText(draftText)
        }
    }
}

/// Before anything is watched: what the page does, and the one step that
/// starts it, in the same voice as the island's other empty pages.
private struct NotchWatchSetupView: View {
    var isFloatingCapsule: Bool = false
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchWatchEnabled) private var enabled = true
    /// The page follows a grant made in System Settings while it is shown;
    /// nothing checks for one while it is away.
    @State private var pollingDemandID = UUID()
    private var text: NotchWatchStrings { FeatureStrings.notchWatch(l10n.language) }

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 12) {
                glyph
                copy.multilineTextAlignment(.center)
                actions
            }
            HStack(spacing: 16) {
                glyph
                VStack(alignment: .leading, spacing: 10) {
                    copy.multilineTextAlignment(.leading)
                    actions
                }
            }
        }
        .frame(maxWidth: 360)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { permissions.setActivePermissionSurface(pollingDemandID, visible: true) }
        .onDisappear { permissions.setActivePermissionSurface(pollingDemandID, visible: false) }
    }

    private var glyph: some View {
        Image(systemName: NotchModule.watch.symbol)
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(.white.opacity(0.65))
            .frame(width: 56, height: 56)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityHidden(true)
    }

    private var copy: some View {
        Text(!enabled ? text.description : permissions.screenRecording ? text.setupHint : text.permissionHint)
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.65))
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var actions: some View {
        if !enabled {
            if AppFeature.notchWatch.isAvailable {
                Toggle(text.title, isOn: $enabled)
                    .toggleStyle(.switch)
                    .onChange(of: enabled) { NotchService.shared.syncWithPreferences() }
            }
        } else if !permissions.screenRecording {
            NotchPillButton(title: text.allowAccess, prominent: true) {
                Permissions.shared.requestScreenRecording()
            }
        } else {
            NotchPillButton(title: text.choose, prominent: true) {
                if isFloatingCapsule {
                    NotchWatchService.shared.chooseAreaFromFloatingCapsule()
                } else {
                    NotchService.shared.perform { NotchWatchService.shared.chooseAreaFromIsland() }
                }
            }
        }
    }
}

/// AppKit pan/scroll surface inside the Screen Watcher viewport. Supports
/// two-finger trackpad panning in both Dynamic Island and the floating capsule,
/// drag-to-pan in Dynamic Island, and drag-to-move-window in the floating capsule.
private struct NotchWatchPanOverlay: NSViewRepresentable {
    let allowsDragPan: Bool
    let movesWindowOnDrag: Bool
    let hasImage: Bool
    let onPan: (CGSize) -> Void

    func makeNSView(context: Context) -> NotchWatchPanNSView {
        let view = NotchWatchPanNSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: NotchWatchPanNSView, context: Context) {
        view.allowsDragPan = allowsDragPan
        view.movesWindowOnDrag = movesWindowOnDrag
        view.hasImage = hasImage
        view.onPan = onPan
    }
}

private final class NotchWatchPanNSView: NSView {
    var allowsDragPan = true
    var movesWindowOnDrag = false
    var hasImage = false
    var onPan: ((CGSize) -> Void)?
    private var lastDragLocation: CGPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if movesWindowOnDrag {
            window?.performDrag(with: event)
            return
        }
        guard allowsDragPan, hasImage else { super.mouseDown(with: event); return }
        lastDragLocation = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard allowsDragPan, hasImage else { super.mouseDragged(with: event); return }
        let current = convert(event.locationInWindow, from: nil)
        if let last = lastDragLocation {
            let dx = current.x - last.x
            let dy = -(current.y - last.y)
            onPan?(CGSize(width: dx, height: dy))
        }
        lastDragLocation = current
    }

    override func mouseUp(with event: NSEvent) {
        lastDragLocation = nil
        super.mouseUp(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        guard hasImage else { super.scrollWheel(with: event); return }
        let factor: CGFloat = event.hasPreciseScrollingDeltas ? 1.0 : 10.0
        let dx = event.scrollingDeltaX * factor
        let dy = event.scrollingDeltaY * factor
        if dx != 0 || dy != 0 {
            onPan?(CGSize(width: dx, height: dy))
        }
    }
}

/// The area itself, small, where a reading would be when it holds no text.
struct NotchWatchThumbnail: View {
    let image: CGImage
    let height: CGFloat

    var body: some View {
        // Whole, so a bar shows how far it has filled.
        Image(decorative: image, scale: 2)
            .resizable().interpolation(.medium).aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .frame(width: NotchWatchSupport.thumbnailWidth, height: height)
            .accessibilityHidden(true)
    }
}

/// The watching eye, breathing like a working agent's mark while the area
/// is read, and still, crossed out, while its window is hidden. The motion
/// is stepped at a limited rate and stops whenever the island is not on screen.
struct NotchWatchEye: View {
    let size: CGFloat
    var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NotchWatchEyeBridge(size: size, hidden: hidden, animates: !hidden && !reduceMotion)
            .frame(width: size + 2, height: size + 2)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

private struct NotchWatchEyeBridge: NSViewRepresentable {
    let size: CGFloat
    let hidden: Bool
    let animates: Bool

    func makeNSView(context: Context) -> NotchAgentAnimationView { NotchAgentAnimationView() }
    func updateNSView(_ view: NotchAgentAnimationView, context: Context) {
        let image = NSImage(systemSymbolName: hidden ? "eye.slash" : "eye", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        view.configureGlyph(image: image, size: size, tint: NotchWatchStrip.eyeTint, animates: animates)
    }
    static func dismantleNSView(_ view: NotchAgentAnimationView, coordinator: ()) { view.stop() }
}

/// The eye at the left end and what the area reads at the right, each
/// anchored to its own edge so the silhouette's curve decides the margin.
struct NotchWatchStrip: View {
    static let tint = Color.blue
    /// Softer than the reading, so the mark does not outshine it.
    static let eyeTint = NSColor.systemBlue.withAlphaComponent(0.75)

    @ObservedObject var service: NotchService
    /// Where the island draws it: its own strip as of the last update, or
    /// another display's when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var watch = NotchWatchService.shared
    @ObservedObject private var l10n = L10n.shared

    private var geometry: NotchGeometry { displayGeometry ?? service.compactActivityGeometry }
    private var iconSize: CGFloat {
        NotchWatchSupport.watchIconSize(for: geometry.compactActivityContentHeight)
    }
    private var textSize: CGFloat { NotchTimerSupport.stripTextSize(height: geometry.compactActivityContentHeight) }
    private var iconInset: CGFloat { geometry.compactActivityEdgeInset(boxHeight: iconSize, radius: iconSize / 2) }
    private var textInset: CGFloat { geometry.compactActivityEdgeInset(boxHeight: textSize * 0.72, radius: 0) }
    private var leadingWingWidth: CGFloat {
        guard !geometry.floats else { return geometry.compactActivityWingWidth }
        return min(geometry.compactActivityWingWidth, NotchWatchSupport.watchLeadingWing(in: geometry))
    }

    var body: some View {
        HStack(spacing: 0) {
            Button { service.openActivity(.watch) } label: {
                NotchWatchEye(size: iconSize, hidden: watch.state == .hidden)
                    .padding(.leading, iconInset)
                    .frame(width: leadingWingWidth, alignment: .leading)
                    .opacity(leadingWingWidth >= 28 ? 1 : 0)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Color.clear.frame(width: geometry.compactActivityCameraGap)

            Button { service.openDefault() } label: {
                reading
                    .padding(.trailing, textInset)
                    .frame(width: geometry.compactActivityWingWidth, alignment: .trailing)
                    .clipped()
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(height: geometry.compactActivityContentHeight)
        .padding(.horizontal, geometry.compactActivityHorizontalPadding)
        .padding(.top, geometry.compactActivityTopPadding)
        .contentShape(Rectangle())
        // Keep the camera gap centred over the physical camera while the left
        // wing stays snug to the eye icon and the right wing fits the reading.
        .frame(width: geometry.compactActivityWingWidth * 2 + geometry.compactActivityCameraGap,
               alignment: .trailing)
        .accessibilityLabel(FeatureStrings.notchWatch(l10n.language).title)
        .accessibilityValue(watch.headline)
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
    }

    @ViewBuilder private var reading: some View {
        if geometry.compactActivityWingWidth < 36 {
            EmptyView()
        } else if watch.showsThumbnail, let preview = watch.preview {
            NotchWatchThumbnail(image: preview, height: max(8, geometry.compactActivityContentHeight - 6))
        } else if watch.headline.isEmpty {
            // A hidden window's slashed eye says enough until it is read.
            if watch.state != .hidden { ProgressView().controlSize(.mini) }
        } else {
            // A reading can change on every pass; rolling each change would
            // keep the closed island animating.
            Text(watch.headline)
                .font(.system(size: textSize, weight: .medium)).monospacedDigit()
                .foregroundStyle(Self.tint)
                .lineLimit(1).minimumScaleFactor(0.7).truncationMode(.tail)
        }
    }
}
