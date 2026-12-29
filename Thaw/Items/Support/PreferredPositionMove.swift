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
