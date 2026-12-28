//
//  MenuPositionRepairTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// Positions of the Thaw icon as logged after display changes on macOS 26.
@Suite("Menu position repair")
struct MenuPositionRepairTests {
    @Test("A position left over from before the display change is off", arguments: [53, 158] as [CGFloat])
    func stalePositionIsOff(reported: CGFloat) {
        #expect(MenuPositionRepair.isOff(reportedMinX: reported, drawnMinX: 1782))
    }

    @Test("The usual difference of a point or two isn't", arguments: [1781, 1782, 1784] as [CGFloat])
    func currentPositionIsNotOff(reported: CGFloat) {
        #expect(!MenuPositionRepair.isOff(reportedMinX: reported, drawnMinX: 1782))
    }
}
