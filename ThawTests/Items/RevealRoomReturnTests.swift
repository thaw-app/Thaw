//
//  RevealRoomReturnTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// Field 00:42: iStat Menus opened from the Thaw Bar twice in a row, and the second time macOS folded it.
@Suite("Making room again right after handing it back")
struct RevealRoomReturnTests {
    private let handedBack: Set = ["com.1password.1password:Item-0", "com.getdropbox.dropbox:Item-0"]

    private func switchedOff(at delay: Duration, drawn: [String], measuredFree: CGFloat) -> Set<String> {
        let start = ContinuousClock.now
        var state = OverflowReturning()
        state.note(before: handedBack, after: [], at: start)
        let returning = state.items(at: start + delay)
        return RevealRoomPlan.switchedOff(
            drawnVisible: drawn + returning.sorted(), clickedApp: "com.bjango.istatmenus.status", concealed: [],
            room: .init(need: 143, free: returning.isEmpty ? measuredFree : 0, arrowUp: false)
        )
    }

    @Test("Apps still coming back are switched off again though their places look free")
    func secondClick() {
        #expect(switchedOff(at: .seconds(3), drawn: [], measuredFree: 300) == handedBack)
    }

    @Test("Once they have settled the bar is measured again")
    func later() {
        #expect(switchedOff(at: .seconds(18), drawn: Array(handedBack), measuredFree: 300).isEmpty)
        #expect(switchedOff(at: .seconds(18), drawn: Array(handedBack), measuredFree: 20) == handedBack)
    }

    @Test("Nothing was handed back yet")
    func none() {
        #expect(OverflowReturning().items(at: .now).isEmpty)
    }

    @Test("An item is coming back from its hand-back on, and no longer once it is concealed again")
    func remembered() {
        let start = ContinuousClock.now
        var state = OverflowReturning()
        state.note(before: ["a", "b"], after: ["b"], at: start)
        #expect(state.items(at: start + .seconds(3)) == ["a"])
        state.note(before: ["b"], after: ["a"], at: start + .seconds(4))
        #expect(state.items(at: start + .seconds(5)) == ["b"])
        #expect(state.items(at: start + .seconds(22)).isEmpty)
    }

    // MARK: Holding the room

    /// Asks every half second, as the hold does, and returns when it ended.
    private func holdEnds(hidesAgain: Bool, concealed: (Double) -> Bool, menuOpen: (Double) -> Bool = { _ in false }) -> Double {
        var hold = RevealRoomHold(hidesAgain: hidesAgain)
        for step in 1 ... 400 {
            let time = Double(step) / 2
            if hold.isOver(isConcealed: concealed(time), isMenuOpen: menuOpen(time), after: .seconds(time)) { return time }
        }
        return .infinity
    }

    @Test("A hidden item keeps the room while it is shown and gives it back once hidden")
    func hiddenItem() {
        #expect(holdEnds(hidesAgain: true, concealed: { $0 < 2 || $0 >= 40 }, menuOpen: { $0 < 30 }) == 40)
    }

    @Test("A reveal that never takes gives it back after ten seconds")
    func revealThatNeverTook() {
        #expect(holdEnds(hidesAgain: true, concealed: { _ in true }) == 10.5)
    }

    @Test("A folded Visible item is never hidden, so its menu closing gives it back")
    func foldedVisibleItem() {
        #expect(holdEnds(hidesAgain: false, concealed: { _ in false }, menuOpen: { $0 < 8 }) == 8)
        #expect(holdEnds(hidesAgain: false, concealed: { _ in false }) == 3.5)
    }

    @Test("No hold outlasts two minutes, except under a menu that is still open")
    func longest() {
        #expect(holdEnds(hidesAgain: true, concealed: { _ in false }) == 120)
        #expect(holdEnds(hidesAgain: true, concealed: { _ in false }, menuOpen: { $0 < 170 }) == 170)
        var hold = RevealRoomHold(hidesAgain: true)
        let isOver = hold.isOver(isConcealed: false, isMenuOpen: true, after: .seconds(1800))
        #expect(isOver)
    }

    @Test("An item a module keeps shown gives the room back when its menu closes")
    func heldItem() {
        var hold = RevealRoomHold(hidesAgain: true)
        let whileOpen = hold.isOver(isConcealed: false, isMenuOpen: true, isHeldShown: true, after: .seconds(20))
        let onceClosed = hold.isOver(isConcealed: false, isMenuOpen: false, isHeldShown: true, after: .seconds(21))
        #expect(!whileOpen && onceClosed)
    }

    @Test("Once its click is over, a hidden item gives the room back shortly after what it opened has closed")
    func clickIsOver() {
        var hold = RevealRoomHold(hidesAgain: true)
        let steps: [(isOpen: Bool, hasWindow: Bool, at: Int)] = [(true, false, 1000), (false, true, 1500), (false, false, 2000), (false, false, 2400)]
        let over = steps.map { step in
            hold.isOver(isConcealed: false, isMenuOpen: step.isOpen, hasWindow: step.hasWindow, after: .milliseconds(step.at), sinceClick: .milliseconds(step.at))
        }
        #expect(over == [false, false, false, true])
    }

    @Test("A click that opens nothing gives it back after two seconds")
    func nothingOpened() {
        var done = ClickedItemDone()
        let early = done.isDone(isMenuOpen: false, hasWindow: false, after: .seconds(1))
        let late = done.isDone(isMenuOpen: false, hasWindow: false, after: ClickedItemDone.nothingOpened)
        #expect(!early && late)
    }

    @Test("A window counts when it came since the click, is taller than the bar and is no tooltip")
    func openedWindow() {
        func isOpened(layer: Int = 0, height: CGFloat = 200, isNew: Bool?) -> Bool {
            ClickedItemDone.isOpened(layer: layer, height: height, barHeight: 33, isNew: isNew, tooltipLayer: 200)
        }
        #expect(isOpened(isNew: true))
        #expect(!isOpened(isNew: false))
        #expect(!isOpened(isNew: nil), "an ordinary window may have been there all along")
        #expect(isOpened(layer: 25, isNew: nil))
        #expect(!isOpened(layer: 25, isNew: false))
        #expect(!isOpened(height: 33, isNew: true))
        #expect(!isOpened(layer: 200, isNew: true))
    }

    // MARK: What is still out

    @Test("A revealed section or a module's hold does not keep the other apps away")
    @MainActor
    func leftoversToHide() {
        let manager = MenuBarItemManager()
        let clicked = ItemsFixture.item("clicked", windowID: 1)
        let held = ItemsFixture.item("held", windowID: 2)
        let visible = ItemsFixture.item("visible", windowID: 3)
        manager.itemCache[.hidden] = [clicked, held]
        manager.itemCache[.visible] = [visible]
        let controller = RecordingSectionController()
        controller.authoredSections[visible.uniqueIdentifier] = .visible
        let holds = HeldItemReveals(reveal: { _ in }, conceal: { _ in }, noteHold: { _, _ in })
        holds.hold(held.uniqueIdentifier, for: "module")

        #expect(manager.leftoversToHide(controller, holds: holds).map(\.uniqueIdentifier) == [clicked.uniqueIdentifier])
        controller.revealedSection = .hidden
        #expect(manager.leftoversToHide(controller, holds: holds).isEmpty)
    }
}
