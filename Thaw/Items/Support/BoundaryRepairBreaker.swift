//
//  BoundaryRepairBreaker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Which items the boundary repair has given up on, and how close each of the others is.
///
/// A repair that keeps failing on one item rewrites its neighbours' order every pass, so after
/// a few failures in a row the item is suppressed and the passes skip it. A suppression lasts
/// for a cooldown, since the item may have been losing to a writer that has since settled.
nonisolated struct BoundaryRepairBreaker<ID: Hashable> {
    struct Outcome: Equatable {
        /// True when this failure reached the limit and the item is now suppressed.
        let suppressed: Bool
        /// Failures in a row including this one, or zero after a repair that worked.
        let trips: Int
    }

    private var trips: [ID: Int] = [:]
    private var suppressedAt: [ID: ContinuousClock.Instant] = [:]

    var suppressedCount: Int {
        suppressedAt.count
    }

    func isSuppressed(_ id: ID) -> Bool {
        suppressedAt[id] != nil
    }

    /// Whether the item is suppressed and its cooldown has not yet passed.
    func suppressionHolds(for id: ID, now: ContinuousClock.Instant, cooldown: Duration) -> Bool {
        suppressedAt[id].map { $0.duration(to: now) < cooldown } ?? false
    }

    func trips(for id: ID) -> Int {
        trips[id] ?? 0
    }

    mutating func addTrip(for id: ID) {
        trips[id, default: 0] += 1
    }

    /// Scores one repair attempt. A repair that worked clears the count; a failure adds to it,
    /// and the one that reaches tripLimit suppresses the item and clears the count.
    @discardableResult
    mutating func record(repaired: Bool, for id: ID, tripLimit: Int, now: ContinuousClock.Instant = .now) -> Outcome {
        guard !repaired else {
            trips[id] = nil
            return Outcome(suppressed: false, trips: 0)
        }
        let count = trips(for: id) + 1
        guard count >= tripLimit else {
            trips[id] = count
            return Outcome(suppressed: false, trips: count)
        }
        trips[id] = nil
        suppressedAt[id] = now
        return Outcome(suppressed: true, trips: count)
    }

    /// Suppresses an item outright, as for one carried over from an earlier launch.
    mutating func suppress(_ id: ID, at now: ContinuousClock.Instant = .now) {
        suppressedAt[id] = now
    }

    /// Lets the repair try this item again, from a clean count.
    mutating func rearm(_ id: ID) {
        suppressedAt[id] = nil
        trips[id] = nil
    }

    mutating func rearmAll() {
        suppressedAt.removeAll()
        trips.removeAll()
    }

    /// Re-arms every item whose cooldown has passed, and returns how many.
    @discardableResult
    mutating func rearmExpired(now: ContinuousClock.Instant, cooldown: Duration) -> Int {
        let expired = suppressedAt.filter { $0.value.duration(to: now) >= cooldown }.keys
        expired.forEach { rearm($0) }
        return expired.count
    }

    /// Forgets the items that are gone, as the caller judges it.
    mutating func prune(keeping isKept: (ID) -> Bool) {
        suppressedAt = suppressedAt.filter { isKept($0.key) }
        trips = trips.filter { isKept($0.key) }
    }
}
