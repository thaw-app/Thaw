//
//  PunktoLifecycle.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// What the app delegate does when Thaw starts or quits, when the panel saves an order and when
/// Punkto quits. Worked out here from plain values, so tests cover it without AppKit or the menu bar.
enum PunktoLifecycle {
    /// What Thaw starting or quitting does, once the model has read the new status.
    enum ThawChange: Equatable {
        /// Without the order engine, the model's refresh is all it takes.
        case nothing
        /// The engine can't pause, so with Thaw now running Punkto starts again without it.
        case relaunchWithoutEngine
        /// Thaw quit, or Thaw runs but the engine hadn't started: start it if it may.
        case startEngineIfReady
    }

    static func thawChange(hasEngine: Bool, status: PunktoModel.Status?, engineStarted: Bool) -> ThawChange {
        guard hasEngine else { return .nothing }
        return status == .thawIsRunning && engineStarted ? .relaunchWithoutEngine : .startEngineIfReady
    }

    /// Where the order the panel saved goes.
    enum PanelOrder: Equatable {
        /// Punkto isn't hiding, or Thaw runs and rewrites the bar's order itself.
        case ignore
        case engine
        case orderKeeper
    }

    static func panelOrder(status: PunktoModel.Status?, hasOrderKeeper: Bool, hasEngine: Bool) -> PanelOrder {
        guard hasOrderKeeper, status == .ready else { return .ignore }
        return hasEngine ? .engine : .orderKeeper
    }

    /// How Punkto quits, once it has asked the model to show every hidden app.
    enum Quit: Equatable {
        /// Nothing was hidden and there's no engine to stop.
        case now
        /// Wait for the shown apps, then let the order keeper put them in their places.
        case afterRestoringOrder
        /// Stop the engine so nothing writes the order table afterwards. When apps were shown,
        /// first wait for them and give them a moment to settle.
        case afterStoppingEngine(waitForApps: Bool)
    }

    @MainActor
    static func quit(prepareEngine: (() -> Void)?, release: () -> Bool) -> Quit {
        prepareEngine?()
        let released = release()
        if prepareEngine != nil {
            return .afterStoppingEngine(waitForApps: released)
        }
        return released ? .afterRestoringOrder : .now
    }
}
