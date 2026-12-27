//
//  MouseMoveThrottle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import Foundation

/// Picks which mouse-moved events to handle, to keep CPU use low.
///
/// Every fifth one passes. So does one that follows a gap, because Screen Sharing
/// sends so few that a short move onto the menu bar can end before the fifth.
nonisolated struct MouseMoveThrottle {
    private var count = 0
    private var lastHandled: TimeInterval = 0

    /// Whether to handle an event that arrives at the given system uptime.
    mutating func shouldHandle(at uptime: TimeInterval) -> Bool {
        count += 1
        guard count.isMultiple(of: 5) || uptime - lastHandled >= 0.05 else {
            return false
        }
        lastHandled = uptime
        return true
    }
}
