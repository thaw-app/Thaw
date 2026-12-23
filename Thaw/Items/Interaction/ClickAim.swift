//
//  ClickAim.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

/// Where a synthetic click on a menu bar item lands.
enum ClickAim {
    /// The display whose bar this task's clicks aim at, or nil to aim by the pointer. A Thaw Bar
    /// sits below its menu bar, so the pointer that clicked it would not pick that bar.
    @TaskLocal static var barDisplay: CGDirectDisplayID?

    /// The display whose menu bar the pointer is in, the bar a click aims at when barDisplay is
    /// nil. Nil when the pointer is in no menu bar, so a click keeps the item's own frame.
    static func pointerBarDisplay() -> CGDirectDisplayID? {
        guard
            let pointer = MouseHelpers.locationCoreGraphics,
            let screen = NSScreen.screen(containingCGPoint: pointer),
            let menuBarHeight = screen.getMenuBarHeight(),
            MenuBarItemGeometry.contains(pointer, inTopBandOf: CGDisplayBounds(screen.displayID), height: menuBarHeight)
        else {
            return nil
        }
        return screen.displayID
    }
}
