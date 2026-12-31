//
//  MenuBarItemManager+ArrangementMode.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension MenuBarItemManager {
    /// Whether the user has taken menu bar arrangement into their own hands (MenuBarArrangementMode.manual).
    /// Every automatic path reads this; the explicit Layout edit path reads arrangementForbidsMoves instead.
    var arrangementIsManual: Bool {
        isStarted && configuration.menuBarArrangementMode == .manual
    }

    /// Whether Manual refuses a move asked for by the current task: all but an explicit Layout edit.
    /// Only the guards a Layout drop, keyboard move, or sort passes through read this.
    var arrangementForbidsMoves: Bool {
        ExplicitLayoutEdit.manualArrangementForbidsMoves(
            arrangementIsManual: arrangementIsManual,
            isExplicitLayoutEdit: ExplicitLayoutEdit.isActive
        )
    }
}
