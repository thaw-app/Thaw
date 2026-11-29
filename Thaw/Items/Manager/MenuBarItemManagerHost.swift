//
//  MenuBarItemManagerHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

extension MenuBarItemManager {
    /// What the item manager asks of the app around it, handed over as closures
    /// so the manager can run, and be tested, without AppState behind it.
    struct Host {
        /// A closure, since MenuBarManager swaps its inert controller for the
        /// real one once hiding starts. Nil before setup and once the app is gone.
        var sectionController: () -> (any MenuBarSectionControlling)? = { nil }
    }

    var sectionController: (any MenuBarSectionControlling)? { host.sectionController() }
}
