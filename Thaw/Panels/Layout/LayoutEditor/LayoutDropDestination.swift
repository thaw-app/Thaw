//
//  LayoutDropDestination.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Where on the menu bar a Layout drop sends an item, as a neighbour to sit beside.
@MainActor
enum LayoutDropDestination {
    /// The drop-time fallback chain for a planned move: the anchor's nearest
    /// orderable neighbours, then the section boundary. Captured here, while
    /// the drop's arrangement is still the truth, because the whole premise of
    /// the chain is that the live scan may no longer be trustworthy by the
    /// time the move runs.
    static func fallbacks(
        for destination: MoveDestination,
        planningItems: [MenuBarItem],
        experimentalSystemItemHiding: Bool
    ) -> [MoveDestination] {
        let anchor = destination.targetItem
        // Left-to-right regardless of the enumeration's native direction: the
        // neighbour entries below name a slot by the edge it is read from.
        let ordered = MenuBarItem.sortByLeadingEdge(planningItems)
        guard let anchorIndex = ordered.firstIndex(where: {
            $0.uniqueIdentifier == anchor.uniqueIdentifier
        }) else {
            return []
        }

        var chain: [MoveDestination] = []

        // The anchor's left neighbour first: the slot the drop asked for is
        // its right edge.
        if let left = ordered[..<anchorIndex].last(where: {
            isUsableAnchor($0, experimentalSystemItemHiding: experimentalSystemItemHiding)
        }) {
            chain.append(.rightOfItem(left))
        }

        // Then the right neighbour, naming the same slot from the other side.
        if let right = ordered[(anchorIndex + 1)...].first(where: {
            isUsableAnchor($0, experimentalSystemItemHiding: experimentalSystemItemHiding)
        }) {
            chain.append(.leftOfItem(right))
        }

        // Last, the leading edge of the section, next to the chevron the
        // layout bar draws. The hidden dividers have no views here.
        if let boundary = ordered.first(where: { $0.tag.matchesVisibleControlItem }) {
            chain.append(.rightOfItem(boundary))
        }

        return chain
    }

    private static func isUsableAnchor(
        _ item: MenuBarItem,
        experimentalSystemItemHiding: Bool
    ) -> Bool {
        !item.isSystemClone &&
            item.bounds.width > 0 &&
            item.isPhysicallyOrderable(experimentalSystemItemHiding: experimentalSystemItemHiding)
    }

    /// The slot beside the movable item nearest to index, looking right first.
    static func besideNeighbor(
        ofItemAt index: Int,
        in items: [MenuBarItem],
        experimentalSystemItemHiding: Bool
    ) -> MoveDestination? {
        let isMovable = { (item: MenuBarItem) in
            !item.isControlItem && item.isPhysicallyOrderable(experimentalSystemItemHiding: experimentalSystemItemHiding)
        }
        if let right = items.dropFirst(index + 1).first(where: isMovable) {
            return .leftOfItem(right)
        }
        return items.prefix(index).last(where: isMovable).map { .rightOfItem($0) }
    }
}
