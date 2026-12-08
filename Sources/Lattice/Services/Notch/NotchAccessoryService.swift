// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Combine
import CoreAudio
import CoreBluetooth

/// The system monitor remains the only battery sampler. Native connection
/// notifications report an actual connection, independently of missing readings.
final class NotchAccessoryService: NSObject {
    static let shared = NotchAccessoryService()
    private var subscription: AnyCancellable?
    private let connectionMonitor = NotchAccessoryConnectionMonitor()
    private var batteryState = NotchAccessoryBatteryState()
    private var active = false
    private var activationTime: TimeInterval = 0
    private var generation = UUID()
    private var pending: [(notice: NotchNotice, device: String, expiresAt: Date)] = []
    private var noticeWork: DispatchWorkItem?
    private var audioOutputListener: AudioObjectPropertyListenerBlock?
    private var lastDefaultOutputDeviceID: AudioDeviceID = 0
    private var recentAnnouncementAt: [String: TimeInterval] = [:]
    private var recentPresentedAt: [String: TimeInterval] = [:]
    private var activeBannerSuppression: (tokens: [String], until: TimeInterval)?
    private var ncObserver: AXObserver?
    private var ncObservedPID: pid_t?
    private let stateLock = NSLock()
    private var syncedActive = false
    private var syncedGeneration = UUID()
    private let bannerDismissQueue = DispatchQueue(
        label: "io.github.sam32j.lattice.notch-accessory-banner-dismiss",
        qos: .utility
    )

    private func isCurrent(generation expected: UUID) -> Bool {
        stateLock.withLock { syncedActive && syncedGeneration == expected }
    }
    private override init() { super.init() }

    func syncWithPreferences() {
        guard NotchAccessorySupport.isEnabled(), CBManager.authorization == .allowedAlways else { stop(); return }
        guard !active else { return }
        active = true
        activationTime = ProcessInfo.processInfo.systemUptime
        generation = UUID()
        let currentGeneration = generation
        stateLock.withLock {
            syncedActive = true
            syncedGeneration = currentGeneration
        }
        // The baseline is silent, including devices that were already low
        // before the user enabled this feature. Connection baselines are
        // rebuilt silently after lock/sleep; battery episodes survive both.
        connectionMonitor.start { [weak self] event in
            guard let self, self.active, self.generation == currentGeneration,
                  NotchAccessorySupport.isEnabled() else { return }
            self.handleConnection(event)
        }
        startAudioOutputMonitoring(generation: currentGeneration)
        attachNotificationCenterObserver()
        subscription = SystemMonitor.shared.$snapshot.map(\.peripheralBatterySample)
            .removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] sample in
                guard let self, self.active, self.generation == currentGeneration,
                      NotchAccessorySupport.isEnabled() else { return }
                self.pending.removeAll { queued in
                    (queued.notice.level != nil || queued.notice.batteryPercent != nil) && sample.devices.contains { device in
                        self.batteryState.isFresh(device, in: sample, observedAfter: self.activationTime)
                            && device.name == queued.device
                            && device.percent >= NotchAccessorySupport.recoveryThreshold
                    }
                }
                let text = FeatureStrings.notchActivities(L10n.shared.language)
                for device in self.batteryState.consume(sample, observedAfter: self.activationTime) {
                    guard device.kind == .audio || device.kind == .mouse
                            || device.kind == .trackpad || device.kind == .keyboard else { continue }
                    self.enqueue(NotchNotice(
                        event: .accessory,
                        title: "",
                        detail: "",
                        symbol: NotchAccessorySupport.symbol(for: device.kind, name: device.name),
                        accessibilityDetail: "\(device.name), \(text.lowBattery) · \(device.percent)%",
                        batteryPercent: device.percent,
                        productTypeID: NotchAccessorySupport.productAssetName(name: device.name)
                    ), device: device.name)
                }
            }
        SystemMonitor.shared.setNotchAccessoryMonitoring(true)
    }

    func stop() {
        batteryState = NotchAccessoryBatteryState()
        suspend()
    }

    func suspend() {
        guard active else { return }
        active = false
        let nextGeneration = UUID()
        generation = nextGeneration
        stateLock.withLock {
            syncedActive = false
            syncedGeneration = nextGeneration
        }
        subscription = nil
        connectionMonitor.stop()
        stopAudioOutputMonitoring()
        detachNotificationCenterObserver()
        activeBannerSuppression = nil
        recentAnnouncementAt.removeAll()
        noticeWork?.cancel(); noticeWork = nil
        pending.removeAll()
        batteryWaits.removeAll()
        SystemMonitor.shared.setNotchAccessoryMonitoring(false)
    }

    private func handleConnection(_ event: NotchAccessoryConnectionEvent) {
        switch event {
        case let .connected(name, majorClass, minorClass):
            announceAccessory(name: name, majorClass: majorClass, minorClass: minorClass)
        case let .disconnected(name):
            if let name {
                pending.removeAll { $0.device == name }
                // One still waiting for its battery is not announced after all.
                batteryWaits[Self.waitKey(name)] = nil
            }
        }
    }

    private func announceAccessory(name: String, majorClass: UInt32, minorClass: UInt32) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let normalized = trimmed.lowercased()
        let now = ProcessInfo.processInfo.systemUptime
        // Deduplicate simultaneous Bluetooth connect + audio route switch for the same device.
        if let last = recentAnnouncementAt[normalized], now - last < 4.0 {
            if let presentedAt = recentPresentedAt[normalized], now - presentedAt < 4.0 {
                suppressSystemAccessoryBanner(for: trimmed)
            }
            return
        }
        recentAnnouncementAt[normalized] = now

        let wait = UUID()
        batteryWaits[Self.waitKey(trimmed)] = wait
        announce(name: trimmed, majorClass: majorClass, minorClass: minorClass, wait: wait, waitingForBattery: 10)
    }

    /// Each connection's wait for its battery, by device, so a disconnect
    /// or a newer connection of the same device ends an older one.
    private var batteryWaits: [String: UUID] = [:]
    private static func waitKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The level a just-connected accessory reports, from the battery sampler
    /// or straight from IOKit. Earbuds report theirs a moment after they
    /// connect; announced before then, the ring showed them empty.
    private func batteryPercent(of name: String) -> Int? {
        // IOKit's reading first: it keeps earbuds' parts apart, so it can
        // show the lower bud. The sampler's single level may be the case's.
        if let parts = QuickStatusBluetoothMonitor.accessoryBatteryPercent(named: name) { return parts }
        let normalized = name.lowercased()
        return SystemMonitor.shared.snapshot.peripheralBatterySample.devices
            .first { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized }
            .flatMap { (0...100).contains($0.percent) ? $0.percent : nil }
    }

    /// Announces the accessory once its battery is known, waiting up to
    /// `attempts` short beats for it, and without a level after that.
    private func announce(name: String, majorClass: UInt32, minorClass: UInt32, wait: UUID,
                          waitingForBattery attempts: Int) {
        guard active, NotchAccessorySupport.isEnabled(), batteryWaits[Self.waitKey(name)] == wait else { return }
        let percent = batteryPercent(of: name)
        if percent == nil, attempts > 0 {
            let generation = self.generation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.generation == generation else { return }
                self.announce(name: name, majorClass: majorClass, minorClass: minorClass, wait: wait,
                              waitingForBattery: attempts - 1)
            }
            return
        }
        batteryWaits[Self.waitKey(name)] = nil
        let text = FeatureStrings.notchActivities(L10n.shared.language)
        let accessibility = percent.map { "\(name), \(text.connected), \($0)%" } ?? "\(name), \(text.connected)"
        self.enqueue(NotchNotice(
            event: .accessory,
            title: "",
            detail: "",
            symbol: NotchAccessorySupport.symbol(name: name, majorClass: majorClass, minorClass: minorClass),
            accessibilityDetail: accessibility,
            batteryPercent: percent,
            productTypeID: NotchAccessorySupport.productAssetName(
                name: name, majorClass: majorClass, minorClass: minorClass)
        ), device: name)
    }

    // MARK: - Default Audio Output Route Monitoring

    private func startAudioOutputMonitoring(generation currentGeneration: UUID) {
        stopAudioOutputMonitoring()
        lastDefaultOutputDeviceID = Self.currentDefaultOutputDeviceID()
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.active, self.generation == currentGeneration,
                  NotchAccessorySupport.isEnabled() else { return }
            self.handleDefaultOutputDeviceChanged()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.main,
            block
        )
        if status == noErr {
            audioOutputListener = block
        }
    }

    private func stopAudioOutputMonitoring() {
        guard let block = audioOutputListener else { return }
        audioOutputListener = nil
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.main,
            block
        )
        lastDefaultOutputDeviceID = 0
    }

    private func handleDefaultOutputDeviceChanged() {
        let deviceID = Self.currentDefaultOutputDeviceID()
        guard deviceID != 0, deviceID != lastDefaultOutputDeviceID else { return }
        lastDefaultOutputDeviceID = deviceID
        guard Self.isBluetoothAudioDevice(deviceID),
              let name = Self.audioDeviceName(deviceID),
              NotchAccessorySupport.announcesConnection(majorClass: 0x04, minorClass: 0x06, name: name) else {
            return
        }
        announceAccessory(name: name, majorClass: 0x04, minorClass: 0x06)
    }

    private static func currentDefaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : 0
    }

    private static func isBluetoothAudioDevice(_ deviceID: AudioDeviceID) -> Bool {
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &transport)
        guard status == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBluetooth
            || transport == kAudioDeviceTransportTypeBluetoothLE
    }

    private static func audioDeviceName(_ deviceID: AudioDeviceID) -> String? {
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &unmanaged)
        guard status == noErr, let cfName = unmanaged?.takeRetainedValue() else { return nil }
        let trimmed = (cfName as String).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Native System Accessory Banner Suppression

    /// Watches Notification Center window creation so AirPods / Bluetooth
    /// connection banners can be dismissed the instant macOS creates them.
    private func attachNotificationCenterObserver() {
        guard AXIsProcessTrusted() else { detachNotificationCenterObserver(); return }
        guard let pid = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.notificationcenterui"
        ).first?.processIdentifier else {
            detachNotificationCenterObserver()
            return
        }
        if ncObservedPID == pid, ncObserver != nil { return }
        detachNotificationCenterObserver()
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, context in
            guard let context else { return }
            let service = Unmanaged<NotchAccessoryService>.fromOpaque(context).takeUnretainedValue()
            service.handleNotificationCenterActivity()
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let created else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        let context = Unmanaged.passUnretained(self).toOpaque()
        var attached = false
        for name in [kAXWindowCreatedNotification, kAXLayoutChangedNotification] {
            if AXObserverAddNotification(created, app, name as CFString, context) == .success {
                attached = true
            }
        }
        guard attached else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        ncObserver = created
        ncObservedPID = pid
    }

    private func detachNotificationCenterObserver() {
        if let observer = ncObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            ncObserver = nil
        }
        ncObservedPID = nil
    }

    private func handleNotificationCenterActivity() {
        guard active, let suppression = activeBannerSuppression else { return }
        guard ProcessInfo.processInfo.systemUptime <= suppression.until else {
            activeBannerSuppression = nil
            return
        }
        let tokens = suppression.tokens
        let currentGeneration = generation
        bannerDismissQueue.async { [weak self] in
            guard let self, self.isCurrent(generation: currentGeneration) else { return }
            _ = Self.dismissMatchingNotificationBanner(matchingAnyOf: tokens)
        }
        bannerDismissQueue.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            guard let self, self.isCurrent(generation: currentGeneration) else { return }
            _ = Self.dismissMatchingNotificationBanner(matchingAnyOf: tokens)
        }
    }

    /// Dismisses macOS's native Notification Center banner/alert for the
    /// just-connected or switched Bluetooth accessory (e.g. "AirPods Pro
    /// Connected" / "Moved to Mac") when Accessibility permission is granted,
    /// leaving all other notifications untouched.
    private func suppressSystemAccessoryBanner(for deviceName: String) {
        guard AXIsProcessTrusted() else { return }
        attachNotificationCenterObserver()
        let tokens = Self.bannerMatchTokens(for: deviceName)
        guard !tokens.isEmpty else { return }
        let currentGeneration = generation
        activeBannerSuppression = (tokens: tokens, until: ProcessInfo.processInfo.systemUptime + 5.0)
        let probeDelays: [TimeInterval] = [0.02, 0.12, 0.28, 0.55, 0.90, 1.40, 2.00, 2.80]
        let stateLock = NSLock()
        var dismissed = false

        for delay in probeDelays {
            bannerDismissQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.active, self.generation == currentGeneration else { return }
                let alreadyDone = stateLock.withLock { dismissed }
                guard !alreadyDone else { return }
                if Self.dismissMatchingNotificationBanner(matchingAnyOf: tokens) {
                    stateLock.withLock { dismissed = true }
                }
            }
        }
    }

    private static func normalizeForMatch(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func bannerMatchTokens(for deviceName: String) -> [String] {
        let normalized = normalizeForMatch(deviceName)
        guard !normalized.isEmpty else { return [] }
        var tokens = [normalized]
        if normalized.contains("airpods max") { tokens.append("airpods max") }
        else if normalized.contains("airpods pro") { tokens.append("airpods pro") }
        else if normalized.contains("airpods") { tokens.append("airpods") }
        else if normalized.contains("beats") { tokens.append("beats") }
        else if normalized.contains("magic mouse") { tokens.append("magic mouse") }
        else if normalized.contains("magic keyboard") { tokens.append("magic keyboard") }
        return tokens
    }

    private static func dismissMatchingNotificationBanner(matchingAnyOf tokens: [String]) -> Bool {
        guard let pid = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.notificationcenterui"
        ).first?.processIdentifier else {
            return false
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        var windowsValue: AnyObject?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windowsValue) == .success,
              let windows = windowsValue as? [AXUIElement] else {
            return false
        }
        let bundle = Bundle(path: "/System/Library/CoreServices/NotificationCenter.app")
        let localizedClose = bundle?.localizedString(forKey: "Close", value: "Close", table: "Localizable") ?? "Close"

        for window in windows {
            if let banner = findMatchingBanner(in: window, matchingAnyOf: tokens, depth: 0) {
                if performCloseAction(on: banner, localizedClose: localizedClose) {
                    return true
                }
            }
        }
        return false
    }

    private static func findMatchingBanner(in element: AXUIElement, matchingAnyOf tokens: [String], depth: Int) -> AXUIElement? {
        guard depth <= 12 else { return nil }
        var subroleValue: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subroleValue) == .success,
           let subrole = subroleValue as? String {
            if NotchNotificationSupport.bannerRoles.contains(subrole) {
                let text = normalizeForMatch(collectText(in: element, depth: 0))
                if bannerMatchesAccessory(text, tokens: tokens) {
                    return element
                }
                return nil
            }
            if NotchNotificationSupport.stackRoles.contains(subrole) {
                // Descend into stack children first to find the specific card.
                var childrenValue: AnyObject?
                if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
                   let children = childrenValue as? [AXUIElement] {
                    for child in children.prefix(24) {
                        if let found = findMatchingBanner(in: child, matchingAnyOf: tokens, depth: depth + 1) {
                            return found
                        }
                    }
                }
                // Single-card modern stack: the stack itself carries the close action.
                let text = normalizeForMatch(collectText(in: element, depth: 0))
                if bannerMatchesAccessory(text, tokens: tokens) {
                    return element
                }
                return nil
            }
        }
        var childrenValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
              let children = childrenValue as? [AXUIElement] else {
            return nil
        }
        for child in children.prefix(24) {
            if let found = findMatchingBanner(in: child, matchingAnyOf: tokens, depth: depth + 1) {
                return found
            }
        }
        return nil
    }

    private static func collectText(in element: AXUIElement, depth: Int) -> String {
        guard depth <= 8 else { return "" }
        var parts: [String] = []
        for attr in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
            var value: AnyObject?
            if AXUIElementCopyAttributeValue(element, attr as CFString, &value) == .success,
               let str = value as? String, !str.isEmpty {
                parts.append(str)
            }
        }
        var childrenValue: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
           let children = childrenValue as? [AXUIElement] {
            for child in children.prefix(20) {
                let childText = collectText(in: child, depth: depth + 1)
                if !childText.isEmpty { parts.append(childText) }
            }
        }
        return parts.joined(separator: " ")
    }

    private static func performCloseAction(on banner: AXUIElement, localizedClose: String) -> Bool {
        var actionsValue: CFArray?
        if AXUIElementCopyActionNames(banner, &actionsValue) == .success,
           let actions = actionsValue as? [String] {
            if let exact = NotchNotificationSupport.closeAction(in: actions, title: localizedClose),
               AXUIElementPerformAction(banner, exact as CFString) == .success {
                return true
            }
            if let closeAction = actions.first(where: { action in
                let lower = action.lowercased()
                return lower == "axcancel" || lower.contains("close") || lower.contains(localizedClose.lowercased())
            }) {
                if AXUIElementPerformAction(banner, closeAction as CFString) == .success {
                    return true
                }
            }
        }
        // Fallback: find a Close button child and press it.
        if let closeButton = findCloseButton(in: banner, localizedClose: localizedClose.lowercased(), depth: 0) {
            return AXUIElementPerformAction(closeButton, kAXPressAction as CFString) == .success
        }
        return false
    }

    private static func findCloseButton(in element: AXUIElement, localizedClose: String, depth: Int) -> AXUIElement? {
        guard depth <= 6 else { return nil }
        var roleValue: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue) == .success,
           let role = roleValue as? String, role == kAXButtonRole as String {
            var titleValue: AnyObject?
            var descValue: AnyObject?
            _ = AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleValue)
            _ = AXUIElementCopyAttributeValue(element, kAXDescriptionAttribute as CFString, &descValue)
            let label = ((titleValue as? String) ?? (descValue as? String) ?? "").lowercased()
            if label.contains("close") || label.contains(localizedClose) {
                return element
            }
        }
        var childrenValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
              let children = childrenValue as? [AXUIElement] else {
            return nil
        }
        for child in children.prefix(16) {
            if let found = findCloseButton(in: child, localizedClose: localizedClose, depth: depth + 1) {
                return found
            }
        }
        return nil
    }

    /// Require both a device token and a Bluetooth connection/battery cue so an
    /// unrelated app notification mentioning the device name is never closed.
    private static func bannerMatchesAccessory(_ text: String, tokens: [String]) -> Bool {
        guard tokens.contains(where: { text.contains($0) }) else { return false }
        let cues = ["connected", "moved to", "battery", "%", "bluetooth", "nearby",
                    "已连接", "已連線", "接続", "연결", "verbunden", "connecté", "conectado"]
        return cues.contains(where: { text.contains($0) })
    }

    private func enqueue(_ notice: NotchNotice, device: String) {
        if pending.count >= 8 { pending.removeFirst() }
        pending.append((notice, device, Date().addingTimeInterval(30)))
        if noticeWork == nil { presentNext() }
    }

    private func presentNext() {
        noticeWork = nil
        pending.removeAll { $0.expiresAt <= Date() }
        guard active, NotchAccessorySupport.isEnabled(), let first = pending.first else { return }
        let notch = NotchService.shared
        if !notch.expanded, notch.show(first.notice) {
            pending.removeFirst()
            recentPresentedAt[first.device.lowercased()] = ProcessInfo.processInfo.systemUptime
            suppressSystemAccessoryBanner(for: first.device)
        }
        let work = DispatchWorkItem { [weak self] in self?.presentNext() }
        noticeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NotchEvent.accessory.duration + 0.1, execute: work)
    }
}
