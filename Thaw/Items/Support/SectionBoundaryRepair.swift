//
//  SectionBoundaryRepair.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Decides which assigned items a reveal boundary repair checks, and whether the bar shows the result.
///
/// The manager still reads the bar, moves items, and records the outcome. These functions only choose.
nonisolated enum SectionBoundaryRepair {
    /// What to do with an item the boundary repair has stopped retrying for now.
    enum SuppressionStep: Equatable {
        /// The item is not suppressed, so this reveal may move it.
        case attempt
        /// The cooldown still holds, so this reveal leaves the item alone.
        case skip
        /// The cooldown ended, so the item is tried again on this reveal.
        case rearmThenAttempt
    }

    /// The assignments this reconcile checks, in identifier order. Other sections wait for their own reveal.
    static func assignments(
        from assignment: [String: MenuBarSectionName],
        in sections: Set<MenuBarSectionName>
    ) -> [(identifier: String, section: MenuBarSectionName)] {
        assignment
            .filter { sections.contains($0.value) }
            .sorted { $0.key < $1.key }
            .map { (identifier: $0.key, section: $0.value) }
    }

    /// A suppressed item stays skipped while its cooldown holds. When the cooldown ends, the repair tries it again.
    /// `holdStillApplies` is read only when the item is suppressed.
    static func suppressionStep(isSuppressed: Bool, holdStillApplies: Bool) -> SuppressionStep {
        guard isSuppressed else {
            return .attempt
        }
        return holdStillApplies ? .skip : .rearmThenAttempt
    }

    /// The pending visible order is done when nothing is left to place, or the live bar already shows it.
    static func pendingVisibleOrderIsSettled(desiredOrderIsEmpty: Bool, liveOrderConfirmed: Bool) -> Bool {
        desiredOrderIsEmpty || liveOrderConfirmed
    }
}
