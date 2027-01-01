//
//  ItemsPanelRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// A row of the Your Items panel: an item, or one of the actions of an item that shows a menu.
nonisolated struct ItemsPanelRow: Equatable, Identifiable {
    enum Press: Equatable {
        case run(CustomItemAction)
        /// Shows or hides the item's actions under it.
        case expand
    }

    let id: UUID
    let title: String
    /// The item whose icon and badge the row shows; nil for an action under its item.
    var item: CustomMenuBarItem?
    let press: Press
}

nonisolated struct ItemsPanelSection: Equatable, Identifiable {
    let id: UUID
    let title: String
    let rows: [ItemsPanelRow]
}

nonisolated enum ItemsPanelRows {
    /// The menu bar's items have no group of their own, so theirs has a fixed id.
    private static let menuBarGroup = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    /// The menu bar's items, then the panel's groups. Items with nothing to run, and groups left empty, are left out.
    static func sections(menuBar: [CustomMenuBarItem], groups: [CustomItemsPanelContents.Group], expanded: Set<UUID>) -> [ItemsPanelSection] {
        ([CustomItemsPanelContents.Group(id: menuBarGroup, items: menuBar)] + groups).compactMap { group in
            let rows = group.items.flatMap { rows(for: $0, isExpanded: expanded.contains($0.id)) }
            return rows.isEmpty ? nil : ItemsPanelSection(id: group.id, title: group.name, rows: rows)
        }
    }

    private static func rows(for item: CustomMenuBarItem, isExpanded: Bool) -> [ItemsPanelRow] {
        // The action that opens this panel has nothing to do in it.
        let actions = item.runnableActions.filter { $0.kind != .panel }
        guard let first = actions.first else { return [] }
        let title = item.name.isEmpty ? first.menuTitle : item.name
        guard item.click == .showMenu else {
            return [ItemsPanelRow(id: item.id, title: title, item: item, press: .run(first))]
        }
        let nested = actions.map { ItemsPanelRow(id: $0.id, title: $0.menuTitle, press: .run($0)) }
        return [ItemsPanelRow(id: item.id, title: title, item: item, press: .expand)] + (isExpanded ? nested : [])
    }

    /// The row the arrow keys go to from focus, going around at the ends.
    static func next(from focus: UUID?, down: Bool, in rows: [ItemsPanelRow]) -> UUID? {
        guard !rows.isEmpty else { return nil }
        guard let index = rows.firstIndex(where: { $0.id == focus }) else {
            return down ? rows.first?.id : rows.last?.id
        }
        return rows[(index + (down ? 1 : rows.count - 1)) % rows.count].id
    }
}
