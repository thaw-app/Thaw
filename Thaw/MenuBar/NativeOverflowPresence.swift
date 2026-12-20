//
//  NativeOverflowPresence.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Observation

/// The displays where macOS's own overflow arrow is showing, copied from the section engine,
/// which doesn't publish it, each time the engine updates its control items.
@MainActor
@Observable
final class NativeOverflowPresence {
    /// When the arrow appeared on each display that shows it, so a warning can wait out a short spell.
    private var shownSince: [CGDirectDisplayID: ContinuousClock.Instant] = [:]

    var displayIDs: Set<CGDirectDisplayID> {
        Set(shownSince.keys)
    }

    /// Rereads the engine's answer for every connected display.
    func refresh(displays: Set<CGDirectDisplayID>, now: ContinuousClock.Instant = .now, isActive: (CGDirectDisplayID) -> Bool) {
        let active = displays.filter(isActive)
        // Observation notifies on every write, so an equal set is not written back.
        if active != displayIDs {
            shownSince = Dictionary(uniqueKeysWithValues: active.map { ($0, shownSince[$0] ?? now) })
        }
    }

    /// Copies the section engine's answer for every connected display.
    func refresh(displays: Set<CGDirectDisplayID>, from controller: any MenuBarSectionControlling) {
        refresh(displays: displays, isActive: controller.isNativeOverflowActive(on:))
    }

    /// When macOS's overflow appeared on displayID, or nil while it isn't showing there or there is no display.
    func since(on displayID: CGDirectDisplayID?) -> ContinuousClock.Instant? {
        displayID.flatMap { shownSince[$0] }
    }
}
