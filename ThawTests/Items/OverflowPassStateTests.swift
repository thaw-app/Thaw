//
//  OverflowPassStateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("What the overflow passes remember, per item manager")
struct OverflowPassStateTests {
    @Test("Two managers keep their own memory")
    func perManager() {
        let first = MenuBarItemManager()
        let second = MenuBarItemManager()
        first.returnStore.pills = ["pill"]
        #expect(second.returnStore.pills.isEmpty)
        #expect(first.returnStore !== second.returnStore)
    }

    @Test("A part is made once and handed back on every later ask")
    func partsPersist() {
        let state = OverflowPassState()
        let first: OverflowSlotStore = state.part()
        let again: OverflowSlotStore = state.part()
        #expect(first === again)
    }

    @Test("Turning overflow off forgets the deficits and the pass state, cancels scheduled passes, and keeps a Layout hold")
    func resetForgetsAll() {
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        manager.overflowDeficits.replaceParkedLane(width: 130, display: .init(id: 1, width: 1728))
        manager.returnStore.pills = ["pill"]
        manager.overflowArrangingHold.acquire()
        _ = manager.followingUpOverflowPass(changed: true, nativeOverflowActive: true)
        let scheduler: OverflowPassScheduler = manager.overflowPassState.part()
        let followUp = scheduler.followUp
        OverflowSlotReference.notePlanned(["com.example.one:Item-0"])

        manager.resetOverflowState()

        #expect(manager.overflowDeficits.parkedLanes.isEmpty)
        #expect(manager.returnStore.pills.isEmpty)
        #expect(followUp?.isCancelled == true)
        let fresh: OverflowPassScheduler = manager.overflowPassState.part()
        #expect(fresh !== scheduler)
        #expect(OverflowSlotReference.order.isEmpty)
        #expect(manager.overflowArrangingHold.isHeld)
        manager.overflowArrangingHold.relinquish()
        #expect(!manager.overflowArrangingHold.isHeld)
    }
}
