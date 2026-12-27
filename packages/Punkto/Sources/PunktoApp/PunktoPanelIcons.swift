//
//  PunktoPanelIcons.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension PunktoModel {
    /// Up or Down in the icon layout on grid, as a step for moveFocus. With nothing focused it starts at an end.
    func iconRowStep(down: Bool, grid: PanelIconGrid, skipping folded: Set<PunktoPanelCard> = []) -> Int {
        let lists = keyboardLists(skipping: folded)
        let order = lists.flatMap(\.self)
        guard let current = (focusedApp ?? selection.anchor?.itemID).flatMap({ id in order.firstIndex { $0.bundleID == id } })
        else { return down ? 1 : -1 }
        return grid.verticalStep(from: current, down: down, counts: lists.map(\.count))
    }
}
