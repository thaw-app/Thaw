//
//  MenuBarItemAXProvider+OverflowWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import PlatformRuntimeKit
import ThawAXCore

/// What MenuBarAgent's own window says about the bar and its overflow control.
public nonisolated extension MenuBarItemAXProvider {
    /// The overflow control MenuBarAgent's window lists for a display, and whether that window could be read.
    /// The extras bar lists only the focused display's control, so another display's is found here.
    /// A control listed without a usable frame leaves the read incomplete: it cannot be ruled out.
    static func windowOverflowFrames(displayBounds: CGRect) -> (frames: [CGRect], wasRead: Bool) {
        guard let result = AXPrimitives.menuBarAgentOverflowIndicators(onDisplay: displayBounds) else { return ([], false) }
        return (result.frames, result.wasComplete)
    }

    /// The bar as MenuBarAgent draws it on `displayBounds`, read off the main actor.
    /// Requires per-Space windows on `displayBounds` to agree so clicks never aim at an inactive Space's seat.
    @concurrent
    static func drawnBarReadConcurrent(onDisplay displayBounds: CGRect?) async -> MenuBarAgentWindow.SettledRead {
        if let displayBounds {
            return AXPrimitives.menuBarAgentAgreedSettledEntries(onDisplay: displayBounds)
        }
        return await drawnBarConcurrent().map(MenuBarAgentWindow.SettledRead.settled) ?? .unavailable
    }

    /// The overflow control as the extras-bar walk and MenuBarAgent's window report it together.
    /// Only reads that finished, and left no control without a place, show that there is none.
    static func overflowObservation(
        walkFrames: [CGRect], windowFrames: [CGRect], isComplete: Bool
    ) -> NativeOverflowObservation {
        var seen = Set<CGRect>()
        let frames = (walkFrames + windowFrames).filter { seen.insert($0).inserted }
        guard frames.isEmpty else { return .present(frames) }
        return isComplete ? .absent : .unavailable
    }
}
