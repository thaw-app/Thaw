//
//  MenuBarItemManagerHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

extension MenuBarItemManager {
    /// What the item manager asks of the app around it, handed over as closures
    /// so the manager can run, and be tested, without AppState behind it.
    struct Host {
        /// A closure, since MenuBarManager swaps its inert controller for the
        /// real one once hiding starts. Nil before setup and once the app is gone.
        var sectionController: () -> (any MenuBarSectionControlling)? = { nil }

        /// Whether the user is ⌘-dragging a menu bar item right now.
        var isUserDraggingItem: () -> Bool = { false }

        /// Whether the window is one of Thaw's own spacers or group folders, which AppKit places.
        var ownsWindow: (CGWindowID) -> Bool = { _ in false }

        /// Tells the Layout editor that a drag under Manual arrangement changed an item's section.
        var noteManualSectionChange: () -> Void = {}

        /// Relaunches the app, for when macOS refuses this process the menu bar's items.
        var restartApp: () -> Void = {}

        /// Stops and restarts Thaw's own event taps around a move, so they don't act on its events.
        var pauseInput: () -> Void = {}
        var resumeInput: () -> Void = {}

        /// Re-reads where the items sit, for hit testing, after a repair moved them.
        var refreshItemBoundsLookup: () -> Void = {}

        /// The items among these whose picture on the bar is blank right now.
        var itemsRenderingBlank: ([MenuBarItem], CGDirectDisplayID) async -> Set<MenuBarItemTag> = { _, _ in [] }

        /// Retakes item pictures once an order change has settled, when something is showing them.
        var refreshImagesAfterReorder: () async -> Void = {}

        /// Retakes every section's pictures if any are missing or stale, as Layout comes on screen.
        var recaptureImagesIfWarranted: () async -> Void = {}
    }

    var sectionController: (any MenuBarSectionControlling)? { host.sectionController() }
}
