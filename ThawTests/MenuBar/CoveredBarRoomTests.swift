//
//  CoveredBarRoomTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Room made for a hidden item, and the items on their way back into it.
@MainActor
@Suite("Room the covered bar owns")
struct CoveredBarRoomTests {
    private let capacity = MenuBarCapacitySnapshot(
        displayID: 1, displayBounds: CGRect(x: 0, y: 0, width: 1728, height: 1117), notchFrame: CGRect(x: 771.5, y: 0, width: 185, height: 32),
        applicationMenuFrame: CGRect(x: 0, y: 0, width: 354, height: 24), trailingBoundary: 1728, overflowControlBounds: []
    )

    @Test("Room the cover owns has no timer, outlives overflow being turned off, and comes back in one step")
    func roomOwnedByCover() async {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        let store = manager.overflowRevealRoom
        #expect(!store.survivesReset && !store.blocks(.externalChange))
        store.isOwnedByCover = true
        store.added = ["com.example.one:a"]
        manager.setOverflowHidden(["com.example.one:a", "com.example.two:b"], controller: controller)
        #expect(store.survivesReset && store.blocks(.externalChange) && store.restore == nil)
        manager.overflowPassState.reset()
        #expect(manager.overflowRevealRoom === store)
        await manager.returnRevealRoomNow(controller: controller)
        #expect(controller.overflowHiddenIdentifiers == ["com.example.two:b"])
        #expect(store.added.isEmpty && !store.isOwnedByCover && !store.survivesReset)
    }

    /// Field 03:47: 2.7 seconds after five apps were handed back their places read as 291 points free.
    @Test("Free room is not known while items handed back may still be missing from the bar")
    func noRoomWhileItemsReturn() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        let drawn = ItemsFixture.item("slack-pill", bundle: "com.example.slack-pill", x: 1271.5, width: 30, windowID: 9301)
        let free = {
            manager.overflowArrowReading(isUp: false, arrowFree: 400, widths: [:], items: [drawn], capacity: capacity, concealed: []).freeRoom
        }
        #expect(free() == CGFloat(291))
        manager.setOverflowHidden(["com.example.one:a", "com.example.two:b"], controller: controller)
        #expect(free() == CGFloat(291))
        manager.setOverflowHidden(["com.example.two:b"], controller: controller)
        #expect(controller.overflowHiddenIdentifiers == ["com.example.two:b"])
        #expect(manager.overflowReturning == ["com.example.one:a"])
        #expect(free() == nil)
        // Seen in place, a click may use the room it reads. The pass, which measures from the cache, still waits.
        #expect(manager.overflowReturningUndrawn == ["com.example.one:a"])
        manager.overflowItemsAreDrawn()
        #expect(manager.overflowReturningUndrawn.isEmpty)
        #expect(free() == nil)
        manager.setOverflowHidden([], controller: controller)
        #expect(manager.overflowReturningUndrawn == ["com.example.one:a", "com.example.two:b"])
    }

    @Test("Room made for one app is enough for the next only when that one needs no more")
    func widerAppNeedsMoreRoom() {
        let store = MenuBarItemManager().overflowRevealRoom
        store.isOwnedByCover = true
        #expect(!store.hasRoom(for: 40))
        store.added = ["com.example.one:a"]
        store.need = 40
        #expect(store.hasRoom(for: 40))
        #expect(!store.hasRoom(for: 180))
        store.isOwnedByCover = false
        #expect(store.hasRoom(for: 180), "a click keeps the room it has")
    }

    @Test("A wider app opened next switches off only what the room already made leaves short")
    func widerAppCountsRoomAlreadyMade() {
        let store = MenuBarItemManager().overflowRevealRoom
        let widths: [String: CGFloat] = ["com.example.one": 60, "com.example.two": 50, "com.example.three": 200]
        #expect(store.knownFree(widths: widths) == nil)
        store.knownFree = 20
        store.added = ["com.example.one:a", "com.example.one:b"]
        let free = store.knownFree(widths: widths) ?? 0
        let off = RevealRoomPlan.switchedOff(
            drawnVisible: ["com.example.one:a", "com.example.one:b", "com.example.two:a", "com.example.three:a"],
            clickedApp: "com.example.clicked", concealed: store.added,
            room: .init(need: 120, free: free, arrowUp: false, widths: widths)
        )
        #expect(off == ["com.example.two:a"])
    }

    @Test("A click takes the cover's room over, and only then does it wait for the item")
    func roomHandedToClick() {
        let manager = MenuBarItemManager()
        let store = manager.overflowRevealRoom
        let item = ItemsFixture.item("clicked", bundle: "com.example.clicked", x: 1200, width: 30, windowID: 9302)
        store.isOwnedByCover = true
        store.added = ["com.example.one:a"]
        manager.handRevealRoom(to: item, controller: RecordingSectionController())
        #expect(!store.isOwnedByCover && store.held.count == 1 && store.restore != nil)
        store.restore?.cancel()
    }
}
