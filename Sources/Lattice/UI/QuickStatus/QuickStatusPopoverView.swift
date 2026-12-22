// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import AppKit
import CoreBluetooth
import SwiftUI

/// Single-page Quick Status panel anchored below the menu bar icon.
///
/// Expanding sections use `QuickStatusDisclosure`: the container's height is
/// driven by a spring and the panel window follows the measured height, so the
/// whole panel grows and shrinks on one curve.
struct QuickStatusPopoverView: View {
    enum AccordionSection: Equatable {
        case bluetooth
        case network
    }

    @ObservedObject var store: QuickStatusStore
    @ObservedObject var layoutState: QuickStatusPanelLayoutState
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var bluetoothAccess = BluetoothPermissionAccess.shared
    @ObservedObject private var locationAccess = LocationPermissionAccess.shared

    private var qs: QuickStatusStrings { FeatureStrings.quickStatus(l10n.language) }

    @AppStorage(DefaultsKey.quickStatusControlsLowPowerMode) private var controlsLowPowerMode = true
    @AppStorage(DefaultsKey.quickStatusShowsChargerInputPower) private var showsChargerInputPower = true

    @State private var expanded: AccordionSection? = nil
    @State private var nearbyWiFiExpanded = false
    @State private var confirmingDisconnectAddress: String? = nil
    @State private var hoveredRow: String? = nil
    @State private var sectionsNaturalHeight: CGFloat = 0

    let onContentHeightChange: (CGFloat) -> Void
    let onOpenBatteryInfo: () -> Void

    private var maxScrollableSectionsHeight: CGFloat {
        max(140, layoutState.maxHeight)
    }

    private var sectionsOverflow: Bool {
        sectionsNaturalHeight > maxScrollableSectionsHeight + 0.5
    }

    /// The window is transparent and at least as tall as the card ever is
    /// during an animation; the card (glass, clip, shadow and content) is drawn
    /// here, top-aligned, so every frame of an expand/collapse is one SwiftUI
    /// render with nothing on a second clock.
    ///
    /// The card is pinned to the top-left of a `GeometryReader` and keeps its
    /// own ideal height. When an expansion makes it momentarily taller than the
    /// window (the window grows on the next turn), it overflows downward only;
    /// a plain root would be re-centered by the hosting view and grow from the
    /// middle in both directions.
    var body: some View {
        GeometryReader { geo in
            card
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, QuickStatusPanelMetrics.topInset)
                .padding(.horizontal, QuickStatusPanelMetrics.sideInset)
                .frame(width: geo.size.width, alignment: .topLeading)
        }
            .onChange(of: expanded) { old, new in
                if new == .bluetooth { store.bluetoothSectionVisibilityChanged(true) }
                else if old == .bluetooth { store.bluetoothSectionVisibilityChanged(false) }
                if new == .network { store.refreshNetworks() }
                if new != .network {
                    nearbyWiFiExpanded = false
                    store.cancelJoin()
                }
                if new != .bluetooth { confirmingDisconnectAddress = nil }
            }
            .onChange(of: store.bluetoothRadioOn) { _, on in
                if !on, expanded == .bluetooth { QuickStatusMotion.animate { expanded = nil } }
            }
            .onChange(of: store.iconState.wifi.isRadioOn) { _, on in
                if !on, expanded == .network { QuickStatusMotion.animate { expanded = nil } }
            }
            .onChange(of: locationAccess.isGranted) { _, granted in
                if granted, expanded == .network { store.refreshNetworks(force: true) }
            }
            .onChange(of: layoutState.maxHeight) { _, _ in
                reportCardHeight()
            }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: QuickStatusPanelMetrics.cornerRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            // One scroll view, always: it takes its content's height up to the
            // budget (the card is laid out at its ideal height), so growing past
            // the budget never swaps view identity mid-animation.
            ScrollView(.vertical) { sections }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(sectionsOverflow ? .automatic : .hidden)
                .frame(maxHeight: maxScrollableSectionsHeight)
        }
        .frame(width: QuickStatusPanelMetrics.cardWidth, alignment: .topLeading)
        .background { HUDBackdrop(cornerRadius: QuickStatusPanelMetrics.cornerRadius) }
        .clipShape(shape)
        .contentShape(shape)
        .compositingGroup()
        .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 8)
        .shadow(color: .black.opacity(0.10), radius: 1.5, x: 0, y: 0.5)
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 12) {
            batterySection
            Divider().opacity(0.55)
            bluetoothSection
            Divider().opacity(0.55)
            wifiSection
        }
        .padding(.top, 14)
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { updateMeasuredSectionsHeight(geo.size.height) }
                    .onChange(of: geo.size.height) { _, newHeight in
                        updateMeasuredSectionsHeight(newHeight)
                    }
            }
        )
    }

    private func hover(_ id: String, _ inside: Bool) {
        if inside { hoveredRow = id } else if hoveredRow == id { hoveredRow = nil }
    }

    /// Reports the card's target height (geometry reports the final layout as
    /// soon as an animated change begins), so the window can grow before the
    /// card animates into the new space.
    private func updateMeasuredSectionsHeight(_ height: CGFloat) {
        guard height.isFinite, height > 0, abs(sectionsNaturalHeight - height) >= 0.5 else { return }
        sectionsNaturalHeight = height
        reportCardHeight()
    }

    private func reportCardHeight() {
        guard sectionsNaturalHeight > 0 else { return }
        onContentHeightChange(sectionsNaturalHeight)
    }

    private func toggle(_ section: AccordionSection) {
        QuickStatusMotion.animate {
            expanded = expanded == section ? nil : section
        }
    }

    // MARK: - Battery Section

    private var batterySection: some View {
        let b = store.iconState.battery
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    guard controlsLowPowerMode else { return }
                    store.toggleLowPowerMode()
                } label: {
                    ZStack {
                        circleIcon(
                            systemName: b.isCharging ? "battery.100.bolt" : "battery.75",
                            background: batteryCircleBackground(b),
                            foreground: b.colorRole == .lowPower ? .black : (batteryCircleHasFill(b) ? .white : .secondary)
                        )
                        .opacity(store.lowPowerModeInFlight ? 0.45 : 1)
                        if store.lowPowerModeInFlight {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(!controlsLowPowerMode || store.lowPowerModeInFlight)
                .help(controlsLowPowerMode ? (b.isLowPowerMode ? qs.turnOffLowPowerMode : qs.turnOnLowPowerMode) : qs.battery)

                VStack(alignment: .leading, spacing: 1) {
                    Text(b.isPresent ? "\(b.percentage)%" : qs.powerAdapter)
                        .font(.system(size: 13.5, weight: .semibold))
                        .monospacedDigit()
                    Text(batterySubtitle(b))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if AppFeature.monitorPower.isAvailable {
                    Button(action: onOpenBatteryInfo) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(hoveredRow == "batteryInfo" ? .primary : .secondary)
                            .frame(width: 26, height: 26)
                            .background(
                                hoveredRow == "batteryInfo" ? Color.primary.opacity(0.08) : Color.clear,
                                in: Circle()
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .onHover { hover("batteryInfo", $0) }
                    .help(qs.openBatteryInfoHelp)
                }
            }
            .contentShape(Rectangle())
            .contextMenu {
                Button(qs.openBatteryInSystemSettings) {
                    store.openSystemSettings(.battery)
                }
            }

            QuickStatusDisclosure(isExpanded: b.canChargeToFullNow && !store.chargeToFullInFlight) {
                Button {
                    store.triggerChargeToFullNow()
                } label: {
                    Text(qs.chargeToFullNow)
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
    }

    private func batteryCircleHasFill(_ b: QuickStatusBatteryState) -> Bool {
        b.colorRole != .normal
    }

    private func batteryCircleBackground(_ b: QuickStatusBatteryState) -> Color {
        switch b.colorRole {
        case .critical: return Color(nsColor: .systemRed)
        case .lowPower: return Color(nsColor: .systemYellow)
        case .charging: return Color(nsColor: .systemGreen)
        case .lowWarning: return Color(nsColor: .systemOrange)
        case .normal: return Color.primary.opacity(0.10)
        }
    }

    private func batterySubtitle(_ b: QuickStatusBatteryState) -> String {
        let wattsSuffix = showsChargerInputPower ? (b.adapterWatts.map { " · \($0)W" } ?? "") : ""
        if store.chargeToFullInFlight { return "\(qs.chargingTo100)\(wattsSuffix)" }
        if b.isHeldAtChargeLimit { return "\(String(format: qs.onHoldAtFormat, b.percentage))\(wattsSuffix)" }
        if b.isCharging {
            if let mins = b.timeToFullMinutes {
                return "\(String(format: qs.chargingTimeToFullFormat, formatMinutes(mins)))\(wattsSuffix)"
            }
            return "\(qs.charging)\(wattsSuffix)"
        }
        if b.isConnectedToPower { return "\(qs.fullyCharged)\(wattsSuffix)" }
        let prefix = b.isLowPowerMode ? qs.lowPowerMode : qs.onBattery
        if let mins = b.timeToEmptyMinutes {
            return String(format: qs.timeLeftFormat, prefix, formatMinutes(mins))
        }
        return prefix
    }

    private func formatMinutes(_ total: Int) -> String {
        let h = total / 60
        let m = total % 60
        return h > 0 ? String(format: qs.hoursMinutesFormat, h, m) : String(format: qs.minutesOnlyFormat, m)
    }

    // MARK: - Shared Row Pieces

    /// `isEnabled` is false while the radio is off: the row neither expands nor
    /// highlights, and the chevron is hidden (there is no list to show).
    /// `titleAccessory` sits right after the title while `showsTitleAccessory`
    /// is true. The header is one button and a button cannot hold another, so
    /// the title keeps a spot for it and the accessory is drawn over that spot.
    private func sectionHeader<TitleAccessory: View>(
        id: String,
        isOpen: Bool,
        isEnabled: Bool = true,
        @ViewBuilder leading: () -> some View,
        title: String,
        subtitle: String,
        showsTitleAccessory: Bool = false,
        @ViewBuilder titleAccessory: () -> TitleAccessory = { EmptyView() },
        onTap: @escaping () -> Void
    ) -> some View {
        // Built here: the overlay below outlives this call.
        let accessory = titleAccessory()
        return HStack(spacing: 10) {
            leading()
            Button(action: onTap) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .lineLimit(1)
                            if showsTitleAccessory {
                                // One point tall, so the title line keeps its
                                // height; its middle is the title's middle.
                                Color.clear
                                    .frame(width: QuickStatusTitleAccessorySlot.width, height: 1)
                                    .anchorPreference(key: QuickStatusTitleAccessorySlot.self,
                                                      value: .bounds) { $0 }
                            }
                        }
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if isEnabled {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .transition(.opacity)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel(title)
            .accessibilityValue(subtitle)
        }
        .overlayPreferenceValue(QuickStatusTitleAccessorySlot.self) { slot in
            GeometryReader { proxy in
                if showsTitleAccessory, let slot {
                    let frame = proxy[slot]
                    accessory
                        .position(x: frame.midX, y: frame.midY)
                        .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            isEnabled && hoveredRow == id ? Color.primary.opacity(0.07) : Color.clear,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .padding(.horizontal, -8)
        .padding(.vertical, -6)
        .onHover { hover(id, $0) }
    }

    /// A quiet group label aligned with the rows' content edge.
    private func subheading(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .padding(.bottom, 2)
    }

    private func placeholderText(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
    }

    /// A compact inline card asking for a permission: icon, one-line title,
    /// short explanation and a text action underneath, so nothing wraps into a
    /// cramped column next to a large button.
    private func permissionCard(symbol: String, title: String, message: String,
                                actionTitle: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24, height: 24)
                .background(Color.accentColor.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Bluetooth Section

    private var bluetoothSection: some View {
        let isOpen = expanded == .bluetooth
        let connectedCount = store.bluetoothDevices.filter(\.isConnected).count
        let btStatus = BluetoothAuthorizationPolicy.status(bluetoothAccess.authorization)

        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader(
                id: "bluetoothRow",
                isOpen: isOpen,
                isEnabled: store.bluetoothRadioOn,
                leading: {
                    Button {
                        store.toggleBluetoothPower()
                    } label: {
                        bluetoothCircleIcon(isOn: store.bluetoothRadioOn)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(store.bluetoothRadioOn ? qs.turnOffBluetooth : qs.turnOnBluetooth)
                },
                title: qs.bluetooth,
                subtitle: store.bluetoothRadioOn
                    ? (connectedCount > 0 ? String(format: qs.connectedCountFormat, connectedCount) : qs.on)
                    : qs.off,
                // Beside the title, and only while the list it refreshes is open.
                showsTitleAccessory: isOpen && store.bluetoothRadioOn,
                titleAccessory: {
                    Button {
                        store.refreshBluetooth()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(qs.refreshBluetoothHelp)
                    .accessibilityLabel(qs.refreshBluetoothHelp)
                },
                onTap: { toggle(.bluetooth) }
            )
            .contextMenu {
                Button(qs.openBluetoothInSystemSettings) {
                    store.openSystemSettings(.bluetooth)
                }
            }

            QuickStatusDisclosure(isExpanded: isOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Divider().opacity(0.45).padding(.vertical, 6)

                    if btStatus != .granted {
                        let canAsk = BluetoothAuthorizationPolicy.canRequest(bluetoothAccess.authorization)
                        permissionCard(
                            symbol: "dot.radiowaves.left.and.right",
                            title: qs.accessoryBatteriesTitle,
                            message: qs.bluetoothAccessMessage,
                            actionTitle: canAsk ? qs.allowBluetoothAccess : qs.openBluetoothSettings,
                            action: {
                                if canAsk { store.requestBluetoothPermission() }
                                else { BluetoothPermissionAccess.shared.openSettings() }
                            }
                        )
                        .padding(.bottom, 4)
                    }

                    if !store.bluetoothRadioOn {
                        placeholderText(qs.bluetoothIsOff)
                    } else {
                        let devices = store.displayedBluetoothDevices
                        let nearby = store.displayedNearbyDevices
                        if devices.isEmpty && nearby.isEmpty {
                            placeholderText(qs.noDevices)
                        }
                        ForEach(devices) { device in
                            bluetoothDeviceRow(device)
                        }
                        ForEach(nearby) { beacon in
                            nearbyDeviceRow(beacon)
                        }
                    }
                }
            }
        }
    }

    private func nearbyDeviceRow(_ nearby: QuickStatusNearbyAppleDevice) -> some View {
        HStack(spacing: 10) {
            Image(systemName: nearby.symbolName)
                .font(.system(size: 12))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .frame(width: 24, height: 24)
                .background(Color(nsColor: .systemGreen).opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(nearby.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                (Text(verbatim: "\(nearby.batteryPercent)%")
                    .foregroundStyle(nearby.batteryPercent <= 20 ? Color(nsColor: .systemRed) : .secondary)
                 + Text(verbatim: " · \(qs.nearbyLabel)").foregroundStyle(.secondary))
                    .font(.caption.monospacedDigit())
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }

    private func bluetoothCircleIcon(isOn: Bool) -> some View {
        ZStack {
            Circle()
                .fill(isOn ? Color.accentColor : Color.primary.opacity(0.10))
            if let rune = NSImage(named: NSImage.bluetoothTemplateName) {
                Image(nsImage: rune)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 17, height: 17)
                    .foregroundStyle(isOn ? .white : .secondary)
            } else {
                Image(systemName: "b.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isOn ? .white : .secondary)
            }
        }
        .frame(width: 30, height: 30)
    }

    private func bluetoothDeviceRow(_ device: QuickStatusBluetoothDevice) -> some View {
        let battery = device.battery.flatMap { $0.hasAnyLevel ? $0 : nil }
        let isPending = store.bluetoothTogglePending == device.id
        let rowID = "bt:\(device.id)"
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if device.isConnected && device.isInputDevice {
                    QuickStatusMotion.animate {
                        confirmingDisconnectAddress = confirmingDisconnectAddress == device.id ? nil : device.id
                    }
                } else {
                    confirmingDisconnectAddress = nil
                    store.toggleBluetoothDevice(device)
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    bluetoothDeviceBadge(device)

                    // Every device that reports a battery shows it under its name.
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                            .font(.system(size: 13, weight: device.isConnected ? .semibold : .regular))
                            .lineLimit(1)
                        if let battery {
                            bluetoothBatteryText(battery)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if isPending {
                        ProgressView().controlSize(.mini)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, battery == nil ? 4 : 3)
                .background(
                    hoveredRow == rowID ? Color.primary.opacity(0.06) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .disabled(isPending)
            .onHover { hover(rowID, $0) }
            .help(device.isConnected ? qs.disconnect : qs.connect)

            QuickStatusDisclosure(isExpanded: store.listeningMode(for: device) != nil) {
                if let state = store.listeningMode(for: device) {
                    ListeningModePicker(
                        state: state,
                        target: store.listeningModeTarget(for: device),
                        strings: FeatureStrings.quickStatusListeningModes(l10n.language),
                        onSelect: { store.setListeningMode($0, for: device) }
                    )
                    .padding(.leading, state.available.count > 3 ? 8 : 40)
                    .padding(.trailing, 4)
                    .padding(.top, 2)
                    .padding(.bottom, 5)
                }
            }

            QuickStatusDisclosure(isExpanded: confirmingDisconnectAddress == device.id) {
                HStack(spacing: 6) {
                    Text(String(format: qs.disconnectConfirmFormat, device.name))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button(qs.cancel) {
                        QuickStatusMotion.animate { confirmingDisconnectAddress = nil }
                    }
                    .buttonStyle(QuickStatusPillButtonStyle())
                    .focusEffectDisabled()
                    Button(qs.disconnect) {
                        confirmingDisconnectAddress = nil
                        store.toggleBluetoothDevice(device)
                    }
                    .buttonStyle(QuickStatusPillButtonStyle(role: .destructive))
                    .focusEffectDisabled()
                }
                .padding(.leading, 40)
                .padding(.trailing, 4)
                .padding(.vertical, 4)
            }
        }
    }

    private func bluetoothDeviceBadge(_ device: QuickStatusBluetoothDevice) -> some View {
        ZStack {
            Circle()
                .fill(device.isConnected ? Color.accentColor : Color.secondary.opacity(0.14))
            if let symbol = device.symbolName {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(device.isConnected ? .white : .secondary)
            } else if let rune = NSImage(named: NSImage.bluetoothTemplateName) {
                Image(nsImage: rune)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 13, height: 13)
                    .foregroundStyle(device.isConnected ? .white : .secondary)
            }
        }
        .frame(width: 24, height: 24)
    }

    /// Renders Main / Left / Right / Charging Case battery levels
    /// (`L 100% · R 100% · [airpods.chargingcase] 85%` + charging bolt).
    private func bluetoothBatteryText(_ battery: QuickStatusBluetoothBattery) -> Text {
        var parts: [Text] = []
        if let main = battery.main {
            parts.append(batteryChannelText(prefix: nil, value: main, isCharging: battery.mainIsCharging))
        }
        if let left = battery.left {
            parts.append(batteryChannelText(prefix: "\(qs.leftEarbudShort) ", value: left, isCharging: battery.leftIsCharging))
        }
        if let right = battery.right {
            parts.append(batteryChannelText(prefix: "\(qs.rightEarbudShort) ", value: right, isCharging: battery.rightIsCharging))
        }
        if let caseLevel = battery.caseLevel {
            var run = Text(Image(systemName: "airpods.chargingcase")) + Text(verbatim: " ")
            if battery.caseIsCharging {
                run = run + Text(Image(systemName: "bolt.fill")) + Text(verbatim: " ")
            }
            run = run + Text(verbatim: "\(caseLevel)%")
            parts.append(run)
        }
        guard var result = parts.first else { return Text(verbatim: "") }
        for part in parts.dropFirst() {
            result = result + Text(verbatim: " · ") + part
        }
        return result
    }

    private func batteryChannelText(prefix: String?, value: Int, isCharging: Bool) -> Text {
        var run = Text(verbatim: prefix ?? "")
        if isCharging {
            run = run + Text(Image(systemName: "bolt.fill")) + Text(verbatim: " ")
        }
        return run + Text(verbatim: "\(value)%")
    }

    // MARK: - Wi-Fi Section

    private var wifiSection: some View {
        let isOpen = expanded == .network
        let wifi = store.iconState.wifi
        let wifiOn = wifi.isRadioOn
        let locationGranted = locationAccess.isGranted

        let title: String = {
            if !wifiOn { return qs.wifi }
            if let ssid = wifi.ssid, !ssid.isEmpty { return ssid }
            return qs.wifi
        }()

        let subtitle: String = {
            switch wifi {
            case .connected(_, _, _, let band):
                return band.map { String(format: qs.connectedBandFormat, $0) } ?? qs.connected
            case .hotspot: return qs.personalHotspot
            case .temporary: return qs.temporaryNetwork
            case .shared: return qs.internetSharing
            case .noInternet: return qs.noInternetConnection
            case .notAssociated: return qs.notConnected
            case .off: return qs.off
            case .unavailable: return qs.unavailable
            }
        }()

        let circleBg: Color = {
            if !wifiOn { return Color.primary.opacity(0.10) }
            if case .noInternet = wifi { return Color(nsColor: .systemOrange) }
            return Color.accentColor
        }()

        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader(
                id: "wifiRow",
                isOpen: isOpen,
                isEnabled: wifiOn,
                leading: {
                    Button {
                        store.toggleWiFiPower()
                    } label: {
                        circleIcon(
                            systemName: wifiOn ? "wifi" : "wifi.slash",
                            background: circleBg,
                            foreground: wifiOn ? .white : .secondary
                        )
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(wifiOn ? qs.turnOffWiFi : qs.turnOnWiFi)
                },
                title: title,
                subtitle: subtitle,
                onTap: { toggle(.network) }
            )
            .contextMenu {
                Button(qs.openWiFiInSystemSettings) {
                    store.openSystemSettings(.wifi)
                }
            }

            QuickStatusDisclosure(isExpanded: isOpen) {
                VStack(alignment: .leading, spacing: 1) {
                    Divider().opacity(0.45).padding(.top, 6).padding(.bottom, 2)

                    if !wifiOn {
                        placeholderText(qs.wifiIsOff)
                    } else if !locationGranted {
                        locationCard
                    } else {
                        wifiNetworkLists
                    }
                }
            }
        }
    }

    private static let appName: String =
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? "Lattice"

    private var locationCard: some View {
        let canAsk = locationAccess.canRequest
        return permissionCard(
            symbol: "location.fill",
            title: qs.showNetworkNamesTitle,
            message: canAsk
                ? qs.locationAskMessage
                : String(format: qs.locationSettingsMessageFormat, Self.appName),
            actionTitle: canAsk ? qs.allowLocationAccess : qs.openLocationSettings,
            action: {
                if canAsk { store.requestLocationPermission() }
                else { locationAccess.openSettings() }
            }
        )
    }

    @ViewBuilder private var wifiNetworkLists: some View {
        let hotspots = store.hotspotNetworks
        let known = store.knownNetworks
        let others = store.nearbyNetworks
        let scanning = store.isScanningNetworks

        if !hotspots.isEmpty {
            subheading(qs.personalHotspot)
            ForEach(hotspots) { net in
                wifiNetworkRow(net)
            }
        }

        subheading(qs.knownNetworks)
        if known.isEmpty {
            if scanning {
                NetworkSkeletonRow(width: 120)
                NetworkSkeletonRow(width: 84)
            } else {
                placeholderText(qs.noKnownNetworksNearby)
            }
        } else {
            ForEach(known) { net in
                wifiNetworkRow(net)
            }
        }

        otherNetworksRow(count: others.count, scanning: scanning)

        QuickStatusDisclosure(isExpanded: nearbyWiFiExpanded) {
            VStack(alignment: .leading, spacing: 1) {
                if others.isEmpty {
                    if scanning {
                        NetworkSkeletonRow(width: 104)
                        NetworkSkeletonRow(width: 136)
                    } else {
                        placeholderText(qs.noOtherNetworksNearby)
                    }
                } else {
                    ForEach(others) { net in
                        wifiNetworkRow(net)
                    }
                }
            }
        }
    }

    /// "Other Networks" is a collapsible group label: styled like the other
    /// section labels, with how many networks are in range and a chevron that
    /// turns as the group opens.
    private func otherNetworksRow(count: Int, scanning: Bool) -> some View {
        let rowID = "wifi:other"
        return Button {
            QuickStatusMotion.animate { nearbyWiFiExpanded.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(qs.otherNetworks)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hoveredRow == rowID ? .primary : .secondary)
                if count > 0 {
                    Text("\(count)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                } else if scanning {
                    ProgressView().controlSize(.mini)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(hoveredRow == rowID ? .secondary : .tertiary)
                    .rotationEffect(.degrees(nearbyWiFiExpanded ? 90 : 0))
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover(rowID, $0) }
    }

    private func wifiNetworkRow(_ net: QuickStatusNetworkItem) -> some View {
        let join = store.wifiJoin
        let isJoining: Bool = {
            if case .joining(let id, _, _) = join { return id == net.id }
            return false
        }()
        let isAsking: Bool = {
            switch join {
            case .askingPassword(let id, _, _), .joining(let id, _, true): return id == net.id
            default: return false
            }
        }()
        let failure: String? = {
            if case .failed(let id, _, let message) = join, id == net.id { return message }
            return nil
        }()
        let rowID = "wifi:\(net.id)"

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if isAsking {
                    store.cancelJoin()
                } else {
                    store.selectNetwork(net)
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: net.isHotspot ? "personalhotspot" : "wifi",
                          variableValue: net.isHotspot ? nil : net.signalFraction)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(net.isCurrent ? Color.white : Color.primary.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(
                            net.isCurrent ? Color.accentColor : Color.primary.opacity(0.08),
                            in: Circle()
                        )
                        .help(String(format: qs.signalDbmFormat, net.rssi))
                    Text(net.ssid)
                        .font(.system(size: 12.5, weight: net.isCurrent ? .semibold : .regular))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isJoining {
                        ProgressView().controlSize(.mini)
                    } else if net.isCurrent {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    } else if net.isSecured {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    hoveredRow == rowID && !net.isCurrent ? Color.primary.opacity(0.06) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .disabled(net.isCurrent || isJoining)
            .onHover { hover(rowID, $0) }
            .help(net.isCurrent ? qs.connected : (net.isEnterprise ? qs.joinInSystemSettings : String(format: qs.joinNetworkFormat, net.ssid)))

            QuickStatusDisclosure(isExpanded: isAsking) {
                WiFiPasswordPrompt(
                    ssid: net.ssid,
                    strings: qs,
                    wrongPassword: { if case .askingPassword(_, _, let wrong) = join { return wrong }; return false }(),
                    isActive: isAsking,
                    isJoining: isJoining,
                    onSubmit: { store.submitPassword($0, for: net) },
                    onCancel: { store.cancelJoin() }
                )
                .padding(.leading, 39)
                .padding(.trailing, 2)
                .padding(.top, 2)
                .padding(.bottom, 5)
            }

            QuickStatusDisclosure(isExpanded: failure != nil) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color(nsColor: .systemOrange))
                    Text(failure ?? "")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .font(.caption)
                .padding(.leading, 39)
                .padding(.vertical, 3)
            }
        }
    }

    private func circleIcon(systemName: String, background: Color, foreground: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: 30, height: 30)
            .background(background, in: Circle())
    }
}

/// Inline password entry for a secured Wi-Fi network: one compact field in
/// the panel's own style, with reveal and join controls inside it. Return
/// joins; clicking the network row again cancels.
private struct WiFiPasswordPrompt: View {
    let ssid: String
    let strings: QuickStatusStrings
    let wrongPassword: Bool
    let isActive: Bool
    let isJoining: Bool
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var password = ""
    @State private var reveal = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)

                Group {
                    if reveal {
                        TextField(strings.passwordPlaceholder, text: $password)
                    } else {
                        SecureField(strings.passwordPlaceholder, text: $password)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .disabled(isJoining)
                .focused($focused)
                .onSubmit(submit)
                .onExitCommand(perform: onCancel)

                Button {
                    reveal.toggle()
                    focused = true
                } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .opacity(password.isEmpty ? 0 : 1)
                .help(reveal ? strings.hidePassword : strings.showPassword)

                Group {
                    if isJoining {
                        ProgressView().controlSize(.mini)
                    } else {
                        Button(action: submit) {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(password.isEmpty ? Color.secondary : Color.white)
                                .frame(width: 20, height: 20)
                                .background(
                                    password.isEmpty ? Color.primary.opacity(0.08) : Color.accentColor,
                                    in: Circle()
                                )
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .disabled(password.isEmpty)
                        .help(String(format: strings.joinNetworkFormat, ssid))
                    }
                }
                .frame(width: 20, height: 20)
            }
            .padding(.leading, 9)
            .padding(.trailing, 4)
            .frame(height: 28)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .overlay(
                Capsule().strokeBorder(
                    wrongPassword ? Color(nsColor: .systemRed).opacity(0.7)
                        : (focused ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08)),
                    lineWidth: 1
                )
            )

            if wrongPassword {
                Text(strings.incorrectPassword)
                    .font(.caption)
                    .foregroundStyle(Color(nsColor: .systemRed))
                    .padding(.leading, 10)
            }
        }
        .onChange(of: isActive) { _, active in
            if active {
                password = ""
                DispatchQueue.main.async { focused = true }
            } else {
                focused = false
            }
        }
        .onChange(of: isJoining) { _, joining in
            // A join that came back to this prompt was rejected.
            if !joining, isActive, wrongPassword {
                password = ""
                DispatchQueue.main.async { focused = true }
            }
        }
        .onAppear { if isActive { DispatchQueue.main.async { focused = true } } }
    }

    private func submit() {
        guard !password.isEmpty, !isJoining else { return }
        onSubmit(password)
    }
}

/// A placeholder network row shown while the first scan is running, shaped like
/// the real row so the list keeps its height when results arrive.
private struct NetworkSkeletonRow: View {
    let width: CGFloat
    @State private var dimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 9) {
            Circle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 24, height: 24)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.primary.opacity(0.08))
                .frame(width: width, height: 9)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .opacity(dimmed ? 0.45 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                dimmed = true
            }
        }
        .accessibilityHidden(true)
    }
}

/// Compact capsule buttons used across the panel.
private struct QuickStatusPillButtonStyle: ButtonStyle {
    enum Role { case normal, destructive, prominent }
    var role: Role = .normal

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color
        let foreground: Color
        switch role {
        case .normal:
            fill = Color.primary.opacity(configuration.isPressed ? 0.14 : 0.08)
            foreground = .primary
        case .destructive:
            fill = Color(nsColor: .systemRed).opacity(configuration.isPressed ? 0.8 : 1)
            foreground = .white
        case .prominent:
            fill = Color.accentColor.opacity(configuration.isPressed ? 0.8 : 1)
            foreground = .white
        }
        return configuration.label
            .font(.system(size: 11.5, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .foregroundStyle(foreground)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
    }
}

/// AirPods listening-mode switch: one pill per supported mode in a pill track.
/// The current mode is filled with the accent color; the one being switched to
/// shows a spinner until the AirPods confirm it.
private struct ListeningModePicker: View {
    let state: QuickStatusListeningModeState
    let target: QuickStatusListeningMode?
    let strings: QuickStatusListeningModeStrings
    let onSelect: (QuickStatusListeningMode) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ListeningModePillRowLayout(spacing: 2) {
            ForEach(state.available, id: \.self) { mode in
                segment(mode)
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.07), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(strings.group)
    }

    private func segment(_ mode: QuickStatusListeningMode) -> some View {
        let shownMode = target ?? state.current
        let isSelected = shownMode == mode
        let isBusy = target == mode
        let fullTitle = strings.title(for: mode)
        let compactTitle = strings.compactTitle(for: mode)
        return Button {
            onSelect(mode)
        } label: {
            HStack(spacing: 4) {
                Group {
                    if isBusy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(nsImage: QuickStatusListeningModeSymbols.image(for: mode))
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                    }
                }
                .frame(width: 12, height: 12)
                Text(compactTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .allowsTightening(true)
            }
            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .background {
                if isSelected {
                    Capsule().fill(Color.accentColor)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(target != nil)
        .help(fullTitle)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: isSelected)
        .accessibilityLabel(fullTitle)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Allocates pill widths based on each label's natural width so short labels
/// like `ANC` do not starve longer labels like `Transparency` inside a narrow
/// segmented track. Extra space is distributed evenly; overflow scales down
/// proportionally so every pill fits inside the track.
private struct ListeningModePillRowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 24
        if let proposedWidth = proposal.width, proposedWidth.isFinite {
            return CGSize(width: proposedWidth, height: height)
        }
        let idealTotal = subviews.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(.unspecified).width }
            + spacing * CGFloat(max(0, subviews.count - 1))
        return CGSize(width: idealTotal, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let totalSpacing = spacing * CGFloat(max(0, subviews.count - 1))
        let available = max(0, bounds.width - totalSpacing)
        let ideals = subviews.map { max(24, $0.sizeThatFits(.unspecified).width) }
        let sumIdeals = ideals.reduce(0, +)
        let widths: [CGFloat]
        if sumIdeals <= available {
            let extra = (available - sumIdeals) / CGFloat(subviews.count)
            widths = ideals.map { $0 + extra }
        } else if sumIdeals > 0 {
            let scale = available / sumIdeals
            widths = ideals.map { $0 * scale }
        } else {
            widths = Array(repeating: available / CGFloat(subviews.count), count: subviews.count)
        }
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(at: CGPoint(x: x, y: bounds.midY),
                          anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

/// Where a section header's title keeps room for the button beside it.
private struct QuickStatusTitleAccessorySlot: PreferenceKey {
    static let width: CGFloat = 16
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}
