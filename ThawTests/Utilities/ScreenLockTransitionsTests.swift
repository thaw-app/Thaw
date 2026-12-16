//
//  ScreenLockTransitionsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// A repair the lock put off runs once, after the unlock.
struct ScreenLockTransitionsTests {
    @Test("A repair put off while locked is owed once the screen unlocks, and only once")
    func owedRepairRunsOnceAfterUnlock() {
        var transitions = ScreenLockTransitions()
        let locked = transitions.update(true)
        #expect(locked)
        transitions.putOffRepair()
        transitions.putOffRepair()
        let whileLocked = transitions.takeOwedRepair()
        #expect(!whileLocked)
        #expect(transitions.owesRepair, "the periodic tick asks this to notice the unlock")

        let unlocked = transitions.update(false)
        #expect(unlocked)
        let first = transitions.takeOwedRepair()
        let second = transitions.takeOwedRepair()
        #expect(first)
        #expect(!second)
        #expect(!transitions.owesRepair)
    }

    @Test("An unlock with nothing put off owes nothing")
    func nothingOwed() {
        var transitions = ScreenLockTransitions()
        _ = transitions.update(true)
        _ = transitions.update(false)
        let owed = transitions.takeOwedRepair()
        #expect(!owed)
    }
}
