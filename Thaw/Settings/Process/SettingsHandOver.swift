//
//  SettingsHandOver.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// What a Settings window draws while it hands a page to the app.
nonisolated enum SettingsHandOver {
    /// Whether the window draws `pane` itself. For a page only the app can show, the settings process
    /// keeps its last page up, since its own copy has no menu bar and would flash stand-in items.
    static func drawsHere(_ pane: SettingsNavigationIdentifier, inSettingsProcess: Bool, simpleMode: Bool) -> Bool {
        !inSettingsProcess || SettingsProcessRoute.runsInOwnProcess(pane: pane.rawValue, simpleMode: simpleMode, isEnabled: true)
    }
}
