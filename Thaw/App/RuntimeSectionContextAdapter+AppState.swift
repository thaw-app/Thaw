//
//  RuntimeSectionContextAdapter+AppState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension RuntimeSectionContextAdapter {
    convenience init(appState: AppState, revealAttribution: RevealAttribution) {
        self.init(
            itemManager: appState.itemManager,
            menuBarManager: appState.menuBarManager,
            itemGroupManager: appState.itemGroupManager,
            nativeOverflowPresence: appState.nativeOverflowPresence,
            settings: appState.settings,
            revealAttribution: revealAttribution
        )
    }
}
