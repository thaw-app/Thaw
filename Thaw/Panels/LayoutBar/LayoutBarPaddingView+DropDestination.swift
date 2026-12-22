//
//  LayoutBarPaddingView+DropDestination.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarPaddingView {
    /// The drop-time fallback chain for a planned move: the anchor's nearest
    /// orderable neighbours, then the section boundary. Captured here, while
    /// the drop's arrangement is still the truth, because the whole premise of
    /// the chain is that the live scan may no longer be trustworthy by the
    /// time the move runs.
    func anchorFallbackChain(
        for destination: MenuBarItemManager.MoveDestination,
        planningItems: [MenuBarItem],
        experimentalSystemItemHiding: Bool
    ) -> [MenuBarItemManager.MoveDestination] {
        let anchor = destination.targetItem
        // Left-to-right regardless of the enumeration's native direction: the
        // neighbour entries below name a slot by the edge it is read from.
        let ordered = MenuBarItem.sortByLeadingEdge(planningItems)
        guard let anchorIndex = ordered.firstIndex(where: {
            $0.uniqueIdentifier == anchor.uniqueIdentifier
        }) else {
            return []
        }

        var chain: [MenuBarItemManager.MoveDestination] = []

        // The anchor's left neighbour first: the slot the drop asked for is
        // its right edge.
        if let left = ordered[..<anchorIndex].last(where: {
            Self.isUsableAnchor($0, experimentalSystemItemHiding: experimentalSystemItemHiding)
        }) {
            chain.append(.rightOfItem(left))
        }

        // Then the right neighbour, naming the same slot from the other side.
        if anchorIndex + 1 < ordered.count,
           let right = ordered[(anchorIndex + 1)...].first(where: {
               Self.isUsableAnchor($0, experimentalSystemItemHiding: experimentalSystemItemHiding)
           })
        {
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

    /// Fallback move target for the visible Thaw control when the planner
    /// cannot derive a destination from persisted order alone.
    func visibleThawControlNeighborDestination(
        for item: MenuBarItem,
        at index: Int,
        experimentalSystemItemHiding: Bool
    ) -> MenuBarItemManager.MoveDestination? {
        guard item.tag.matchesVisibleControlItem else { return nil }
        return neighborDestination(at: index, experimentalSystemItemHiding: experimentalSystemItemHiding)
    }

    /// The slot beside the nearest movable item, looking right first.
    func neighborDestination(
        at index: Int,
        experimentalSystemItemHiding: Bool
    ) -> MenuBarItemManager.MoveDestination? {
        if let target = nearestItem(
            toRightOf: index,
            requiringMovable: true,
            experimentalSystemItemHiding: experimentalSystemItemHiding
        ) {
            return .leftOfItem(target)
        }
        if let target = nearestItem(
            toLeftOf: index,
            requiringMovable: true,
            experimentalSystemItemHiding: experimentalSystemItemHiding
        ) {
            return .rightOfItem(target)
        }
        return nil
    }

    private func nearestItem(
        toRightOf index: Int,
        requiringMovable: Bool = false,
        experimentalSystemItemHiding: Bool = false
    ) -> MenuBarItem? {
        guard arrangedViews.indices.contains(index + 1) else {
            return nil
        }
        for candidateIndex in (index + 1) ..< arrangedViews.count {
            if case let .item(item) = arrangedViews[candidateIndex].kind {
                if requiringMovable,
                   item.isControlItem ||
                   !item.isPhysicallyOrderable(experimentalSystemItemHiding: experimentalSystemItemHiding)
                {
                    continue
                }
                return item
            }
        }
        return nil
    }

    private func nearestItem(
        toLeftOf index: Int,
        requiringMovable: Bool = false,
        experimentalSystemItemHiding: Bool = false
    ) -> MenuBarItem? {
        guard arrangedViews.indices.contains(index - 1) else {
            return nil
        }
        for candidateIndex in stride(from: index - 1, through: 0, by: -1) {
            if case let .item(item) = arrangedViews[candidateIndex].kind {
                if requiringMovable,
                   item.isControlItem ||
                   !item.isPhysicallyOrderable(experimentalSystemItemHiding: experimentalSystemItemHiding)
                {
                    continue
                }
                return item
            }
        }
        return nil
    }
}
