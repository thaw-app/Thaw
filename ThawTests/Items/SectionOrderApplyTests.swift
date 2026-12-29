//
//  SectionOrderApplyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

struct SectionOrderApplyTests {
    @Test("A drag pass waits a second and a half for idle input, and only when positions are preferred writes")
    func inputPauseIsBoundedAndOnlyForPreferredWrites() {
        #expect(SectionOrderApply.inputPauseTimeout == .seconds(1.5))
        #expect(SectionOrderApply.shouldWaitForInputPause(prefersPositionWrites: true))
        #expect(!SectionOrderApply.shouldWaitForInputPause(prefersPositionWrites: false))
    }

    @Test("A section with fewer than two recorded items is left alone")
    func shortSectionIsLeftAlone() {
        #expect(!SectionOrderApply.sectionNeedsOrdering(desiredOrderCount: 0))
        #expect(!SectionOrderApply.sectionNeedsOrdering(desiredOrderCount: 1))
    }

    @Test("A section with two or more recorded items is ordered")
    func longerSectionIsOrdered() {
        #expect(SectionOrderApply.sectionNeedsOrdering(desiredOrderCount: 2))
        #expect(SectionOrderApply.sectionNeedsOrdering(desiredOrderCount: 5))
    }

    @Test("Only Visible waits for members to republish")
    func visibleSectionWaitsForMembers() {
        #expect(SectionOrderApply.waitsForVisibleMembers(section: .visible))
        #expect(!SectionOrderApply.waitsForVisibleMembers(section: .hidden))
        #expect(!SectionOrderApply.waitsForVisibleMembers(section: .alwaysHidden))
    }

    @Test("A write-only reason stops after the cursor-free write")
    func writeOnlyReasonSkipsDrags() {
        #expect(!SectionOrderApply.shouldDragAfterWrite(isPositionWriteOnly: true))
        #expect(SectionOrderApply.shouldDragAfterWrite(isPositionWriteOnly: false))
    }

    @Test("A background pass yields to a waiting user reorder, and a user pass does not")
    func backgroundPassYieldsToPendingUserReorder() {
        #expect(SectionOrderApply.shouldYieldToUserReorder(isUserInitiated: false, pendingUserReorderCount: 1))
        #expect(!SectionOrderApply.shouldYieldToUserReorder(isUserInitiated: false, pendingUserReorderCount: 0))
        #expect(!SectionOrderApply.shouldYieldToUserReorder(isUserInitiated: true, pendingUserReorderCount: 2))
    }

    @Test("The drag budget is twice the recorded count, and at least one")
    func dragBudgetFollowsTheRecordedCount() {
        #expect(SectionOrderApply.maximumMoves(desiredOrderCount: 0) == 1)
        #expect(SectionOrderApply.maximumMoves(desiredOrderCount: 1) == 2)
        #expect(SectionOrderApply.maximumMoves(desiredOrderCount: 3) == 6)
    }

    @Test("An unresolved move replans once, then stops")
    func unresolvedMoveReplansOnce() {
        #expect(SectionOrderApply.maximumReplans == 1)
        #expect(SectionOrderApply.stepAfterUnresolvedMove(needsReplan: false, replanCount: 0) == .finished)
        #expect(SectionOrderApply.stepAfterUnresolvedMove(needsReplan: false, replanCount: 1) == .finished)
        #expect(SectionOrderApply.stepAfterUnresolvedMove(needsReplan: true, replanCount: 0) == .replan)
        #expect(SectionOrderApply.stepAfterUnresolvedMove(needsReplan: true, replanCount: 1) == .budgetExhausted)
    }

    @Test("Residue is checked only after a finished plan")
    func residueIsCheckedOnlyForAFinishedPlan() {
        #expect(SectionOrderApply.shouldCheckResidue(planIsComplete: true))
        #expect(!SectionOrderApply.shouldCheckResidue(planIsComplete: false))
        #expect(!SectionOrderApply.shouldCheckResidue(planIsComplete: nil))
    }

    @Test("The layout capture is refreshed only when the pass moved something")
    func imagesRefreshOnlyAfterAReorder() {
        #expect(SectionOrderApply.shouldRefreshImages(didReorder: true))
        #expect(!SectionOrderApply.shouldRefreshImages(didReorder: false))
    }
}
