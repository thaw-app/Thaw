//
//  OverflowDeficitsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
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
            competingUIDs: ["s1", "p1", "p2"],
            display: builtIn
        )
    }

    @Test("A learned shortfall survives an item leaving Visible")
    func shortfallSurvivesAnItemLeaving() {
        var deficits = OverflowDeficits()
        learnShortfall(&deficits)

        // One non-failed app moved to Hidden: 637.5 pt of room, 517 pt still seated (demand 536 > 524).
        let update = deficits.updateParkedLane(
            parkedItems: [],
            isNativeOverflowActive: false,
            referenceBudget: 637.5,
            seatedWidth: 517,
            competingUIDs: ["s1", "p1", "p2"],
            display: builtIn
        )

        #expect(update == .init(width: 113.5, previousWidth: 113.5))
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
            parkedUIDs: [itemA, itemB],
            referenceBudget: 354,
            seatedWidth: 140,
            readGeneration: 12
        )
        #expect(deficits.pendingParkedObservation?.consecutiveReads == 1)
        #expect(deficits.pendingParkedObservation?.parkedUIDs == [itemA, itemB])
        #expect(deficits.pendingParkedObservation?.followUpCount == 2)
        #expect(deficits.pendingParkedObservation?.minShortfall == 214)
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
    // Field fixture: four Visible items parked at x == -1 despite 924 pt modeled capacity for 324 pt of items (175 pt seated).
    // A 320 pt per-item cap cannot absorb that modeled headroom.
    @Test("Parked items withhold the headroom above the confirmed seated footprint")
    func absorbsHeadroom() throws {
        let deficit = try #require(OverflowDeficits.parkedLaneDeficit(
            carried: 0,
            referenceBudget: 924,
            seatedWidth: 175,
            hasParkedItems: true,
            isNativeOverflowActive: true
        ))
        let expected: CGFloat = 749
        #expect(deficit == expected)
    }

    /// Field fixture: macOS left five Visible items (174 pt) off a notched bar the model already saw as over budget.
    @Test("When the model already sees the bar as too full, parked items withhold only the part above seated width")
    func countsNegativeHeadroom() throws {
        let deficit = try #require(OverflowDeficits.parkedLaneDeficit(
            carried: 0,
            referenceBudget: 300,
            seatedWidth: 276,
            hasParkedItems: true,
            isNativeOverflowActive: true
        ))
        #expect(deficit == 24)

        #expect(OverflowDeficits.parkedLaneDeficit(
            carried: 0,
            referenceBudget: 300,
            seatedWidth: 354,
            hasParkedItems: true,
            isNativeOverflowActive: true
        ) == nil, "the model already conceals more than macOS left off")
    }

    @Test("Once the parked items are concealed the deficit carries, so they stay out")
    func carriesAfterConcealing() throws {
        let held = try #require(OverflowDeficits.parkedLaneDeficit(
            carried: 749,
            referenceBudget: 924,
            seatedWidth: 175,
            hasParkedItems: false,
            isNativeOverflowActive: true
        ))
        #expect(held == 749)
    }

    @Test("Parked items without native overflow are not proof of a full bar")
    func ignoresParkedItemsWithoutNativeOverflow() {
        #expect(OverflowDeficits.parkedLaneDeficit(
            carried: 0,
            referenceBudget: 924,
            seatedWidth: 175,
            hasParkedItems: true,
            isNativeOverflowActive: false
        ) == nil)
    }

    @Test("A held deficit survives native overflow clearing")
    func carriesWithoutNativeOverflow() throws {
        let held = try #require(OverflowDeficits.parkedLaneDeficit(
            carried: 749,
            referenceBudget: 924,
            seatedWidth: 175,
            hasParkedItems: true,
            isNativeOverflowActive: false
        ))
        #expect(held == 749)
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
    }
}
