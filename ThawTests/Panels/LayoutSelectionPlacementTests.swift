//
//  LayoutSelectionPlacementTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

struct LayoutSelectionPlacementTests {
    @Test("A drop lands after the nearest unselected item before it, or at the start")
    func dropPlacement() {
        let order = ["a", "b", "c", "d"]
        #expect(LayoutSelection.placement(insertingAt: 2, in: order, selected: ["x"]) == .after("b"))
        #expect(LayoutSelection.placement(insertingAt: 2, in: order, selected: ["b"]) == .after("a"))
        #expect(LayoutSelection.placement(insertingAt: 2, in: order, selected: ["a", "b"]) == .start)
        #expect(LayoutSelection.placement(insertingAt: 0, in: order, selected: []) == .start)
        #expect(LayoutSelection.placement(insertingAt: 9, in: order, selected: []) == .after("d"))
        #expect(LayoutSelection.placement(insertingAt: -1, in: order, selected: []) == .start)
    }
}
