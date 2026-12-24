// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

enum MusicFavoriteSupport {
    /// Marks the song the star was pressed for, and no other: the player may
    /// have gone on to the next one since. It is addressed by itself, so a
    /// change of song on the way cannot redirect the mark. A song from outside
    /// the library may only be known as the current one; it is looked at again
    /// right before it is marked as that.
    /// - Parameters:
    ///   - current: the song playing, named for itself.
    ///   - set: marks that song, or with nil the current one.
    static func mark<Song>(_ expected: String, current: () -> Song?, identity: (Song?) -> String?,
                           set: (Song?) -> Bool) -> Bool {
        if let song = current(), identity(song) == expected, set(song) { return true }
        return identity(nil) == expected && set(nil)
    }
}
