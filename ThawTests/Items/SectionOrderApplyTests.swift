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
}
