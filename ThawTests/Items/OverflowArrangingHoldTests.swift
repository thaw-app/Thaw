//
//  OverflowArrangingHoldTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Overflow holds still while Layout is edited under Native hiding")
struct OverflowArrangingHoldTests {
    @Test("Held while any holder remains, and one pass is asked for when the last lets go")
    func releasesOnceWhenTheLastHolderLetsGo() {
        let hold = OverflowArrangingHold()
        var passes = 0
        hold.configure { passes += 1 }

        hold.acquire()
        hold.acquire()
        #expect(hold.isHeld)
        hold.relinquish()
        #expect(hold.isHeld)
        #expect(passes == 0)
        hold.relinquish()
        #expect(!hold.isHeld)
        #expect(passes == 1)
    }

    @Test("Letting go with nothing held asks for nothing")
    func strayReleaseIsIgnored() {
        let hold = OverflowArrangingHold()
        var passes = 0
        hold.configure { passes += 1 }
        hold.relinquish()
        #expect(!hold.isHeld)
        #expect(passes == 0)
    }

    @Test("The hold stops observation and reorder passes, so the overflow switch and profiles still run")
    func onlyObservationWaits() {
        let hold = OverflowArrangingHold()
        #expect(!hold.blocks(.externalChange))
        hold.acquire()
        #expect(hold.blocks(.externalChange))
        #expect(!hold.blocks(.settingChange))
        #expect(!hold.blocks(.profileApply))
        #expect(hold.blocks(.userReorder))
        hold.relinquish()
    }

    @Test("The release pass observes, so it enforces no order")
    func releaseObserves() {
        #expect(OverflowArrangingHold.releaseReason == .externalChange)
        #expect(!OverflowArrangingHold.releaseReason.permitsOrderEnforcement)
    }

    @Test("What a drop moved is what left the order the rest kept")
    func moved() {
        #expect(OverflowArrangingHold.moved(from: ["a", "b", "c", "d"], to: ["b", "c", "a", "d"]) == ["a"])
        #expect(OverflowArrangingHold.moved(from: ["a", "b"], to: ["a", "new", "b"]) == ["new"])
        #expect(OverflowArrangingHold.moved(from: ["a", "b"], to: ["a", "b"]).isEmpty)
    }

    @Test("In Manual only the dropped item goes to its saved neighbor, and the rest stay as the bar has them")
    func orderToPlace() {
        #expect(OverflowArrangingHold.orderToPlace(bar: ["b", "a", "c"], saved: ["a", "b", "c"], dropped: ["c"]) == ["b", "c", "a"])
        #expect(OverflowArrangingHold.orderToPlace(bar: ["b", "a"], saved: ["away", "a", "b"], dropped: ["a"]) == ["away", "a", "b"])
        #expect(OverflowArrangingHold.orderToPlace(bar: ["a", "b", "c"], saved: ["a", "b", "c"], dropped: ["c"]) == nil)
        #expect(OverflowArrangingHold.orderToPlace(bar: ["a"], saved: ["a"], dropped: ["a"]) == nil)
    }

    @Test("The release places a drop made in Manual, unless the order was changed since")
    func releaseIsUserEdit() {
        func isEdit(owed: [String]? = ["a", "b"], saved: [String] = ["a", "b"], isPending: Bool = true, manual: Bool = true, native: Bool = true) -> Bool {
            OverflowArrangingHold.releaseIsUserEdit(owed: owed, saved: saved, isPending: isPending, arrangementIsManual: manual, nativeHiding: native)
        }
        #expect(isEdit())
        #expect(isEdit(saved: ["a", "new", "b"]), "an item that arrived rearranges nothing")
        #expect(!isEdit(saved: ["b", "a"]))
        #expect(!isEdit(owed: nil))
        #expect(!isEdit(isPending: false))
        #expect(!isEdit(manual: false))
        #expect(!isEdit(native: false))
    }

    @Test("An undo under the hold takes its move back")
    func undoneDropIsNotOwed() {
        let hold = OverflowArrangingHold()
        hold.acquire()
        hold.noteEditBegins(visibleOrder: ["a", "b", "c"])
        hold.noteOrder(["b", "a", "c"], isUserEdit: true)
        #expect(hold.dropped?.count == 1)
        #expect(hold.owedOrder == ["b", "a", "c"])
        hold.noteEditBegins(visibleOrder: ["b", "a", "c"])
        hold.noteOrder(["a", "b", "c"], isUserEdit: true)
        #expect(hold.dropped?.isEmpty == true)
        hold.relinquish()
        #expect(hold.owedOrder == nil)
    }
}
