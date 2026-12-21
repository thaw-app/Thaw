//
//  WriteHoldTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// A pass holds on the first check in its list whose condition holds, and on nothing else.
@MainActor
@Suite("Write hold")
struct WriteHoldTests {
    @Test("The first holding check in the list order wins")
    func firstHoldingCheckWins() {
        var situation = WriteHold.Situation()
        situation.membershipReadPending = true
        situation.userDragging = true
        #expect(WriteHold.first([.userDragging, .membershipReadPending], in: situation) == .userDragging)
        #expect(WriteHold.first([.membershipReadPending, .userDragging], in: situation) == .membershipReadPending)
    }

    @Test("No listed check holding returns nil")
    func noListedCheckHolds() {
        #expect(WriteHold.first(Array(WriteHold.Check.allCases), in: WriteHold.Situation()) == nil)
        var situation = WriteHold.Situation()
        situation.profileApplying = true
        #expect(WriteHold.first([.startupSettling, .circuitBreakerOpen], in: situation) == nil)
    }

    @Test("A holding check outside the list is ignored")
    func unlistedCheckIsIgnored() {
        var situation = WriteHold.Situation()
        situation.sectionRevealed = true
        #expect(WriteHold.first([.layoutPublicationStale, .profileApplying], in: situation) == nil)
        #expect(WriteHold.first([.layoutPublicationStale, .sectionRevealed], in: situation) == .sectionRevealed)
    }

    @Test("Every check is wired to its own condition")
    func everyCheckIsWiredToAField() {
        var all = WriteHold.Situation()
        all.startupSettling = true
        all.circuitBreakerOpen = true
        all.notificationCenterSuspended = true
        all.userDragging = true
        all.profileApplying = true
        all.membershipReadPending = true
        all.layoutPublicationStale = true
        all.sectionRevealed = true
        all.revealTransitionActive = true
        all.barOnUncachedDisplay = true
        all.barReadIncomplete = true
        #expect(all.heldChecks == Set(WriteHold.Check.allCases))
    }
}

/// The normalization pass rechecks reveal state after taking the repair lane, so a reveal that
/// starts during its waits rearms it instead of being written over.
@Suite("Structural normalization holds")
struct StructuralNormalizationHoldsTests {
    @Test("The checks include both reveal checks")
    func checksCoverRevealState() {
        #expect(StructuralNormalizationHolds.checks.contains(.sectionRevealed))
        #expect(StructuralNormalizationHolds.checks.contains(.revealTransitionActive))
    }

    /// 2026-11-05: the bar moved to another display and the pass, reading
    /// frames from both bars, moved an item that was in place.
    @Test("The pass waits while the cache is on another display than the bar")
    func checksCoverDisplayMove() {
        var situation = WriteHold.Situation()
        situation.barOnUncachedDisplay = true
        #expect(WriteHold.first(StructuralNormalizationHolds.checks, in: situation) == .barOnUncachedDisplay)
    }

    /// A structural pass on a read that missed items would re-lay the whole bar, so it waits.
    @Test("The pass waits while the last bar read was incomplete, and says so")
    func checksCoverIncompleteRead() {
        var situation = WriteHold.Situation()
        situation.barReadIncomplete = true

        let held = WriteHold.first(StructuralNormalizationHolds.checks, in: situation)

        #expect(held == .barReadIncomplete)
        #expect(held.flatMap(StructuralNormalizationHolds.deferralNote(for:))
            == "structural normalization: the last bar read was incomplete; deferring")
        #expect(StructuralNormalizationHolds.deferralNote(for: .sectionRevealed) == nil)
        StructuralNormalizationHolds.logDeferral(on: .barReadIncomplete)
        StructuralNormalizationHolds.logDeferral(on: .sectionRevealed)
    }

    @Test("Settling or an open breaker that began during the waits ends an admitted pass")
    func admittedPassEndsOnSettlingOrOpenBreaker() {
        var settling = WriteHold.Situation()
        settling.startupSettling = true
        #expect(WriteHold.first(StructuralNormalizationHolds.endingAfterAdmission, in: settling) == .startupSettling)
        var breakerOpen = WriteHold.Situation()
        breakerOpen.circuitBreakerOpen = true
        #expect(WriteHold.first(StructuralNormalizationHolds.endingAfterAdmission, in: breakerOpen) == .circuitBreakerOpen)
    }

    @Test("The item manager reports the bar read as incomplete before any read")
    @MainActor func managerSituationReadsTheLastBarRead() {
        let manager = MenuBarItemManager()
        #expect(manager.structuralNormalizationSituation().barReadIncomplete)
    }

    /// 2026-11-06: with the last read incomplete, the pass deferred eight times
    /// without ever asking for a fresh read, ran out, and never pinned a drag's order.
    @Test("A deferral on an incomplete read, like a move to another display, asks for a fresh read")
    func deferredPassAsksForAFreshRead() {
        var situation = WriteHold.Situation()
        #expect(!StructuralNormalizationHolds.needsFreshRead(situation))

        situation.barReadIncomplete = true
        #expect(StructuralNormalizationHolds.needsFreshRead(situation))

        situation.barReadIncomplete = false
        situation.barOnUncachedDisplay = true
        #expect(StructuralNormalizationHolds.needsFreshRead(situation))
    }
}

/// The record of the cache's last bar read, which the settle and the structural pass both trust.
@Suite("Bar read record")
struct BarReadRecordTests {
    @Test("A read that missed only a hung app whose items are known is steady for the settle, not complete for a write")
    func hungAppReadIsSteadyNotComplete() {
        var record = BarReadRecord()
        record.note(.init(hasFreshKnownInventory: false, hasSteadyKnownInventory: true))
        #expect(record.isSteady)
        #expect(!record.isComplete)

        record.note(.init(hasFreshKnownInventory: false, hasSteadyKnownInventory: true, mergedWithOlderItems: true))
        #expect(!record.isSteady, "a read patched with older items shows nothing new")

        record.note(.init(hasFreshKnownInventory: false))
        #expect(!record.isSteady, "a truncated read is neither")

        record.note(.init(hasFreshKnownInventory: true))
        #expect(record.isSteady)
        #expect(record.isComplete)
    }

    @Test("Each read gets a new number and is complete only when every known owner answered it")
    func readsAreNumberedAndJudged() {
        var record = BarReadRecord()
        #expect(record.generation == 0)
        #expect(!record.isComplete)

        record.note(.init(hasFreshKnownInventory: true))
        #expect(record.generation == 1)
        #expect(record.isComplete)

        record.note(.init(hasFreshKnownInventory: false))
        #expect(record.generation == 2)
        #expect(!record.isComplete)

        record.note(nil)
        #expect(record.generation == 2, "a pass that never read the bar")
    }

    @Test("A quick read that refreshed every known owner counts, though it skipped apps without items")
    func quickFreshReadIsComplete() {
        var record = BarReadRecord()

        record.note(.init(hasFreshKnownInventory: true))

        #expect(record.isComplete)
    }

    @Test("A truncated read with stale owners does not count")
    func truncatedStaleReadIsIncomplete() {
        var record = BarReadRecord()

        record.note(.init(hasFreshKnownInventory: false))

        #expect(!record.isComplete)
    }

    @Test("A read merged with older items is incomplete")
    func mergedReadIsIncomplete() {
        var record = BarReadRecord()

        record.note(.init(hasFreshKnownInventory: true, mergedWithOlderItems: true))

        #expect(record.generation == 1)
        #expect(record.hasFreshKnownInventory)
        #expect(!record.isComplete)
        #expect(!record.isSteady)
    }

    @Test("Partial and retained reads record fresh canonical UIDs only from current-generation freshItems")
    func partialAndRetainedReadsTrackOnlyFreshInventoryItems() {
        let freshRaw = ItemsFixture.item("Item-0", bundle: "com.apple.controlcenter", x: 1000, width: 40, windowID: 101)
        let freshCorrected = ItemsFixture.item("Item-0", bundle: "com.example.fresh", x: 1000, width: 40, windowID: 101)
        let retainedStale = ItemsFixture.item("Stale", bundle: "com.example.stale", x: 1050, width: 50, windowID: 202)
        let recoveredSynthetic = ItemsFixture.item("Recovered", bundle: "com.example.recovered", x: -1, width: 30, windowID: 303)
        let zeroWindowFresh = ItemsFixture.item("Zero", bundle: "com.example.zero", x: 1110, width: 25, windowID: 0)

        let freshUIDs = BarReadRecord.freshCanonicalIdentifiers(
            in: [freshCorrected, retainedStale, recoveredSynthetic, zeroWindowFresh],
            freshInventoryItems: [freshRaw, zeroWindowFresh]
        )
        #expect(freshUIDs == ["com.example.fresh:Item-0", "com.example.zero:Zero"])

        // Merged partial read excludes retained and recovered entries from freshCanonicalUIDs.
        var record = BarReadRecord()
        var mergedRead = BarReadRecord.Read(hasFreshKnownInventory: false, hasSteadyKnownInventory: true)
        mergedRead.noteFreshInventory(
            items: [freshCorrected, retainedStale, recoveredSynthetic],
            freshInventoryItems: [freshRaw],
            merged: true
        )
        record.note(mergedRead)
        #expect(!record.isComplete)
        #expect(record.freshCanonicalUIDs == ["com.example.fresh:Item-0"])

        // Unmerged read with a retained stale item still populates freshCanonicalUIDs.
        var unmergedWithStale = BarReadRecord.Read(hasFreshKnownInventory: false, hasSteadyKnownInventory: true)
        unmergedWithStale.noteFreshInventory(
            items: [freshCorrected, retainedStale],
            freshInventoryItems: [freshRaw],
            merged: false
        )
        record.note(unmergedWithStale)
        #expect(!record.isComplete)
        #expect(record.freshCanonicalUIDs == ["com.example.fresh:Item-0"])

        // Unmerged read where every item came from freshInventoryItems leaves freshCanonicalUIDs nil.
        var fullyFresh = BarReadRecord.Read(hasFreshKnownInventory: true)
        fullyFresh.noteFreshInventory(
            items: [freshCorrected],
            freshInventoryItems: [freshRaw],
            merged: false
        )
        record.note(fullyFresh)
        #expect(record.isComplete)
        #expect(record.freshCanonicalUIDs == nil)

        // Matching includes ownerPID and excludes any canonical UID that also carries a stale owner
        // in the same snapshot (so first-wins cache deduplication cannot authorize stale geometry).
        let staleCopy = ItemsFixture.item("Dup", bundle: "com.example.dup", x: 980, width: 30, windowID: 555, ownerPID: 100)
        let freshCopy = ItemsFixture.item("Dup", bundle: "com.example.dup", x: 1010, width: 30, windowID: 555, ownerPID: 200)
        let dupFresh = BarReadRecord.freshCanonicalIdentifiers(
            in: [staleCopy, freshCopy],
            freshInventoryItems: [freshCopy]
        )
        #expect(dupFresh.isEmpty)
        var partialDup = BarReadRecord.Read(hasFreshKnownInventory: false, hasSteadyKnownInventory: true)
        partialDup.noteFreshInventory(items: [staleCopy, freshCopy], freshInventoryItems: [freshCopy], merged: false)
        #expect(partialDup.freshCanonicalUIDs == [])

        let staleOnly = ItemsFixture.item("OnlyStale", bundle: "com.example.staleCopy", x: 980, width: 30, windowID: 777, ownerPID: 100)
        let freshOtherPID = ItemsFixture.item("FreshOther", bundle: "com.example.freshCopy", x: 1010, width: 30, windowID: 777, ownerPID: 200)
        #expect(BarReadRecord.freshCanonicalIdentifiers(in: [staleOnly], freshInventoryItems: [freshOtherPID]).isEmpty)

        // A successful sanity rescan clears a prior restricted freshness mask and marks the read complete.
        var rescanned = mergedRead
        rescanned.replaceWithFreshRescan()
        record.note(rescanned)
        #expect(record.isComplete)
        #expect(record.isSteady)
        #expect(record.freshCanonicalUIDs == nil)
    }

    @Test("A failed attempted walk invalidates completeness and breaks confirmation without advancing publishedGeneration")
    func failedAttemptInvalidatesWriteEligibilityAndPublishedGeneration() {
        var record = BarReadRecord()
        record.note(.init(hasFreshKnownInventory: true))
        #expect(record.generation == 1)
        #expect(record.publishedGeneration == 1)
        #expect(record.isComplete)
        #expect(record.isSteady)

        record.note(.failedAttempt)
        #expect(record.generation == 2)
        #expect(record.publishedGeneration == 1)
        #expect(!record.isComplete)
        #expect(!record.isSteady)
        #expect(!record.hasFreshKnownInventory)
        #expect(record.freshCanonicalUIDs == [])

        var situation = WriteHold.Situation()
        situation.barReadIncomplete = !record.isComplete
        #expect(WriteHold.first([.barReadIncomplete], in: situation) == .barReadIncomplete)

        // Nil still leaves the record unchanged for coalesced passes that performed no walk.
        record.note(nil)
        #expect(record.generation == 2)
        #expect(record.publishedGeneration == 1)
    }
}
