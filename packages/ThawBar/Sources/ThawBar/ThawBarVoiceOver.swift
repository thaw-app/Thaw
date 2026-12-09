//
//  ThawBarVoiceOver.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// VoiceOver as the bar sees it. Tests replace both, so they neither depend on VoiceOver nor speak through it.
struct ThawBarVoiceOver {
    var isRunning: () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled }

    /// Stands in for ThawUI's shared announcement helper until the package's ThawUI pin includes it.
    /// High, so a held arrow key speaks where the highlight is now, not every item it passed.
    var announce: (String) -> Void = { message in
        NSAccessibility.post(
            element: NSApplication.shared,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}
