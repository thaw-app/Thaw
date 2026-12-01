//
//  MenuBarItemManager+Lifecycle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension MenuBarItemManager {
    /// Whether setup has run. The menu bar stack only starts once the required
    /// permissions are granted, and until then the manager reads and writes nothing.
    var isStarted: Bool {
        appState != nil
    }
}
