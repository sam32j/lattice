// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Feedback keeps the central camera area clear on physical and simulated notches.
struct NotchNoticeView: View {
    let notice: NotchNotice
    let geometry: NotchGeometry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wings: NotchNoticeWings { notice.wings(in: geometry) }
    private var isWarningMic: Bool {
        notice.event == .microphone && (notice.symbol == "mic.badge.xmark" || notice.symbol.hasPrefix("exclamationmark"))
    }
    private var isMutedMic: Bool {
        notice.event == .microphone && !isWarningMic && (notice.symbol.contains("slash") || notice.detail == "Muted")
    }
    private var isCapsLockOn: Bool {
        notice.event == .capsLock && notice.symbol == "capslock.fill"
    }
    private var batteryTint: Color {
        if notice.batteryCharging { return Color(red: 0.19, green: 0.82, blue: 0.35) }
        if (notice.batteryPercent ?? 100) <= 20 { return Color(red: 1, green: 0.27, blue: 0.23) }
        return .white
    }
    private var tint: Color {
        switch notice.event {
        // A warning reads as one in any agent's color; other AI notices wear it.
        case .agents: return notice.symbol.hasPrefix("exclamationmark") ? .orange : notice.agent?.tint ?? .white
        // The timer's notice keeps the orange its strip and page wear.
        case .timer: return .orange
        case .microphone: return isWarningMic ? .orange : isMutedMic ? .red : .white
        case .battery: return batteryTint
        // Green as on the page a cleaned link opens.
        case .clipboard: return notice.isCleanedLink ? .green : .white
        default: return .white
        }
    }
    /// The words of a timer's notice share its orange too; muted microphone wears red.
    private var textTint: Color {
        switch notice.event {
        case .timer: return .orange
        case .microphone: return isWarningMic ? .orange : isMutedMic ? .red : .white
        case .battery: return batteryTint
        default: return .white
        }
    }
    var body: some View {
        HStack(spacing: 0) {
            leading
                .padding(.leading, notice.inset(wing: wings.leading))
                .padding(.trailing, notice.cameraGap)
                .frame(width: wings.leading, height: geometry.stripHeight)
                .clipped()
            Color.clear.frame(width: geometry.noticeCameraGap)
            trailing
                .padding(.trailing, notice.inset(wing: wings.trailing))
                .padding(.leading, notice.cameraGap)
                .frame(width: wings.trailing, height: geometry.stripHeight)
                .clipped()
        }
        .foregroundStyle(.white)
        .frame(height: geometry.stripHeight)
        // Each side is as wide as what it shows, so the island reaches
        // further toward the wider one and the camera's gap stays over it.
        .offset(x: (wings.trailing - wings.leading) / 2)
        // A new reading that needs another width, as a level passing 99%,
        // moves its mark and meter with the island's steady ease, not ahead of it.
        // Keyed on the notice's own widths, so a display change does not ease it.
        .animation(reduceMotion ? nil : .spring(duration: NotchMotion.steadyWidth.duration, bounce: 0),
                   value: notice.preferredWings)
        .transaction { $0.disablesAnimations = false }
        // Another kind of notice is drawn anew at its place, as the island
        // springs to it, rather than easing out of the last one's layout.
        .id(notice.event)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.accessibilityText)
    }

    @ViewBuilder private var leading: some View {
        if let content = notice.notification {
            HStack(spacing: NotchNotificationBannerLayout.spacing) {
                NotchNotificationAppIcon(app: content.app, size: min(NotchNotificationBannerLayout.iconSize, geometry.stripHeight - 4))
                Text(content.compactTitle)
                    .font(Font(NotchNotificationBannerLayout.titleFont as CTFont))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            HStack(spacing: 8) {
                Group {
                    // A notice about the agent itself wears its mark, and a
                    // warning keeps a symbol that says what happened.
                    if notice.event == .agents, let agent = notice.agent, notice.symbol == agent.symbol {
                        NotchAgentMark(provider: agent, size: 13)

                    } else if notice.event == .accessory {
                        NotchAccessoryProductImage(
                            assetName: notice.productTypeID,
                            fallbackSymbol: notice.symbol,
                            size: 22,
                            rotates: NotchAccessorySupport.rotatesProductArtwork(assetName: notice.productTypeID)
                        )
                    } else if notice.event == .battery, let percent = notice.batteryPercent {
                        NotchBatteryIcon(percent: percent, charging: notice.batteryCharging)
                    } else if notice.event == .capsLock {
                        NotchCapsLockDot(on: isCapsLockOn)
                    } else if notice.event == .microphone {
                        AnimatedMicMuteSymbol(muted: isMutedMic, warning: isWarningMic,
                                              fontSize: 14, weight: .medium,
                                              animateInitialChange: !isWarningMic)
                            .foregroundStyle(tint)
                            .frame(width: 18)
                    } else {
                        NotchLevelMark(name: notice.symbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(tint)
                            .modifier(NotchCopyNoticeFade(notice: notice))
                    }
                }
                .frame(width: notice.event == .battery && notice.batteryPercent != nil ? 26
                       : notice.event == .accessory ? 22 : notice.event == .capsLock ? NotchNotice.capsLockDot : 18)
                if !notice.title.isEmpty || notice.level != nil {
                    let text = Text(notice.level == nil ? notice.title : notice.detail)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(textTint)
                        .monospacedDigit()
                        .lineLimit(1)
                        .truncationMode(notice.event == .track ? .tail : .middle)
                        .contentTransition(.numericText())
                    if notice.event == .keyboardLight {
                        text.frame(
                            minWidth: NotchNotice.keyboardLightMaxReadoutWidth(
                                font: .monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                                detail: notice.detail
                            ),
                            alignment: .trailing
                        )
                    } else {
                        text
                    }
                }
            }
            // A level's mark keeps its place while a shorter reading leaves
            // room it holds for the widest.
            .frame(maxWidth: .infinity, alignment: notice.readsFromEnds || notice.level != nil ? .leading : .trailing)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: notice.detail)
            .transaction { $0.disablesAnimations = false }
        }
    }

    @ViewBuilder private var trailing: some View {
        if let content = notice.notification {
            // At the far end, as far from it as the sender is from the other
            // one, with the air that fits it beside the camera.
            Text(content.compactDetail)
                .font(Font(NotchNotificationBannerLayout.messageFont as CTFont))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(NotchNotificationBannerLayout.messageLines)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else if notice.event == .accessory, notice.level == nil, notice.batteryPercent != nil {
            NotchBatteryRing(percent: notice.batteryPercent)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else if let level = notice.level {
            NotchMeter(value: level, height: 5, tint: tint)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: level)
                .transaction { $0.disablesAnimations = false }
        } else if notice.event == .battery {
            Text(notice.detail)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(batteryTint)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else if notice.event == .capsLock {
            Text(notice.detail)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isCapsLockOn ? Color.white : Color.white.opacity(0.55))
                .lineLimit(1)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: notice.detail)
                .transaction { $0.disablesAnimations = false }
        } else if notice.event == .microphone {
            ZStack(alignment: .trailing) {
                Text(notice.detail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isMutedMic ? Color.red : textTint.opacity(0.8))
                    .lineLimit(1)
                    .id(notice.detail)
                    .transition(reduceMotion ? .identity : .opacity)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: notice.detail)
            .transaction { $0.disablesAnimations = false }
        } else {
            Text(notice.detail)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isMutedMic ? Color.red : textTint.opacity(0.8))
                .lineLimit(1)
                .truncationMode(notice.event == .accessory ? .middle : .tail)
                .modifier(NotchCopyNoticeFade(notice: notice))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// A second copy soon after the first changes the copy notice already on
/// screen; its mark and word fade over rather than jump. So do the words of
/// one input source as the next takes their place.
struct NotchCopyNoticeFade: ViewModifier {
    let notice: NotchNotice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder func body(content: Content) -> some View {
        if notice.event == .clipboard || notice.event == .inputSource {
            content
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: [notice.symbol, notice.title, notice.detail])
                .transaction { $0.disablesAnimations = false }
        } else {
            content
        }
    }
}

/// A symbol in the place of the widest one of its kind, so a speaker losing a
/// wave stays where it is. Any other symbol is drawn as it is.
struct NotchLevelMark: View {
    let name: String

    var body: some View {
        let widest = NotchLevelSymbol.widest(name)
        if widest == name {
            LatticeSymbol(name)
        } else {
            LatticeSymbol(widest).hidden()
                .overlay(alignment: Alignment(horizontal: NotchLevelSymbol.isSpeaker(name) ? .leading : .center,
                                              vertical: .firstTextBaseline)) { LatticeSymbol(name) }
        }
    }
}

/// Level feedback occupies the header while the current page stays usable.
struct NotchExpandedLevelView: View {
    let notice: NotchNotice
    /// The percentage after the meter. A side too narrow for it, as across
    /// from the player's cover, keeps the glyph and a meter long enough to read.
    var showsDetail = true

    var body: some View {
        HStack(spacing: 8) {
            NotchLevelMark(name: notice.symbol)
                .frame(width: 18)
            NotchMeter(value: notice.level ?? 0, height: 5, tint: .white)
                .frame(maxWidth: 96)
            if showsDetail {
                Text(notice.detail)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .font(.system(size: 11, weight: .medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.accessibilityText)
    }
}

/// Resolves and caches bundled photorealistic product artwork (including
/// multi-frame 3D turntable APNGs for audio wearables) for Bluetooth accessories.
enum NotchAccessoryArtwork {
    private static var framesCache: [String: [CGImage]] = [:]

    static func frames(for assetName: String?) -> [CGImage] {
        guard let assetName, !assetName.isEmpty else { return [] }
        if let cached = framesCache[assetName] { return cached }
        guard let url = Bundle.main.url(forResource: assetName, withExtension: "png", subdirectory: "Accessories"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return []
        }
        let count = CGImageSourceGetCount(source)
        var images: [CGImage] = []
        images.reserveCapacity(count)
        for index in 0..<count {
            if let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) {
                images.append(cgImage)
            }
        }
        if !images.isEmpty {
            framesCache[assetName] = images
        }
        return images
    }
}

/// Rendered product visual for an audio or pointer Bluetooth accessory:
/// plays Apple/Beats USDZ-rendered 60-frame 3D turntable APNGs for audio
/// wearables, crisp static product artwork for pointer devices, and SF Symbol fallback.
struct NotchAccessoryProductImage: View {
    let assetName: String?
    let fallbackSymbol: String
    var size: CGFloat = 22
    var rotates: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()

    private static let revolutionDuration: TimeInterval = 5.2

    var body: some View {
        let frames = NotchAccessoryArtwork.frames(for: assetName)
        if let first = frames.first {
            if rotates, !reduceMotion, frames.count > 1 {
                let frameInterval = Self.revolutionDuration / Double(frames.count)
                TimelineView(.periodic(from: startDate, by: frameInterval)) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                    let index = Int(elapsed / frameInterval) % frames.count
                    Image(decorative: frames[index], scale: 2.0)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: size, height: size)
                }
                .onAppear { startDate = Date() }
            } else {
                Image(decorative: first, scale: 2.0)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            }
        } else {
            LatticeSymbol(fallbackSymbol)
                .font(.system(size: min(14, size * 0.7), weight: .medium))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
        }
    }
}

/// Clean Alcove-style circular battery ring for Bluetooth accessories (no inner text).
struct NotchBatteryRing: View {
    let percent: Int?
    var size: CGFloat = 18

    private static let green = Color(red: 0.30, green: 0.90, blue: 0.54)
    private static let red = Color(red: 1, green: 0.27, blue: 0.23)

    var body: some View {
        let clamped = percent.map { min(100, max(0, $0)) }
        let ringColor: Color = clamped.map { $0 <= 20 ? Self.red : Self.green } ?? Color.white.opacity(0.45)
        let fraction: CGFloat = clamped.map { CGFloat($0) / 100 } ?? 0
        ZStack {
            Circle()
                .stroke(ringColor.opacity(clamped == nil ? 0.35 : 0.28), lineWidth: 2.8)
            if fraction > 0 {
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
    }
}

/// Proportional Apple-style battery status glyph that reflects exact charge level and state color.
struct NotchBatteryIcon: View {
    let percent: Int
    let charging: Bool

    private static let green = Color(red: 0.19, green: 0.82, blue: 0.35)
    private static let red = Color(red: 1, green: 0.27, blue: 0.23)

    private var clamped: Int { min(100, max(0, percent)) }

    private var fillColor: Color {
        if charging { return Self.green }
        if clamped <= 20 { return Self.red }
        return .white
    }

    private var outlineColor: Color {
        if charging { return Self.green.opacity(0.55) }
        if clamped <= 20 { return Self.red.opacity(0.6) }
        return .white.opacity(0.45)
    }

    var body: some View {
        let bodyWidth: CGFloat = 22
        let bodyHeight: CGFloat = 12
        let innerPadding: CGFloat = 2
        let innerMaxWidth = bodyWidth - innerPadding * 2
        let innerHeight = bodyHeight - innerPadding * 2
        let fraction = CGFloat(clamped) / 100
        let fillWidth = clamped > 0 ? max(1.5, innerMaxWidth * fraction) : 0

        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(outlineColor, lineWidth: 1.1)
                    .frame(width: bodyWidth, height: bodyHeight)
                if fillWidth > 0 {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(fillColor)
                        .frame(width: fillWidth, height: innerHeight)
                        .padding(.leading, innerPadding)
                }
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.45), radius: 1, y: 0.5)
                        .frame(width: bodyWidth, height: bodyHeight)
                }
            }
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(outlineColor)
                .frame(width: 1.8, height: 4.5)
        }
        .frame(width: 26, height: 13)
    }
}

/// Caps Lock's state at a glance: green while on, grey while off, easing
/// between the two when the key is pressed again during the notice.
struct NotchCapsLockDot: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(on ? Color(red: 0.19, green: 0.82, blue: 0.35) : Color.white.opacity(0.35))
            .frame(width: NotchNotice.capsLockDot, height: NotchNotice.capsLockDot)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: on)
    }
}
