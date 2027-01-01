//
//  CustomItemList.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The user's own items in their groups, as the panel shows them. Up to four, counting the panel's own icon,
/// are in the menu bar too, each in the slot of a helper bundle.
nonisolated struct CustomItemList: Codable, Equatable {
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
    /// The menu bar icon that opens the panel. The panel doesn't list it.
    private(set) var panelIcon: CustomMenuBarItem?

    init(groups: [Group] = []) {
        groups.forEach { append($0) }
    }

    /// A group or item this build can't read is left out rather than losing the list.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(groups: container.decodeIfPresent([Lenient<Group>].self, forKey: .groups)?.compactMap(\.value) ?? [])
        panelIcon = try container.decodeIfPresent(Lenient<CustomMenuBarItem>.self, forKey: .panelIcon)?.value
    }

    var items: [CustomMenuBarItem] {
        groups.flatMap(\.items)
    }

    /// The items with a slot, in the order of their slots.
    var menuBarItems: [CustomMenuBarItem] {
        (items + [panelIcon].compactMap(\.self))
            .filter { $0.slotIdentity != nil }
            .sorted { ($0.slot ?? 0) < ($1.slot ?? 0) }
    }

    var freeSlot: Int? {
        let taken = Set(menuBarItems.compactMap(\.slot))
        return CustomItemSlot.numbers.first { !taken.contains($0) }
    }

    func item(_ id: UUID) -> CustomMenuBarItem? {
        items.first { $0.id == id }
    }

    /// Ids stay unique across the list, and so do slots.
    private mutating func append(_ group: Group) {
        guard !groups.contains(where: { $0.id == group.id }) else { return }
        var seen = Set(items.map(\.id))
        var slots = Set(menuBarItems.compactMap(\.slot))
        var group = group
        group.items = group.items.filter { seen.insert($0.id).inserted }.map { item in
            guard let slot = item.slotIdentity, slots.insert(slot.number).inserted else { return item.withSlot(nil) }
            return item
        }
        groups.append(group)
    }

    /// Takes the menu bar's list as it was saved, which builds without the panel read and write too: its items
    /// win over the copies here, one it lacks has left the menu bar, and one that is new goes to a group without a name.
    func merging(menuBar saved: [CustomMenuBarItem]) -> CustomItemList {
        var list = self
        let icon = list.panelIcon
        list.panelIcon = nil
        for group in list.groups.indices {
            list.groups[group].items = list.groups[group].items.map { $0.withSlot(nil) }
        }
        var new = [CustomMenuBarItem]()
        for item in saved {
            if item.id == icon?.id || item.isPanelIcon {
                // A build without the panel drops the action that opens it.
                list.panelIcon = item.isPanelIcon ? item : icon?.withSlot(item.slot)
            } else if list.item(item.id) != nil {
                list.replace(item)
            } else {
                new.append(item)
            }
        }
        guard !new.isEmpty else { return list }
        if let index = list.groups.firstIndex(where: \.name.isEmpty) {
            list.groups[index].items += new
        } else {
            list.groups.insert(Group(items: new), at: 0)
        }
        return list
    }

    private mutating func replace(_ item: CustomMenuBarItem) {
        for group in groups.indices {
            guard let index = groups[group].items.firstIndex(where: { $0.id == item.id }) else { continue }
            groups[group].items[index] = item
        }
    }
}

/// One change to the list. The settings page and the app both apply it, so a page shows it at once.
nonisolated enum CustomItemListEdit: Codable, Equatable {
    case addGroup(CustomItemList.Group)
    case renameGroup(UUID, to: String)
    /// Removes the group and keeps its items.
    case ungroup(UUID)
    /// Puts a group before another one, or last.
    case moveGroup(UUID, before: UUID?)
    /// Adds an item to the last group, or to a new one with this id when there is none.
    case addItem(CustomMenuBarItem, newGroup: UUID)
    /// Changes an item. Its slot stays as it is.
    case updateItem(CustomMenuBarItem)
    case removeItem(UUID)
    /// Puts an item in a group before another of its items, or last.
    case moveItem(UUID, to: UUID, before: UUID?)
    /// Puts an item in the menu bar, when a slot is free, or takes it out.
    case setInMenuBar(UUID, Bool)
    /// Shows this icon for the panel in the menu bar, when a slot is free, or none.
    case setPanelIcon(CustomMenuBarItem?)
}

nonisolated extension CustomItemList {
    /// An edit that names a group or item no longer here changes nothing.
    mutating func apply(_ edit: CustomItemListEdit) {
        switch edit {
        case let .addGroup(group): append(group)
        case let .renameGroup(id, name): change(id) { $0.name = name }
        case let .ungroup(id): ungroup(id)
        case let .moveGroup(id, next): moveGroup(id, before: next)
        case let .addItem(item, group): add(item, newGroup: group)
        case let .updateItem(item): replace(item.withSlot(self.item(item.id)?.slot))
        case let .removeItem(id): _ = take(id)
        case let .moveItem(id, group, next): moveItem(id, to: group, before: next)
        case let .setInMenuBar(id, isShown): setInMenuBar(id, isShown)
        case let .setPanelIcon(icon): setPanelIcon(icon)
        }
    }

    private mutating func change(_ group: UUID, _ change: (inout Group) -> Void) {
        guard let index = groups.firstIndex(where: { $0.id == group }) else { return }
        change(&groups[index])
    }

    /// The items go to the group above, or the one below for the first. The only group just loses its name.
    private mutating func ungroup(_ id: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        guard groups.count > 1 else {
            groups[index].name = ""
            return
        }
        let items = groups.remove(at: index).items
        if index > 0 {
            groups[index - 1].items += items
        } else {
            groups[0].items = items + groups[0].items
        }
    }

    private mutating func moveGroup(_ id: UUID, before next: UUID?) {
        guard id != next, let index = groups.firstIndex(where: { $0.id == id }),
              next == nil || groups.contains(where: { $0.id == next })
        else { return }
        let group = groups.remove(at: index)
        groups.insert(group, at: groups.firstIndex { $0.id == next } ?? groups.endIndex)
    }

    private mutating func add(_ item: CustomMenuBarItem, newGroup: UUID) {
        guard self.item(item.id) == nil else { return }
        if groups.isEmpty {
            groups.append(Group(id: newGroup))
        }
        groups[groups.endIndex - 1].items.append(item.withSlot(nil))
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

    private mutating func setInMenuBar(_ id: UUID, _ isShown: Bool) {
        guard let item = item(id), (item.slot != nil) != isShown else { return }
        replace(item.withSlot(isShown ? freeSlot : nil))
    }

    private mutating func setPanelIcon(_ icon: CustomMenuBarItem?) {
        guard let icon else {
            panelIcon = nil
            return
        }
        guard panelIcon == nil, let freeSlot else { return }
        panelIcon = icon.withSlot(freeSlot)
    }
}

nonisolated extension CustomItemList {
    /// The edits that move an item or a group one place, each nil where there is nowhere to go.
    struct Moves: Equatable {
        var up: CustomItemListEdit?
        var down: CustomItemListEdit?
    }

    func moves(ofGroup id: UUID) -> Moves {
        Self.neighbors(of: id, in: groups.map(\.id)) { .moveGroup(id, before: $0) }
    }

    func moves(ofItem id: UUID) -> Moves {
        guard let group = group(of: id) else { return Moves() }
        return Self.neighbors(of: id, in: group.items.map(\.id)) { .moveItem(id, to: group.id, before: $0) }
    }

    /// What dropping an item on another one does: it takes that one's place, and the rest make room.
    func drop(_ id: UUID, on target: UUID) -> CustomItemListEdit? {
        guard id != target, item(id) != nil, let group = group(of: target),
              let to = group.items.firstIndex(where: { $0.id == target })
        else { return nil }
        let from = group.items.firstIndex { $0.id == id } ?? group.items.endIndex
        guard from < to else { return .moveItem(id, to: group.id, before: target) }
        return .moveItem(id, to: group.id, before: group.items.dropFirst(to + 1).first?.id)
    }

    private func group(of item: UUID) -> Group? {
        groups.first { $0.items.contains { $0.id == item } }
    }

    private static func neighbors(of id: UUID, in ids: [UUID], edit: (UUID?) -> CustomItemListEdit) -> Moves {
        guard let index = ids.firstIndex(of: id) else { return Moves() }
        return Moves(
            up: index > 0 ? edit(ids[index - 1]) : nil,
            down: index + 1 < ids.count ? edit(index + 2 < ids.count ? ids[index + 2] : nil) : nil
        )
    }
}
