//
//  WorkshopLive.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The display whose menu bar the stage draws, and that bar's height.
struct WorkshopDisplay: Equatable {
    /// Below this, items' pictures would be cut off.
    static let shortestBar: CGFloat = 22

    let id: CGDirectDisplayID?
    let barHeight: CGFloat

    @MainActor static var current: Self {
        let screen = NSScreen.activeMenuBarScreenOrMain
        // Not the estimate, which logs on every read.
        let height = screen.map { $0.getMenuBarHeight() ?? $0.menuBarHeightFallback } ?? NSStatusBar.system.thickness
        return Self(id: screen?.displayID, barHeight: max(height, shortestBar))
    }
}
