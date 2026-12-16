//
//  WorkshopPending.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// A section's apps as the stage draws them.
nonisolated struct WorkshopRow: Equatable {
    let section: MenuBarSectionName
    /// The row's apps, left to right as the bar has them.
    let ids: [String]
}
