//
//  SavedLayoutApplyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

struct SavedLayoutApplyTests {
    @Test("The move cooldown matches the 5 second reconcile deferral")
    func moveCooldownIsFiveSeconds() {
        #expect(SavedLayoutApply.moveCooldown == .seconds(5))
    }

    @Test("A clear gate lets saved-layout reconciliation run")
    func clearGateRuns() {
        #expect(SavedLayoutApply.firstSkip(SavedLayoutApply.GateRequest()) == nil)
    }

    @Test("Each gate reports its own skip")
    func individualGates() {
        #expect(SavedLayoutApply.firstSkip(.init(isNotificationCenterSuspended: true)) == .notificationCenterSuspended)
        #expect(SavedLayoutApply.firstSkip(.init(isMoveCircuitBreakerOpen: true)) == .moveCircuitBreakerOpen)
        #expect(SavedLayoutApply.firstSkip(.init(isManualArrangement: true)) == .manualArrangement)
        #expect(SavedLayoutApply.firstSkip(.init(hasSavedSectionOrder: false)) == .emptySavedSectionOrder)
        #expect(SavedLayoutApply.firstSkip(.init(isLeftmostRelocationSuppressed: true)) == .leftmostRelocationSuppressed)
        #expect(SavedLayoutApply.firstSkip(.init(isApplyingProfileLayout: true)) == .profileApplyInFlight)
        #expect(SavedLayoutApply.firstSkip(.init(isWithinMoveCooldown: true)) == .moveCooldown)
        #expect(SavedLayoutApply.firstSkip(.init(isUserDraggingMenuBarItem: true)) == .userDragInProgress)
        #expect(SavedLayoutApply.firstSkip(.init(isWithinRestrictionReflow: true)) == .restrictionReflowSettle)
    }

    @Test("Earlier gates win across every adjacent boundary")
    func gatePrecedence() {
        #expect(SavedLayoutApply.firstSkip(.init(isNotificationCenterSuspended: true, isMoveCircuitBreakerOpen: true)) == .notificationCenterSuspended)
        #expect(SavedLayoutApply.firstSkip(.init(isMoveCircuitBreakerOpen: true, isManualArrangement: true)) == .moveCircuitBreakerOpen)
        #expect(SavedLayoutApply.firstSkip(.init(isManualArrangement: true, hasSavedSectionOrder: false)) == .manualArrangement)
        #expect(SavedLayoutApply.firstSkip(.init(hasSavedSectionOrder: false, isLeftmostRelocationSuppressed: true)) == .emptySavedSectionOrder)
        #expect(SavedLayoutApply.firstSkip(.init(isLeftmostRelocationSuppressed: true, isApplyingProfileLayout: true)) == .leftmostRelocationSuppressed)
        #expect(SavedLayoutApply.firstSkip(.init(isApplyingProfileLayout: true, isWithinMoveCooldown: true)) == .profileApplyInFlight)
        #expect(SavedLayoutApply.firstSkip(.init(isWithinMoveCooldown: true, isUserDraggingMenuBarItem: true)) == .moveCooldown)
        #expect(SavedLayoutApply.firstSkip(.init(isUserDraggingMenuBarItem: true, isWithinRestrictionReflow: true)) == .userDragInProgress)
    }

    @Test("Only transient skips schedule deferred retries, with matching delays and reasons")
    func skipDeferralsAndMessages() {
        #expect(SavedLayoutApply.Skip.notificationCenterSuspended.deferral == nil)
        #expect(SavedLayoutApply.Skip.moveCircuitBreakerOpen.deferral == nil)
        #expect(SavedLayoutApply.Skip.manualArrangement.deferral == nil)
        #expect(SavedLayoutApply.Skip.emptySavedSectionOrder.deferral == nil)
        #expect(SavedLayoutApply.Skip.leftmostRelocationSuppressed.deferral == .init(delay: .seconds(2), reason: "leftmost relocation suppressed"))
        #expect(SavedLayoutApply.Skip.profileApplyInFlight.deferral == .init(delay: .seconds(2), reason: "profile apply in flight"))
        #expect(SavedLayoutApply.Skip.moveCooldown.deferral == .init(delay: .seconds(5), reason: "move cooldown"))
        #expect(SavedLayoutApply.Skip.userDragInProgress.deferral == .init(delay: .seconds(1), reason: "user drag in progress"))
        #expect(SavedLayoutApply.Skip.restrictionReflowSettle.deferral == .init(delay: BarSettling.restrictionReflowWindow, reason: "restriction-reflow settle"))

        #expect(SavedLayoutApply.Skip.moveCooldown.logMessage == "applySavedLayout: skipping, within 5s move cooldown")
        let messages = SavedLayoutApply.Skip.allCases.map(\.logMessage)
        #expect(messages.allSatisfy { !$0.isEmpty })
        #expect(Set(messages).count == SavedLayoutApply.Skip.allCases.count)
    }

    @Test("No-move explanations separate missing controls, unresolved entries, and exact matches")
    func noMoveReasons() {
        let empty = SavedLayoutApply.noMoveReason(desiredOrder: [], liveIdentifiers: [], visibleControlIdentifiers: [])
        #expect(empty == .alreadyMatches)

        let missingAllLive = SavedLayoutApply.noMoveReason(
            desiredOrder: ["a", "b"],
            liveIdentifiers: ["a", "b"],
            visibleControlIdentifiers: ["ctrl"]
        )
        #expect(missingAllLive == .missingVisibleControl(desiredCount: 2, unresolvedCount: 0))

        let missingSomeUnresolved = SavedLayoutApply.noMoveReason(
            desiredOrder: ["a", "b", "c"],
            liveIdentifiers: ["a"],
            visibleControlIdentifiers: ["ctrl"]
        )
        #expect(missingSomeUnresolved == .missingVisibleControl(desiredCount: 3, unresolvedCount: 2))

        let matchedUnresolved = SavedLayoutApply.noMoveReason(
            desiredOrder: ["ctrl", "a", "b"],
            liveIdentifiers: ["ctrl", "a"],
            visibleControlIdentifiers: ["ctrl"]
        )
        #expect(matchedUnresolved == .matchedWithUnresolved(unresolvedCount: 1, desiredCount: 3))

        let matched = SavedLayoutApply.noMoveReason(
            desiredOrder: ["ctrl", "a"],
            liveIdentifiers: ["ctrl", "a"],
            visibleControlIdentifiers: ["ctrl"]
        )
        #expect(matched == .alreadyMatches)

        #expect(SavedLayoutApply.noMoveReason(desiredOrder: ["a"], liveIdentifiers: ["a"], visibleControlIdentifiers: []) == .missingVisibleControl(desiredCount: 1, unresolvedCount: 0))
        #expect(SavedLayoutApply.noMoveReason(desiredOrder: ["ctrl", "gone", "gone"], liveIdentifiers: ["ctrl"], visibleControlIdentifiers: ["ctrl"]) == .matchedWithUnresolved(unresolvedCount: 2, desiredCount: 3))
        #expect(SavedLayoutApply.noMoveReason(desiredOrder: ["ctrl-2", "a"], liveIdentifiers: ["ctrl-2", "a"], visibleControlIdentifiers: ["ctrl-1", "ctrl-2"]) == .alreadyMatches)

        #expect(missingSomeUnresolved.logMessage.contains("3 entries, 2 unresolved"))
        #expect(matchedUnresolved.logMessage.contains("1 of 3"))
        let messages = [missingSomeUnresolved.logMessage, matchedUnresolved.logMessage, matched.logMessage]
        #expect(messages.allSatisfy { !$0.isEmpty })
        #expect(Set(messages).count == 3)
    }

    @Test("Attempt cooldown holds strictly before the deadline")
    func attemptCooldownBounds() {
        let now = ContinuousClock.now
        let cooldown = Duration.seconds(30)
        #expect(!SavedLayoutApply.isWithinAttemptCooldown(lastAttempt: nil, now: now, cooldown: cooldown))
        #expect(SavedLayoutApply.isWithinAttemptCooldown(lastAttempt: now - cooldown + .milliseconds(1), now: now, cooldown: cooldown))
        #expect(!SavedLayoutApply.isWithinAttemptCooldown(lastAttempt: now - cooldown, now: now, cooldown: cooldown))
        #expect(!SavedLayoutApply.isWithinAttemptCooldown(lastAttempt: now - cooldown - .milliseconds(1), now: now, cooldown: cooldown))
        #expect(SavedLayoutApply.isWithinAttemptCooldown(lastAttempt: now + .seconds(1), now: now, cooldown: cooldown))
    }

    @Test("Unfulfilled restore retries once only after an unlocked position refresh succeeds")
    func unfulfilledRetryPolicy() {
        var calls = 0
        #expect(SavedLayoutApply.stepAfterUnfulfilled(isScreenLocked: true) {
            calls += 1
            return true
        } == .stop)
        #expect(calls == 0)

        #expect(SavedLayoutApply.stepAfterUnfulfilled(isScreenLocked: false) {
            calls += 1
            return false
        } == .stop)
        #expect(calls == 1)

        #expect(SavedLayoutApply.stepAfterUnfulfilled(isScreenLocked: false) {
            calls += 1
            return true
        } == .retryOnce)
        #expect(calls == 2)
    }
}
