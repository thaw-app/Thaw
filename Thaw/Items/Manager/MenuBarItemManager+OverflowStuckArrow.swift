//
//  MenuBarItemManager+OverflowStuckArrow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel

/// What one pass read about macOS's overflow arrow.
nonisolated enum OverflowStuckArrow {
    struct Reading {
        let isUp: Bool
        /// The arrow-free budget less the demand.
        let headroom: CGFloat
        let display: CGDirectDisplayID
        var displayWidth: CGFloat = 0
        /// Nil with the arrow up or when unmeasured.
        var freeRoom: CGFloat?
        /// Where the lane starts, which moves with the front app's menus. Nil when unknown.
        var laneLeadingEdge: CGFloat?
    }
}
