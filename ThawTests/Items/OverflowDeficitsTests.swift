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

    private let itemAUID = "com.example.a:A"
    private let itemBUID = "com.example.b:B"
    private let itemCUID = "com.example.c:C"

    /// Thaw's Visible control under its bundle identifier, seated further left than the bench's own.
    private let namedControl = ItemsFixture.item("Thaw.ControlItem.Visible", bundle: "com.stonerl.Thaw", x: 1050, width: 30)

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

        let found = deficits.pass(["p1": 32, "p2": 38], budget: 400, seated: 230, competing: ["s1", "p1", "p2"])
        let expected: CGFloat = 170
        #expect(found == .init(width: expected, previousWidth: nil))

        let held = deficits.pass(overflowing: false, budget: 400, seated: 230, competing: ["s1", "p1", "p2"])
        #expect(held == .init(width: expected, previousWidth: expected))
        #expect(!held.changed)
    }

    /// macOS left two of 16 Visible items (29.5 pt each, 59 pt total) off a bar the model
    /// gave 54.5 pt of headroom: 630.5 pt of room for 576 pt of items (517 pt seated).
    private func learnedShortfall() -> OverflowDeficits {
        var deficits = OverflowDeficits()
        deficits.pass(["p1": 29.5, "p2": 29.5], budget: 630.5, seated: 517, competing: ["s1", "s2", "p1", "p2"])
        return deficits
    }

    @Test("A learned shortfall survives an item leaving Visible")
    func shortfallSurvivesAnItemLeaving() {
        var deficits = learnedShortfall()

        // Non-failed seated item s2 left Visible while failed items p1 and p2 remain competing.
        let update = deficits.pass(overflowing: false, budget: 637.5, seated: 517, competing: ["s1", "p1", "p2"])

        #expect(update == .init(width: 113.5, previousWidth: 113.5))
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["p1", "p2"])

        // One of the two failed items (p2) leaves Visible: shortfall remains held for p1.
        let partialDeparture = deficits.pass(overflowing: false, budget: 637.5, seated: 517, competing: ["s1", "p1"])
        #expect(partialDeparture == .init(width: 113.5, previousWidth: 113.5))
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["p1"])

        // Once the last failed item (p1) leaves Visible on a complete read, the shortfall clears.
        let allFailedGone = deficits.pass(overflowing: false, budget: 637.5, seated: 517, competing: ["s1"])
        #expect(allFailedGone == .init(width: nil, previousWidth: 113.5))
        #expect(deficits.parkedLanes[builtIn.id] == nil)
    }

    @Test("A learned shortfall survives an item arriving in Visible")
    func shortfallSurvivesAnItemArriving() {
        var deficits = learnedShortfall()

        // A 30 pt app arrived: 630.5 pt of room for 606 pt of items (517 pt seated).
        let update = deficits.pass(overflowing: false, budget: 630.5, seated: 517, competing: ["s1", "s2", "p1", "p2", "a1"])

        #expect(update == .init(width: 113.5, previousWidth: 113.5))
    }

    @Test("A learned shortfall is dropped when its display changes width")
    func shortfallDropsWhenTheDisplayWidthChanges() {
        var deficits = learnedShortfall()

        let update = deficits.pass(
            overflowing: false, budget: 637.5, seated: 517, competing: ["s1", "p1", "p2"], on: .init(id: 1, width: 1800)
        )

        #expect(update == .init(width: nil, previousWidth: 113.5))
    }

    @Test("A shortfall learned on one display is not withheld on another")
    func shortfallIsNotWithheldOnAnotherDisplay() {
        var deficits = learnedShortfall()

        let update = deficits.pass(
            overflowing: false, budget: 1200, seated: 517, competing: ["s1", "p1", "p2"], on: .init(id: 2, width: 1512)
        )

        #expect(update.width == nil)
    }

    @Test("Each display keeps its own shortfall while the menu bar moves between them")
    func shortfallIsKeptPerDisplay() {
        var deficits = learnedShortfall()
        deficits.pass(
            overflowing: false, budget: 1200, seated: 517, competing: ["s1", "p1", "p2"], on: .init(id: 2, width: 2560)
        )

        let update = deficits.pass(overflowing: false, budget: 630.5, seated: 517, competing: ["s1", "p1", "p2"])

        #expect(update.width == 113.5)
    }

    @Test("The two deficits are held apart")
    func deficitsAreIndependent() {
        var deficits = OverflowDeficits()
        _ = deficits.updateNotchOcclusion(occludedControlWidth: 20, visibleUIDs: ["a", "b"], overflowUIDs: [])

        let parked = deficits.pass(budget: 500, seated: 200, competing: ["a", "b"])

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

        let learned = deficits.pass([wide: 159], budget: referenceBudget, seated: seatedWidth, competing: [wide, medium, wifi])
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
        let cleared = deficits.pass(overflowing: false, budget: referenceBudget, seated: seatedWidth, competing: [medium, wifi])
        #expect(cleared == .init(width: nil, previousWidth: 233))
        #expect(deficits.parkedLanes.isEmpty)
    }

    @Test("A wider seated observation on a settled, non-overflowing bar relaxes an excessive shortfall")
    func widerSeatedObservationRelaxesShortfall() {
        var deficits = OverflowDeficits()
        let competing: Set = ["wide", "medium", "wifi"]
        deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing)
        #expect(deficits.parkedLanes[builtIn.id]?.width == 233)

        let relaxed = deficits.pass(overflowing: false, budget: 354, seated: 180, competing: competing)
        #expect(relaxed == .init(width: 174, previousWidth: 233))

        let fullyCleared = deficits.pass(overflowing: false, budget: 354, seated: 360, competing: competing)
        #expect(fullyCleared == .init(width: nil, previousWidth: 174))
    }

    @Test("Persistent parked-lane learning waits for three distinct complete reads and ignores transient reflows")
    func confirmationRequiresDistinctCompleteReads() {
        var deficits = OverflowDeficits()
        let competing: Set = ["wide", "medium"]

        // Read 1: pending.
        let read1 = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: 10)
        #expect(read1 == .init(width: nil, previousWidth: nil, isPendingConfirmation: true))
        #expect(deficits.hasPendingConfirmation)

        // Incomplete read clears pending and commits nothing.
        let partial = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, complete: false, generation: 11)
        #expect(partial == .init(width: nil, previousWidth: nil, isPendingConfirmation: false))
        #expect(!deficits.hasPendingConfirmation)

        // Three distinct complete reads confirm and commit.
        for gen: UInt64 in [12, 13] {
            let pending = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: gen)
            #expect(pending.isPendingConfirmation)
            #expect(pending.width == nil)
        }
        let confirmed = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: 14)
        #expect(confirmed == .init(width: 233, previousWidth: nil, isPendingConfirmation: false))
        #expect(!deficits.hasPendingConfirmation)
    }

    @Test("Fresh merged scans still confirm parking when macOS folds Thaw's icon behind its arrow, without dropping held items")
    func freshMergedScanConfirmsParkingWithoutDroppingHeldShortfall() {
        var deficits = OverflowDeficits()
        let competing: Set = ["wide", "medium", "wifi"]

        for gen: UInt64 in [20, 21] {
            let pending = deficits.pass(
                ["wide": 159], budget: 308, seated: 121, competing: competing, complete: false, fresh: true, generation: gen
            )
            #expect(pending.isPendingConfirmation)
            #expect(pending.width == nil)
        }
        let confirmed = deficits.pass(
            ["wide": 159], budget: 308, seated: 121, competing: competing, complete: false, fresh: true, generation: 22
        )
        #expect(confirmed == .init(width: 187, previousWidth: nil, isPendingConfirmation: false))

        // An incomplete merged scan must not falsely invalidate the learned shortfall even if competingUIDs is partial.
        let preserved = deficits.pass(
            overflowing: false, budget: 308, seated: 121, competing: ["medium", "wifi"], complete: false, fresh: true, generation: 23
        )
        #expect(preserved == .init(width: 187, previousWidth: 187))
    }

    @Test("Duplicate generations preserve progress so generations 10, 11, 11, 12 confirm on the third distinct read")
    func duplicateGenerationsAreIdempotent() {
        var deficits = OverflowDeficits()

        // The coalesced scan that repeats generation 11 must not clear the 2-read streak.
        for gen: UInt64 in [10, 11, 11] {
            let pending = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: ["wide", "medium"], generation: gen)
            #expect(pending.isPendingConfirmation && pending.width == nil)
        }

        let confirmed = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: ["wide", "medium"], generation: 12)
        #expect(!confirmed.isPendingConfirmation && confirmed.width == 233)
    }

    @Test("Switching displays invalidates pending confirmation and retry consumption is hard-bounded")
    func pendingConfirmationClearsOnDisplaySwitchAndCapsFollowUps() {
        var deficits = OverflowDeficits()

        deficits.pass(["wide": 159], budget: 354, seated: 121, competing: ["wide"], generation: 1)
        #expect(deficits.hasPendingConfirmation)

        // Active menu bar moves to another display without native overflow: old pending clears.
        deficits.pass(
            overflowing: false, budget: 1200, seated: 200, competing: ["wide"], on: .init(id: 2, width: 2560), generation: 2
        )
        #expect(!deficits.hasPendingConfirmation)

        // Start a fresh confirmation and verify follow-ups terminate at the hard cap.
        deficits.pass(["wide": 159], budget: 354, seated: 121, competing: ["wide"], generation: 3)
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
            let update = deficits.pass([uid: 60], budget: 354, seated: 121, competing: Set(sequence), generation: UInt64(10 + offset))
            #expect(update.isPendingConfirmation)
            #expect(update.width == nil)
        }
    }

    @Test("An item parked only on the final confirming read is not committed and cannot inflate the deficit")
    func expandingParkedSetCommitsOnlyPersistingIdentitiesAndMaxSeatedWidth() {
        var deficits = OverflowDeficits()
        let competing: Set = ["itemA", "itemB"]
        for gen: UInt64 in [10, 11] {
            let pending = deficits.pass(["itemA": 80], budget: 354, seated: 200, competing: competing, generation: gen)
            #expect(pending.isPendingConfirmation)
        }
        // Read 3 transiently adds itemB and lowers seatedWidth from 200 to 140.
        let third = deficits.pass(["itemA": 80, "itemB": 60], budget: 354, seated: 140, competing: competing, generation: 12)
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
            using: .init(
                seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedA)],
                parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(foldedItem)],
                groups: .empty,
                originalDesiredFiltered: desired,
                originalSectionMap: sectionMap
            )
        )
        #expect(protected.sparedSeated == [seatedA])
        #expect(protected.result.overflowUIDs.isEmpty)
        #expect(protected.result.updatedSectionMap[seatedA] == MenuBarSection.Name.visible.rawValue)

        // When no parked item exists (pure geometric overcommitment), seated items are not spared.
        let pureGeometric = MenuBarItemManager.protectingSeatedItems(
            in: raw,
            using: .init(
                seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedA)],
                parkedCanonicalUIDs: [],
                groups: .empty,
                originalDesiredFiltered: desired,
                originalSectionMap: sectionMap
            )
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
            using: .init(
                seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedS)],
                parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
                groups: .empty,
                originalDesiredFiltered: desiredWithAH,
                originalSectionMap: sectionMap,
                alwaysHiddenControlUID: ahCtrl
            )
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
            using: .init(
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
            using: .init(
                seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seatedS)],
                parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
                groups: .empty,
                originalDesiredFiltered: desiredNoAH,
                originalSectionMap: sectionMap
            )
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
            using: .init(
                seatedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(groupA)],
                parkedCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(parkedP)],
                groups: groupSet,
                originalDesiredFiltered: desiredGroup,
                originalSectionMap: groupSectionMap,
                alwaysHiddenControlUID: ahCtrl
            )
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
        deficits.pass(["wide": 159], budget: 354, seated: 121, competing: ["wide", "small", "medium"])
        #expect(deficits.parkedLanes[builtIn.id]?.width == 233)

        // Another item fails with a much smaller shortfall (40 pt < 233 pt).
        deficits.pass(["small": 30], budget: 354, seated: 314, competing: ["wide", "small", "medium"])
        #expect(deficits.parkedLanes[builtIn.id]?.failedUIDs == ["wide"])

        // Once the wide item leaves Visible, its 233 pt shortfall is released rather than held by "small".
        let cleared = deficits.pass(overflowing: false, budget: 354, seated: 121, competing: ["small", "medium"])
        #expect(cleared == .init(width: nil, previousWidth: 233))
    }

    @Test("Shrinking referenceBudget during confirmation commits the minimum per-read shortfall rather than zero")
    func shrinkingReferenceBudgetCommitsMinShortfall() {
        var deficits = OverflowDeficits()

        deficits.pass(["wide": 159], budget: 300, seated: 200, competing: ["wide", "medium"], generation: 1)
        deficits.pass(["wide": 159], budget: 180, seated: 100, competing: ["wide", "medium"], generation: 2)
        let confirmed = deficits.pass(["wide": 159], budget: 180, seated: 100, competing: ["wide", "medium"], generation: 3)
        #expect(confirmed == .init(width: 80, previousWidth: nil, isPendingConfirmation: false))
    }

    @Test("A skipped cache generation restarts parked confirmation instead of bridging an unseen read")
    func nonConsecutiveGenerationRestartsStreak() {
        var deficits = OverflowDeficits()
        let competing: Set = ["wide", "medium"]

        let r1 = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: 10)
        #expect(r1.isPendingConfirmation && r1.width == nil)

        // Generation 11 was never seen by the planner: generation 12 must restart at streak 1.
        let r2 = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: 12)
        #expect(r2.isPendingConfirmation && r2.width == nil)
        #expect(deficits.pendingParkedObservation?.consecutiveReads == 1)

        let r3 = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: 13)
        #expect(r3.isPendingConfirmation && r3.width == nil)

        let r4 = deficits.pass(["wide": 159], budget: 354, seated: 121, competing: competing, generation: 14)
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
        deficits.pass([itemA: 80], budget: 354, seated: 200, competing: [itemA, itemB], generation: 10)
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
        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 70, windowID: 2)
        let parkedB = ItemsFixture.item("B", bundle: "com.example.b", x: -1, width: 70, windowID: 3)
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)

        func makeBenchWithConfirmedDeficitForA() -> OverflowBench {
            let bench = OverflowBench()
            // Total visible width is 250 pt (30 + 70 + 70 + 80), fitting the 282 pt geometric budget.
            for read in 1 ... 3 {
                let result = bench.plan([parkedA, seatedB, seatedC], order: [itemAUID, itemBUID, itemCUID])
                if read < 3 {
                    #expect(result.overflowUIDs.isEmpty)
                    #expect(bench.lane == nil)
                } else {
                    #expect(result.overflowUIDs == [itemAUID])
                    #expect(bench.lane?.width == 120)
                    #expect(bench.lane?.failedUIDs == [itemAUID])
                    #expect(bench.deficits.pendingParkedObservation == nil)
                }
            }
            return bench
        }

        // Matrix case 1: [B, A] order with A concealed (still competing) and B newly parked.
        // Held lane-wide capacity (180 pt) conceals leftmost B while B enters pending confirmation.
        do {
            let bench = makeBenchWithConfirmedDeficitForA()
            bench.controller.overflowHiddenIdentifiers = [itemAUID]
            let read4 = bench.plan([parkedA, parkedB, seatedC], order: [itemBUID, itemAUID, itemCUID])
            #expect(read4.overflowUIDs == [itemBUID])
            #expect(bench.lane?.width == 120)
            #expect(bench.lane?.failedUIDs == [itemAUID])
            #expect(bench.deficits.pendingParkedObservation?.parkedUIDs == [itemBUID])
            #expect(bench.deficits.pendingParkedObservation?.consecutiveReads == 1)

            // Once A leaves Visible on a complete read, its 120 pt shortfall is released.
            bench.controller.overflowHiddenIdentifiers = []
            let read5 = bench.plan([seatedB, seatedC], order: [itemBUID, itemCUID], overflowing: false, available: 282)
            #expect(read5.overflowUIDs.isEmpty)
            #expect(bench.lane == nil)
            #expect(bench.deficits.pendingParkedObservation == nil)
        }

        // Matrix case 2: [A, B] order with A concealed (still competing) and B newly parked.
        // Held lane-wide capacity (180 pt) keeps B visible to A's right and conceals only A.
        do {
            let bench = makeBenchWithConfirmedDeficitForA()
            bench.controller.overflowHiddenIdentifiers = [itemAUID]
            let read4 = bench.plan([parkedA, parkedB, seatedC], order: [itemAUID, itemBUID, itemCUID])
            #expect(read4.overflowUIDs == [itemAUID])
            #expect(bench.lane?.width == 120)
            #expect(bench.lane?.failedUIDs == [itemAUID])
            #expect(bench.deficits.pendingParkedObservation?.parkedUIDs == [itemBUID])
            #expect(bench.deficits.pendingParkedObservation?.consecutiveReads == 1)
        }

        // Matrix case 3: [B, A] order with B confirmed seated while confirmed-failed A remains parked.
        // Reserving confirmed-failed A conceals only A instead of letting saved order eject seated B.
        do {
            let bench = makeBenchWithConfirmedDeficitForA()
            let read4 = bench.plan([parkedA, seatedB, seatedC], order: [itemBUID, itemAUID, itemCUID])
            #expect(read4.overflowUIDs == [itemAUID])
            #expect(bench.lane?.width == 120)
            #expect(bench.lane?.failedUIDs == [itemAUID])
            #expect(bench.deficits.pendingParkedObservation?.parkedUIDs == [itemAUID])
        }
    }

    @Test("Explicit non-Visible assignment prunes a failed item's deficit on an incomplete live profile rebalance")
    func explicitReassignmentPrunesDeficitOnIncompleteLiveRebalance() {
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
        let widerB = ItemsFixture.item("B", bundle: "com.example.b", x: 1000, width: 90, windowID: 3)

        func makeConfirmed() -> OverflowBench {
            let bench = OverflowBench()
            let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 100, windowID: 2)
            let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
            for _ in 1 ... 3 {
                bench.plan([parkedA, seatedB, seatedC], order: [itemAUID, itemBUID, itemCUID], available: 300)
            }
            #expect(bench.lane?.width == 120)
            #expect(bench.lane?.failedUIDs == [itemAUID])
            return bench
        }

        // Profile switches A to Hidden and leaves B(90) + C(80) + V(30) = 200 pt (> 180 pt held cap).
        // First live rebalance (fromCache: false) must discard A's deficit and keep B Visible.
        do {
            let bench = makeConfirmed()
            bench.controller.authoredSections[itemAUID] = .hidden
            bench.controller.sectionAssignment = [itemAUID: .hidden]
            let liveResult = bench.plan([widerB, seatedC], order: [itemBUID, itemCUID], overflowing: false, fromCache: false)
            #expect(liveResult.overflowUIDs.isEmpty)
            #expect(bench.lane == nil)
        }

        // Contrast: when A is merely missing from an incomplete live read without reassignment, keep its deficit.
        do {
            let bench = makeConfirmed()
            bench.plan([widerB, seatedC], order: [itemBUID, itemCUID], overflowing: false, fromCache: false)
            #expect(bench.lane?.width == 120)
            #expect(bench.lane?.failedUIDs == [itemAUID])
        }

        // Reassignment helper excludes items still competing live in Visible and clears pending confirmation.
        #expect(OverflowDeficits.reassignedOutOfVisibleUIDs(
            from: [itemAUID: .hidden, itemBUID: .alwaysHidden, itemCUID: .visible],
            competingUIDs: [itemBUID, itemCUID]
        ) == [itemAUID])

        var deficits = OverflowDeficits()
        deficits.pass(
            [itemAUID: 100, itemBUID: 70], budget: 300, seated: 180, competing: [itemAUID, itemBUID, itemCUID], generation: 1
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
        let bench = OverflowBench()
        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 90, windowID: 2)
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1020, width: 70, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1100, width: 80, windowID: 4)
        let savedOrder = [itemAUID, itemBUID, itemCUID]
        for _ in 1 ... 3 {
            bench.plan([parkedA, seatedB, seatedC], order: savedOrder)
        }
        #expect(bench.lane?.width == 120)

        // Read 4: A is concealed, native arrow stays active, and seated B widens from 70 to 90 pt
        // (seatedWidth = 200 pt > 180 pt held cap, still <= 282 pt geometric budget).
        // B must stay Visible while A stays concealed and the 120 pt deficit remains held.
        bench.controller.overflowHiddenIdentifiers = [itemAUID]
        let widerB = ItemsFixture.item("B", bundle: "com.example.b", x: 1000, width: 90, windowID: 3)
        let read4 = bench.plan([parkedA, widerB, seatedC], order: savedOrder)
        #expect(read4.overflowUIDs == [itemAUID])
        #expect(bench.lane?.width == 120)

        // Reversed saved order [B, A, C] must still keep previously concealed failed A in overflow
        // rather than re-admitting A and ejecting seated B.
        let reversedOrder = [itemBUID, itemAUID, itemCUID]
        let reversed = bench.plan([parkedA, widerB, seatedC], order: reversedOrder)
        #expect(reversed.overflowUIDs == [itemAUID])

        // When A's trusted width exceeds the remaining room after C (30 + 80 + 91 = 201 > 200),
        // the raw solver stops at A and overflows BOTH B and A; reserving concealed failed A must
        // still replan [B, C] cleanly so seated B stays Visible across consecutive reads.
        let widerA91 = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 91, windowID: 2)
        let reversed91 = bench.plan([widerA91, widerB, seatedC], order: reversedOrder)
        #expect(reversed91.overflowUIDs == [itemAUID])
        #expect(bench.controller.setOverflowHiddenIdentifiers(Set(reversed91.overflowUIDs)) == false)
        let reversed91FollowUp = bench.plan([widerA91, widerB, seatedC], order: reversedOrder)
        #expect(reversed91FollowUp.overflowUIDs == [itemAUID])

        // Ordinary [A, B, C] order with unmanaged seated B must also keep A concealed and B Visible.
        let unmanagedB = bench.plan([parkedA, widerB, seatedC], order: savedOrder, unmanaged: [itemBUID])
        #expect(unmanagedB.overflowUIDs == [itemAUID])

        // Tightening live geometric budget below seated width (170 < 200) must still overflow B as well as A.
        let geometricTight = bench.plan([parkedA, widerB, seatedC], order: reversedOrder, available: 170)
        #expect(geometricTight.overflowUIDs == [itemBUID, itemAUID])

        // Tight geometric budget with a newly parked item P must still not spare seated B past geometry.
        let itemPUID = "com.example.p:P"
        bench.controller.authoredSections[itemPUID] = .visible
        let parkedP = ItemsFixture.item("P", bundle: "com.example.p", x: -1, width: 50, windowID: 5)
        let narrowA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 50, windowID: 2)
        let geometricWithParkedP = bench.plan(
            [narrowA, widerB, parkedP, seatedC], order: [itemBUID, itemPUID, itemAUID, itemCUID], budget: 170, available: 170
        )
        #expect(geometricWithParkedP.overflowUIDs == [itemBUID, itemAUID])

        // Multiple previously concealed failures [A, D] must all be reserved when replanning [B, A, D, C].
        let itemDUID = "com.example.d:D"
        let multi = OverflowBench()
        multi.controller.authoredSections[itemDUID] = .visible
        let multiA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 60, windowID: 2)
        let multiD = ItemsFixture.item("D", bundle: "com.example.d", x: -1, width: 60, windowID: 6)
        for _ in 1 ... 3 {
            multi.plan([multiA, multiD, seatedB, seatedC], order: [itemAUID, itemDUID, itemBUID, itemCUID])
        }
        multi.controller.overflowHiddenIdentifiers = [itemAUID, itemDUID]
        let multiReversed = multi.plan([multiA, multiD, widerB, seatedC], order: [itemBUID, itemAUID, itemDUID, itemCUID])
        #expect(multiReversed.overflowUIDs == [itemAUID, itemDUID])

        // Read 5: B shrinks back to 70 pt while the arrow is still active; held deficit still keeps A out.
        let read5 = bench.plan([parkedA, seatedB, seatedC], order: savedOrder)
        #expect(read5.overflowUIDs == [itemAUID])
        #expect(bench.lane?.width == 120)

        // Read 6: an unfresh read does not lift the held floor with unverified seated widths.
        let read6 = bench.plan([parkedA, widerB, seatedC], order: savedOrder, fresh: false)
        #expect(read6.overflowUIDs == [itemAUID, itemBUID])
    }

    @Test("Confirming read retains non-collapsed trusted width from earlier confirming reads when final read collapses")
    func confirmingReadRetainsEarlierNonCollapsedTrustedWidth() {
        var deficits = OverflowDeficits()
        let competing: Set = ["s1", "wide"]

        for gen: UInt64 in 1 ... 2 {
            deficits.pass(["wide": 159], budget: 300, seated: 180, competing: competing, generation: gen)
        }
        // Read 3 confirms while AX collapses wide's measured width to a 2 pt sliver.
        let committed = deficits.pass(["wide": 2], budget: 300, seated: 180, competing: competing, generation: 3)
        #expect(committed.width == 120)
        #expect(deficits.trustedWidth(forCanonicalUID: "wide", on: builtIn.id) == 159)

        // Pending trusted width is already exposed before the 3rd read commits, so the confirming pass
        // charges 100 pt instead of 24 pt even if AX collapses on read 3 (and clears on display width change).
        var preCommit = OverflowDeficits()
        for gen: UInt64 in 1 ... 2 {
            preCommit.pass(["wide": 100], budget: 300, seated: 180, competing: competing, generation: gen)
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
        gapped.pass(["wide": 159], budget: 300, seated: 180, competing: competing, generation: 1)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 1) == 159)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 2) == 159)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 3) == nil)
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id, readGeneration: 2, allowPending: false) == nil)
        for gen: UInt64 in [4, 5, 6] {
            gapped.pass(["wide": 2], budget: 300, seated: 180, competing: competing, generation: gen)
        }
        #expect(gapped.trustedWidth(forCanonicalUID: "wide", on: builtIn.id) == nil)
    }

    @Test("Third-read confirmation compares newly parked items against prior pending referenceBudget and defers single-read concealment")
    func thirdReadConfirmationComparesAgainstPendingReferenceBudget() {
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1080, width: 40, windowID: 2)
        let parkedB = ItemsFixture.item("B", bundle: "com.example.b", x: -1, width: 40, windowID: 2)
        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 80, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1120, width: 140, windowID: 4)
        let bac = [itemBUID, itemAUID, itemCUID]
        let bench = OverflowBench(control: namedControl, arrowX: 971)

        // Reads 1 & 2: A parked, B & C seated. Pending uses referenceBudget (300) so nothing overflows.
        #expect(bench.plan([seatedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        #expect(bench.plan([seatedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        #expect(bench.deficits.hasPendingConfirmation)

        // Read 3: A hits 3 reads while B parks for the first time (effective budget would drop to 170 and
        // conceal both B and A). Baseline must use the prior pending referenceBudget (300, overflow [])
        // rather than geometric 282 (which would overflow B), so B is NOT concealed on its first observation.
        let read3 = bench.plan([parkedB, parkedA, seatedC], order: bac)
        #expect(read3.overflowUIDs.isEmpty)
        #expect(bench.lane == nil)
        #expect(bench.deficits.hasPendingConfirmation)

        // Reads 4 & 5: if B remains parked alongside A across 3 consecutive reads (3, 4, 5), both
        // confirm together and conceal cleanly while keeping seated C Visible.
        #expect(bench.plan([parkedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        let read5 = bench.plan([parkedB, parkedA, seatedC], order: bac)
        #expect(read5.overflowUIDs == [itemBUID, itemAUID])
        #expect(bench.lane?.failedUIDs == [itemBUID, itemAUID])

        // Recovery branch: if B recovers onto its seat after Read 3 while A stays parked in [B, A, C] order,
        // Read 5 reserves confirmed parked A instead of ejecting seated B alongside A.
        let recovery = OverflowBench(control: namedControl, arrowX: 971)
        #expect(recovery.plan([seatedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        #expect(recovery.plan([seatedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        #expect(recovery.plan([parkedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        #expect(recovery.plan([seatedB, parkedA, seatedC], order: bac).overflowUIDs.isEmpty)
        let recoveryRead5 = recovery.plan([seatedB, parkedA, seatedC], order: bac)
        #expect(recoveryRead5.overflowUIDs == [itemAUID])
        #expect(recovery.lane?.failedUIDs == [itemAUID])

        // Saved order [B, C, A]: reserving confirmed parked A keeps seated C and unconfirmed B visible
        // when remaining items fit; when unconfirmed B still exceeds the new budget, confirmation defers.
        let bca = [itemBUID, itemCUID, itemAUID]
        let bcaBench = OverflowBench(control: namedControl, arrowX: 971)
        #expect(bcaBench.plan([seatedB, seatedC, parkedA], order: bca).overflowUIDs.isEmpty)
        #expect(bcaBench.plan([seatedB, seatedC, parkedA], order: bca).overflowUIDs.isEmpty)
        let bcaRead3 = bcaBench.plan([parkedB, seatedC, parkedA], order: bca)
        #expect(bcaRead3.overflowUIDs == [itemAUID])
        #expect(bcaBench.lane?.failedUIDs == [itemAUID])

        let widerBBench = OverflowBench(control: namedControl, arrowX: 971)
        let widerParkedB = ItemsFixture.item("B", bundle: "com.example.b", x: -1, width: 50, windowID: 2)
        #expect(widerBBench.plan([seatedB, seatedC, parkedA], order: bca).overflowUIDs.isEmpty)
        #expect(widerBBench.plan([seatedB, seatedC, parkedA], order: bca).overflowUIDs.isEmpty)
        let widerBRead3 = widerBBench.plan([widerParkedB, seatedC, parkedA], order: bca)
        #expect(widerBRead3.overflowUIDs.isEmpty)
        #expect(widerBBench.lane == nil)
        #expect(widerBBench.deficits.hasPendingConfirmation)
    }

    @Test("Confirmed parked item conceals without ejecting a seated left neighbor and grouped rejection stays on referenceBudget")
    func confirmedParkedItemConcealsWithoutEjectingSeatedNeighborAndGroupedFallbackSparesSeated() {
        let seatedB = ItemsFixture.item("B", bundle: "com.example.b", x: 1080, width: 16, windowID: 2)
        let parkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 100, windowID: 3)
        let seatedC = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 154, windowID: 4)
        let order = [itemBUID, itemAUID, itemCUID]

        // Non-grouped [B(16), A(100), C(154)] with ref=300, geom=282: Read 3 conceals only A, holds
        // deficit 100, and keeps seated B and C Visible after the arrow disappears on Read 4.
        let bench = OverflowBench(control: namedControl, arrowX: 971)
        for _ in 1 ... 2 {
            let pending = bench.plan([seatedB, parkedA, seatedC], order: order)
            #expect(pending.overflowUIDs.isEmpty)
        }
        let read3 = bench.plan([seatedB, parkedA, seatedC], order: order)
        #expect(read3.overflowUIDs == [itemAUID])
        #expect(bench.lane?.width == 100)
        #expect(bench.lane?.failedUIDs == [itemAUID])

        bench.controller.overflowHiddenIdentifiers = Set(read3.overflowUIDs)
        let read4 = bench.plan([seatedB, parkedA, seatedC], order: order, overflowing: false)
        #expect(read4.overflowUIDs == [itemAUID])
        #expect(bench.lane?.width == 100)

        // Grouped {B(16), A(100)} cannot split A from seated B: seated rejection falls back using
        // referenceBudget (300) instead of arrow-reduced 282 so seated B is not concealed.
        let grouped = OverflowBench(control: namedControl, arrowX: 971)
        grouped.manager.host.groupSet = { [itemAUID, itemBUID] in
            MenuBarItemGroupSet(groups: [
                MenuBarItemGroup(memberIdentifiers: [itemBUID, itemAUID]),
            ])
        }
        for _ in 1 ... 3 {
            let result = grouped.plan([seatedB, parkedA, seatedC], order: order)
            #expect(result.overflowUIDs.isEmpty)
        }
        #expect(grouped.lane == nil)
        #expect(!grouped.deficits.hasPendingConfirmation)

        // Direct protectingSeatedItems check when all parked items are overflowed alongside a seated
        // neighbor: sparing B leaves [A] covering all parked items within budget (200 <= 282).
        let controlUID = bench.control.uniqueIdentifier
        let desired = [controlUID] + order + [OverflowBench.hiddenControlUID]
        let sectionMap = Dictionary(uniqueKeysWithValues: ([controlUID] + order).map { ($0, MenuBarSection.Name.visible.rawValue) })
        let widths: [String: CGFloat] = [controlUID: 30, itemBUID: 16, itemAUID: 100, itemCUID: 154]
        let rawGeom = LayoutSolver.planNotchOverflow(
            desiredFiltered: desired,
            unmanagedUIDs: [],
            controlUIDs: bench.controlUIDs,
            sectionMap: sectionMap,
            uidWidths: widths,
            availableWidth: 282
        )
        #expect(rawGeom.overflowUIDs == [itemBUID, itemAUID])
        let sparedWithinBudget = MenuBarItemManager.protectingSeatedItems(
            in: rawGeom,
            using: .init(
                seatedCanonicalUIDs: [itemBUID, itemCUID],
                parkedCanonicalUIDs: [itemAUID],
                groups: .empty,
                originalDesiredFiltered: desired,
                originalSectionMap: sectionMap,
                uidWidths: widths,
                budget: 282
            )
        )
        #expect(sparedWithinBudget.sparedSeated == [itemBUID])
        #expect(sparedWithinBudget.result.overflowUIDs == [itemAUID])

        let overTightBudget = MenuBarItemManager.protectingSeatedItems(
            in: rawGeom,
            using: .init(
                seatedCanonicalUIDs: [itemBUID, itemCUID],
                parkedCanonicalUIDs: [itemAUID],
                groups: .empty,
                originalDesiredFiltered: desired,
                originalSectionMap: sectionMap,
                uidWidths: widths,
                budget: 190
            )
        )
        #expect(overTightBudget.sparedSeated.isEmpty)
        #expect(overTightBudget.result.overflowUIDs == [itemBUID, itemAUID])

        // Geometrically overflowed item A concealed on Read 1 ([B(16), A(100), C(174)], ref=300):
        // Read 2 sees A concealed (not parked), clears pending confirmation, and must still keep
        // only [A] concealed; Read 3 with A's AX width collapsed to 2 pt still charges trusted 100 pt.
        let geom = OverflowBench(control: namedControl, arrowX: 971)
        let widerC = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 174, windowID: 4)
        let geomRead1 = geom.plan([seatedB, parkedA, widerC], order: order)
        #expect(geomRead1.overflowUIDs == [itemAUID])
        #expect(geom.deficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == 100)
        geom.controller.overflowHiddenIdentifiers = Set(geomRead1.overflowUIDs)
        let geomRead2 = geom.plan([seatedB, parkedA, widerC], order: order, overflowing: false)
        #expect(geomRead2.overflowUIDs == [itemAUID])
        #expect(!geom.deficits.hasPendingConfirmation)
        #expect(geom.deficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == 100)

        let collapsedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 2, windowID: 3)
        let trustedAWidth = geom.trustedWidthOnNextRead(of: itemAUID)
        #expect(trustedAWidth == 100)
        let budgetedA = OverflowDeficits.budgetWidth(forMeasuredWidth: collapsedA.bounds.width, trustedWidth: trustedAWidth)
        #expect(budgetedA == 100)
        let geomRead3 = geom.plan([seatedB, collapsedA, widerC], order: order, overflowing: false, collapsed: [itemAUID: budgetedA])
        #expect(geomRead3.overflowUIDs == [itemAUID])

        // Once C shrinks enough for A to fit again, A re-admits and its concealed trusted width clears.
        let smallerC = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 100, windowID: 4)
        let geomRead4 = geom.plan([seatedB, parkedA, smallerC], order: order, overflowing: false)
        #expect(geomRead4.overflowUIDs.isEmpty)
        #expect(geom.deficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == nil)

        // Newer concealed measurement (100 pt) takes precedence over an older parked width (24 pt)
        // when the item later collapses to 2 pt.
        let grown = OverflowBench(control: namedControl, arrowX: 971)
        let narrowParkedA = ItemsFixture.item("A", bundle: "com.example.a", x: -1, width: 24, windowID: 3)
        let wideC230 = ItemsFixture.item("C", bundle: "com.example.c", x: 1096, width: 230, windowID: 4)
        for _ in 1 ... 3 {
            grown.plan([seatedB, narrowParkedA, wideC230], order: order)
        }
        #expect(grown.lane?.width == 24)
        grown.controller.overflowHiddenIdentifiers = [itemAUID]
        let grownRead4 = grown.plan([seatedB, parkedA, widerC], order: order, overflowing: false)
        #expect(grownRead4.overflowUIDs == [itemAUID])
        #expect(grown.deficits.trustedWidth(forCanonicalUID: itemAUID, on: builtIn.id) == 100)
        #expect(grown.trustedWidthOnNextRead(of: itemAUID) == 100)
        let grownRead5 = grown.plan([seatedB, collapsedA, widerC], order: order, overflowing: false, collapsed: [itemAUID: budgetedA])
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
    func absorbsHeadroom() {
        var deficits = OverflowDeficits()
        let update = deficits.pass(["p1": 40], budget: 924, seated: 175, competing: ["s1", "p1"])
        #expect(update.width == 749)
    }

    /// Field fixture: macOS left five Visible items (174 pt) off a notched bar the model already saw as over budget.
    @Test("When the model already sees the bar as too full, parked items withhold only the part above seated width")
    func countsNegativeHeadroom() {
        var deficits = OverflowDeficits()
        let update = deficits.pass(["p1": 40], budget: 300, seated: 276, competing: ["s1", "p1"])
        #expect(update.width == 24)

        var overSeated = OverflowDeficits()
        let none = overSeated.pass(["p1": 40], budget: 300, seated: 354, competing: ["s1", "p1"])
        #expect(none.width == nil, "the model already conceals more than macOS left off")
    }

    @Test("Once the parked items are concealed the deficit carries, so they stay out")
    func carriesAfterConcealing() {
        var deficits = OverflowDeficits()
        deficits.pass(["p1": 40], budget: 924, seated: 175, competing: ["s1", "p1"])
        let held = deficits.pass(budget: 924, seated: 175, competing: ["s1", "p1"])
        #expect(held.width == 749)
    }

    @Test("Parked items without native overflow are not proof of a full bar")
    func ignoresParkedItemsWithoutNativeOverflow() {
        var deficits = OverflowDeficits()
        let update = deficits.pass(["p1": 40], overflowing: false, budget: 924, seated: 175, competing: ["s1", "p1"])
        #expect(update.width == nil)
    }

    @Test("A held deficit survives native overflow clearing")
    func carriesWithoutNativeOverflow() {
        var deficits = OverflowDeficits()
        deficits.pass(["p1": 40], budget: 924, seated: 175, competing: ["s1", "p1"])
        let held = deficits.pass(["p1": 40], overflowing: false, budget: 924, seated: 175, competing: ["s1", "p1"])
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

private extension OverflowDeficits {
    /// One parked-lane pass, on the built-in display unless told otherwise. `parked` gives each parked
    /// item's measured width. A read with a generation has to be confirmed three times.
    @discardableResult
    mutating func pass(
        _ parked: KeyValuePairs<String, CGFloat> = [:],
        overflowing: Bool = true,
        budget: CGFloat,
        seated: CGFloat,
        competing: Set<String>,
        on display: Display = Display(id: 1, width: 1512),
        complete: Bool = true,
        fresh: Bool? = nil,
        generation: UInt64? = nil
    ) -> Update {
        updateParkedLane(
            parkedItems: parked.map { ParkedItem(canonicalUID: $0.key, measuredWidth: $0.value) },
            isNativeOverflowActive: overflowing,
            referenceBudget: budget,
            seatedWidth: seated,
            competingUIDs: competing,
            display: display,
            isCompleteRead: complete,
            hasFreshRead: fresh,
            readGeneration: generation,
            requiredConfirmations: generation == nil ? 1 : 3
        )
    }
}

/// A manager, its section controller and its read record on a 1512 pt built-in display, with Thaw's
/// Visible control and items A, B and C authored in Visible.
@MainActor
private final class OverflowBench {
    static let hiddenControlUID = "com.stonerl.Thaw:Thaw.ControlItem.Hidden"

    let manager = MenuBarItemManager()
    let controller = RecordingSectionController()
    let control: MenuBarItem
    let controlUIDs: ControlUIDs
    private let arrow: CGRect
    private let display = OverflowDeficits.Display(id: 1, width: 1512)
    private var record = BarReadRecord()

    var deficits: OverflowDeficits {
        manager.overflowDeficits
    }

    var lane: OverflowDeficits.ParkedLaneRecord? {
        deficits.parkedLanes[display.id]
    }

    init(control: MenuBarItem? = nil, arrowX: CGFloat = 970) {
        let control = control ?? ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title, tag: .visibleControlItem, x: 1200, width: 30
        )
        self.control = control
        arrow = CGRect(x: arrowX, y: 1, width: 18, height: 30)
        controlUIDs = ControlUIDs(visible: control.uniqueIdentifier, hidden: Self.hiddenControlUID, alwaysHidden: nil)
        controller.authoredSections = [
            control.uniqueIdentifier: .visible,
            "com.example.a:A": .visible,
            "com.example.b:B": .visible,
            "com.example.c:C": .visible,
        ]
    }

    /// The width the next read would trust for an item, including one still being confirmed.
    func trustedWidthOnNextRead(of uid: String) -> CGFloat? {
        deficits.trustedWidth(forCanonicalUID: uid, on: display.id, readGeneration: record.generation + 1, allowPending: true)
    }

    /// Plans one read of the bar. macOS's arrow takes 18 pt of the 300 pt budget unless `available` says
    /// otherwise, `collapsed` gives the widths charged for items read as slivers, and a plan that is not
    /// from the cache has no read record.
    @discardableResult
    func plan(
        _ live: [MenuBarItem],
        order: [String],
        unmanaged: [String] = [],
        overflowing: Bool = true,
        budget: CGFloat = 300,
        available: CGFloat? = nil,
        collapsed: [String: CGFloat] = [:],
        fresh: Bool = true,
        fromCache: Bool = true
    ) -> LayoutSolver.NotchOverflowResult {
        if fromCache {
            record.note(.init(hasFreshKnownInventory: fresh))
        }
        let displayBounds = CGRect(x: 0, y: 0, width: display.width, height: 982)
        let items = [control] + live
        let arrows = overflowing ? [arrow] : []
        let room = available ?? (overflowing ? 282 : 300)
        let widths = Dictionary(uniqueKeysWithValues: items.map { ($0.uniqueIdentifier, $0.bounds.width) })
            .merging(collapsed) { _, charged in charged }
        let context = MenuBarItemManager.OverflowPlanContext(
            display: display,
            capacity: MenuBarCapacitySnapshot(
                displayID: display.id,
                displayBounds: displayBounds,
                notchFrame: nil,
                applicationMenuFrame: nil,
                trailingBoundary: 1250,
                overflowControlBounds: arrows
            ),
            referenceBudget: budget,
            availableWidth: room,
            geometricAvailableWidth: room,
            overflowControlBounds: arrows,
            isNativeOverflowActive: overflowing,
            usesCacheInventory: fromCache,
            items: items,
            visibleLive: live,
            visibleControlWidth: control.bounds.width,
            desiredFiltered: [control.uniqueIdentifier] + order + [Self.hiddenControlUID],
            unmanagedUIDs: unmanaged,
            controlUIDs: controlUIDs,
            sectionMap: widths.mapValues { _ in MenuBarSection.Name.visible.rawValue },
            uidWidths: widths,
            trailingLaneItemWidth: widths.values.reduce(0, +),
            collapsedWidthCount: collapsed.count
        )
        return manager.planMacOS27Overflow(
            context: context,
            controller: controller,
            screens: [displayBounds],
            lastRead: fromCache ? record : nil
        )
    }
}
