//
//  BarWishTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("When the real menu bar is needed under an open Thaw Bar")
struct BarWishTests {
    /// The pointer is still on the bar after a click on the Thaw icon. iStat Menus' readouts stood still then.
    @Test("A pointer resting on an item leaves the pictures going, a Command-drag does not")
    func pointer() {
        #expect(!BarWish.forDrag(isOnItem: true, commandHeldFor: nil))
        #expect(BarWish.forDrag(isOnItem: true, commandHeldFor: .milliseconds(400)))
        #expect(!BarWish.forDrag(isOnItem: false, commandHeldFor: .seconds(2)))
    }

    @Test("A shortcut typed while the pointer rests on the bar leaves them going too")
    func shortcut() {
        #expect(!BarWish.forDrag(isOnItem: true, commandHeldFor: .milliseconds(250)))
    }

    @Test("A hidden bar needs to be back only when it shows and could not be covered")
    func hiddenBar() {
        #expect(!BarWish.forShowing(wasUnseen: true, isGone: true, hasLateCover: false, isPointerNearFullScreenEdge: true))
        #expect(!BarWish.forShowing(wasUnseen: true, isGone: false, hasLateCover: true, isPointerNearFullScreenEdge: true))
        #expect(BarWish.forShowing(wasUnseen: true, isGone: false, hasLateCover: false, isPointerNearFullScreenEdge: false))
    }

    @Test("In full screen, a bar that was covered on its desktop has to be back when the pointer nears the edge")
    func fullScreen() {
        #expect(BarWish.forShowing(wasUnseen: false, isGone: true, hasLateCover: false, isPointerNearFullScreenEdge: true))
        #expect(!BarWish.forShowing(wasUnseen: false, isGone: true, hasLateCover: false, isPointerNearFullScreenEdge: false))
        #expect(!BarWish.forShowing(wasUnseen: false, isGone: false, hasLateCover: false, isPointerNearFullScreenEdge: true))
    }
}
