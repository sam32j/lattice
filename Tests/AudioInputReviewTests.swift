// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import CoreAudio
import Combine

extension MixerInputVolumeContract {
    static func pendingMuteSurvivesDeviceChange() -> Bool {
        HAL.reset()
        HAL.levels[HAL.key(10)] = 0.5
        let service = MicMuteService.shared
        service.setMuted(true)
        service.currentInputDidChange()
        DispatchQueue.drain()
        let kept = service.isMuted && HAL.levels[HAL.key(10)] == 0
            && UserDefaults.standard.bool(forKey: DefaultsKey.micMuteActive)
        HAL.reset()
        return kept
    }

    static func reviewChecks(_ suite: TestSuite) {
        func manager() -> AudioInputDeviceManager {
            let manager = AudioInputDeviceManager()
            manager.start()
            DispatchQueue.drain()
            return manager
        }
        HAL.reset()
        HAL.devices = [10, 20]
        HAL.levels[HAL.key(10)] = 0.5; HAL.levels[HAL.key(20)] = 0.5
        let preferred = manager()
        preferred.setPreferredInputDeviceUID("device-10")
        DispatchQueue.drain()
        HAL.current = 20
        let readsBeforeNotification = HAL.reads
        preferred.scheduleListenerRefresh()
        suite.expect(HAL.reads == readsBeforeNotification,
                     "default-input notifications never synchronously query the audio daemon")
        DispatchQueue.drain()
        suite.expect(UserDefaults.standard.string(forKey: DefaultsKey.preferredInputDevice) == "device-10",
                     "external input changes cannot overwrite the user's saved microphone preference")
        preferred.stop(); DispatchQueue.drain()

        HAL.reset()
        HAL.devices = [10, 20]
        HAL.running = [10, 20]
        HAL.levels[HAL.key(10)] = 0.5; HAL.levels[HAL.key(20)] = 0.5
        let active = manager()
        var activity: [Bool] = []
        let subscription = active.$isInputActive.sink { activity.append($0) }
        activity = []
        HAL.current = 20
        active.refreshAndApply()
        DispatchQueue.drain()
        suite.expect(active.isInputActive && !activity.contains(false),
                     "moving between active microphones never reports a synthetic session end")
        HAL.running = []
        active.updateInputActiveState(for: 20)
        suite.expect(!active.isInputActive && activity.last == false,
                     "a real recording-session end still publishes inactivity")
        subscription.cancel()
        active.stop(); DispatchQueue.drain()
        HAL.reset()
    }
}
