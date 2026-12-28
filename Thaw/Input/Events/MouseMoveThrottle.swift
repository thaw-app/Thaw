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
    /// Seconds after a handled event from which the next one always passes.
    static let gap: TimeInterval = 0.05

    private var count = 0
    private var lastHandled: TimeInterval = 0
    private var hasSkipped = false

    /// Whether to handle an event that arrives at the given system uptime.
    mutating func shouldHandle(at uptime: TimeInterval) -> Bool {
        count += 1
        guard count.isMultiple(of: 5) || uptime - lastHandled >= Self.gap else {
            hasSkipped = true
            return false
        }
        lastHandled = uptime
        hasSkipped = false
        return true
    }

    /// Whether the newest event was skipped. Answers yes once.
    mutating func takeSkipped() -> Bool {
        defer { hasSkipped = false }
        return hasSkipped
    }
}
