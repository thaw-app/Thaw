//
//  WorkshopFeedbackTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// What the desktop under the stage's bar says.
@Suite("Workshop feedback")
struct WorkshopFeedbackTests {
    @Test("Section names sit on either side of the boundary they share, and a narrow run pushes the next name left")
    func runLabels() {
        #expect(WorkshopRunLabels.minXs(runs: [(.hidden, 228 ... 272), (.visible, 272 ... 392)], widths: [40, 44]) == [226, 278])
        let narrow = WorkshopRunLabels.minXs(runs: [(.alwaysHidden, 100 ... 200), (.hidden, 200 ... 210), (.visible, 210 ... 392)], widths: [70, 44, 40])
        #expect(narrow == [86, 160, 216])
    }
}
