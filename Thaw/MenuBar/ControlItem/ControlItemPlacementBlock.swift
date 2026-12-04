//
//  ControlItemPlacementBlock.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawAXProvider

extension ControlItem {
    /// Why the visible item stays out of the bar once the ladder is spent.
    nonisolated enum PlacementBlock: Equatable {
        /// macOS has Thaw switched off in its menu bar settings, which no
        /// re-register can change.
        case deniedBySystem
        /// macOS's overflow arrow is showing: the bar has no room for the item.
        case menuBarFull
        /// The item never landed, and neither the switch nor the bar explains it.
        case unknown
    }

    /// The block for what Control Center's switch reads and where macOS's overflow
    /// arrow was at the last look: the bar is full when the arrow is on any menu bar.
    /// Pure, so the rule is testable without the app list or a live bar. Callers pass
    /// the cached frames, as a walk of the bar can stall the main actor for seconds.
    static nonisolated func placementBlock(systemAllowsThaw: Bool?, overflowArrowFrames: [CGRect]) -> PlacementBlock {
        if systemAllowsThaw == false { return .deniedBySystem }
        return overflowArrowFrames.isEmpty ? .unknown : .menuBarFull
    }

    /// Looks for the overflow arrow off the main actor, so the next cached read has
    /// an answer when the section engine has not looked yet. A stuck item is noted
    /// again each cooldown, and each note asks for a look.
    static func refreshMenuBarFullness() {
        guard let display = Bridging.getActiveMenuBarDisplayID() else { return }
        Task { _ = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display) }
    }
}
