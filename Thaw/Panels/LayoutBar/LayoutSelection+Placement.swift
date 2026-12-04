//
//  LayoutSelection+Placement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

extension LayoutSelection {
    /// A drop at index lands after the nearest unselected item before it, or at the start.
    nonisolated static func placement(
        insertingAt index: Int,
        in order: [String],
        selected: Set<String>
    ) -> LayoutBatchMove.Placement {
        let before = order.prefix(max(0, index))
        if let anchor = before.last(where: { !selected.contains($0) }) {
            return .after(anchor)
        }
        return .start
    }
}
