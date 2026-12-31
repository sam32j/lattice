// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import SwiftUI

extension ScreenRecorderSettings {
    var screenRecorderInstalled: Bool {
        AppFeature.screenRecorder.isAvailable
    }
}
