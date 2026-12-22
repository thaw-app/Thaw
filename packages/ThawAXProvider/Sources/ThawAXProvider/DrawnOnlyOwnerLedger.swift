//
//  DrawnOnlyOwnerLedger.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Synchronization

/// Owners found drawn and silent, and since when.
///
/// An owner must stay drawn and silent for the confirmation delay before its item is synthesized, so
/// an app that publishes its items a moment after drawing them is read the normal way. An owner that
/// answers with items, or is no longer drawn, leaves; one that quits is dropped. Entries folded behind
/// macOS's native overflow control bypass the confirmation delay only while folded, without backdating
/// `silentSince`.
public nonisolated final class DrawnOnlyOwnerLedger: Sendable {
    public static let confirmationDelay = Duration.seconds(2)

    /// Whether an owner first seen silent at start has stayed silent for the confirmation delay.
    public static func hasStayedSilent(since start: ContinuousClock.Instant?, now: ContinuousClock.Instant) -> Bool {
        guard let start else { return false }
        return now - start >= confirmationDelay
    }

    public struct Confirmation: Equatable, Sendable {
        public let confirmed: Set<pid_t>
        public let newlyConfirmed: Set<pid_t>
    }

    /// Atomic split of owners matured by elapsed silence vs. eligible only while overflow-folded.
    public struct ConfirmedSnapshot: Equatable, Sendable {
        public let matured: Set<pid_t>
        public let immediateOnly: Set<pid_t>

        public var all: Set<pid_t> { matured.union(immediateOnly) }
        public var isEmpty: Bool { matured.isEmpty && immediateOnly.isEmpty }
    }

    private struct State {
        var silentSince: [pid_t: ContinuousClock.Instant] = [:]
        var immediatelyConfirmed: Set<pid_t> = []
        var confirmed: Set<pid_t> = []
        var skipped: Set<pid_t> = []
    }

    private let state = Mutex(State())

    /// The owners being watched, confirmed or not.
    public var owners: Set<pid_t> {
        state.withLock { Set($0.silentSince.keys) }
    }

    /// Atomic snapshot of naturally matured and overflow-folded-only confirmed owners.
    public func confirmedSnapshot(now: ContinuousClock.Instant = .now) -> ConfirmedSnapshot {
        state.withLock { state in
            let matured = Set(state.silentSince.filter { Self.hasStayedSilent(since: $0.value, now: now) }.keys)
            let immediateOnly = state.immediatelyConfirmed.subtracting(matured)
            return ConfirmedSnapshot(matured: matured, immediateOnly: immediateOnly)
        }
    }

    /// The owners eligible for drawn-only synthesis as of now.
    public func confirmedOwners(now: ContinuousClock.Instant = .now) -> Set<pid_t> {
        confirmedSnapshot(now: now).all
    }

    /// Records one pass; `immediatelyConfirmed` bypasses the delay only while folded, without backdating `silentSince`.
    public func confirm(
        silent: Set<pid_t>,
        answered: Set<pid_t>,
        running: Set<pid_t>,
        immediatelyConfirmed: Set<pid_t> = [],
        now: ContinuousClock.Instant = .now
    ) -> Confirmation {
        state.withLock { state in
            let active = silent.intersection(running)
            let leaving = answered.subtracting(active)
            state.silentSince = state.silentSince.filter { running.contains($0.key) && !leaving.contains($0.key) }
            for owner in active where state.silentSince[owner] == nil {
                state.silentSince[owner] = now
            }
            let watched = Set(state.silentSince.keys)
            state.skipped.formIntersection(running)
            state.confirmed.formIntersection(watched)
            state.immediatelyConfirmed.formIntersection(watched)
            state.immediatelyConfirmed.subtract(active)
            state.immediatelyConfirmed.formUnion(immediatelyConfirmed.intersection(active))
            let confirmed = Set(active.filter {
                state.immediatelyConfirmed.contains($0) || Self.hasStayedSilent(since: state.silentSince[$0], now: now)
            })
            let newlyConfirmed = confirmed.subtracting(state.confirmed)
            state.confirmed.formUnion(confirmed)
            return Confirmation(confirmed: confirmed, newlyConfirmed: newlyConfirmed)
        }
    }

    /// The owners among skipped not reported before, so each skip is logged once per process.
    public func firstSkips(of skipped: Set<pid_t>) -> Set<pid_t> {
        state.withLock { state in
            let fresh = skipped.subtracting(state.skipped)
            state.skipped.formUnion(fresh)
            return fresh
        }
    }
}
