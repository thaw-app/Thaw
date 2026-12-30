//
//  PreferredPositionMove.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Decides which items can cross a divider and what to do after observing a preferred-position write.
nonisolated enum PreferredPositionMove {
    enum FollowUp: Equatable {
        case verified
        case observationUnavailable
        case barDidNotMove(recordEvidence: Bool)
        case retry(MenuBarItem)
        case unverified
    }

    enum StoreWriteGate: Equatable {
        case allow
        case allowUserOverride(logMessage: String)
        case skip(logMessage: String)
    }

    /// Only user-initiated writes pass while the move circuit breaker is open.
    static func storeWriteGate(
        breakerOpen: Bool,
        isUserInitiated: Bool,
        itemLog: String
    ) -> StoreWriteGate {
        guard breakerOpen else { return .allow }
        if isUserInitiated {
            return .allowUserOverride(logMessage: "Move circuit breaker open; allowing the user's store write for \(itemLog)")
        }
        return .skip(logMessage: "Move circuit breaker open; skipping store write for \(itemLog)")
    }

    /// The first wait bails early on a frozen bar; the retry uses the full remaining window.
    static func earlyBailProbe(isRetry: Bool, probeWindow: Duration) -> Duration? {
        isRetry ? nil : probeWindow
    }

    /// Info-level verification summary distinguishing an initial write from a key-resolution retry.
    static func verifiedLogMessage(isRetry: Bool, itemLog: String, destinationLog: String) -> String {
        if isRetry {
            return "Preferred-position move verified after key-resolution retry for \(itemLog) \(destinationLog)"
        }
        return "Preferred-position move verified for \(itemLog) \(destinationLog)"
    }

    /// Returns nil if neither the assignment nor the transition authorizes the crossing.
    /// An explicit transition authorizes only the requested item.
    static func boundaryCrossingItems(
        for item: MenuBarItem,
        into crossingSection: MenuBarSectionName,
        transitionSection: MenuBarSectionName?,
        sameAppCluster: () -> [MenuBarItem],
        sectionOf: (String) -> MenuBarSectionName
    ) -> [MenuBarItem]? {
        guard sectionOf(item.uniqueIdentifier) == crossingSection || transitionSection == crossingSection else {
            return nil
        }
        if transitionSection != nil {
            return [item]
        }
        let cluster = sameAppCluster().filter { sectionOf($0.uniqueIdentifier) == crossingSection }
        return cluster.isEmpty ? [item] : cluster
    }

    /// A verified move succeeds even if cancelled. Otherwise cancellation ends the move before any follow-up.
    /// A frozen bar is evidence of an ignored write only if MenuBarAgent was asked to reread the positions.
    static func followUp(
        after verdict: MenuBarAgentLayoutWait.MoveVerdict,
        isRetry: Bool,
        nudgeRan: Bool,
        isCancelled: Bool,
        item: MenuBarItem,
        observedItems: [MenuBarItem]
    ) throws -> FollowUp {
        switch (verdict, isCancelled) {
        case (.verified, _):
            return .verified
        case (_, true):
            throw CancellationError()
        case (.observationUnavailable, false):
            return .observationUnavailable
        case (.agentIgnored, false):
            return isRetry ? .unverified : .barDidNotMove(recordEvidence: nudgeRan)
        case (.unsatisfied, false):
            if !isRetry, let refreshed = observedItems.first(where: { $0.tag.matchesIgnoringWindowID(item.tag) }) {
                return .retry(refreshed)
            }
            return .unverified
        }
    }
}
