//
//  SectionBoundaryRepairTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

struct SectionBoundaryRepairTests {
    @Test("A reconcile checks only the sections for this reveal, in identifier order")
    func assignmentsStayInTheRevealedSectionsAndKeepIdentifierOrder() {
        let assignments = SectionBoundaryRepair.assignments(
            from: [
                "zeta": .hidden,
                "alpha": .visible,
                "middle": .alwaysHidden,
                "beta": .hidden,
            ],
            in: [.hidden, .visible]
        )
        #expect(assignments.map(\.identifier) == ["alpha", "beta", "zeta"])
        #expect(assignments.map(\.section) == [.visible, .hidden, .hidden])
    }

    @Test("An assignment outside the reveal is left alone")
    func assignmentsOutsideTheRevealAreDropped() {
        let assignments = SectionBoundaryRepair.assignments(
            from: ["solo": .alwaysHidden],
            in: [.hidden, .visible]
        )
        #expect(assignments.isEmpty)
    }

    @Test("An item that is not suppressed is tried, even if a cooldown would still hold")
    func unsuppressedItemIsAttempted() {
        #expect(SectionBoundaryRepair.suppressionStep(isSuppressed: false, holdStillApplies: true) == .attempt)
        #expect(SectionBoundaryRepair.suppressionStep(isSuppressed: false, holdStillApplies: false) == .attempt)
    }

    @Test("A suppressed item stays skipped while its cooldown holds")
    func heldSuppressionSkipsTheItem() {
        #expect(SectionBoundaryRepair.suppressionStep(isSuppressed: true, holdStillApplies: true) == .skip)
    }

    @Test("A suppressed item is tried again once its cooldown ends")
    func endedSuppressionRearmsTheItem() {
        #expect(SectionBoundaryRepair.suppressionStep(isSuppressed: true, holdStillApplies: false) == .rearmThenAttempt)
    }

    @Test("A pending visible order is settled when nothing is left to place, or the bar already shows it")
    func pendingVisibleOrderSettlesWhenEmptyOrConfirmed() {
        #expect(SectionBoundaryRepair.pendingVisibleOrderIsSettled(desiredOrderIsEmpty: true, liveOrderConfirmed: false))
        #expect(SectionBoundaryRepair.pendingVisibleOrderIsSettled(desiredOrderIsEmpty: false, liveOrderConfirmed: true))
        #expect(!SectionBoundaryRepair.pendingVisibleOrderIsSettled(desiredOrderIsEmpty: false, liveOrderConfirmed: false))
    }
}
