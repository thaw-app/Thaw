//
//  OverflowArrowReadTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw
import ThawAXProvider

/// Under Native an overflow pass takes the arrow from the bar, not from the engine's lagging view.
@Suite("Overflow reads the arrow from the bar")
struct OverflowArrowReadTests {
    private static let chevron = CGRect(x: 1134, y: 0, width: 18, height: 24)

    @Test("Field 22:21: the bar has no arrow, the engine still says up: the pass sees no arrow")
    func goneArrowIsGone() {
        #expect(!MenuBarItemManager.overflowArrowUp(observed: .absent) { true })
    }

    @Test("Mic pill folds an item, the engine still says down: the pass sees the arrow")
    func newArrowIsSeenAtOnce() {
        #expect(MenuBarItemManager.overflowArrowUp(observed: .present([Self.chevron])) { false })
    }

    @Test("An unreadable bar falls back to the engine")
    func unreadableFallsBack() {
        #expect(MenuBarItemManager.overflowArrowUp(observed: .unavailable) { true })
        #expect(!MenuBarItemManager.overflowArrowUp(observed: .unavailable) { false })
    }
}
