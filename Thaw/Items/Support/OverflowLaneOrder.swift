//
//  OverflowLaneOrder.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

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
        return AuthoredLayout.reinsertingConcealed(held, into: kept, reference: reference)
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
