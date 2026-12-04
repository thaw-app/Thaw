//
//  PunktoOrderPlan.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// Turns Punkto's rows into what the order engine takes: item-level section assignments and section
/// orders. Only the order engine path uses it; the pure rules live here so they can be tested.
nonisolated enum PunktoOrderPlan {
    /// The panel row an item belongs to: its app's bundle ID, or `system:<key>` for one of Apple's
    /// own items. Nil for items the panel doesn't list, such as Punkto's and Thaw's.
    static func rowID(
        of item: MenuBarItem,
        isOwn: (String) -> Bool,
        systemKey: (MenuBarItem) -> String?
    ) -> String? {
        if PunktoInventory.isSystemRow(item, isOwn: isOwn) {
            return PunktoInventory.systemPrefix + (systemKey(item) ?? item.canonicalIdentifier)
        }
        guard PunktoHider.canHide(item) else { return nil }
        return PunktoHider.bundleID(of: item)
    }

    /// The hider's assignment without any item the kit won't assign to the hidden section, so the
    /// ones of Apple's own items that macOS keeps on the bar are never in it, whatever is chosen.
    static func assignment(
        hiding bundleIDs: Set<String>,
        items: [MenuBarItem],
        choiceID: (MenuBarItem) -> String? = PunktoHider.bundleID(of:),
        canAssign: (MenuBarItem, MenuBarSectionName) -> Bool
    ) -> [String: MenuBarSectionName] {
        PunktoHider.assignment(hiding: bundleIDs, items: items.filter { canAssign($0, .hidden) }, bundleID: choiceID)
    }

    /// The hidden apps left to right as the panel last saved them; chosen apps it hasn't placed follow, sorted.
    static func hiddenRows(order: [String], hidden: Set<String>) -> [String] {
        let placed = order.filter(hidden.contains)
        return placed + hidden.subtracting(placed).sorted()
    }

    /// The items of these rows, in row order, each app's items together. Items of unlisted rows are left
    /// out, so the engine only plans moves among the rows the panel orders.
    static func sectionOrder(rows: [String], items: [MenuBarItem], rowID: (MenuBarItem) -> String?) -> [MenuBarItem] {
        var byRow = [String: [MenuBarItem]]()
        for item in items.sorted(by: { ($0.bounds.minX, $0.uniqueIdentifier) < ($1.bounds.minX, $1.uniqueIdentifier) }) {
            guard let row = rowID(item) else { continue }
            byRow[row, default: []].append(item)
        }
        var seen = Set<String>()
        return rows.filter { seen.insert($0).inserted }.flatMap { byRow[$0] ?? [] }
    }
}
