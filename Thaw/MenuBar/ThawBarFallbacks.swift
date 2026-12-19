//
//  ThawBarFallbacks.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Observation

/// The last time a display showed hidden items in the Thaw Bar without its setting asking for it.
nonisolated struct ThawBarFallback: Codable, Equatable, Sendable {
    var displayID: CGDirectDisplayID
    var reason: ThawBarReason
    var date: Date
}

/// Each display's last Thaw Bar fallback this session, for the Thaw Bar page to explain. Kept in
/// memory only, so a relaunch starts empty; the settings process mirrors the app's.
@MainActor
@Observable
final class ThawBarFallbacks {
    /// One record a display, sorted by display, so the same records always encode to the same bytes.
    private(set) var all: [ThawBarFallback] = []

    /// Replaces the display's record. The setting's own reason is no fallback and is not kept.
    func record(_ reason: ThawBarReason, on displayID: CGDirectDisplayID, at date: Date = .now) {
        guard reason.isFallback else { return }
        mirror(all.filter { $0.displayID != displayID } + [ThawBarFallback(displayID: displayID, reason: reason, date: date)])
    }

    func last(on displayID: CGDirectDisplayID?) -> ThawBarFallback? {
        all.first { $0.displayID == displayID }
    }

    /// Takes the app's records. The same records again change nothing, so nobody watching redraws.
    func mirror(_ records: [ThawBarFallback]) {
        let sorted = records.sorted { $0.displayID < $1.displayID }
        guard sorted != all else { return }
        all = sorted
    }
}
