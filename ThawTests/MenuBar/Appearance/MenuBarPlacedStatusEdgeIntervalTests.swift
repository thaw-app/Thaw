//
//  MenuBarPlacedStatusEdgeIntervalTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw
@testable import ThawAXProvider

@MainActor
@Suite("Placed edge reads")
struct MenuBarPlacedStatusEdgeIntervalTests {
    @Test("Beside a notch the edge is read before the arrow's click target expires, and less often elsewhere")
    func interval() {
        let besideNotch = MenuBarPlacedStatusEdge.interval(besideNotch: true)
        #expect(besideNotch < MenuBarItemAXProvider.OverflowObservationMemo.placementLifetime)
        #expect(MenuBarPlacedStatusEdge.interval(besideNotch: false) > besideNotch)
    }
}
