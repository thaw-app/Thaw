//
//  OverflowConfirmationGapTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// Field 22:57: iStat Menus and the Thaw icon were folded at launch, every pass found reads by other
/// work since the last one, and the arrow stayed until something else changed.
@Suite("Confirming a folded item while other work reads the bar")
struct OverflowConfirmationGapTests {
    private let display = OverflowDeficits.Display(id: 1, width: 1728)
    private let fresh = BarReadRecord.Read(hasFreshKnownInventory: true)

    /// Runs one pass after each group of reads, and returns the width the last one learned.
    private func learned(_ groups: [[BarReadRecord.Read]]) -> CGFloat? {
        var (record, deficits, width) = (BarReadRecord(), OverflowDeficits(), CGFloat?.none)
        for reads in groups {
            for read in reads { record.note(read) }
            width = deficits.updateParkedLane(
                parkedItems: [.init(canonicalUID: "cpu", measuredWidth: 66)], isNativeOverflowActive: true,
                referenceBudget: 412.5, seatedWidth: 259, competingUIDs: ["cpu"], display: display,
                isCompleteRead: false, hasFreshRead: record.hasFreshKnownInventory, readGeneration: record.generation,
                lastUnfreshGeneration: record.lastUnfreshGeneration, requiredConfirmations: 3
            ).width
        }
        return width
    }

    @Test("Good reads by other work between passes don't start the count over")
    func extraReads() {
        #expect(learned([[fresh], [fresh, fresh], [fresh, fresh, fresh]]) == 153.5)
    }

    @Test("Three passes are still needed, each with a read of its own")
    func threePasses() {
        #expect(learned([[fresh], [fresh, fresh]]) == nil)
        #expect(learned([[fresh], [], [], []]) == nil)
    }

    @Test("A bad read in between starts it over")
    func badRead() {
        #expect(learned([[fresh], [fresh], [.failedAttempt, fresh]]) == nil)
        #expect(learned([[fresh], [fresh], [.failedAttempt, fresh], [fresh], [fresh, fresh]]) == 153.5)
    }
}
