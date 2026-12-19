//
//  NativeRevealSeatsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("Native reveal seats")
struct NativeRevealSeatsTests {
    private func isParked(_ weight: Int) -> Bool { weight >= 100_000 }

    // Weights grow toward the left on this bar: Visible 814, Hidden divider 910, Always Hidden divider 1144.

    @Test("A hidden item already in its band is left alone")
    func insideBandIsLeftAlone() {
        let seat = NativeRevealSeats.bandSeat(weight: 990, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [1012, 968], ascending: false, isParked: isParked)
        #expect(seat == nil)
    }

    @Test("A hidden item on the visible side of Thaw's icon goes into the gap beside the divider")
    func outsideBandGoesBesideDivider() {
        let seat = NativeRevealSeats.bandSeat(weight: 476, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [1012, 968, 940], ascending: false, isParked: isParked)
        #expect(seat == 925)
    }

    @Test("With no other item in the band, the seat is one step beyond the divider")
    func emptyBandUsesStep() {
        let seat = NativeRevealSeats.bandSeat(weight: 476, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [], ascending: false, isParked: isParked)
        #expect(seat == 932)
    }

    @Test("A parked item is seated like one outside the band")
    func parkedIsSeated() {
        let seat = NativeRevealSeats.bandSeat(weight: 100_050, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [], ascending: false, isParked: isParked)
        #expect(seat == 932)
    }

    @Test("A hidden item beyond the Always Hidden divider comes back into the hidden band")
    func beyondFarDividerComesBack() {
        let seat = NativeRevealSeats.bandSeat(weight: 1300, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [1012], ascending: false, isParked: isParked)
        #expect(seat == 961)
    }

    @Test("An always-hidden item sits beyond the Always Hidden divider")
    func alwaysHiddenBeyondFarDivider() {
        #expect(NativeRevealSeats.bandSeat(weight: 1149, section: .alwaysHidden, divider: 910, farDivider: 1144, bandWeights: [], ascending: false, isParked: isParked) == nil)
        #expect(NativeRevealSeats.bandSeat(weight: 600, section: .alwaysHidden, divider: 910, farDivider: 1144, bandWeights: [], ascending: false, isParked: isParked) == 1166)
    }

    @Test("Visible items are never seated")
    func visibleIsNeverSeated() {
        #expect(NativeRevealSeats.bandSeat(weight: 5, section: .visible, divider: 910, farDivider: 1144, bandWeights: [], ascending: false, isParked: isParked) == nil)
    }

    @Test("The rules mirror when weights grow toward the right")
    func ascendingAxisMirrors() {
        #expect(NativeRevealSeats.bandSeat(weight: 1200, section: .hidden, divider: 910, farDivider: 700, bandWeights: [800], ascending: true, isParked: isParked) == 855)
        #expect(NativeRevealSeats.bandSeat(weight: 800, section: .hidden, divider: 910, farDivider: 700, bandWeights: [], ascending: true, isParked: isParked) == nil)
    }

    @Test("A seat never lands on a sibling's weight")
    func aFullGapGivesTheNextFreeWeight() {
        // 911 leaves no gap beside the divider and 932 holds the step out; 912 is the first free weight.
        let seat = NativeRevealSeats.bandSeat(weight: 476, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [911, 932], ascending: false, isParked: isParked)
        #expect(seat == 912)
    }

    @Test("Items seated one after another, as a reveal of a whole section does, all get their own weight")
    func aSectionSeatedInOnePassHasNoTies() {
        var band: [Int] = []
        for _ in 0 ..< 12 {
            let seat = NativeRevealSeats.bandSeat(weight: 476, section: .hidden, divider: 910, farDivider: 1144, bandWeights: band, ascending: false, isParked: isParked)
            band.append(seat ?? 910)
        }
        #expect(Set(band).count == 12)
        #expect(band.allSatisfy { $0 > 910 && $0 < 1144 })
    }

    @Test("A band with no weight between its dividers is left as it is")
    func aBandWithNoRoomIsNotSeated() {
        let seat = NativeRevealSeats.bandSeat(weight: 476, section: .hidden, divider: 910, farDivider: 911, bandWeights: [], ascending: false, isParked: isParked)
        #expect(seat == nil)
    }

    @Test
    func aStrandedAlwaysHiddenDividerDoesNotInvertTheBand() {
        // Descending axis: the hidden band is above 910. The Always Hidden divider's row at 800 sits
        // on the visible side, so it bounds nothing; the seat goes beside the Hidden divider.
        let seat = NativeRevealSeats.bandSeat(
            weight: 300, section: .hidden, divider: 910, farDivider: 800, bandWeights: [], ascending: false, isParked: { _ in false }
        )
        #expect(seat == 932)
        // Both sections share that band until the divider is back, so an always-hidden item seated
        // in the same pass keeps clear of the hidden one at 932.
        let next = NativeRevealSeats.bandSeat(
            weight: 300, section: .alwaysHidden, divider: 910, farDivider: 800, bandWeights: [932], ascending: false, isParked: { _ in false }
        )
        #expect(next == 921)
    }

    @Test("Rows outside the band are not measured against")
    func rowsOutsideTheBandAreIgnored() {
        // 905 is a visible item's row and 1200 an always-hidden one's; only 950 is in the hidden band.
        let seat = NativeRevealSeats.bandSeat(weight: 476, section: .hidden, divider: 910, farDivider: 1144, bandWeights: [905, 950, 1200], ascending: false, isParked: isParked)
        #expect(seat == 930)
    }
}
