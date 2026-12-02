//
//  ThawBarPanel+ThawHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine

extension ThawBarPanel {
    /// Sets the bar up with Thaw's host, and the host's color manager with the panel.
    func performSetup(
        with appState: AppState,
        displayInvalidations: some Publisher<Void, Never>,
        displaySettlements: some Publisher<EnvironmentChange, Never>
    ) {
        // Reused across calls, so the color manager is set up again on the same instance, as before.
        let host = host as? ThawBarAppHost ?? ThawBarAppHost(appState: appState)
        host.appState = appState
        performSetup(host: host, spaceOrDisplayChanges: DisplayEnvironment.spaceOrDisplayChanges(merging: displayInvalidations))
        host.colorManager.performSetup(
            with: self,
            appearanceManager: appState.appearanceManager,
            menuBarManager: appState.menuBarManager,
            displaySettlements: displaySettlements
        )
    }
}
