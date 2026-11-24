//
//  LayoutSelection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// A selection of menu bar items and its rules, on identifiers only, with each group as one unit.
/// Thaw's Layout pane and Punkto's Visible and Hidden lists both select this way.
public nonisolated struct LayoutSelection: Equatable, Sendable {
    /// One thing a click selects: a single item, or every member of a group.
    public struct Unit: Equatable, Sendable {
        public let memberIDs: [String]
        /// False for Thaw's own control items and items that cannot move anywhere.
        public let isSelectable: Bool

        public init(memberIDs: [String], isSelectable: Bool) {
            self.memberIDs = memberIDs
            self.isSelectable = isSelectable
        }
    }

    /// How a click changes the selection.
    public enum Click: Equatable, Sendable {
        /// Selects just the clicked unit.
        case replace
        /// Adds the clicked unit, or removes it when it is already selected.
        case toggle
        /// Adds every selectable unit from the anchor to the clicked unit, in one section.
        case extend

        /// Command toggles and wins over Shift, which extends; a plain click replaces.
        public init(command: Bool, shift: Bool) {
            if command {
                self = .toggle
            } else if shift {
                self = .extend
            } else {
                self = .replace
            }
        }
    }

    /// The item a Shift click starts its range from.
    public struct Anchor: Equatable, Sendable {
        public let section: MenuBarSectionName
        public let itemID: String

        public init(section: MenuBarSectionName, itemID: String) {
            self.section = section
            self.itemID = itemID
        }
    }

    /// The sections left to right as they sit in the menu bar, which is the order a batch keeps.
    public static let barOrder: [MenuBarSectionName] = [.alwaysHidden, .hidden, .visible]

    public private(set) var itemIDs = [MenuBarSectionName: Set<String>]()
    /// The item the last plain or Command click landed on.
    public private(set) var anchor: Anchor?

    public init() {}

    public var count: Int {
        itemIDs.values.reduce(0) { $0 + $1.count }
    }

    public var isEmpty: Bool {
        itemIDs.values.allSatisfy(\.isEmpty)
    }

    public func contains(_ itemID: String) -> Bool {
        itemIDs.values.contains { $0.contains(itemID) }
    }

    /// The sections that hold at least one selected item.
    public var sections: Set<MenuBarSectionName> {
        Set(itemIDs.filter { !$0.value.isEmpty }.keys)
    }

    public mutating func clear() {
        itemIDs = [:]
        anchor = nil
    }

    /// Selects every selectable item in layout, keeping the anchor.
    public mutating func selectAll(in layout: [MenuBarSectionName: [Unit]]) {
        itemIDs = layout.compactMapValues { units in
            let ids = Set(units.filter(\.isSelectable).flatMap(\.memberIDs))
            return ids.isEmpty ? nil : ids
        }
    }

    /// Selects the selectable units in layout that hold any of itemIDs, keeping the anchor.
    /// A group comes whole, as a click on one member brings the rest.
    public mutating func selectAll(among itemIDs: Set<String>, in layout: [MenuBarSectionName: [Unit]]) {
        self.itemIDs = layout.compactMapValues { units in
            let ids = Set(units.filter { $0.isSelectable && $0.memberIDs.contains(where: itemIDs.contains) }.flatMap(\.memberIDs))
            return ids.isEmpty ? nil : ids
        }
    }

    /// Selects exactly the selectable units that hold any of itemIDs, such as a group's members,
    /// anchored on the leftmost one.
    public mutating func select(_ itemIDs: Set<String>, in layout: [MenuBarSectionName: [Unit]]) {
        self.itemIDs = layout.compactMapValues { units in
            let ids = Set(units.filter { $0.isSelectable && !itemIDs.isDisjoint(with: $0.memberIDs) }.flatMap(\.memberIDs))
            return ids.isEmpty ? nil : ids
        }
        anchor = nil
        for section in Self.barOrder {
            let selected = self.itemIDs[section] ?? []
            if let first = (layout[section] ?? []).flatMap(\.memberIDs).first(where: selected.contains) {
                anchor = Anchor(section: section, itemID: first)
                return
            }
        }
    }

    /// Applies a click on itemID in section, whose units are listed left to right.
    public mutating func click(_ itemID: String, in section: MenuBarSectionName, units: [Unit], kind: Click) {
        guard let index = units.firstIndex(where: { $0.memberIDs.contains(itemID) }), units[index].isSelectable else {
            if kind == .replace {
                clear()
            }
            return
        }
        let members = Set(units[index].memberIDs)
        switch kind {
        case .replace:
            itemIDs = [section: members]
            anchor = Anchor(section: section, itemID: itemID)
        case .toggle:
            if members.isSubset(of: itemIDs[section] ?? []) {
                itemIDs[section]?.subtract(members)
            } else {
                itemIDs[section, default: []].formUnion(members)
            }
            anchor = Anchor(section: section, itemID: itemID)
        case .extend:
            guard let anchor, anchor.section == section, let start = units.firstIndex(where: { $0.memberIDs.contains(anchor.itemID) })
            else {
                click(itemID, in: section, units: units, kind: .replace)
                return
            }
            for unit in units[min(start, index) ... max(start, index)] where unit.isSelectable {
                itemIDs[section, default: []].formUnion(unit.memberIDs)
            }
        }
        if itemIDs[section]?.isEmpty == true {
            itemIDs[section] = nil
        }
    }

    /// Deselects the items a section no longer shows as selectable, after its items were read again.
    public mutating func retain(_ units: [Unit], in section: MenuBarSectionName) {
        let present = Set(units.filter(\.isSelectable).flatMap(\.memberIDs))
        if let selected = itemIDs[section] {
            let kept = selected.intersection(present)
            itemIDs[section] = kept.isEmpty ? nil : kept
        }
        if let anchor, anchor.section == section, !present.contains(anchor.itemID) {
            self.anchor = nil
        }
    }

    /// The selected items left to right as they sit in the menu bar, given each section's units.
    public func orderedItemIDs(in layout: [MenuBarSectionName: [Unit]]) -> [String] {
        Self.barOrder.flatMap { section in
            let selected = itemIDs[section] ?? []
            return (layout[section] ?? []).flatMap(\.memberIDs).filter { selected.contains($0) }
        }
    }

    /// The enabled sections the selection is not wholly in already and would be accepted by.
    public func moveTargets(
        enabledSections: [MenuBarSectionName],
        accepts: (MenuBarSectionName) -> Bool
    ) -> [MenuBarSectionName] {
        guard !isEmpty else { return [] }
        return enabledSections.filter { sections != [$0] && accepts($0) }
    }
}
