//
//  MenuStayTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("How long an opened hidden item stays on the menu bar")
struct MenuStayTests {
    /// Whether each look, at its time in milliseconds, ends the stay.
    private func verdicts(_ looks: [(isOpen: Bool, at: Int)], waitsForConceal: Bool = false) -> [Bool] {
        var stay = MenuStay(waitsForConceal: waitsForConceal)
        return looks.map { stay.isOver(isMenuOpen: $0.isOpen, isConcealed: false, after: .milliseconds($0.at)) }
    }

    @Test("Over once the menu has closed for good, not when another opens in its place")
    func menu() {
        let looks = [
            (false, 100), (true, 200), (true, 400), (false, 600), (false, 800), (true, 900), (false, 1000), (false, 1200), (false, 1300),
        ]
        #expect(verdicts(looks) == [false, false, false, false, false, false, false, false, true])
    }

    @Test("With nothing away for it, an item stays on the bar after its menu closed until its timer hides it")
    func staysForItsTimer() {
        var stay = MenuStay(waitsForConceal: true)
        let steps: [(isOpen: Bool, isConcealed: Bool, at: Int)] = [
            (true, false, 1), (false, false, 2), (false, false, 3), (false, false, 14), (false, true, 15),
        ]
        let over = steps.map { stay.isOver(isMenuOpen: $0.isOpen, isConcealed: $0.isConcealed, after: .seconds($0.at)) }
        #expect(over == [false, false, false, false, true])
        #expect(verdicts([(true, 1000), (false, 2000), (false, 3000), (false, 200_000)], waitsForConceal: true) == [false, false, false, true])
    }

    @Test("A window the item opened is waited for as its menu is, and after half a minute the item is left to its own timer")
    func window() {
        var stay = MenuStay()
        let steps: [(hasWindow: Bool, at: Int)] = [(true, 1000), (true, 28000), (false, 29000), (false, 29300)]
        let over = steps.map { stay.isOver(isMenuOpen: false, hasWindow: $0.hasWindow, isConcealed: false, after: .milliseconds($0.at)) }
        #expect(over == [false, false, false, true])
        var long = MenuStay()
        let isOver = long.isOver(isMenuOpen: false, hasWindow: true, isConcealed: false, after: MenuStay.longest)
        #expect(isOver)
    }

    @Test("An open menu is waited for as long as someone may read it, and not for good")
    func longMenu() {
        #expect(verdicts([(true, 600_000)]) == [false])
        var stay = MenuStay()
        let isOver = stay.isOver(isMenuOpen: true, isConcealed: false, after: MenuStay.longestWithMenu)
        #expect(isOver)
    }

    @Test("An item that opens nothing is done with after two seconds, or stays until it hides when it waits for that")
    func nothingOpens() {
        #expect(verdicts([(false, 1000), (false, 2000)]) == [false, true])
        #expect(verdicts([(false, 10000), (false, 29000), (false, 30000)], waitsForConceal: true) == [false, false, true])
        var stay = MenuStay(waitsForConceal: true)
        let isOver = stay.isOver(isMenuOpen: false, isConcealed: true, after: .seconds(15))
        #expect(isOver)
    }
}
