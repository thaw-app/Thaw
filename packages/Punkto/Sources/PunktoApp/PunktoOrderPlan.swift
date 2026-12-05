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
    static func rowID(of item: MenuBarItem, isOwn: (String) -> Bool) -> String? {
        if PunktoInventory.isSystemRow(item, isOwn: isOwn) {
            return PunktoInventory.systemRow(of: item)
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

    /// `order` with the ids of `live` it leaves out put back where they stood on the bar, left to
    /// right, among the ones that didn't move. One at either end of the bar stays at that end.
    /// `moved` names the ids that were dragged; the order alone can't tell which of two neighbours moved.
    static func keepingPlaces(in order: [String], live: [String], moved: Set<String> = []) -> [String] {
        let named = Set(order)
        let before = live.filter(named.contains)
        let stayed = moved.isEmpty ? unmoved(before, order.filter(Set(before).contains)) : Set(before).subtracting(moved)
        var result = order
        for (index, id) in live.enumerated() where !named.contains(id) {
            let left = live[..<index], right = live[(index + 1)...]
            let at: Int? = if !right.contains(where: named.contains) {
                result.endIndex
            } else if !left.contains(where: named.contains) {
                left.last.flatMap(result.firstIndex).map { $0 + 1 }
            } else if let neighbour = left.last(where: { !named.contains($0) || stayed.contains($0) }) {
                result.firstIndex(of: neighbour).map { $0 + 1 }
            } else {
                right.first(where: stayed.contains).flatMap(result.firstIndex)
            }
            result.insert(id, at: at ?? 0)
        }
        return result
    }

    /// The ids that keep their order from `before` to `after`: a longest common subsequence.
    private static func unmoved(_ before: [String], _ after: [String]) -> Set<String> {
        var lengths = Array(repeating: Array(repeating: 0, count: after.count + 1), count: before.count + 1)
        for row in before.indices.reversed() {
            for column in after.indices.reversed() {
                lengths[row][column] = before[row] == after[column]
                    ? lengths[row + 1][column + 1] + 1
                    : max(lengths[row + 1][column], lengths[row][column + 1])
            }
        }
        var unmoved = Set<String>(), row = 0, column = 0
        while row < before.count, column < after.count {
            if before[row] == after[column] {
                unmoved.insert(before[row])
                row += 1
                column += 1
            } else if lengths[row + 1][column] >= lengths[row][column + 1] {
                row += 1
            } else {
                column += 1
            }
        }
        return unmoved
    }
}
