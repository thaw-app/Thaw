//
//  LayoutDropCommit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Carries out a drop made in the reorder editor through the same paths the
/// keyboard and the item menu use: record the order, then let the manager apply it.
@MainActor
enum LayoutDropCommit {
    struct Drop {
        let items: [MenuBarItem]
        let source: MenuBarSection.Name
        let target: MenuBarSection.Name
        let previousTargetOrder: [MenuBarItem]
        let targetOrder: [MenuBarItem]
        /// Several separate items that land in targetOrder. Without it, several items are a group,
        /// which lands in the target's stored order.
        var isBatch = false
    }

    /// Records a drop into a section that is not physically live. Only a lane change reassigns the
    /// item, so an Always Hidden item folded into Hidden keeps its assignment on a same-lane drop.
    static func recordIntent(
        of item: MenuBarItem,
        orderedAs orderedItems: [MenuBarItem],
        from source: MenuBarSection.Name,
        to target: MenuBarSection.Name,
        controller: (any MenuBarSectionControlling)?,
        appState: AppState? = nil,
        undoManager: UndoManager? = nil
    ) {
        if source != target {
            LayoutSectionMoveUndo.setSection(target, of: item, from: source, controller: controller, appState: appState, undoManager: undoManager)
        }
        controller?.setSectionOrder(from: orderedItems, for: target)
    }
}
