//
//  ControlItemPlacementBlock.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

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

    /// The block for what Control Center's switch and the overflow arrow read.
    /// Pure, so the rule is testable without the app list or a live bar.
    static nonisolated func placementBlock(systemAllowsThaw: Bool?, isMenuBarFull: Bool) -> PlacementBlock {
        if systemAllowsThaw == false { return .deniedBySystem }
        return isMenuBarFull ? .menuBarFull : .unknown
    }

    /// Whether macOS's overflow arrow was on a menu bar at the last look. Never walks
    /// the bar, which can stall the main actor for seconds.
    static func isMenuBarFull() -> Bool {
        !MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: nil).isEmpty
    }

    /// Looks for the overflow arrow off the main actor, so isMenuBarFull() has an
    /// answer when the section engine has not looked yet.
    static func refreshMenuBarFullness() {
        guard let display = Bridging.getActiveMenuBarDisplayID() else { return }
        Task { _ = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display) }
    }
}
