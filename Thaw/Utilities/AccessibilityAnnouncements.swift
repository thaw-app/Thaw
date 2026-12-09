//
//  AccessibilityAnnouncements.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

@MainActor
enum AccessibilityAnnouncements {
    /// Kept as a plain function so callers can pass it where a (String) -> Void is wanted.
    static func post(_ message: String) {
        ThawAnnouncement.post(message)
    }
}
