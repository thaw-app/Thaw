//
//  LayoutEdit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// One change the user asked for in Layout, without the view it was made in.
/// The app's own editors name live items; an edit that leaves its process names them by identifier.
nonisolated enum LayoutEdit<Item: Sendable>: Sendable {
    /// Puts a section in a new order, from the keyboard.
    case reorder(Reorder)
    /// Moves one item to another section, from the keyboard.
    case move(Move)
    case itemDrop(ItemDrop)
    /// A group's handle dropped within its own section.
    case groupReorder(GroupReorder)
    /// A group's handle dropped on another section.
    case groupMove(GroupMove)
    /// A folder's icon, items or handle dropped on Visible or Hidden.
    case folderMove(FolderMove)
    /// Where the folders in Hidden are, once something else was dropped among them.
    case folderPlaces(inHiddenOrder: [String])
    case newItemsBadge(NewItemsBadge)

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

    struct ItemDrop: Sendable {
        var item: Item
        /// The section's items as the bar shows them with the item dropped.
        var order: [Item]
        /// The item's index in order, nil when the bar no longer shows it.
        var place: Int?
        /// The section's order when the drag began, nil when it was not recorded.
        var previousOrder: [Item]?
        var source: MenuBarSectionName
        var section: MenuBarSectionName
    }

    struct GroupReorder: Sendable {
        var members: [String]
        /// The section's items before the drop.
        var order: [Item]
        /// Where in order the group was dropped.
        var destination: Int
        /// The section's order when the drag began, nil when it was not recorded.
        var previousOrder: [Item]?
        var section: MenuBarSectionName
    }

    struct GroupMove: Sendable {
        var members: [String]
        var source: MenuBarSectionName
        var target: MenuBarSectionName
    }

    struct FolderMove: Sendable {
        var folder: UUID
        /// Hidden's items as the bar shows them, when the folder's icon was dropped at a place in it.
        var hiddenOrder: [Item]?
        var target: MenuBarSectionName
    }

    struct NewItemsBadge: Sendable {
        /// Nil when the bar does not show the badge.
        var neighbors: BadgeNeighbors?
        var section: MenuBarSectionName
    }

    struct BadgeNeighbors: Sendable {
        var left: Item?
        var right: Item?
    }
}

nonisolated extension LayoutEdit {
    /// The section whose bar the edit was made on.
    var section: MenuBarSectionName {
        switch self {
        case let .reorder(edit): edit.section
        case let .move(edit): edit.source
        case let .itemDrop(edit): edit.section
        case let .groupReorder(edit): edit.section
        case let .groupMove(edit): edit.target
        case let .folderMove(edit): edit.target
        case .folderPlaces: .hidden
        case let .newItemsBadge(edit): edit.section
        }
    }

    /// The same edit on what find returns for each item, or nil when an item it needs is gone.
    /// An order that is only there to be undone to does without the items that are gone.
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>? {
        switch self {
        case let .reorder(edit): edit.resolved(find).map { .reorder($0) }
        case let .move(edit): find(edit.item).map { .move(.init(item: $0, source: edit.source, target: edit.target)) }
        case let .itemDrop(edit): edit.resolved(find).map { .itemDrop($0) }
        case let .groupReorder(edit): edit.resolved(find).map { .groupReorder($0) }
        case let .groupMove(edit): .groupMove(.init(members: edit.members, source: edit.source, target: edit.target))
        case let .folderMove(edit): edit.resolved(find).map { .folderMove($0) }
        case let .folderPlaces(order): .folderPlaces(inHiddenOrder: order)
        case let .newItemsBadge(edit): edit.resolved(find).map { .newItemsBadge($0) }
        }
    }

    fileprivate static func all<Other>(_ items: [Item], _ find: (Item) -> Other?) -> [Other]? {
        let found = items.compactMap(find)
        return found.count == items.count ? found : nil
    }
}

private nonisolated extension LayoutEdit.Reorder {
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>.Reorder? {
        guard let item = find(item), let order = LayoutEdit<Item>.all(order, find) else { return nil }
        return .init(item: item, order: order, previousOrder: previousOrder.compactMap(find), section: section)
    }
}

private nonisolated extension LayoutEdit.ItemDrop {
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>.ItemDrop? {
        guard let item = find(item), let order = LayoutEdit<Item>.all(order, find) else { return nil }
        return .init(item: item, order: order, place: place, previousOrder: previousOrder?.compactMap(find), source: source, section: section)
    }
}

private nonisolated extension LayoutEdit.GroupReorder {
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>.GroupReorder? {
        guard let order = LayoutEdit<Item>.all(order, find) else { return nil }
        return .init(members: members, order: order, destination: destination, previousOrder: previousOrder?.compactMap(find), section: section)
    }
}

private nonisolated extension LayoutEdit.FolderMove {
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>.FolderMove? {
        guard let hiddenOrder else { return .init(folder: folder, hiddenOrder: nil, target: target) }
        guard let order = LayoutEdit<Item>.all(hiddenOrder, find) else { return nil }
        return .init(folder: folder, hiddenOrder: order, target: target)
    }
}

private nonisolated extension LayoutEdit.NewItemsBadge {
    func resolved<Other: Sendable>(_ find: (Item) -> Other?) -> LayoutEdit<Other>.NewItemsBadge? {
        guard let neighbors else { return .init(neighbors: nil, section: section) }
        let left = neighbors.left.flatMap(find)
        let right = neighbors.right.flatMap(find)
        guard (left == nil) == (neighbors.left == nil), (right == nil) == (neighbors.right == nil) else { return nil }
        return .init(neighbors: .init(left: left, right: right), section: section)
    }
}

nonisolated extension LayoutEdit: Codable where Item: Codable {}
nonisolated extension LayoutEdit.Reorder: Codable where Item: Codable {}
nonisolated extension LayoutEdit.Move: Codable where Item: Codable {}
nonisolated extension LayoutEdit.ItemDrop: Codable where Item: Codable {}
nonisolated extension LayoutEdit.GroupReorder: Codable where Item: Codable {}
nonisolated extension LayoutEdit.GroupMove: Codable where Item: Codable {}
nonisolated extension LayoutEdit.FolderMove: Codable where Item: Codable {}
nonisolated extension LayoutEdit.NewItemsBadge: Codable where Item: Codable {}
nonisolated extension LayoutEdit.BadgeNeighbors: Codable where Item: Codable {}

nonisolated extension LayoutEdit: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.Reorder: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.Move: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.ItemDrop: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.GroupReorder: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.GroupMove: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.FolderMove: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.NewItemsBadge: Equatable where Item: Equatable {}
nonisolated extension LayoutEdit.BadgeNeighbors: Equatable where Item: Equatable {}
