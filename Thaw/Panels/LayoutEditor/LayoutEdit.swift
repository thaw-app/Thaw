//
//  LayoutEdit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// One change the user asked for in Layout, without the view it was made in.
/// The app's own editors name live items; an edit that leaves its process names them by identifier.
nonisolated enum LayoutEdit<Item: Sendable>: Sendable {
    /// Puts a section in a new order, from the keyboard.
    case reorder(Reorder)
    /// Moves one item to another section, from the keyboard.
    case move(Move)

    struct Reorder: Sendable {
        /// The item that was moved, which names the undo step.
        var item: Item
        var order: [Item]
        var previousOrder: [Item]
        var section: MenuBarSectionName
    }

    struct Move: Sendable {
        var item: Item
        var source: MenuBarSectionName
        var target: MenuBarSectionName
    }
}

nonisolated extension LayoutEdit {
    /// The same edit on what find returns for each item, or nil when an item it needs is gone.
    /// An order that is only there to be undone to does without the items that are gone.
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>? {
        switch self {
        case let .reorder(edit):
            guard let item = find(edit.item), let order = Self.all(edit.order, find) else { return nil }
            return .reorder(.init(item: item, order: order, previousOrder: edit.previousOrder.compactMap(find), section: edit.section))
        case let .move(edit):
            guard let item = find(edit.item) else { return nil }
            return .move(.init(item: item, source: edit.source, target: edit.target))
        }
    }

    private static func all<Other>(_ items: [Item], _ find: (Item) -> Other?) -> [Other]? {
        let found = items.compactMap(find)
        return found.count == items.count ? found : nil
    }
}

nonisolated extension LayoutEdit: Codable where Item: Codable {}
nonisolated extension LayoutEdit.Reorder: Codable where Item: Codable {}
nonisolated extension LayoutEdit.Move: Codable where Item: Codable {}

nonisolated extension LayoutEdit: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.Reorder: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.Move: Equatable where Item: Equatable {}
