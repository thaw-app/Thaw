//
//  OverflowNarrowerReturnTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// Field, 01:53: iStat Menus (213 pt) came back, the arrow answered, and the memo then held every
/// unit back, 1Password (20), Superwhisper (29) and Dropbox (24) included, with 246 pt free.
@Suite("A failed return holds back only units as wide as it")
struct OverflowNarrowerReturnTests {
    private static let memo = OverflowFailedReturn(
        display: 1, displayWidth: 1728,
        freeRoom: 246, concealedWidth: 73, pills: [], returnedWidth: 213
    )
    private static let reading = OverflowStuckArrow.Reading(isUp: false, headroom: 0, display: 1, displayWidth: 1728, freeRoom: 246)

    @Test("Without a unit the memo still holds as before")
    func holdsWithoutUnit() {
        #expect(Self.memo.blocks(reading: Self.reading, concealedWidth: 286))
    }

    @Test("Dropbox (24 pt) may come back after iStat (213 pt) failed")
    func narrowerUnitPasses() {
        #expect(!Self.memo.blocks(reading: Self.reading, concealedWidth: 286, unitWidth: 24))
    }

    @Test("iStat itself, or anything as wide, stays held")
    func asWideStaysHeld() {
        #expect(Self.memo.blocks(reading: Self.reading, concealedWidth: 286, unitWidth: 213))
        #expect(Self.memo.blocks(reading: Self.reading, concealedWidth: 286, unitWidth: 260))
    }

    @Test("A narrower unit that also fails lowers the limit, so the next must be narrower still")
    func limitOnlyFalls() {
        var second = Self.memo
        second.returnedWidth = 24
        #expect(second.blocks(reading: Self.reading, concealedWidth: 286, unitWidth: 24))
        #expect(!second.blocks(reading: Self.reading, concealedWidth: 286, unitWidth: 20))
    }

    @Test("A memo made before the width was kept holds every unit")
    func unknownWidthHoldsAll() {
        var old = Self.memo
        old.returnedWidth = .infinity
        #expect(old.blocks(reading: Self.reading, concealedWidth: 286, unitWidth: 20) == old.blocks(reading: Self.reading, concealedWidth: 286))
    }
}
