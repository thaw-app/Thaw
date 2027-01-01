//
//  CustomItemsPanelContents.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What the Your Items panel holds: as many of the user's items as they like, in groups. The items in the
/// menu bar aren't part of it, since each of those needs one of the four helper bundles.
nonisolated struct CustomItemsPanelContents: Codable, Equatable {
    struct Group: Codable, Equatable, Identifiable {
        let id: UUID
        /// The heading over the group; empty shows none.
        var name: String
        var items: [CustomMenuBarItem]

        init(id: UUID = UUID(), name: String = "", items: [CustomMenuBarItem] = []) {
            self.id = id
            self.name = name
            self.items = items
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(UUID.self, forKey: .id)
            name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
            items = try container.decodeIfPresent([Lenient<CustomMenuBarItem>].self, forKey: .items)?
                .compactMap(\.value) ?? []
        }
    }

    private(set) var groups = [Group]()

    init(groups: [Group] = []) {
        groups.forEach { append($0) }
    }

    /// A group or item this build can't read is left out rather than losing the panel.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let groups = try container.decodeIfPresent([Lenient<Group>].self, forKey: .groups)?.compactMap(\.value) ?? []
        self.init(groups: groups)
    }

    var items: [CustomMenuBarItem] {
        groups.flatMap(\.items)
    }

    func item(_ id: UUID) -> CustomMenuBarItem? {
        items.first { $0.id == id }
    }

    /// Ids stay unique across the panel, and nothing in it holds a menu bar slot.
    private mutating func append(_ group: Group) {
        guard !groups.contains(where: { $0.id == group.id }) else { return }
        var group = group
        var seen = Set(items.map(\.id))
        group.items = group.items.filter { seen.insert($0.id).inserted }.map(\.withoutSlot)
        groups.append(group)
    }
}

/// One change to the panel. The settings page and the app both apply it, so a page shows it at once.
nonisolated enum CustomItemsPanelEdit: Codable, Equatable {
    case addGroup(CustomItemsPanelContents.Group)
    case renameGroup(UUID, to: String)
    case removeGroup(UUID)
    /// Puts a group before another one, or last.
    case moveGroup(UUID, before: UUID?)
    case addItem(CustomMenuBarItem, to: UUID)
    case updateItem(CustomMenuBarItem)
    case removeItem(UUID)
    /// Puts an item in a group before another of its items, or last.
    case moveItem(UUID, to: UUID, before: UUID?)
}

nonisolated extension CustomItemsPanelContents {
    /// An edit that names a group or item no longer here changes nothing.
    mutating func apply(_ edit: CustomItemsPanelEdit) {
        switch edit {
        case let .addGroup(group): append(group)
        case let .renameGroup(id, name): change(id) { $0.name = name }
        case let .removeGroup(id): groups.removeAll { $0.id == id }
        case let .moveGroup(id, next): moveGroup(id, before: next)
        case let .addItem(item, id): add(item, to: id)
        case let .updateItem(item): replace(item)
        case let .removeItem(id): _ = take(id)
        case let .moveItem(id, group, next): moveItem(id, to: group, before: next)
        }
    }

    private mutating func change(_ group: UUID, _ change: (inout Group) -> Void) {
        guard let index = groups.firstIndex(where: { $0.id == group }) else { return }
        change(&groups[index])
    }

    private mutating func moveGroup(_ id: UUID, before next: UUID?) {
        guard id != next, let index = groups.firstIndex(where: { $0.id == id }),
              next == nil || groups.contains(where: { $0.id == next })
        else { return }
        let group = groups.remove(at: index)
        groups.insert(group, at: groups.firstIndex { $0.id == next } ?? groups.endIndex)
    }

    private mutating func add(_ item: CustomMenuBarItem, to group: UUID) {
        guard self.item(item.id) == nil else { return }
        change(group) { $0.items.append(item.withoutSlot) }
    }

    private mutating func replace(_ item: CustomMenuBarItem) {
        for group in groups.indices {
            guard let index = groups[group].items.firstIndex(where: { $0.id == item.id }) else { continue }
            groups[group].items[index] = item.withoutSlot
        }
    }

    private mutating func take(_ id: UUID) -> CustomMenuBarItem? {
        let item = item(id)
        for group in groups.indices {
            groups[group].items.removeAll { $0.id == id }
        }
        return item
    }

    private mutating func moveItem(_ id: UUID, to group: UUID, before next: UUID?) {
        guard id != next, let target = groups.first(where: { $0.id == group }),
              next == nil || target.items.contains(where: { $0.id == next }),
              let item = take(id)
        else { return }
        change(group) { group in
            group.items.insert(item, at: group.items.firstIndex { $0.id == next } ?? group.items.endIndex)
        }
    }
}

nonisolated extension CustomItemsPanelContents {
    /// The edits that move an item or a group one place, each nil where there is nowhere to go.
    struct Moves: Equatable {
        var up: CustomItemsPanelEdit?
        var down: CustomItemsPanelEdit?
    }

    func moves(ofGroup id: UUID) -> Moves {
        Self.neighbors(of: id, in: groups.map(\.id)) { .moveGroup(id, before: $0) }
    }

    func moves(ofItem id: UUID) -> Moves {
        guard let group = groups.first(where: { $0.items.contains { $0.id == id } }) else { return Moves() }
        return Self.neighbors(of: id, in: group.items.map(\.id)) { .moveItem(id, to: group.id, before: $0) }
    }

    private static func neighbors(of id: UUID, in ids: [UUID], edit: (UUID?) -> CustomItemsPanelEdit) -> Moves {
        guard let index = ids.firstIndex(of: id) else { return Moves() }
        return Moves(
            up: index > 0 ? edit(ids[index - 1]) : nil,
            down: index + 1 < ids.count ? edit(index + 2 < ids.count ? ids[index + 2] : nil) : nil
        )
    }
}
