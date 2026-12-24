//
//  LastPressTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// A press on the still that is passed on as a click must still be what the user wants.
@Suite("A press passed on late")
struct LastPressTests {
    @Test("Passed on while recent and nothing was pressed since", arguments: [
        (2.1, 2.1, true), (2.1, 2.0, true), (2.1, 0.8, false), (6, 6, false),
    ] as [(TimeInterval, TimeInterval, Bool)])
    func lastPress(age: TimeInterval, sinceLatest: TimeInterval, isLast: Bool) {
        #expect(BarPointer.isLastPress(age: age, sinceLatest: sinceLatest) == isLast)
    }
}
