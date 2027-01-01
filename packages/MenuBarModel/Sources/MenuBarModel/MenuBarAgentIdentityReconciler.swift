//
//  MenuBarAgentIdentityReconciler.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import os

/// Restores stable identities to MenuBarAgent extras that a transition walk
/// saw unnamed.
///
/// Mid-reveal, MenuBarAgent republishes its extras with no identifier yet, so
/// the walk mints positional ids (Item-0, …) that the position store's title
/// matching resolves to stale rows' keys.
///
/// An unnamed extra takes the tag of the previous walk's identified extra at
/// the same slot and keeps its fresh frame, window and on-screen state. The
/// next walk that reads identifiers overwrites any wrong carry-forward.
public enum MenuBarAgentIdentityReconciler {
    /// How far apart two slots may sit and still count as the same seat.
    /// Covers a mid-transition reflow; small against the narrowest real extra.
    static let slotTolerance: CGFloat = 8

    /// The outcome of one reconciliation.
    public struct Result: Equatable, Sendable {
        /// The items to publish: fresh geometry, restored identities.
        public let items: [MenuBarItem]
        /// How many unnamed items adopted a previous identity.
        public let restoredCount: Int
    }

    /// Carries previous identities forward onto unnamed fresh items.
    ///
    /// - Parameters:
    ///   - fresh: The walk just completed.
    ///   - previous: The last walk whose MenuBarAgent extras were identified.
    public static func reconcile(fresh: [MenuBarItem], previous: [MenuBarItem]) -> Result {
        let unnamed = fresh.indices.filter { fresh[$0].tag.isUnnamedMenuBarAgentExtra }
        guard !unnamed.isEmpty else { return Result(items: fresh, restoredCount: 0) }

        let taken = Set(fresh.map(\.tag))
        var matches = [SlotMatch]()
        for source in previous where isIdentifiedExtra(source) && !taken.contains(source.tag) {
            for index in unnamed {
                let distance = abs(source.bounds.midX - fresh[index].bounds.midX)
                if distance <= slotTolerance {
                    matches.append(SlotMatch(index: index, source: source, distance: distance))
                }
            }
        }

        let ordered = matches.sorted { $0.precedes($1, in: fresh) }
        let assignments = assignSlots(ordered)
        var items = fresh
        for (tag, index) in assignments {
            items[index] = MenuBarItem(
                tag: tag,
                windowID: items[index].windowID,
                ownerPID: items[index].ownerPID,
                sourcePID: items[index].sourcePID,
                bounds: items[index].bounds,
                title: items[index].title,
                isOnScreen: items[index].isOnScreen,
                isFoldedBehindNativeOverflow: items[index].isFoldedBehindNativeOverflow
            )
        }
        return Result(items: items, restoredCount: assignments.count)
    }

    /// Start with the closest pairs. Only move a match if that restores
    /// another name without leaving any previously matched item unnamed.
    private static func assignSlots(_ ordered: [SlotMatch]) -> [MenuBarItemTag: Int] {
        var owners = [MenuBarItemTag: Int]()
        var assigned = Set<Int>()
        for match in ordered where owners[match.source.tag] == nil && assigned.insert(match.index).inserted {
            owners[match.source.tag] = match.index
        }
        let remaining = ordered.filter { !assigned.contains($0.index) }
        guard !remaining.isEmpty else { return owners }

        let choices = Dictionary(grouping: ordered, by: \.index)
        func place(_ index: Int, visited: inout Set<MenuBarItemTag>) -> Bool {
            for match in choices[index] ?? [] {
                let tag = match.source.tag
                guard visited.insert(tag).inserted else { continue }
                if let owner = owners[tag], !place(owner, visited: &visited) { continue }
                owners[tag] = index
                return true
            }
            return false
        }

        for match in remaining where assigned.insert(match.index).inserted {
            var visited = Set<MenuBarItemTag>()
            _ = place(match.index, visited: &visited)
        }
        return owners
    }

    private struct SlotMatch {
        let index: Int
        let source: MenuBarItem
        let distance: CGFloat

        /// Prefer the left slot on either side of an equal-distance match.
        func precedes(_ other: Self, in fresh: [MenuBarItem]) -> Bool {
            if distance != other.distance { return distance < other.distance }
            if source.bounds.midX != other.source.bounds.midX {
                return source.bounds.midX < other.source.bounds.midX
            }
            return fresh[index].bounds.midX < fresh[other.index].bounds.midX
        }
    }

    private static func isIdentifiedExtra(_ item: MenuBarItem) -> Bool {
        item.tag.namespace == .menuBarAgent && !item.tag.isUnnamedMenuBarAgentExtra
            && !item.isControlItem && !item.isNativeOverflowControl
    }

    // MARK: Stateful front for walk call sites

    /// The last walk whose MenuBarAgent extras were identified. Walk call
    /// sites with no memory of their previous answer reconcile against this.
    private static let lastIdentified = OSAllocatedUnfairLock<[MenuBarItem]>(
        initialState: []
    )

    private static let diagLog = DiagLog(category: "MenuBarAgentIdentityReconciler")

    /// Reconciles fresh against the last identified walk and remembers it.
    ///
    /// Degraded and empty walks leave the snapshot standing, so a transition
    /// cannot erase the memory the next degraded walk needs.
    public static func reconciling(_ fresh: [MenuBarItem]) -> Result {
        let result = lastIdentified.withLock { previous in
            let result = reconcile(fresh: fresh, previous: previous)
            let identified = fresh.filter(isIdentifiedExtra)
            guard !identified.isEmpty else { return result }

            // A mixed walk can update the slots it actually named. Keep the
            // original positions for restored names so guesses cannot drift.
            if result.restoredCount == 0 {
                previous = identified
            } else {
                let restored = Set(result.items.map(\.tag)).subtracting(fresh.map(\.tag))
                previous = identified + previous.filter { restored.contains($0.tag) }
            }
            return result
        }
        if result.restoredCount > 0 {
            diagLog.warning(
                "\(result.restoredCount) MenuBarAgent extra(s) arrived unnamed; identity restored from the previous walk"
            )
        }
        return result
    }

    /// Forgets the snapshot. Tests only.
    static func resetState() {
        lastIdentified.withLock { $0 = [] }
    }
}
