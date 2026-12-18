//
//  ConcealedItemOpenMethodTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// Pins the order ConcealedItemOpenMethod.openAttempts(for:learned:onAnotherDisplay:pressEndsApp:) tries
/// the ways of opening a concealed item.
@MainActor
struct ConcealedItemOpenMethodTests {
    @Test("with nothing learned, a left click climbs from the press to the real click")
    func defaultLeftOrder() {
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .left, learned: nil)
                == [[.pressInPlace], [.revealAndPress, .revealAndClick]]
        )
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .left, learned: .pressInPlace)
                == [[.pressInPlace], [.revealAndPress, .revealAndClick]]
        )
    }

    @Test("a learned reveal and press goes first and never falls through to the real click")
    func learnedRevealAndPressNeverClicks() {
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .left, learned: .revealAndPress)
                == [[.revealAndPress], [.pressInPlace]]
        )
    }

    @Test("a learned real click goes straight to it, skipping both presses' waits")
    func learnedRealClickSkipsPresses() {
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .left, learned: .revealAndClick)
                == [[.revealAndClick], [.pressInPlace]]
        )
    }

    @Test("an item learned as reveal in place, before the real click split off, isn't read as reveal and press")
    func oldRevealInPlaceIsNotRead() {
        #expect(ConcealedItemOpenMethod(rawValue: "revealInPlace") == nil)
    }

    @Test("a right click opens its menu in place first and never tries a press")
    func rightClickSkipsPress() {
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .right, learned: nil)
                == [[.showMenuInPlace], [.revealAndClick]]
        )
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .right, learned: .pressInPlace)
                == [[.showMenuInPlace], [.revealAndClick]]
        )
    }

    @Test("a right click's method is never tried first on a left click")
    func leftClickIgnoresLearnedShowMenu() {
        #expect(
            ConcealedItemOpenMethod.openAttempts(for: .left, learned: .showMenuInPlace)
                == [[.pressInPlace], [.revealAndPress, .revealAndClick]]
        )
    }

    @Test("an item opened from another display is clicked on that display's bar before any press")
    func anotherDisplayClicksFirst() {
        for learned in [nil] + ConcealedItemOpenMethod.allCases.map(Optional.some) {
            #expect(
                ConcealedItemOpenMethod.openAttempts(for: .left, learned: learned, onAnotherDisplay: true)
                    == [[.revealAndClick], [.pressInPlace]]
            )
            #expect(
                ConcealedItemOpenMethod.openAttempts(for: .right, learned: learned, onAnotherDisplay: true)
                    == [[.revealAndClick], [.showMenuInPlace]]
            )
        }
    }

    @Test("the item stays shown between two attempts that both show it, and after a last one that did")
    func keepsRevealedBetweenRevealingAttempts() {
        let left = ConcealedItemOpenMethod.openAttempts(for: .left, learned: nil)
        #expect(ConcealedItemOpenMethod.keepsItemRevealed(after: 0, in: left))
        #expect(ConcealedItemOpenMethod.keepsItemRevealed(after: 1, in: left))
        let rightOnAnotherDisplay = ConcealedItemOpenMethod.openAttempts(for: .right, learned: nil, onAnotherDisplay: true)
        #expect(!ConcealedItemOpenMethod.keepsItemRevealed(after: 0, in: rightOnAnotherDisplay))
        #expect(!ConcealedItemOpenMethod.keepsItemRevealed(after: 1, in: rightOnAnotherDisplay))
        #expect(!ConcealedItemOpenMethod.keepsItemRevealed(after: 5, in: rightOnAnotherDisplay))
        #expect(ConcealedItemOpenMethod.allCases.filter(\.revealsItem) == [.pressInPlace, .revealAndPress, .revealAndClick])
    }

    @Test("an item whose app quit right after a press gets only the real click")
    func pressEndingTheAppLeavesOnlyTheClick() {
        for learned in [nil] + ConcealedItemOpenMethod.allCases.map(Optional.some) {
            for button in [CGMouseButton.left, .right] {
                for onAnotherDisplay in [false, true] {
                    #expect(
                        ConcealedItemOpenMethod.openAttempts(
                            for: button,
                            learned: learned,
                            onAnotherDisplay: onAnotherDisplay,
                            pressEndsApp: true
                        ) == [[.revealAndClick]]
                    )
                }
            }
        }
    }
}
