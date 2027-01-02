//
//  OverflowLaneOrder.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import PlatformRuntimeKit

/// A concealed item stays authored Visible, though the cache files it under Hidden.
/// Reordering concealed items in the overflow area changes their order among their own Visible slots.
nonisolated enum OverflowLaneOrder {
    private static func key(_ identifier: String) -> String {
        MenuBarItemTag.canonicalPersistentIdentifier(identifier)
    }

    /// Concealed identifiers the reference never saw stay where recorded put them.
    static func slotted(recorded: [String], reference: [String], concealed: Set<String>) -> [String] {
        guard !concealed.isEmpty, !reference.isEmpty else { return recorded }
        let held = reference.filter { concealed.contains(key($0)) }
        guard !held.isEmpty else { return recorded }
        let heldKeys = Set(held.map(key))
        let kept = recorded.filter { !heldKeys.contains(key($0)) }
        return IdentifierOrder.reinserting(held, into: kept, reference: reference)
    }

    /// A concealed item the lane lists was placed by the user and stays there.
    static func visibleOrder(committed: [String], lane: [String], authored: [String], concealed: Set<String>) -> [String] {
        let laneKeys = Set(lane.map(key))
        let unlisted = authored.filter { concealed.contains(key($0)) && !laneKeys.contains(key($0)) }
        guard !unlisted.isEmpty else { return committed }
        let unlistedKeys = Set(unlisted.map(key))
        let kept = committed.filter { !unlistedKeys.contains(key($0)) }
        return IdentifierOrder.reinserting(unlisted, into: kept, reference: authored)
    }

    /// Entries in another section (`elsewhere`) and transient indicators were left out on purpose.
    static func keepingDropped(
        previous: [String],
        committed: [String],
        elsewhere: Set<String>,
        isTransient: (String) -> Bool
    ) -> [String] {
        let kept = Set(committed.map(key))
        let dropped = previous.filter { !kept.contains(key($0)) && !elsewhere.contains(key($0)) && !isTransient($0) }
        guard !dropped.isEmpty else { return committed }
        return IdentifierOrder.reinserting(dropped, into: committed, reference: previous)
    }

    /// Entries of an app that is not running keep their places. Only entries the commit kept are placed.
    static func keepingPlaces(ofUnlistedIn previous: [String], committed: [String], listed: [String]) -> [String] {
        let known = Set(committed.map(key)).subtracting(listed.map(key))
        let unlisted = previous.filter { known.contains(key($0)) }
        guard !unlisted.isEmpty else { return committed }
        let placed = Set(unlisted.map(key))
        return IdentifierOrder.reinserting(unlisted, into: committed.filter { !placed.contains(key($0)) }, reference: previous)
    }

    /// The entry goes back after the neighbor it had before, among the entries that are there now.
    static func restoring(_ identifier: String, from previous: [String], into current: [String]) -> [String] {
        let canonical = key(identifier)
        let entries = previous.filter { key($0) == canonical }
        return IdentifierOrder.reinserting(entries, into: current.filter { !entries.contains($0) }, reference: previous)
    }

    /// Every other entry keeps its index.
    static func refilling(_ authored: [String], inOrderOf members: [String]) -> [String] {
        var rank = [String: Int]()
        for (index, identifier) in members.enumerated() where rank[key(identifier)] == nil {
            rank[key(identifier)] = index
        }
        let slots = authored.indices.filter { rank[key(authored[$0])] != nil }
        let refill = slots.map { authored[$0] }.sorted { (rank[key($0)] ?? 0) < (rank[key($1)] ?? 0) }
        var result = authored
        for (slot, identifier) in zip(slots, refill) {
            result[slot] = identifier
        }
        return result
    }

    /// Every other item keeps its slot.
    static func displayed<Item>(
        _ items: [Item],
        identifier: (Item) -> String,
        authored: [String],
        concealed: Set<String>
    ) -> [Item] {
        guard !concealed.isEmpty else { return items }
        var rank = [String: Int]()
        for (index, entry) in authored.enumerated() where rank[key(entry)] == nil {
            rank[key(entry)] = index
        }
        let slots = items.indices.filter {
            let itemKey = key(identifier(items[$0]))
            return concealed.contains(itemKey) && rank[itemKey] != nil
        }
        guard slots.count > 1 else { return items }
        let refill = slots.map { items[$0] }.enumerated().sorted {
            (rank[key(identifier($0.element))] ?? 0, $0.offset) < (rank[key(identifier($1.element))] ?? 0, $1.offset)
        }.map(\.element)
        var result = items
        for (slot, item) in zip(slots, refill) {
            result[slot] = item
        }
        return result
    }
}

/// The controller's record can move a concealed group, so everything that needs its slot reads it here.
/// Process-wide: Layout's commits reach it with no manager in hand.
@MainActor
enum OverflowSlotReference {
    private(set) static var order = [String]()
    private static var pendingEdit: [String]?

    static func notePlanned(_ order: [String]) {
        self.order = order
    }

    /// The next pass keeps this order rather than the slots from before the edit.
    static func noteEdited(_ order: [String]) {
        self.order = order
        pendingEdit = order
    }

    /// Answers once.
    static func takeEdit() -> [String]? {
        defer { pendingEdit = nil }
        return pendingEdit
    }

    /// `live` is the controller's overflow set, nil without a controller.
    static func slotted(_ recorded: [String], live: Set<String>?) -> [String] {
        OverflowLaneOrder.slotted(recorded: recorded, reference: order, concealed: live ?? [])
    }

    static func slotting(_ source: AuthoredLayoutSource, live: Set<String>?) -> AuthoredLayoutSource {
        guard let visible = source.sectionItemOrder[.visible] else { return source }
        var result = source
        result.sectionItemOrder[.visible] = slotted(visible, live: live)
        return result
    }

    static func reset() {
        order = []
        pendingEdit = nil
    }
}
