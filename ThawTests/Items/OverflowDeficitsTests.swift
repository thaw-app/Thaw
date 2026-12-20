//
//  OverflowDeficitsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

@MainActor
@Suite("A notch deficit drops when an item arrives or leaves; a learned shortfall stays with its display")
struct OverflowDeficitsTests {
    private let nominal = OverflowDeficits.nominalStatusItemWidth

    // A notched 14-inch built-in display.
    private let builtIn = OverflowDeficits.Display(id: 1, width: 1512)

    @Test("A held width carries whole while membership is unchanged")
    func carriesWhileMembershipIsUnchanged() {
        let held = (width: CGFloat(44), visibleUIDs: Set(["a", "b", "c"]))

        #expect(OverflowDeficits.carriedWidth(from: held, membership: ["a", "b", "c"]) == 44)
    }

    @Test("A held width carries nothing once an item arrived or left")
    func carriesNothingAfterMembershipChange() {
        let held = (width: CGFloat(44), visibleUIDs: Set(["a", "b", "c"]))

        #expect(OverflowDeficits.carriedWidth(from: held, membership: ["a", "b"]) == 0)
        #expect(OverflowDeficits.carriedWidth(from: held, membership: ["a", "b", "c", "d"]) == 0)
        #expect(OverflowDeficits.carriedWidth(from: nil, membership: ["a", "b", "c"]) == 0)
    }

    @Test("Nothing is withheld to begin with, and a pass that finds nothing reports no change")
    func startsEmpty() {
        var deficits = OverflowDeficits()

        let update = deficits.updateNotchOcclusion(occludedControlWidth: 0, visibleUIDs: ["a"], overflowUIDs: [])

        #expect(update == .init(width: nil, previousWidth: nil))
        #expect(!update.changed)
        #expect(deficits.notchOcclusion == nil)
        #expect(deficits.parkedLanes.isEmpty)
    }

    @Test("The notch deficit grows while covered, then holds once the concealed item moved to overflow")
    func notchDeficitGrowsThenHolds() {
        var deficits = OverflowDeficits()

        let first = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "b", "c"], overflowUIDs: [])
        #expect(first == .init(width: 20 + nominal, previousWidth: nil))
        #expect(first.changed)

        let second = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "b"], overflowUIDs: ["c"])
        #expect(second == .init(width: 2 * (20 + nominal), previousWidth: 20 + nominal))
        #expect(second.changed)

        let third = deficits.updateNotchOcclusion(occludedControlWidth: 0, visibleUIDs: ["a", "b"], overflowUIDs: ["c"])
        #expect(third == .init(width: 2 * (20 + nominal), previousWidth: 2 * (20 + nominal)))
        #expect(!third.changed)
        #expect(deficits.notchOcclusion?.visibleUIDs == ["a", "b", "c"])
    }

    @Test("An item leaving drops the held notch deficit, and the pass reports what it was")
    func notchDeficitDropsWhenAnItemLeaves() {
        var deficits = OverflowDeficits()
        _ = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "b", "c"], overflowUIDs: [])

        let update = deficits.updateNotchOcclusion(occludedControlWidth: 0, visibleUIDs: ["a", "b"], overflowUIDs: [])

        #expect(update == .init(width: nil, previousWidth: 20 + nominal))
        #expect(update.changed)
        #expect(deficits.notchOcclusion == nil)
    }

    @Test("An item arriving restarts a still-covered notch deficit from nothing")
    func notchDeficitRestartsWhenAnItemArrives() {
        var deficits = OverflowDeficits()
        _ = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "b"], overflowUIDs: [])
        _ = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a"], overflowUIDs: ["b"])

        let update = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "d"], overflowUIDs: ["b"])

        #expect(update == .init(width: 20 + nominal, previousWidth: 2 * (20 + nominal)))
        #expect(deficits.notchOcclusion?.visibleUIDs == ["a", "b", "d"])
    }

    @Test("The parked deficit holds after its items are concealed")
    func parkedDeficitHoldsAfterConcealing() {
        var deficits = OverflowDeficits()

        let found = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 32), .init(canonicalUID: "p2", measuredWidth: 38)],
            isNativeOverflowActive: true,
            referenceBudget: 400,
            seatedWidth: 230,
            competingUIDs: ["s1", "p1", "p2"],
            display: builtIn
        )
        let expected: CGFloat = 170
        #expect(found == .init(width: expected, previousWidth: nil))

        let held = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 400,
            seatedWidth: 230,
            competingUIDs: ["s1", "p1", "p2"],
            display: builtIn
        )
        #expect(held == .init(width: expected, previousWidth: expected))
        #expect(!held.changed)
    }

    /// macOS left two of 16 Visible items (29.5 pt each, 59 pt total) off a bar the model
    /// gave 54.5 pt of headroom: 630.5 pt of room for 576 pt of items (517 pt seated).
    private func learnShortfall(_ deficits: inout OverflowDeficits) {
        _ = deficits.updateParkedLane(
            parkedItems: [
                .init(canonicalUID: "p1", measuredWidth: 29.5),
                .init(canonicalUID: "p2", measuredWidth: 29.5),
            ],
            isNativeOverflowActive: true,
            referenceBudget: 630.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "s2", "p1", "p2"],
            display: builtIn
        )
    }

    @Test("A learned shortfall survives an item leaving Visible")
    func shortfallSurvivesAnItemLeaving() {
        var deficits = OverflowDeficits()
        learnShortfall(&deficits)

        // Non-failed seated item s2 left Visible while failed items p1 and p2 remain competing.
        let update = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 637.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1", "p2"],
            display: builtIn
        )

        #expect(update == .init(width: 113.5, previousWidth: 113.5))
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["p1", "p2"])

        // One of the two failed items (p2) leaves Visible: shortfall remains held for p1.
        let partialDeparture = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 637.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1"],
            display: builtIn
        )
        #expect(partialDeparture == .init(width: 113.5, previousWidth: 113.5))
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["p1"])

        // Once the last failed item (p1) leaves Visible on a complete read, the shortfall clears.
        let allFailedGone = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 637.5,
            seatedWidth: 517,
            competingUIDs: ["s1"],
            display: builtIn
        )
        #expect(allFailedGone == .init(width: nil, previousWidth: 113.5))
        #expect(deficits.parkedLanes[builtIn.id] == nil)
    }

    @Test("A learned shortfall survives an item arriving in Visible")
    func shortfallSurvivesAnItemArriving() {
        var deficits = OverflowDeficits()
        learnShortfall(&deficits)

        // A 30 pt app arrived: 630.5 pt of room for 606 pt of items (517 pt seated).
        let update = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 630.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "s2", "p1", "p2"],
            display: builtIn
        )

        #expect(update == .init(width: 113.5, previousWidth: 113.5))
    }

    @Test("A learned shortfall is dropped when its display changes width")
    func shortfallDropsWhenTheDisplayWidthChanges() {
        var deficits = OverflowDeficits()
        learnShortfall(&deficits)

        let update = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 637.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1", "p2"],
            display: .init(id: 1, width: 1800)
        )

        #expect(update == .init(width: nil, previousWidth: 113.5))
    }

    @Test("A shortfall learned on one display is not withheld on another")
    func shortfallIsNotWithheldOnAnotherDisplay() {
        var deficits = OverflowDeficits()
        learnShortfall(&deficits)

        let update = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 1200,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1", "p2"],
            display: .init(id: 2, width: 1512)
        )

        #expect(update.width == nil)
    }

    @Test("Each display keeps its own shortfall while the menu bar moves between them")
    func shortfallIsKeptPerDisplay() {
        var deficits = OverflowDeficits()
        learnShortfall(&deficits)
        _ = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 1200,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1", "p2"],
            display: .init(id: 2, width: 2560)
        )

        let update = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 630.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1", "p2"],
            display: builtIn
        )

        #expect(update.width == 113.5)
    }

    @Test("The two deficits are held apart")
    func deficitsAreIndependent() {
        var deficits = OverflowDeficits()
        _ = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "b"], overflowUIDs: [])

        let parked = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: true,
            referenceBudget: 500,
            seatedWidth: 200,
            competingUIDs: ["a", "b"],
            display: builtIn
        )

        #expect(parked == .init(width: nil, previousWidth: nil))
        #expect(deficits.notchOcclusion?.width == 20 + nominal)
        #expect(deficits.parkedLanes.isEmpty)
    }

    @Test("Wide parked item keeps seated neighbours visible in LayoutSolver, preserves trusted width, and clears when removed")
    func wideItemOverflowKeepsSeatedItemsAndClearsOnDeparture() {
        var deficits = OverflowDeficits()
        let wide = "com.example.wide:Wide"
        let medium = "com.example.medium:Medium"
        let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
        let thaw = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
        let hiddenCtrl = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let referenceBudget: CGFloat = 354
        let seatedWidth: CGFloat = 31 + 68 + 22 // Thaw + Medium + WiFi = 121

        let learned = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: wide, measuredWidth: 159)],
            isNativeOverflowActive: true,
            referenceBudget: referenceBudget,
            seatedWidth: seatedWidth,
            competingUIDs: [wide, medium, wifi],
            display: builtIn
        )
        #expect(learned == .init(width: 233, previousWidth: nil))
        #expect(deficits.trustedWidth(forCanonicalUID: wide, on: builtIn.id) == 159)

        let effectiveBudget = referenceBudget - (learned.width ?? 0)
        #expect(effectiveBudget == 121)

        // Feed the resulting budget directly into the real LayoutSolver.
        let result = LayoutSolver.planNotchOverflow(
            desiredFiltered: [wide, thaw, medium, wifi, hiddenCtrl],
            unmanagedUIDs: [],
            controlUIDs: .init(visible: thaw, hidden: hiddenCtrl, alwaysHidden: nil),
            sectionMap: [wide: "visible", thaw: "visible", medium: "visible", wifi: "visible"],
            uidWidths: [
                wide: OverflowDeficits.budgetWidth(
                    forMeasuredWidth: 2,
                    trustedWidth: deficits.trustedWidth(forCanonicalUID: wide, on: builtIn.id)
                ),
                thaw: 31,
                medium: 68,
                wifi: 22,
            ],
            availableWidth: effectiveBudget
        )
        #expect(result.overflowUIDs == [wide])

        // Once the wide item leaves Visible on a complete read, the shortfall learned for it is dropped.
        let cleared = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: referenceBudget,
            seatedWidth: seatedWidth,
            competingUIDs: [medium, wifi],
            display: builtIn,
            isCompleteRead: true
        )
        #expect(cleared == .init(width: nil, previousWidth: 233))
        #expect(deficits.parkedLanes.isEmpty)
    }

    @Test("A wider seated observation on a settled, non-overflowing bar relaxes an excessive shortfall")
    func widerSeatedObservationRelaxesShortfall() {
        var deficits = OverflowDeficits()
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "wide", measuredWidth: 159)],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium", "wifi"],
            display: builtIn
        )
        #expect(deficits.parkedLanes[builtIn.id]?.width == 233)

        let relaxed = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 354,
            seatedWidth: 180,
            competingUIDs: ["wide", "medium", "wifi"],
            display: builtIn
        )
        #expect(relaxed == .init(width: 174, previousWidth: 233))

        let fullyCleared = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 354,
            seatedWidth: 360,
            competingUIDs: ["wide", "medium", "wifi"],
            display: builtIn
        )
        #expect(fullyCleared == .init(width: nil, previousWidth: 174))
    }

    @Test("Persistent parked-lane learning waits for three distinct complete reads and ignores transient reflows")
    func confirmationRequiresDistinctCompleteReads() {
        var deficits = OverflowDeficits()
        let parked = [OverflowDeficits.ParkedItem(canonicalUID: "wide", measuredWidth: 159)]

        // Read 1: pending.
        let read1 = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            isCompleteRead: true,
            readGeneration: 10,
            requiredConfirmations: 3
        )
        #expect(read1 == .init(width: nil, previousWidth: nil, isPendingConfirmation: true))
        #expect(deficits.hasPendingConfirmation)

        // Incomplete read clears pending and commits nothing.
        let partial = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            isCompleteRead: false,
            readGeneration: 11,
            requiredConfirmations: 3
        )
        #expect(partial == .init(width: nil, previousWidth: nil, isPendingConfirmation: false))
        #expect(!deficits.hasPendingConfirmation)

        // Three distinct complete reads confirm and commit.
        for gen: UInt64 in [12, 13] {
            let pending = deficits.updateParkedLane(
                parkedItems: parked,
                isNativeOverflowActive: true,
                referenceBudget: 354,
                seatedWidth: 121,
                competingUIDs: ["wide", "medium"],
                display: builtIn,
                isCompleteRead: true,
                readGeneration: gen,
                requiredConfirmations: 3
            )
            #expect(pending.isPendingConfirmation)
            #expect(pending.width == nil)
        }
        let confirmed = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            isCompleteRead: true,
            readGeneration: 14,
            requiredConfirmations: 3
        )
        #expect(confirmed == .init(width: 233, previousWidth: nil, isPendingConfirmation: false))
        #expect(!deficits.hasPendingConfirmation)
    }

    @Test("Fresh merged scans still confirm parking when macOS folds Thaw's icon behind its arrow, without dropping held items")
    func freshMergedScanConfirmsParkingWithoutDroppingHeldShortfall() {
        var deficits = OverflowDeficits()
        let parked = [OverflowDeficits.ParkedItem(canonicalUID: "wide", measuredWidth: 159)]

        for gen: UInt64 in [20, 21] {
            let pending = deficits.updateParkedLane(
                parkedItems: parked,
                isNativeOverflowActive: true,
                referenceBudget: 308,
                seatedWidth: 121,
                competingUIDs: ["wide", "medium", "wifi"],
                display: builtIn,
                isCompleteRead: false,
                hasFreshRead: true,
                readGeneration: gen,
                requiredConfirmations: 3
            )
            #expect(pending.isPendingConfirmation)
            #expect(pending.width == nil)
        }
        let confirmed = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 308,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium", "wifi"],
            display: builtIn,
            isCompleteRead: false,
            hasFreshRead: true,
            readGeneration: 22,
            requiredConfirmations: 3
        )
        #expect(confirmed == .init(width: 187, previousWidth: nil, isPendingConfirmation: false))

        // An incomplete merged scan must not falsely invalidate the learned shortfall even if competingUIDs is partial.
        let preserved = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 308,
            seatedWidth: 121,
            competingUIDs: ["medium", "wifi"],
            display: builtIn,
            isCompleteRead: false,
            hasFreshRead: true,
            readGeneration: 23,
            requiredConfirmations: 3
        )
        #expect(preserved == .init(width: 187, previousWidth: 187))
    }

    @Test("Duplicate generations preserve progress so generations 10, 11, 11, 12 confirm on the third distinct read")
    func duplicateGenerationsAreIdempotent() {
        var deficits = OverflowDeficits()
        let parked = [OverflowDeficits.ParkedItem(canonicalUID: "wide", measuredWidth: 159)]

        let r1 = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            readGeneration: 10,
            requiredConfirmations: 3
        )
        #expect(r1.isPendingConfirmation && r1.width == nil)

        let r2 = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            readGeneration: 11,
            requiredConfirmations: 3
        )
        #expect(r2.isPendingConfirmation && r2.width == nil)

        // Coalesced scan repeats generation 11: must not clear the 2-read streak.
        let r2Dup = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            readGeneration: 11,
            requiredConfirmations: 3
        )
        #expect(r2Dup.isPendingConfirmation && r2Dup.width == nil)

        let r3 = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "medium"],
            display: builtIn,
            readGeneration: 12,
            requiredConfirmations: 3
        )
        #expect(!r3.isPendingConfirmation && r3.width == 233)
    }

    @Test("Switching displays invalidates pending confirmation and retry consumption is hard-bounded")
    func pendingConfirmationClearsOnDisplaySwitchAndCapsFollowUps() {
        var deficits = OverflowDeficits()
        let parked = [OverflowDeficits.ParkedItem(canonicalUID: "wide", measuredWidth: 159)]

        _ = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide"],
            display: builtIn,
            readGeneration: 1,
            requiredConfirmations: 3
        )
        #expect(deficits.hasPendingConfirmation)

        // Active menu bar moves to another display without native overflow: old pending clears.
        _ = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 1200,
            seatedWidth: 200,
            competingUIDs: ["wide"],
            display: .init(id: 2, width: 2560),
            readGeneration: 2,
            requiredConfirmations: 3
        )
        #expect(!deficits.hasPendingConfirmation)

        // Start a fresh confirmation and verify follow-ups terminate at the hard cap.
        _ = deficits.updateParkedLane(
            parkedItems: parked,
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide"],
            display: builtIn,
            readGeneration: 3,
            requiredConfirmations: 3
        )
        for _ in 0 ..< OverflowDeficits.maximumPendingFollowUps {
            let allowed = deficits.consumeConfirmationFollowUp()
            #expect(allowed)
        }
        let exhausted = deficits.consumeConfirmationFollowUp()
        #expect(!exhausted)
        #expect(!deficits.hasPendingConfirmation)
    }

    @Test("Confirmation requires overlapping parked identities rather than three unrelated single-frame failures")
    func confirmationTracksParkedItemIdentities() {
        var deficits = OverflowDeficits()
        let sequence = ["itemA", "itemB", "itemC"]
        for (offset, uid) in sequence.enumerated() {
            let update = deficits.updateParkedLane(
                parkedItems: [.init(canonicalUID: uid, measuredWidth: 60)],
                isNativeOverflowActive: true,
                referenceBudget: 354,
                seatedWidth: 121,
                competingUIDs: ["itemA", "itemB", "itemC"],
                display: builtIn,
                readGeneration: UInt64(10 + offset),
                requiredConfirmations: 3
            )
            #expect(update.isPendingConfirmation)
            #expect(update.width == nil)
        }
    }

    @Test("An item parked only on the final confirming read is not committed and cannot inflate the deficit")
    func expandingParkedSetCommitsOnlyPersistingIdentitiesAndMaxSeatedWidth() {
        var deficits = OverflowDeficits()
        let competing: Set = ["itemA", "itemB"]
        let first = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "itemA", measuredWidth: 80)],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 200,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 10,
            requiredConfirmations: 3
        )
        #expect(first.isPendingConfirmation)
        let second = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "itemA", measuredWidth: 80)],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 200,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 11,
            requiredConfirmations: 3
        )
        #expect(second.isPendingConfirmation)
        // Read 3 transiently adds itemB and lowers seatedWidth from 200 to 140.
        let third = deficits.updateParkedLane(
            parkedItems: [
                .init(canonicalUID: "itemA", measuredWidth: 80),
                .init(canonicalUID: "itemB", measuredWidth: 60),
            ],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 140,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 12,
            requiredConfirmations: 3
        )
        #expect(!third.isPendingConfirmation)
        // Uses maxSeatedWidth (200) -> 354 - 200 = 154, not 354 - 140 = 214, and commits only itemA.
        #expect(third.width == 154)
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["itemA"])
        #expect(deficits.trustedWidth(forCanonicalUID: "itemA", on: builtIn.id) == 80)
        #expect(deficits.trustedWidth(forCanonicalUID: "itemB", on: builtIn.id) == nil)
    }

    @Test("Seated-item protection prevents a folded item ordered to the right from ejecting a seated item")
    func protectingSeatedItemsSparesSeatedWhenParkedRemainsUnconcealed() {
        let visibleCtrl = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
        let hiddenCtrl = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let controlUIDs = ControlUIDs(visible: visibleCtrl, hidden: hiddenCtrl, alwaysHidden: nil)
        let seatedA = "com.example.seated:A"
        let foldedItem = "com.example.folded:Folded"
        let desired = [visibleCtrl, seatedA, foldedItem, hiddenCtrl]
        let sectionMap = [
            visibleCtrl: MenuBarSection.Name.visible.rawValue,
            seatedA: MenuBarSection.Name.visible.rawValue,
            foldedItem: MenuBarSection.Name.visible.rawValue,
        ]
        let raw = LayoutSolver.planNotchOverflow(
            desiredFiltered: desired,
            unmanagedUIDs: [],
            controlUIDs: controlUIDs,
            sectionMap: sectionMap,
            uidWidths: [
                visibleCtrl: 31,
                seatedA: 68,
                foldedItem: 84,
            ],
            availableWidth: 120
        )
        // Raw trailing-edge solver admits foldedItem (31 + 84 = 115 <= 120) and ejects seatedA.
        #expect(raw.overflowUIDs == [seatedA])

        let protected = MenuBarItemManager.protectingSeatedItems(
            in: raw,
            seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedA)],
            parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(foldedItem)],
            groups: .empty,
            originalDesiredFiltered: desired,
            originalSectionMap: sectionMap
        )
        #expect(protected.sparedSeated == [seatedA])
        #expect(protected.result.overflowUIDs.isEmpty)
        #expect(protected.result.updatedSectionMap[seatedA] == MenuBarSection.Name.visible.rawValue)

        // When no parked item exists (pure geometric overcommitment), seated items are not spared.
        let pureGeometric = MenuBarItemManager.protectingSeatedItems(
            in: raw,
            seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedA)],
            parkedCanonicalUIDs: [],
            groups: .empty,
            originalDesiredFiltered: desired,
            originalSectionMap: sectionMap
        )
        #expect(pureGeometric.sparedSeated.isEmpty)
        #expect(pureGeometric.result.overflowUIDs == [seatedA])
    }

    @Test("Seated-item protection rebuilds updatedDesiredFiltered when sparing a strict subset of overflowed items")
    func protectingSeatedItemsRebuildsDesiredOrderForStrictSubset() {
        let visibleCtrl = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
        let hiddenCtrl = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let ahCtrl = "com.stonerl.Thaw:Thaw.ControlItem.AlwaysHidden"
        let itemX = "com.example.x:X"
        let seatedS = "com.example.seated:S"
        let parkedP = "com.example.parked:P"
        let hiddenH = "com.example.hidden:H"
        let alwaysHiddenItem = "com.example.alwaysHidden:AH"

        let desiredWithAH = [visibleCtrl, itemX, seatedS, parkedP, hiddenCtrl, hiddenH, ahCtrl, alwaysHiddenItem]
        let sectionMap = [
            visibleCtrl: MenuBarSection.Name.visible.rawValue,
            itemX: MenuBarSection.Name.visible.rawValue,
            seatedS: MenuBarSection.Name.visible.rawValue,
            parkedP: MenuBarSection.Name.visible.rawValue,
            hiddenH: MenuBarSection.Name.hidden.rawValue,
            alwaysHiddenItem: MenuBarSection.Name.alwaysHidden.rawValue,
        ]
        let widths: [String: CGFloat] = [
            visibleCtrl: 30,
            itemX: 60,
            seatedS: 60,
            parkedP: 80,
        ]

        let rawWithAH = LayoutSolver.planNotchOverflow(
            desiredFiltered: desiredWithAH,
            unmanagedUIDs: [],
            controlUIDs: ControlUIDs(visible: visibleCtrl, hidden: hiddenCtrl, alwaysHidden: ahCtrl),
            sectionMap: sectionMap,
            uidWidths: widths,
            availableWidth: 120
        )
        #expect(rawWithAH.overflowUIDs == [itemX, seatedS])

        // Strict subset: seatedS is spared while itemX remains overflowed before the Always Hidden divider.
        let strictSubset = MenuBarItemManager.protectingSeatedItems(
            in: rawWithAH,
            seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedS)],
            parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
            groups: .empty,
            originalDesiredFiltered: desiredWithAH,
            originalSectionMap: sectionMap,
            alwaysHiddenControlUID: ahCtrl
        )
        #expect(strictSubset.sparedSeated == [seatedS])
        #expect(strictSubset.result.overflowUIDs == [itemX])
        #expect(strictSubset.result.updatedDesiredFiltered == [
            visibleCtrl, seatedS, parkedP, hiddenCtrl, hiddenH, itemX, ahCtrl, alwaysHiddenItem,
        ])
        #expect(strictSubset.result.updatedSectionMap[itemX] == MenuBarSection.Name.hidden.rawValue)
        #expect(strictSubset.result.updatedSectionMap[seatedS] == MenuBarSection.Name.visible.rawValue)
        #expect(strictSubset.result.updatedSectionMap[parkedP] == MenuBarSection.Name.visible.rawValue)

        // All overflowed items spared: original order and section map are preserved intact.
        let allSpared = MenuBarItemManager.protectingSeatedItems(
            in: rawWithAH,
            seatedCanonicalUIDs: [
                MenuBarItemTag.canonicalPersistentIdentifier(itemX),
                MenuBarItemTag.canonicalPersistentIdentifier(seatedS),
            ],
            parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
            groups: .empty,
            originalDesiredFiltered: desiredWithAH,
            originalSectionMap: sectionMap,
            alwaysHiddenControlUID: ahCtrl
        )
        #expect(allSpared.sparedSeated == [itemX, seatedS])
        #expect(allSpared.result.overflowUIDs.isEmpty)
        #expect(allSpared.result.updatedDesiredFiltered == desiredWithAH)
        #expect(allSpared.result.updatedSectionMap == sectionMap)

        // Without an Always Hidden divider, kept overflow appends to the end of Hidden.
        let desiredNoAH = [visibleCtrl, itemX, seatedS, parkedP, hiddenCtrl, hiddenH]
        let rawNoAH = LayoutSolver.planNotchOverflow(
            desiredFiltered: desiredNoAH,
            unmanagedUIDs: [],
            controlUIDs: ControlUIDs(visible: visibleCtrl, hidden: hiddenCtrl, alwaysHidden: nil),
            sectionMap: sectionMap,
            uidWidths: widths,
            availableWidth: 120
        )
        let noAH = MenuBarItemManager.protectingSeatedItems(
            in: rawNoAH,
            seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedS)],
            parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
            groups: .empty,
            originalDesiredFiltered: desiredNoAH,
            originalSectionMap: sectionMap
        )
        #expect(noAH.result.overflowUIDs == [itemX])
        #expect(noAH.result.updatedDesiredFiltered == [visibleCtrl, seatedS, parkedP, hiddenCtrl, hiddenH, itemX])

        // Group sparing keeps every member of the spared group in Visible while moving unrelated overflow.
        let groupA = "com.example.group:A"
        let groupB = "com.example.group:B"
        let groupSet = MenuBarItemGroupPolicy.GroupSet(groups: [[groupA, groupB]])
        let desiredGroup = [visibleCtrl, itemX, groupA, groupB, parkedP, hiddenCtrl, hiddenH, ahCtrl]
        let groupSectionMap = [
            visibleCtrl: MenuBarSection.Name.visible.rawValue,
            itemX: MenuBarSection.Name.visible.rawValue,
            groupA: MenuBarSection.Name.visible.rawValue,
            groupB: MenuBarSection.Name.visible.rawValue,
            parkedP: MenuBarSection.Name.visible.rawValue,
            hiddenH: MenuBarSection.Name.hidden.rawValue,
        ]
        let rawGroup = LayoutSolver.planNotchOverflow(
            desiredFiltered: desiredGroup,
            unmanagedUIDs: [],
            controlUIDs: ControlUIDs(visible: visibleCtrl, hidden: hiddenCtrl, alwaysHidden: ahCtrl),
            sectionMap: groupSectionMap,
            uidWidths: [visibleCtrl: 30, itemX: 60, groupA: 30, groupB: 30, parkedP: 80],
            availableWidth: 120,
            groups: groupSet
        )
        #expect(rawGroup.overflowUIDs == [itemX, groupA, groupB])
        let sparedGroup = MenuBarItemManager.protectingSeatedItems(
            in: rawGroup,
            seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(groupA)],
            parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
            groups: groupSet,
            originalDesiredFiltered: desiredGroup,
            originalSectionMap: groupSectionMap,
            alwaysHiddenControlUID: ahCtrl
        )
        #expect(sparedGroup.sparedSeated == [groupA])
        #expect(sparedGroup.result.overflowUIDs == [itemX])
        #expect(sparedGroup.result.groupsOverflowedWhole.isEmpty)
        #expect(sparedGroup.result.updatedDesiredFiltered == [
            visibleCtrl, groupA, groupB, parkedP, hiddenCtrl, hiddenH, itemX, ahCtrl,
        ])
        #expect(sparedGroup.result.updatedSectionMap[groupA] == MenuBarSection.Name.visible.rawValue)
        #expect(sparedGroup.result.updatedSectionMap[groupB] == MenuBarSection.Name.visible.rawValue)
        #expect(sparedGroup.result.updatedSectionMap[itemX] == MenuBarSection.Name.hidden.rawValue)
    }

    @Test("A smaller subsequent failure does not inherit a wide item's shortfall once the wide item leaves")
    func smallerFailureDoesNotInheritWideShortfall() {
        var deficits = OverflowDeficits()
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "wide", measuredWidth: 159)],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["wide", "small", "medium"],
            display: builtIn
        )
        #expect(deficits.parkedLanes[builtIn.id]?.width == 233)

        // Another item fails with a much smaller shortfall (40 pt < 233 pt).
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "small", measuredWidth: 30)],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 314,
            competingUIDs: ["wide", "small", "medium"],
            display: builtIn
        )
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["wide"])

        // Once the wide item leaves Visible, its 233 pt shortfall is released rather than held by "small".
        let cleared = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 354,
            seatedWidth: 121,
            competingUIDs: ["small", "medium"],
            display: builtIn,
            isCompleteRead: true
        )
        #expect(cleared == .init(width: nil, previousWidth: 233))
    }

    @Test("Shrinking referenceBudget during confirmation commits the minimum per-read shortfall rather than zero")
    func shrinkingReferenceBudgetCommitsMinShortfall() {
        var deficits = OverflowDeficits()
        let parked = [OverflowDeficits.ParkedItem(canonicalUID: "wide", measuredWidth: 159)]

        _ = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 300, seatedWidth: 200, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 1, requiredConfirmations: 3
        )
        _ = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 180, seatedWidth: 100, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 2, requiredConfirmations: 3
        )
        let confirmed = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 180, seatedWidth: 100, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 3, requiredConfirmations: 3
        )
        #expect(confirmed == .init(width: 80, previousWidth: nil, isPendingConfirmation: false))
    }

    @Test("A skipped cache generation restarts parked confirmation instead of bridging an unseen read")
    func nonConsecutiveGenerationRestartsStreak() {
        var deficits = OverflowDeficits()
        let parked = [OverflowDeficits.ParkedItem(canonicalUID: "wide", measuredWidth: 159)]

        let r1 = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 354, seatedWidth: 121, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 10, requiredConfirmations: 3
        )
        #expect(r1.isPendingConfirmation && r1.width == nil)

        // Generation 11 was never seen by the planner: generation 12 must restart at streak 1.
        let r2 = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 354, seatedWidth: 121, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 12, requiredConfirmations: 3
        )
        #expect(r2.isPendingConfirmation && r2.width == nil)
        #expect(deficits.pendingParkedObservation?.consecutiveReads == 1)

        let r3 = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 354, seatedWidth: 121, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 13, requiredConfirmations: 3
        )
        #expect(r3.isPendingConfirmation && r3.width == nil)

        let r4 = deficits.updateParkedLane(
            parkedItems: parked, isNativeOverflowActive: true,
            referenceBudget: 354, seatedWidth: 121, competingUIDs: ["wide", "medium"],
            display: builtIn, readGeneration: 14, requiredConfirmations: 3
        )
        #expect(!r4.isPendingConfirmation && r4.width == 233)
    }

    @Test("Deferring confirmation spares unconfirmed parked items while preserving follow-up count and baseline overflow")
    func newlyConcealedUnconfirmedParkedDefersConfirmation() {
        let itemA = "com.example.a:A"
        let itemB = "com.example.b:B"
        let newlyConcealed = MenuBarItemManager.newlyConcealedUnconfirmedParked(
            in: [itemB, itemA],
            baselineOverflowUIDs: [],
            parkedCanonicalUIDs: [itemA, itemB],
            confirmedFailedUIDs: [itemA]
        )
        #expect(newlyConcealed == [itemB])

        // If B was already concealed under the baseline budget, A's confirmation is not blocked.
        let alreadyBaseline = MenuBarItemManager.newlyConcealedUnconfirmedParked(
            in: [itemB, itemA],
            baselineOverflowUIDs: [itemB],
            parkedCanonicalUIDs: [itemA, itemB],
            confirmedFailedUIDs: [itemA]
        )
        #expect(alreadyBaseline.isEmpty)

        var deficits = OverflowDeficits()
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: itemA, measuredWidth: 80)],
            isNativeOverflowActive: true,
            referenceBudget: 354,
            seatedWidth: 200,
            competingUIDs: [itemA, itemB],
            display: builtIn,
            readGeneration: 10,
            requiredConfirmations: 3
        )
        let firstFollowUp = deficits.consumeConfirmationFollowUp()
        let secondFollowUp = deficits.consumeConfirmationFollowUp()
        #expect(firstFollowUp)
        #expect(secondFollowUp)
        deficits.deferConfirmation(
            for: builtIn,
            parkedItems: [
                .init(canonicalUID: itemA, measuredWidth: 159),
                .init(canonicalUID: itemB, measuredWidth: 80),
            ],
            referenceBudget: 354,
            seatedWidth: 140,
            readGeneration: 12
        )
        #expect(deficits.pendingParkedObservation?.consecutiveReads == 1)
        #expect(deficits.pendingParkedObservation?.parkedUIDs == [itemA, itemB])
        #expect(deficits.pendingParkedObservation?.followUpCount == 2)
        #expect(deficits.pendingParkedObservation?.minShortfall == 214)
    }

    @Test("Planner preserves lane-wide held deficit semantics when a second item parks across saved orders")
    func heldDeficitPlannerMatrixWithNewlyParkedItem() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let arrow = CGRect(x: 970, y: 1, width: 18, height: 30)
        let visibleCtrl = ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title,
            tag: .visibleControlItem,
            x: 1200,
            width: 30,
            windowID: 1
        )
        let hiddenCtrlUID = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let controlUIDs = ControlUIDs(visible: visibleCtrl.uniqueIdentifier, hidden: hiddenCtrlUID, alwaysHidden: nil)
        let itemAUID = "com.example.a:A"
        let itemBUID = "com.example.b:B"
        let itemCUID = "com.example.c:C"

        func makeItem(_ title: String, bundle: String, x: CGFloat, width: CGFloat, windowID: CGWindowID) -> MenuBarItem {
            ItemsFixture.item(title, bundle: bundle, x: x, width: width, windowID: windowID)
        }

        func planRead(
            manager: MenuBarItemManager,
            controller: RecordingSectionController,
            readRecord: inout BarReadRecord,
            visibleLive: [MenuBarItem],
            desiredOrder: [String],
            isNativeOverflowActive: Bool
        ) -> LayoutSolver.NotchOverflowResult {
            readRecord.note(.init(hasFreshKnownInventory: true))
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let overflowBounds = isNativeOverflowActive ? [arrow] : []
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: overflowBounds
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: 282,
                geometricAvailableWidth: 282,
                overflowControlBounds: overflowBounds,
                isNativeOverflowActive: isNativeOverflowActive,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier] + desiredOrder + [hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return manager.planMacOS27Overflow(
                context: context,
                controller: controller,
                screens: [displayBounds],
                lastRead: readRecord
            )
        }

        func makeManagerWithConfirmedDeficitForA() -> (MenuBarItemManager, RecordingSectionController, BarReadRecord) {
            let manager = MenuBarItemManager()
            let controller = RecordingSectionController()
            var readRecord = BarReadRecord()
            controller.authoredSections = [
                visibleCtrl.uniqueIdentifier: .visible,
                itemAUID: .visible,
                itemBUID: .visible,
                itemCUID: .visible,
            ]
            let parkedA = makeItem("A", bundle: "com.example.a", x: -1, width: 70, windowID: 2)
            let seatedB = makeItem("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
            let seatedC = makeItem("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            // Total visible width is 250 pt (30 + 70 + 70 + 80), fitting the 282 pt geometric budget.
            for read in 1 ... 3 {
                let result = planRead(
                    manager: manager,
                    controller: controller,
                    readRecord: &readRecord,
                    visibleLive: [parkedA, seatedB, seatedC],
                    desiredOrder: [itemAUID, itemBUID, itemCUID],
                    isNativeOverflowActive: true
                )
                if read < 3 {
                    #expect(result.overflowUIDs.isEmpty)
                    #expect(manager.overflowDeficits.parkedLanes[builtIn.id] == nil)
                } else {
                    #expect(result.overflowUIDs == [itemAUID])
                    #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)
                    #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])
                    #expect(manager.overflowDeficits.pendingParkedObservation == nil)
                }
            }
            return (manager, controller, readRecord)
        }

        // Matrix case 1: [B, A] order with A concealed (still competing) and B newly parked.
        // Held lane-wide capacity (180 pt) conceals leftmost B while B enters pending confirmation.
        do {
            let (manager, controller, initialRead) = makeManagerWithConfirmedDeficitForA()
            var readRecord = initialRead
            controller.overflowHiddenIdentifiers = [itemAUID]
            let concealedA = makeItem("A", bundle: "com.example.a", x: -1, width: 70, windowID: 2)
            let parkedB = makeItem("B", bundle: "com.example.b", x: -1, width: 70, windowID: 3)
            let seatedC = makeItem("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            let read4 = planRead(
                manager: manager,
                controller: controller,
                readRecord: &readRecord,
                visibleLive: [concealedA, parkedB, seatedC],
                desiredOrder: [itemBUID, itemAUID, itemCUID],
                isNativeOverflowActive: true
            )
            #expect(read4.overflowUIDs == [itemBUID])
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])
            #expect(manager.overflowDeficits.pendingParkedObservation?.parkedUIDs == [itemBUID])
            #expect(manager.overflowDeficits.pendingParkedObservation?.consecutiveReads == 1)

            // Once A leaves Visible on a complete read, its 120 pt shortfall is released.
            controller.overflowHiddenIdentifiers = []
            let seatedB = makeItem("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
            let read5 = planRead(
                manager: manager,
                controller: controller,
                readRecord: &readRecord,
                visibleLive: [seatedB, seatedC],
                desiredOrder: [itemBUID, itemCUID],
                isNativeOverflowActive: false
            )
            #expect(read5.overflowUIDs.isEmpty)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id] == nil)
            #expect(manager.overflowDeficits.pendingParkedObservation == nil)
        }

        // Matrix case 2: [A, B] order with A concealed (still competing) and B newly parked.
        // Held lane-wide capacity (180 pt) keeps B visible to A's right and conceals only A.
        do {
            let (manager, controller, initialRead) = makeManagerWithConfirmedDeficitForA()
            var readRecord = initialRead
            controller.overflowHiddenIdentifiers = [itemAUID]
            let concealedA = makeItem("A", bundle: "com.example.a", x: -1, width: 70, windowID: 2)
            let parkedB = makeItem("B", bundle: "com.example.b", x: -1, width: 70, windowID: 3)
            let seatedC = makeItem("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            let read4 = planRead(
                manager: manager,
                controller: controller,
                readRecord: &readRecord,
                visibleLive: [concealedA, parkedB, seatedC],
                desiredOrder: [itemAUID, itemBUID, itemCUID],
                isNativeOverflowActive: true
            )
            #expect(read4.overflowUIDs == [itemAUID])
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])
            #expect(manager.overflowDeficits.pendingParkedObservation?.parkedUIDs == [itemBUID])
            #expect(manager.overflowDeficits.pendingParkedObservation?.consecutiveReads == 1)
        }

        // Matrix case 3: [B, A] order with B confirmed seated while confirmed-failed A remains parked.
        // Reserving confirmed-failed A conceals only A instead of letting saved order eject seated B.
        do {
            let (manager, controller, initialRead) = makeManagerWithConfirmedDeficitForA()
            var readRecord = initialRead
            let parkedA = makeItem("A", bundle: "com.example.a", x: -1, width: 70, windowID: 2)
            let seatedB = makeItem("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
            let seatedC = makeItem("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            let read4 = planRead(
                manager: manager,
                controller: controller,
                readRecord: &readRecord,
                visibleLive: [parkedA, seatedB, seatedC],
                desiredOrder: [itemBUID, itemAUID, itemCUID],
                isNativeOverflowActive: true
            )
            #expect(read4.overflowUIDs == [itemAUID])
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])
            #expect(manager.overflowDeficits.pendingParkedObservation?.parkedUIDs == [itemAUID])
        }
    }

    @Test("Explicit non-Visible assignment prunes a failed item's deficit on an incomplete live profile rebalance")
    func explicitReassignmentPrunesDeficitOnIncompleteLiveRebalance() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let arrow = CGRect(x: 970, y: 1, width: 18, height: 30)
        let visibleCtrl = ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title,
            tag: .visibleControlItem,
            x: 1200,
            width: 30,
            windowID: 1
        )
        let hiddenCtrlUID = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let controlUIDs = ControlUIDs(visible: visibleCtrl.uniqueIdentifier, hidden: hiddenCtrlUID, alwaysHidden: nil)
        let itemAUID = "com.example.a:A"
        let itemBUID = "com.example.b:B"
        let itemCUID = "com.example.c:C"

        func plan(
            manager: MenuBarItemManager,
            controller: RecordingSectionController,
            readRecord: BarReadRecord?,
            usesCacheInventory: Bool,
            visibleLive: [MenuBarItem],
            desiredOrder: [String],
            isNativeOverflowActive: Bool
        ) -> LayoutSolver.NotchOverflowResult {
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let overflowBounds = isNativeOverflowActive ? [arrow] : []
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: overflowBounds
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: 300,
                geometricAvailableWidth: 300,
                overflowControlBounds: overflowBounds,
                isNativeOverflowActive: isNativeOverflowActive,
                usesCacheInventory: usesCacheInventory,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier] + desiredOrder + [hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return manager.planMacOS27Overflow(
                context: context,
                controller: controller,
                screens: [displayBounds],
                lastRead: readRecord
            )
        }

        func makeConfirmed() -> (MenuBarItemManager, RecordingSectionController) {
            let manager = MenuBarItemManager()
            let controller = RecordingSectionController()
            controller.authoredSections = [
                visibleCtrl.uniqueIdentifier: .visible,
                itemAUID: .visible,
                itemBUID: .visible,
                itemCUID: .visible,
            ]
            var readRecord = BarReadRecord()
            let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 100, windowID: 2)
            let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
            let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            for _ in 1 ... 3 {
                readRecord.note(.init(hasFreshKnownInventory: true))
                _ = plan(
                    manager: manager,
                    controller: controller,
                    readRecord: readRecord,
                    usesCacheInventory: true,
                    visibleLive: [parkedA, seatedB, seatedC],
                    desiredOrder: [itemAUID, itemBUID, itemCUID],
                    isNativeOverflowActive: true
                )
            }
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])
            return (manager, controller)
        }

        // Profile switches A to Hidden and leaves B(90) + C(80) + V(30) = 200 pt (> 180 pt held cap).
        // First live rebalance (usesCacheInventory: false) must discard A's deficit and keep B Visible.
        do {
            let (manager, controller) = makeConfirmed()
            controller.authoredSections[itemAUID] = .hidden
            controller.sectionAssignment = [itemAUID: .hidden]
            let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1000, width: 90, windowID: 3)
            let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            let liveResult = plan(
                manager: manager,
                controller: controller,
                readRecord: nil,
                usesCacheInventory: false,
                visibleLive: [seatedB, seatedC],
                desiredOrder: [itemBUID, itemCUID],
                isNativeOverflowActive: false
            )
            #expect(liveResult.overflowUIDs.isEmpty)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id] == nil)
        }

        // Contrast: when A is merely missing from an incomplete live read without reassignment, keep its deficit.
        do {
            let (manager, controller) = makeConfirmed()
            let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1000, width: 90, windowID: 3)
            let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
            _ = plan(
                manager: manager,
                controller: controller,
                readRecord: nil,
                usesCacheInventory: false,
                visibleLive: [seatedB, seatedC],
                desiredOrder: [itemBUID, itemCUID],
                isNativeOverflowActive: false
            )
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)
            #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])
        }

        // Reassignment helper excludes items still competing live in Visible and clears pending confirmation.
        #expect(OverflowDeficits.reassignedOutOfVisibleUIDs(
            from: [itemAUID: .hidden, itemBUID: .alwaysHidden, itemCUID: .visible],
            competingUIDs: [itemBUID, itemCUID]
        ) == [itemAUID])

        var deficits = OverflowDeficits()
        _ = deficits.updateParkedLane(
            parkedItems: [
                .init(canonicalUID: itemAUID, measuredWidth: 100),
                .init(canonicalUID: itemBUID, measuredWidth: 70),
            ],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 180,
            competingUIDs: [itemAUID, itemBUID, itemCUID],
            display: builtIn,
            readGeneration: 1,
            requiredConfirmations: 3
        )
        #expect(deficits.pendingParkedObservation?.parkedUIDs == [itemAUID, itemBUID])
        deficits.pruneParkedLane(
            for: builtIn,
            competingUIDs: [itemBUID, itemCUID],
            isCompleteRead: false,
            reassignedOutOfVisibleUIDs: [itemAUID]
        )
        #expect(deficits.pendingParkedObservation?.parkedUIDs == [itemBUID])
        deficits.pruneParkedLane(
            for: builtIn,
            competingUIDs: [itemCUID],
            isCompleteRead: false,
            reassignedOutOfVisibleUIDs: [itemBUID]
        )
        #expect(!deficits.hasPendingConfirmation)
    }

    @Test("A held parked deficit does not conceal seated Visible items that fit geometry while native overflow stays active")
    func heldDeficitDoesNotConcealSeatedItemsWhileNativeOverflowStaysActive() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let arrow = CGRect(x: 970, y: 1, width: 18, height: 30)
        let visibleCtrl = ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title,
            tag: .visibleControlItem,
            x: 1200,
            width: 30,
            windowID: 1
        )
        let hiddenCtrlUID = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let controlUIDs = ControlUIDs(visible: visibleCtrl.uniqueIdentifier, hidden: hiddenCtrlUID, alwaysHidden: nil)
        let itemAUID = "com.example.a:A"
        let itemBUID = "com.example.b:B"
        let itemCUID = "com.example.c:C"

        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        controller.authoredSections = [
            visibleCtrl.uniqueIdentifier: .visible,
            itemAUID: .visible,
            itemBUID: .visible,
            itemCUID: .visible,
        ]
        var readRecord = BarReadRecord()

        func planRead(
            visibleLive: [MenuBarItem],
            desiredOrder: [String] = [itemAUID, itemBUID, itemCUID],
            unmanagedUIDs: [String] = [],
            referenceBudget: CGFloat = 300,
            geometricAvailable: CGFloat = 282,
            isFresh: Bool
        ) -> LayoutSolver.NotchOverflowResult {
            readRecord.note(.init(hasFreshKnownInventory: isFresh))
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: [arrow]
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: referenceBudget,
                availableWidth: geometricAvailable,
                geometricAvailableWidth: geometricAvailable,
                overflowControlBounds: [arrow],
                isNativeOverflowActive: true,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier] + desiredOrder + [hiddenCtrlUID],
                unmanagedUIDs: unmanagedUIDs,
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return manager.planMacOS27Overflow(
                context: context,
                controller: controller,
                screens: [displayBounds],
                lastRead: readRecord
            )
        }

        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 90, windowID: 2)
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
        for _ in 1 ... 3 {
            _ = planRead(visibleLive: [parkedA, seatedB, seatedC], isFresh: true)
        }
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)

        // Read 4: A is concealed, native arrow stays active, and seated B widens from 70 to 90 pt
        // (seatedWidth = 200 pt > 180 pt held cap, still <= 282 pt geometric budget).
        // B must stay Visible while A stays concealed and the 120 pt deficit remains held.
        controller.overflowHiddenIdentifiers = [itemAUID]
        let widerB = ItemsFixture.item("B", bundle: "com.example.b", x: 1000, width: 90, windowID: 3)
        let read4 = planRead(visibleLive: [parkedA, widerB, seatedC], isFresh: true)
        #expect(read4.overflowUIDs == [itemAUID])
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)

        // Reversed saved order [B, A, C] must still keep previously concealed failed A in overflow
        // rather than re-admitting A and ejecting seated B.
        let reversed = planRead(
            visibleLive: [parkedA, widerB, seatedC],
            desiredOrder: [itemBUID, itemAUID, itemCUID],
            isFresh: true
        )
        #expect(reversed.overflowUIDs == [itemAUID])

        // When A's trusted width exceeds the remaining room after C (30 + 80 + 91 = 201 > 200),
        // the raw solver stops at A and overflows BOTH B and A; reserving concealed failed A must
        // still replan [B, C] cleanly so seated B stays Visible across consecutive reads.
        let widerA91 = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 91, windowID: 2)
        let reversed91 = planRead(
            visibleLive: [widerA91, widerB, seatedC],
            desiredOrder: [itemBUID, itemAUID, itemCUID],
            isFresh: true
        )
        #expect(reversed91.overflowUIDs == [itemAUID])
        #expect(controller.setOverflowHiddenIdentifiers(Set(reversed91.overflowUIDs)) == false)
        let reversed91FollowUp = planRead(
            visibleLive: [widerA91, widerB, seatedC],
            desiredOrder: [itemBUID, itemAUID, itemCUID],
            isFresh: true
        )
        #expect(reversed91FollowUp.overflowUIDs == [itemAUID])

        // Ordinary [A, B, C] order with unmanaged seated B must also keep A concealed and B Visible.
        let unmanagedB = planRead(
            visibleLive: [parkedA, widerB, seatedC],
            desiredOrder: [itemAUID, itemBUID, itemCUID],
            unmanagedUIDs: [itemBUID],
            isFresh: true
        )
        #expect(unmanagedB.overflowUIDs == [itemAUID])

        // Tightening live geometric budget below seated width (170 < 200) must still overflow B as well as A.
        let geometricTight = planRead(
            visibleLive: [parkedA, widerB, seatedC],
            desiredOrder: [itemBUID, itemAUID, itemCUID],
            geometricAvailable: 170,
            isFresh: true
        )
        #expect(geometricTight.overflowUIDs == [itemBUID, itemAUID])

        // Tight geometric budget with a newly parked item P must still not spare seated B past geometry.
        let itemPUID = "com.example.p:P"
        controller.authoredSections[itemPUID] = .visible
        let parkedP = ItemsFixture.item("P", bundle: "com.example.p", x: -1, width: 50, windowID: 5)
        let narrowA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 50, windowID: 2)
        let geometricWithParkedP = planRead(
            visibleLive: [narrowA, widerB, parkedP, seatedC],
            desiredOrder: [itemBUID, itemPUID, itemAUID, itemCUID],
            referenceBudget: 170,
            geometricAvailable: 170,
            isFresh: true
        )
        #expect(geometricWithParkedP.overflowUIDs == [itemBUID, itemAUID])

        // Multiple previously concealed failures [A, D] must all be reserved when replanning [B, A, D, C].
        let itemDUID = "com.example.d:D"
        let multiManager = MenuBarItemManager()
        let multiController = RecordingSectionController()
        multiController.authoredSections = [
            visibleCtrl.uniqueIdentifier: .visible,
            itemAUID: .visible,
            itemBUID: .visible,
            itemCUID: .visible,
            itemDUID: .visible,
        ]
        var multiRead = BarReadRecord()
        let multiA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 60, windowID: 2)
        let multiD = ItemsFixture.item("D", bundle: "com.example.d", x: -1, width: 60, windowID: 6)
        func planMulti(visibleLive: [MenuBarItem], desiredOrder: [String]) -> LayoutSolver.NotchOverflowResult {
            multiRead.note(.init(hasFreshKnownInventory: true))
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: [arrow]
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: 282,
                geometricAvailableWidth: 282,
                overflowControlBounds: [arrow],
                isNativeOverflowActive: true,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier] + desiredOrder + [hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return multiManager.planMacOS27Overflow(
                context: context,
                controller: multiController,
                screens: [displayBounds],
                lastRead: multiRead
            )
        }
        for _ in 1 ... 3 {
            _ = planMulti(visibleLive: [multiA, multiD, seatedB, seatedC], desiredOrder: [itemAUID, itemDUID, itemBUID, itemCUID])
        }
        multiController.overflowHiddenIdentifiers = [itemAUID, itemDUID]
        let multiReversed = planMulti(visibleLive: [multiA, multiD, widerB, seatedC], desiredOrder: [itemBUID, itemAUID, itemDUID, itemCUID])
        #expect(multiReversed.overflowUIDs == [itemAUID, itemDUID])

        // Read 5: B shrinks back to 70 pt while the arrow is still active; held deficit still keeps A out.
        let read5 = planRead(visibleLive: [parkedA, seatedB, seatedC], isFresh: true)
        #expect(read5.overflowUIDs == [itemAUID])
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 120)

        // Read 6: an unfresh read does not lift the held floor with unverified seated widths.
        let read6 = planRead(visibleLive: [parkedA, widerB, seatedC], isFresh: false)
        #expect(read6.overflowUIDs == [itemAUID, itemBUID])
    }

    @Test("Confirming read retains non-collapsed trusted width from earlier confirming reads when final read collapses")
    func confirmingReadRetainsEarlierNonCollapsedTrustedWidth() {
        var deficits = OverflowDeficits()
        let competing: Set = ["s1", "wide"]

        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "wide", measuredWidth: 159)],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 180,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 1,
            requiredConfirmations: 3
        )
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "wide", measuredWidth: 159)],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 180,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 2,
            requiredConfirmations: 3
        )
        // Read 3 confirms while AX collapses wide's measured width to a 2 pt sliver.
        let committed = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "wide", measuredWidth: 2)],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 180,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 3,
            requiredConfirmations: 3
        )
        #expect(committed.width == 120)
        #expect(deficits.trustedWidth(forCanonicalUID: "wide", on: builtIn.id) == 159)

        // Pending trusted width is already exposed before the 3rd read commits, so the confirming pass
        // charges 100 pt instead of 24 pt even if AX collapses on read 3 (and clears on display width change).
        var preCommit = OverflowDeficits()
        for gen: UInt64 in 1 ... 2 {
            _ = preCommit.updateParkedLane(
                parkedItems: [.init(canonicalUID: "wide", measuredWidth: 100)],
                isNativeOverflowActive: true,
                referenceBudget: 300,
                seatedWidth: 180,
                competingUIDs: competing,
                display: builtIn,
                readGeneration: gen,
                requiredConfirmations: 3
            )
        }
        #expect(preCommit.trustedWidth(forCanonicalUID: "wide", on: builtIn.id) == 100)
        #expect(OverflowDeficits.budgetWidth(
            forMeasuredWidth: 2,
            trustedWidth: preCommit.trustedWidth(forCanonicalUID: "wide", on: builtIn.id)
        ) == 100)
        preCommit.pruneParkedLane(for: OverflowDeficits.Display(id: builtIn.id, width: 1728), competingUIDs: competing, isCompleteRead: true)
        #expect(preCommit.trustedWidth(forCanonicalUID: "wide", on: builtIn.id) == nil)

        // A generation gap restarts confirmation and drops stale pending trusted widths.
        var gapped = OverflowDeficits()
        _ = gapped.updateParkedLane(
            parkedItems: [.init(canonicalUID: "wide", measuredWidth: 159)],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 180,
            competingUIDs: competing,
            display: builtIn,
            readGeneration: 1,
            requiredConfirmations: 3
        )
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 1) == 159)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 2) == 159)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 3) == nil)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 2, allowPending: false) == nil)
        for gen: UInt64 in [4, 5, 6] {
            _ = gapped.updateParkedLane(
                parkedItems: [.init(canonicalUID: "wide", measuredWidth: 2)],
                isNativeOverflowActive: true,
                referenceBudget: 300,
                seatedWidth: 180,
                competingUIDs: competing,
                display: builtIn,
                readGeneration: gen,
                requiredConfirmations: 3
            )
        }
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id) == nil)
    }

    @Test("Third-read confirmation compares newly parked items against prior pending referenceBudget and defers single-read concealment")
    func thirdReadConfirmationComparesAgainstPendingReferenceBudget() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        let displayBounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let arrow = CGRect(x: 971, y: 1, width: 18, height: 30)
        let visibleCtrl = ItemsFixture.item("Thaw.ControlItem.Visible", bundle: "com.stonerl.Thaw", x: 1050, width: 30, windowID: 1)
        let hiddenCtrlUID = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let controlUIDs = ControlUIDs(visible: visibleCtrl.uniqueIdentifier, hidden: hiddenCtrlUID, alwaysHidden: nil)
        let itemAUID = "com.example.a:A"
        let itemBUID = "com.example.b:B"
        let itemCUID = "com.example.c:C"
        controller.authoredSections = [
            visibleCtrl.uniqueIdentifier: .visible,
            itemAUID: .visible,
            itemBUID: .visible,
            itemCUID: .visible,
        ]
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1080, width: 40, windowID: 2)
        let parkedB = ItemsFixture.item("B", bundle: "com.example.b", x: -1, width: 40, windowID: 2)
        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 80, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1120, width: 140, windowID: 4)
        var readRecord = BarReadRecord()

        func plan(_ visibleLive: [MenuBarItem]) -> LayoutSolver.NotchOverflowResult {
            readRecord.note(.init(hasFreshKnownInventory: true))
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: [arrow]
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: 282,
                geometricAvailableWidth: 282,
                overflowControlBounds: [arrow],
                isNativeOverflowActive: true,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier, itemBUID, itemAUID, itemCUID, hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return manager.planMacOS27Overflow(
                context: context,
                controller: controller,
                screens: [displayBounds],
                lastRead: readRecord
            )
        }

        // Reads 1 & 2: A parked, B & C seated. Pending uses referenceBudget (300) so nothing overflows.
        #expect(plan([seatedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        #expect(plan([seatedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        #expect(manager.overflowDeficits.hasPendingConfirmation)

        // Read 3: A hits 3 reads while B parks for the first time (effective budget would drop to 170 and
        // conceal both B and A). Baseline must use the prior pending referenceBudget (300, overflow [])
        // rather than geometric 282 (which would overflow B), so B is NOT concealed on its first observation.
        let read3 = plan([parkedB, parkedA, seatedC])
        #expect(read3.overflowUIDs.isEmpty)
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id] == nil)
        #expect(manager.overflowDeficits.hasPendingConfirmation)

        // Reads 4 & 5: if B remains parked alongside A across 3 consecutive reads (3, 4, 5), both
        // confirm together and conceal cleanly while keeping seated C Visible.
        #expect(plan([parkedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        let read5 = plan([parkedB, parkedA, seatedC])
        #expect(read5.overflowUIDs == [itemBUID, itemAUID])
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemBUID, itemAUID])

        // Recovery branch: if B recovers onto its seat after Read 3 while A stays parked in [B, A, C] order,
        // Read 5 reserves confirmed parked A instead of ejecting seated B alongside A.
        let recoveryManager = MenuBarItemManager()
        var recoveryRead = BarReadRecord()
        func planRecovery(_ visibleLive: [MenuBarItem]) -> LayoutSolver.NotchOverflowResult {
            recoveryRead.note(.init(hasFreshKnownInventory: true))
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: [arrow]
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: 282,
                geometricAvailableWidth: 282,
                overflowControlBounds: [arrow],
                isNativeOverflowActive: true,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier, itemBUID, itemAUID, itemCUID, hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return recoveryManager.planMacOS27Overflow(
                context: context,
                controller: controller,
                screens: [displayBounds],
                lastRead: recoveryRead
            )
        }
        #expect(planRecovery([seatedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        #expect(planRecovery([seatedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        #expect(planRecovery([parkedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        #expect(planRecovery([seatedB, parkedA, seatedC]).overflowUIDs.isEmpty)
        let recoveryRead5 = planRecovery([seatedB, parkedA, seatedC])
        #expect(recoveryRead5.overflowUIDs == [itemAUID])
        #expect(recoveryManager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])

        // Saved order [B, C, A]: reserving confirmed parked A keeps seated C and unconfirmed B visible
        // when remaining items fit; when unconfirmed B still exceeds the new budget, confirmation defers.
        let bcaManager = MenuBarItemManager()
        var bcaRead = BarReadRecord()
        func planBCA(_ visibleLive: [MenuBarItem], manager targetManager: MenuBarItemManager, read: inout BarReadRecord) -> LayoutSolver.NotchOverflowResult {
            read.note(.init(hasFreshKnownInventory: true))
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: [arrow]
            )
            let context = MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: 282,
                geometricAvailableWidth: 282,
                overflowControlBounds: [arrow],
                isNativeOverflowActive: true,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier, itemBUID, itemCUID, itemAUID, hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
            return targetManager.planMacOS27Overflow(
                context: context,
                controller: controller,
                screens: [displayBounds],
                lastRead: read
            )
        }
        #expect(planBCA([seatedB, seatedC, parkedA], manager: bcaManager, read: &bcaRead).overflowUIDs.isEmpty)
        #expect(planBCA([seatedB, seatedC, parkedA], manager: bcaManager, read: &bcaRead).overflowUIDs.isEmpty)
        let bcaRead3 = planBCA([parkedB, seatedC, parkedA], manager: bcaManager, read: &bcaRead)
        #expect(bcaRead3.overflowUIDs == [itemAUID])
        #expect(bcaManager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])

        let widerBManager = MenuBarItemManager()
        var widerBRead = BarReadRecord()
        let widerParkedB = ItemsFixture.item("B", bundle: "com.example.b", x: -1, width: 50, windowID: 2)
        #expect(planBCA([seatedB, seatedC, parkedA], manager: widerBManager, read: &widerBRead).overflowUIDs.isEmpty)
        #expect(planBCA([seatedB, seatedC, parkedA], manager: widerBManager, read: &widerBRead).overflowUIDs.isEmpty)
        let widerBRead3 = planBCA([widerParkedB, seatedC, parkedA], manager: widerBManager, read: &widerBRead)
        #expect(widerBRead3.overflowUIDs.isEmpty)
        #expect(widerBManager.overflowDeficits.parkedLanes[builtIn.id] == nil)
        #expect(widerBManager.overflowDeficits.hasPendingConfirmation)
    }

    @Test("Confirmed parked item conceals without ejecting a seated left neighbor and grouped rejection stays on referenceBudget")
    func confirmedParkedItemConcealsWithoutEjectingSeatedNeighborAndGroupedFallbackSparesSeated() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let arrow = CGRect(x: 971, y: 1, width: 18, height: 30)
        let visibleCtrl = ItemsFixture.item("Thaw.ControlItem.Visible", bundle: "com.stonerl.Thaw", x: 1050, width: 30, windowID: 1)
        let hiddenCtrlUID = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"
        let controlUIDs = ControlUIDs(visible: visibleCtrl.uniqueIdentifier, hidden: hiddenCtrlUID, alwaysHidden: nil)
        let itemBUID = "com.example.b:B"
        let itemAUID = "com.example.a:A"
        let itemCUID = "com.example.c:C"
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1080, width: 16, windowID: 2)
        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 100, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 154, windowID: 4)

        func makeContext(visibleLive: [MenuBarItem], arrowActive: Bool) -> MenuBarItemManager.OverflowPlanContext {
            let items = [visibleCtrl] + visibleLive
            var sectionMap = [visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue]
            var uidWidths: [String: CGFloat] = [visibleCtrl.uniqueIdentifier: visibleCtrl.bounds.width]
            for item in visibleLive {
                sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
                uidWidths[item.uniqueIdentifier] = item.bounds.width
            }
            let arrows = arrowActive ? [arrow] : []
            let geom: CGFloat = arrowActive ? 282 : 300
            let capacity = MenuBarCapacitySnapshot(
                displayID: builtIn.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: arrows
            )
            return MenuBarItemManager.OverflowPlanContext(
                display: builtIn,
                capacity: capacity,
                referenceBudget: 300,
                availableWidth: geom,
                geometricAvailableWidth: geom,
                overflowControlBounds: arrows,
                isNativeOverflowActive: arrowActive,
                usesCacheInventory: true,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl.bounds.width,
                desiredFiltered: [visibleCtrl.uniqueIdentifier, itemBUID, itemAUID, itemCUID, hiddenCtrlUID],
                unmanagedUIDs: [],
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: uidWidths.values.reduce(0, +),
                collapsedWidthCount: 0
            )
        }

        // Non-grouped [B(16), A(100), C(154)] with ref=300, geom=282: Read 3 conceals only A, holds
        // deficit 100, and keeps seated B and C Visible after the arrow disappears on Read 4.
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        controller.authoredSections = [
            visibleCtrl.uniqueIdentifier: .visible,
            itemBUID: .visible,
            itemAUID: .visible,
            itemCUID: .visible,
        ]
        var readRecord = BarReadRecord()
        for _ in 1 ... 2 {
            readRecord.note(.init(hasFreshKnownInventory: true))
            let pending = manager.planMacOS27Overflow(
                context: makeContext(visibleLive: [seatedB, parkedA, seatedC], arrowActive: true),
                controller: controller,
                screens: [displayBounds],
                lastRead: readRecord
            )
            #expect(pending.overflowUIDs.isEmpty)
        }
        readRecord.note(.init(hasFreshKnownInventory: true))
        let read3 = manager.planMacOS27Overflow(
            context: makeContext(visibleLive: [seatedB, parkedA, seatedC], arrowActive: true),
            controller: controller,
            screens: [displayBounds],
            lastRead: readRecord
        )
        #expect(read3.overflowUIDs == [itemAUID])
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 100)
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.failedUIDs == [itemAUID])

        controller.overflowHiddenIdentifiers = Set(read3.overflowUIDs)
        readRecord.note(.init(hasFreshKnownInventory: true))
        let read4 = manager.planMacOS27Overflow(
            context: makeContext(visibleLive: [seatedB, parkedA, seatedC], arrowActive: false),
            controller: controller,
            screens: [displayBounds],
            lastRead: readRecord
        )
        #expect(read4.overflowUIDs == [itemAUID])
        #expect(manager.overflowDeficits.parkedLanes[builtIn.id]?.width == 100)

        // Grouped {B(16), A(100)} cannot split A from seated B: seated rejection falls back using
        // referenceBudget (300) instead of arrow-reduced 282 so seated B is not concealed.
        let groupedManager = MenuBarItemManager()
        groupedManager.host.groupSet = {
            MenuBarItemGroupSet(groups: [
                MenuBarItemGroup(memberIdentifiers: [itemBUID, itemAUID]),
            ])
        }
        let groupedController = RecordingSectionController()
        groupedController.authoredSections = controller.authoredSections
        var groupedRead = BarReadRecord()
        for _ in 1 ... 3 {
            groupedRead.note(.init(hasFreshKnownInventory: true))
            let result = groupedManager.planMacOS27Overflow(
                context: makeContext(visibleLive: [seatedB, parkedA, seatedC], arrowActive: true),
                controller: groupedController,
                screens: [displayBounds],
                lastRead: groupedRead
            )
            #expect(result.overflowUIDs.isEmpty)
        }
        #expect(groupedManager.overflowDeficits.parkedLanes[builtIn.id] == nil)
        #expect(!groupedManager.overflowDeficits.hasPendingConfirmation)

        // Direct protectingSeatedItems check when all parked items are overflowed alongside a seated
        // neighbor: sparing B leaves [A] covering all parked items within budget (200 <= 282).
        let desired = [visibleCtrl.uniqueIdentifier, itemBUID, itemAUID, itemCUID, hiddenCtrlUID]
        let sectionMap = [
            visibleCtrl.uniqueIdentifier: MenuBarSection.Name.visible.rawValue,
            itemBUID: MenuBarSection.Name.visible.rawValue,
            itemAUID: MenuBarSection.Name.visible.rawValue,
            itemCUID: MenuBarSection.Name.visible.rawValue,
        ]
        let widths: [String: CGFloat] = [
            visibleCtrl.uniqueIdentifier: 30,
            itemBUID: 16,
            itemAUID: 100,
            itemCUID: 154,
        ]
        let rawGeom = LayoutSolver.planNotchOverflow(
            desiredFiltered: desired,
            unmanagedUIDs: [],
            controlUIDs: controlUIDs,
            sectionMap: sectionMap,
            uidWidths: widths,
            availableWidth: 282
        )
        #expect(rawGeom.overflowUIDs == [itemBUID, itemAUID])
        let sparedWithinBudget = MenuBarItemManager.protectingSeatedItems(
            in: rawGeom,
            seatedCanonicalUIDs: [itemBUID, itemCUID],
            parkedCanonicalUIDs: [itemAUID],
            groups: .empty,
            originalDesiredFiltered: desired,
            originalSectionMap: sectionMap,
            uidWidths: widths,
            budget: 282
        )
        #expect(sparedWithinBudget.sparedSeated == [itemBUID])
        #expect(sparedWithinBudget.result.overflowUIDs == [itemAUID])

        let overTightBudget = MenuBarItemManager.protectingSeatedItems(
            in: rawGeom,
            seatedCanonicalUIDs: [itemBUID, itemCUID],
            parkedCanonicalUIDs: [itemAUID],
            groups: .empty,
            originalDesiredFiltered: desired,
            originalSectionMap: sectionMap,
            uidWidths: widths,
            budget: 190
        )
        #expect(overTightBudget.sparedSeated.isEmpty)
        #expect(overTightBudget.result.overflowUIDs == [itemBUID, itemAUID])

        // Geometrically overflowed item A concealed on Read 1 ([B(16), A(100), C(174)], ref=300):
        // Read 2 sees A concealed (not parked), clears pending confirmation, and must still keep
        // only [A] concealed; Read 3 with A's AX width collapsed to 2 pt still charges trusted 100 pt.
        let geomManager = MenuBarItemManager()
        let geomController = RecordingSectionController()
        geomController.authoredSections = controller.authoredSections
        let widerC = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 174, windowID: 4)
        var geomRead = BarReadRecord()
        geomRead.note(.init(hasFreshKnownInventory: true))
        let geomRead1 = geomManager.planMacOS27Overflow(
            context: makeContext(visibleLive: [seatedB, parkedA, widerC], arrowActive: true),
            controller: geomController,
            screens: [displayBounds],
            lastRead: geomRead
        )
        #expect(geomRead1.overflowUIDs == [itemAUID])
        #expect(geomManager.overflowDeficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == 100)
        geomController.overflowHiddenIdentifiers = Set(geomRead1.overflowUIDs)
        geomRead.note(.init(hasFreshKnownInventory: true))
        let geomRead2 = geomManager.planMacOS27Overflow(
            context: makeContext(visibleLive: [seatedB, parkedA, widerC], arrowActive: false),
            controller: geomController,
            screens: [displayBounds],
            lastRead: geomRead
        )
        #expect(geomRead2.overflowUIDs == [itemAUID])
        #expect(!geomManager.overflowDeficits.hasPendingConfirmation)
        #expect(geomManager.overflowDeficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == 100)

        let collapsedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 2, windowID: 3)
        geomRead.note(.init(hasFreshKnownInventory: true))
        let trustedAWidth = geomManager.overflowDeficits.trustedWidth(
            forCanonicalUID: itemAUID,
            on: builtIn.id,
            readGeneration: geomRead.generation,
            allowPending: true
        )
        #expect(trustedAWidth == 100)
        let budgetedA = OverflowDeficits.budgetWidth(forMeasuredWidth: collapsedA.bounds.width, trustedWidth: trustedAWidth)
        #expect(budgetedA == 100)
        let read3Items = [visibleCtrl, seatedB, collapsedA, widerC]
        let read3Widths: [String: CGFloat] = [
            visibleCtrl.uniqueIdentifier: 30,
            itemBUID: 16,
            itemAUID: budgetedA,
            itemCUID: 174,
        ]
        let read3Context = MenuBarItemManager.OverflowPlanContext(
            display: builtIn,
            capacity: MenuBarCapacitySnapshot(displayID: builtIn.id, displayBounds: displayBounds, notchFrame: nil, applicationMenuFrame: nil, trailingBoundary: 1250, overflowControlBounds: []),
            referenceBudget: 300,
            availableWidth: 300,
            geometricAvailableWidth: 300,
            overflowControlBounds: [],
            isNativeOverflowActive: false,
            usesCacheInventory: true,
            items: read3Items,
            visibleLive: [seatedB, collapsedA, widerC],
            visibleControlWidth: 30,
            desiredFiltered: [visibleCtrl.uniqueIdentifier, itemBUID, itemAUID, itemCUID, hiddenCtrlUID],
            unmanagedUIDs: [],
            controlUIDs: controlUIDs,
            sectionMap: sectionMap,
            uidWidths: read3Widths,
            trailingLaneItemWidth: read3Widths.values.reduce(0, +),
            collapsedWidthCount: 1
        )
        let geomRead3 = geomManager.planMacOS27Overflow(
            context: read3Context,
            controller: geomController,
            screens: [displayBounds],
            lastRead: geomRead
        )
        #expect(geomRead3.overflowUIDs == [itemAUID])

        // Once C shrinks enough for A to fit again, A re-admits and its concealed trusted width clears.
        let smallerC = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 100, windowID: 4)
        geomRead.note(.init(hasFreshKnownInventory: true))
        let geomRead4 = geomManager.planMacOS27Overflow(
            context: makeContext(visibleLive: [seatedB, parkedA, smallerC], arrowActive: false),
            controller: geomController,
            screens: [displayBounds],
            lastRead: geomRead
        )
        #expect(geomRead4.overflowUIDs.isEmpty)
        #expect(geomManager.overflowDeficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == nil)

        // Newer concealed measurement (100 pt) takes precedence over an older parked width (24 pt)
        // when the item later collapses to 2 pt.
        let grownManager = MenuBarItemManager()
        let grownController = RecordingSectionController()
        grownController.authoredSections = controller.authoredSections
        let narrowParkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 24, windowID: 3)
        let wideC230 = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 230, windowID: 4)
        var grownRead = BarReadRecord()
        for _ in 1 ... 3 {
            grownRead.note(.init(hasFreshKnownInventory: true))
            _ = grownManager.planMacOS27Overflow(
                context: makeContext(visibleLive: [seatedB, narrowParkedA, wideC230], arrowActive: true),
                controller: grownController,
                screens: [displayBounds],
                lastRead: grownRead
            )
        }
        #expect(grownManager.overflowDeficits.parkedLanes[builtIn.id]?.width == 24)
        grownController.overflowHiddenIdentifiers = [itemAUID]
        grownRead.note(.init(hasFreshKnownInventory: true))
        let grownRead4 = grownManager.planMacOS27Overflow(
            context: makeContext(visibleLive: [seatedB, parkedA, widerC], arrowActive: false),
            controller: grownController,
            screens: [displayBounds],
            lastRead: grownRead
        )
        #expect(grownRead4.overflowUIDs == [itemAUID])
        #expect(grownManager.overflowDeficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == 100)
        grownRead.note(.init(hasFreshKnownInventory: true))
        let trustedAfterGrowth = grownManager.overflowDeficits.trustedWidth(
            forCanonicalUID: itemAUID,
            on: builtIn.id,
            readGeneration: grownRead.generation,
            allowPending: true
        )
        #expect(trustedAfterGrowth == 100)
        let grownRead5 = grownManager.planMacOS27Overflow(
            context: read3Context,
            controller: grownController,
            screens: [displayBounds],
            lastRead: grownRead
        )
        #expect(grownRead5.overflowUIDs == [itemAUID])
    }

    @Test("A cache-backed observation rebalance waits out a read that missed part of the bar, or a stale one during confirmation; fresh merged reads consume it")
    func stalePendingRebalanceDeferralAndFreshMergedConsumption() {
        func defers(cache: Bool = true, enforcing: Bool = false, _ read: BarReadRecord.Read, pending: Bool = false) -> Bool {
            var record = BarReadRecord()
            record.note(read)
            return MenuBarItemManager.shouldDeferStaleOverflowRebalance(usesCacheInventory: cache, permitsOrderEnforcement: enforcing, read: record, hasPendingConfirmation: pending)
        }
        let truncated = BarReadRecord.Read(hasFreshKnownInventory: false)
        let hungApp = BarReadRecord.Read(hasFreshKnownInventory: false, hasSteadyKnownInventory: true)
        #expect(defers(truncated))
        #expect(defers(.failedAttempt))
        #expect(!defers(hungApp), "one app that isn't answering doesn't stop overflow")
        #expect(defers(hungApp, pending: true), "a stale read would wipe the confirmation's count")
        #expect(!defers(.init(hasFreshKnownInventory: true), pending: true))
        #expect(!defers(.init(hasFreshKnownInventory: true, mergedWithOlderItems: true)))
        #expect(!defers(enforcing: true, truncated))
        #expect(!defers(cache: false, truncated))

        #expect(MenuBarItemManager.canConsumeDeferredOverflowRebalance(pending: true, hasFreshKnownInventory: true))
        #expect(!MenuBarItemManager.canConsumeDeferredOverflowRebalance(pending: true, hasFreshKnownInventory: false))
        #expect(!MenuBarItemManager.canConsumeDeferredOverflowRebalance(pending: false, hasFreshKnownInventory: true))
    }
}

@MainActor
@Suite("Notch occlusion deficit")
struct NotchOcclusionDeficitTests {
    private let nominal = OverflowDeficits.nominalStatusItemWidth

    @Test("A covered control withholds its width plus one item, and grows while still covered")
    func growsWhileCovered() throws {
        let first = try #require(OverflowDeficits.notchOcclusionDeficit(
            previous: nil,
            occludedControlWidth: 20,
            visibleUIDs: ["a", "b", "c"],
            overflowUIDs: []
        ))
        #expect(first.width == 20 + nominal)

        // The pass concealed "c"; membership counts it, so the deficit carries.
        let second = try #require(OverflowDeficits.notchOcclusionDeficit(
            previous: first,
            occludedControlWidth: 20,
            visibleUIDs: ["a", "b"],
            overflowUIDs: ["c"]
        ))
        #expect(second.width == first.width + 20 + nominal)
    }

    @Test("Once the icon clears the notch the deficit holds, so the concealed item is not re-admitted")
    func holdsAfterClearing() throws {
        let previous = (width: CGFloat(44), visibleUIDs: Set(["a", "b", "c"]))
        let held = try #require(OverflowDeficits.notchOcclusionDeficit(
            previous: previous,
            occludedControlWidth: 0,
            visibleUIDs: ["a", "b"],
            overflowUIDs: ["c"]
        ))
        #expect(held.width == 44)
    }

    @Test("An item arriving or leaving drops the deficit")
    func dropsOnMembershipChange() {
        let previous = (width: CGFloat(44), visibleUIDs: Set(["a", "b", "c"]))
        #expect(OverflowDeficits.notchOcclusionDeficit(
            previous: previous,
            occludedControlWidth: 0,
            visibleUIDs: ["a", "b"],
            overflowUIDs: []
        ) == nil)
    }

    @Test("The deficit is capped so a cover that never clears cannot empty the bar")
    func isCapped() throws {
        let previous = (width: OverflowDeficits.maximumNotchOcclusionDeficit, visibleUIDs: Set(["a"]))
        let capped = try #require(OverflowDeficits.notchOcclusionDeficit(
            previous: previous,
            occludedControlWidth: 20,
            visibleUIDs: ["a"],
            overflowUIDs: []
        ))
        #expect(capped.width == OverflowDeficits.maximumNotchOcclusionDeficit)
    }
}

@MainActor
@Suite("Parked lane deficit")
struct ParkedLaneDeficitTests {
    private let display = OverflowDeficits.Display(id: 1, width: 1512)

    // Field fixture: four Visible items parked at x == -1 despite 924 pt modeled capacity for 324 pt of items (175 pt seated).
    // A 320 pt per-item cap cannot absorb that modeled headroom.
    @Test("Parked items withhold the headroom above the confirmed seated footprint")
    func absorbsHeadroom() {
        var deficits = OverflowDeficits()
        let update = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: true,
            referenceBudget: 924,
            seatedWidth: 175,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        #expect(update.width == 749)
    }

    /// Field fixture: macOS left five Visible items (174 pt) off a notched bar the model already saw as over budget.
    @Test("When the model already sees the bar as too full, parked items withhold only the part above seated width")
    func countsNegativeHeadroom() {
        var deficits = OverflowDeficits()
        let update = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 276,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        #expect(update.width == 24)

        var overSeated = OverflowDeficits()
        let none = overSeated.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: true,
            referenceBudget: 300,
            seatedWidth: 354,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        #expect(none.width == nil, "the model already conceals more than macOS left off")
    }

    @Test("Once the parked items are concealed the deficit carries, so they stay out")
    func carriesAfterConcealing() {
        var deficits = OverflowDeficits()
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: true,
            referenceBudget: 924,
            seatedWidth: 175,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        let held = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: true,
            referenceBudget: 924,
            seatedWidth: 175,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        #expect(held.width == 749)
    }

    @Test("Parked items without native overflow are not proof of a full bar")
    func ignoresParkedItemsWithoutNativeOverflow() {
        var deficits = OverflowDeficits()
        let update = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: false,
            referenceBudget: 924,
            seatedWidth: 175,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        #expect(update.width == nil)
    }

    @Test("A held deficit survives native overflow clearing")
    func carriesWithoutNativeOverflow() {
        var deficits = OverflowDeficits()
        _ = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: true,
            referenceBudget: 924,
            seatedWidth: 175,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        let held = deficits.updateParkedLane(
            parkedItems: [.init(canonicalUID: "p1", measuredWidth: 40)],
            isNativeOverflowActive: false,
            referenceBudget: 924,
            seatedWidth: 175,
            competingUIDs: ["s1", "p1"],
            display: display
        )
        #expect(held.width == 749)
    }

    @Test("A collapsed width falls back to nominal unless a trusted width was recorded")
    func collapsedWidthUsesTrustedOrNominal() {
        #expect(OverflowDeficits.budgetWidth(forMeasuredWidth: 2) == OverflowDeficits.nominalStatusItemWidth)
        #expect(OverflowDeficits.budgetWidth(forMeasuredWidth: 2, trustedWidth: 159) == 159)
        #expect(OverflowDeficits.budgetWidth(forMeasuredWidth: 68, trustedWidth: 159) == 68)
    }

    @Test("effectiveBudget takes the tighter of live geometry and held capacity without double-subtracting native chrome")
    func effectiveBudgetUsesMinWithoutDoubleCharging() {
        #expect(OverflowDeficits.effectiveBudget(
            geometricAvailable: 336,
            referenceBudget: 354,
            parkedDeficit: 233,
            notchDeficit: nil
        ) == 121)
        #expect(OverflowDeficits.effectiveBudget(
            geometricAvailable: 100,
            referenceBudget: 354,
            parkedDeficit: 233,
            notchDeficit: nil
        ) == 100)
        #expect(OverflowDeficits.effectiveBudget(
            geometricAvailable: 336,
            referenceBudget: 354,
            parkedDeficit: 233,
            notchDeficit: 44
        ) == 77)
        #expect(OverflowDeficits.effectiveBudget(
            geometricAvailable: 282,
            referenceBudget: 300,
            parkedDeficit: 120,
            notchDeficit: nil,
            confirmedSeatedWidth: 200
        ) == 200)
        #expect(OverflowDeficits.effectiveBudget(
            geometricAvailable: 190,
            referenceBudget: 300,
            parkedDeficit: 120,
            notchDeficit: nil,
            confirmedSeatedWidth: 200
        ) == 190)
        #expect(OverflowDeficits.effectiveBudget(
            geometricAvailable: 282,
            referenceBudget: 300,
            parkedDeficit: 120,
            notchDeficit: 44,
            confirmedSeatedWidth: 200
        ) == 156)
    }
}
