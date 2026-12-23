//
//  MenuBarItemTag+TransientIndicators.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

public extension MenuBarItemTag {
    /// A camera or microphone pill, drawn by MenuBarAgent while a capture runs. Each run gets a
    /// new identifier, so one from an earlier run never comes back and macOS has no saved position
    /// or switch for it: like a Live Activity, it is shown, and is neither moved nor hidden.
    var isAudioVideoPill: Bool {
        namespace == .menuBarAgent && title.hasPrefix("av-module-pill-")
    }

    /// An indicator MenuBarAgent shows only while something is live.
    var isTransientIndicator: Bool {
        isLiveActivityPill || isAudioVideoPill
    }
}
