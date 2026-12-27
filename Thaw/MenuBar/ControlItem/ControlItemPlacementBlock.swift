//
//  ControlItemPlacementBlock.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import ThawAXProvider

extension ControlItem {
    /// Why the visible item stays out of the bar once the ladder is spent.
    nonisolated enum PlacementBlock: String, Codable {
        /// macOS has Thaw switched off in its menu bar settings, which no
        /// re-register can change.
        case deniedBySystem
        /// macOS's overflow arrow is showing: the bar has no room for the item.
        case menuBarFull
        /// The item never landed, and neither the switch nor the bar explains it.
        case unknown
        /// Thaw runs from outside /Applications, where macOS leaves its icon off the bar while items are hidden.
        case outsideApplications
    }

    /// Whether this copy of Thaw runs from outside /Applications.
    static let runsOutsideApplications = isOutsideApplications(Bundle.main.bundleURL)

    /// The Applications folder in the home folder counts as outside.
    static nonisolated func isOutsideApplications(_ app: URL) -> Bool {
        !app.resolvingSymlinksInPath().path.hasPrefix("/Applications/")
    }

    /// The block to tell the person about. The folder is named without waiting for the ladder,
    /// which can't seat the icon there and takes minutes to give up.
    static nonisolated func blockToShow(_ block: PlacementBlock?, runsOutsideApplications: Bool) -> PlacementBlock? {
        if block == .deniedBySystem { return block }
        return runsOutsideApplications ? .outsideApplications : block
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
