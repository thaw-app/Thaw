//
//  FrontAppLooksTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("When the menus are looked at beneath a cover")
struct FrontAppLooksTests {
    @Test("The menus are looked at when another app comes to the front, and twice more")
    func frontAppLooks() {
        let start = ContinuousClock.now
        var looks = FrontAppLooks(front: 1, at: start)
        let steps: [(pid_t, Int)] = [(1, 0), (1, 5000), (2, 6000), (2, 6100), (2, 6300), (2, 6900), (2, 7000), (2, 9000), (1, 9100)]
        let due = steps.map { looks.isDue(front: $0.0, at: start + .milliseconds($0.1)) }
        #expect(due == [false, false, true, false, true, false, true, false, true])
    }
}
