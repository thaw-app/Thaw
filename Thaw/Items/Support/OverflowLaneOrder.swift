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
