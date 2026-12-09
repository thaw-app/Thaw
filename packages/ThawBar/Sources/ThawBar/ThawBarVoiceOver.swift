//
//  ThawBarVoiceOver.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

/// VoiceOver as the bar sees it. Tests replace both, so they neither depend on VoiceOver nor speak through it.
struct ThawBarVoiceOver {
    var isRunning: () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled }

    /// High, so a held arrow key speaks where the highlight is now, not every item it passed.
    var announce: (String) -> Void = { ThawAnnouncement.post($0, priority: .high) }
}
