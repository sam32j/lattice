// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import SwiftUI

extension AppFeature {
    /// Essential permissions for enabling the feature, not optional capabilities
    /// such as recording microphone audio or automating Finder commands.
    var activationPermissions: [SettingsPermission] {
        switch self {
        case .switcher, .dockPreview: return [.accessibility, .screenRecording]
        case .screenshot, .screenRecorder, .notchWatch: return [.screenRecording]
        case .cameraPreview: return [.camera]
        case .notchCalendar: return [.calendar]
        default: return permissions.contains(.accessibility) ? [.accessibility] : []
        }
    }
}
