// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// The mute indicator on the closed island: it keeps its place in the round
/// end, hovered too, and shows only where the menus leave it room.
enum NotchMicMuteTests {
    class State {
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 993), safeAreaTop: 32,
                                     cameraWidth: 59, menuBarHeight: 45, compactSideRoom: 220, cameraDrop: 5)
        var muted = true
        var hoverEmphasized = false
        var compactActivity: NotchCompactActivity?
        var measuredActivities: [NotchCompactActivity]?
        /// How often the modules' settings were read for what the island shows.
        var activityReads = 0
        func readCompactActivities() -> [NotchCompactActivity] {
            activityReads += 1
            return compactActivity.map { [$0] } ?? []
        }
        var idleContent = NotchIdleContent.none
        var companion = false
        var namedMusicWings: NotchNoticeWings?
        var watchStripWings: NotchNoticeWings?
        var calendarStripWings: NotchNoticeWings?
        var wantsPersistentMicMuteIndicator: Bool { muted }
        func mascotShows(on geometry: NotchGeometry) -> Bool { companion }
        /// As an activity's strip: hovered, it steps out where that still fits.
        var compactActivityGeometry: NotchGeometry {
            var strip = geometry.compactAgentGeometry(wing: 60)
            strip.clearsSystemPill = hoverEmphasized
            if hoverEmphasized, !geometry.fitsMenuRoom(strip.compactActivitySize) { strip.clearsSystemPill = false }
            return strip
        }
    }

    static func run(_ suite: TestSuite) {
        let island = Service()
        suite.expect(island.geometry.cameraCapsule && !island.geometry.floats, "the fixture is an island around a camera capsule")

        /// How far the glyph's box stays from the island's right end.
        func margin() -> CGFloat {
            island.closedRestingSurface.size.width / 2 + island.persistentMicMuteShift
                - island.persistentMicMuteCentreFromCamera - island.persistentMicMuteBoxWidth / 2
        }
        suite.expect(island.showsPersistentMicMuteIndicator && island.persistentMicMuteSymmetric,
                     "muted, the bare island shows the indicator alone")
        let rest = margin(), width = island.closedRestingSurface.size.width
        island.hoverEmphasized = true
        suite.expect(rest > 3 && abs(margin() - rest) < 0.01,
                     "hovered, the island grows with the glyph that steps outward, so its round end never cuts it")
        suite.expect(island.closedRestingSurface.size.width > width, "and the island does grow")

        let slot = island.persistentMicMuteSlot
        island.geometry.compactSideRoom = slot + 2
        suite.expect(island.showsPersistentMicMuteIndicator && island.closedRestingSurface.size.width == width
                     && abs(margin() - rest) < 0.01,
                     "with room for no more than its resting size, hovering leaves it where it is")
        for room in [slot - 2, 0, nil] as [CGFloat?] {
            island.geometry.compactSideRoom = room
            suite.expect(!island.showsPersistentMicMuteIndicator && island.persistentMicMuteExtraWidth == 0
                         && island.closedRestingSurface.size.width == island.geometry.cameraWidth,
                         "where the menus leave it too little room, or none is known, it stays off them")
        }

        island.compactActivity = .agents
        island.hoverEmphasized = false
        island.geometry.compactSideRoom = 220
        let strip = island.compactActivityGeometry.compactActivitySize.width
        island.activityReads = 0
        _ = (island.showsPersistentMicMuteIndicator, island.persistentMicMuteCentreFromCamera)
        suite.expect(island.activityReads == 2 && island.measuredActivities == nil,
                     "each question about its place reads what the island shows once, and keeps nothing after")
        suite.expect(island.showsPersistentMicMuteIndicator && island.closedRestingSurface.size.width == strip + island.persistentMicMuteSlot,
                     "beside an activity it takes a place at the strip's end")
        island.geometry.compactSideRoom = (strip - 59) / 2 + 4
        suite.expect(!island.showsPersistentMicMuteIndicator && island.closedRestingSurface.size.width == strip,
                     "and the activity goes first where the menus leave room for only one of them")
        island.muted = false
        island.geometry.compactSideRoom = 220
        suite.expect(!island.showsPersistentMicMuteIndicator && island.closedRestingSurface.size.width == strip,
                     "with the microphone on there is nothing to show")
    }
}
