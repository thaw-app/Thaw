//
//  OverflowReturningTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Items overflow handed back are not drawn at once, so until they are the bar's free room is not known.
@MainActor
@Suite("Overflow while items it handed back are still coming back")
struct OverflowReturningTests {
    private let item = ItemsFixture.item("back-a", bundle: "com.example.back-a", x: 1000, width: 2, windowID: 9801)
    private var uid: String { MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier) }

    @Test("A pass that hands everything back is remembered, though it conceals nothing by identifier")
    func plainHandBack() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        controller.overflowHiddenIdentifiers = [uid]
        let changed = RepairOrchestrator().writeNow(.overflowRebalance, cause: .cachePublished) { permit in
            manager.concealOverflow([], planned: [], controller: controller, permit: permit)
        }
        #expect(changed)
        #expect(controller.overflowHiddenIdentifiers.isEmpty)
        #expect(manager.overflowReturning == [uid])
    }

    @Test("A pass that began before a click made room does not give that room away")
    func roomMadeMeanwhile() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        controller.overflowHiddenIdentifiers = [uid]
        manager.overflowRevealRoom.added = [uid]
        _ = RepairOrchestrator().writeNow(.overflowRebalance, cause: .cachePublished) { permit in
            manager.concealOverflow([], planned: [], controller: controller, permit: permit)
        }
        #expect(controller.overflowHiddenIdentifiers == [uid])
        #expect(manager.overflowReturning.isEmpty)
    }

    @Test("A failed return stays held while the room is not known")
    func failedReturnStaysHeld() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        manager.host.isNativeHidingActive = { true }
        manager.host.sectionController = { controller }
        let display = OverflowDeficits.Display(id: 1, width: 1728)
        func reading(up: Bool, free: CGFloat?) -> OverflowStuckArrow.Reading {
            .init(isUp: up, headroom: 0, display: 1, displayWidth: 1728, freeRoom: free)
        }
        func pass(_ reading: OverflowStuckArrow.Reading) {
            manager.returnAnsweredByArrow([item], arrow: reading)
        }
        // The unit goes back on 60 measured points, and the arrow answers it.
        controller.overflowHiddenIdentifiers = [uid]
        pass(reading(up: false, free: 60))
        manager.noteOverflowReturns(planned: [], controller: controller)
        controller.overflowHiddenIdentifiers = []
        pass(reading(up: true, free: nil))

        let held = {
            manager.blockedNativeReturns(visibleLive: [item], concealed: [uid], display: display, reading: reading(up: false, free: nil))
        }
        #expect(held().isEmpty)
        controller.overflowHiddenIdentifiers = [uid, "com.example.back-b:b"]
        manager.setOverflowHidden([uid], controller: controller)
        #expect(held() == [item.uniqueIdentifier])
        let state: OverflowReturningState = manager.overflowPassState.part()
        state.cancelTasks()
    }

    @Test("A return made while the room was not known does not replace a measured memo")
    func measuredMemoIsKept() {
        let measured = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: 60, returnedWidth: 200)
        let unmeasured = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: nil, returnedWidth: 30)
        let newer = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: 80, returnedWidth: 40)
        #expect(OverflowFailedReturn.learned(unmeasured, over: measured)?.returnedWidth == CGFloat(200))
        #expect(OverflowFailedReturn.learned(nil, over: measured)?.returnedWidth == CGFloat(200))
        #expect(OverflowFailedReturn.learned(newer, over: measured)?.returnedWidth == CGFloat(40))
        #expect(OverflowFailedReturn.learned(unmeasured, over: nil)?.returnedWidth == CGFloat(30))
    }

    @Test("A read that was skipped, failed or missed an app is not taken for a new one")
    func skippedReadIsNotFresh() {
        var record = BarReadRecord()
        record.note(.init(hasFreshKnownInventory: true))
        let published = record.publishedGeneration
        #expect(!record.isFresh(since: published))
        record.note(.failedAttempt)
        #expect(!record.isFresh(since: published))
        record.note(.init(hasFreshKnownInventory: false))
        #expect(!record.isFresh(since: published))
        record.note(.init(hasFreshKnownInventory: true))
        #expect(record.isFresh(since: published))
    }

    @Test("The pass that measures again is asked for until one has measured, and not while items return")
    func asksUntilMeasured() async {
        let state = OverflowReturningState()
        // Handed back in the future: on a busy machine the first pass can run after the item stopped counting as returning.
        state.returning.note(before: ["com.example.back-a:a"], after: [], at: .now + .seconds(3600))
        var asked = 0
        state.ask(after: .zero, every: .milliseconds(5)) {
            asked += 1
            // A pass that still sees the item returning measured nothing.
            state.measured()
            if asked == 3 { state.returning.clear() }
            return true
        }
        // Bounded by turns and not by time, so a slow machine gets as long as it needs and asking which ends early still fails.
        for _ in 0 ..< 1000 where asked < 4 {
            try? await Task.sleep(for: .milliseconds(5))
        }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(asked == 4)
    }
}
