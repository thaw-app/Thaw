//
//  OverflowArrowMirrorTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawAXProvider

/// A bar that overflowed while its Space changed: the first three Visible items are folded behind the
/// arrow at x = 994.5, and the one between the other two in the saved order isn't in the read at all.
@MainActor
@Suite("Overflow arrow and the saved-order mirror", .scratchDefaults)
struct OverflowArrowMirrorTests {
    private static let displays = [CGRect(x: 0, y: 0, width: 1512, height: 982)]
    private static let arrow = CGRect(x: 994.5, y: 1, width: 18, height: 30)

    private static func item(_ name: String, x: CGFloat, width: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(
            "Item-0", bundle: "com.example.\(name)",
            x: x, y: 4.5, width: width, windowID: windowID, ownerPID: pid_t(windowID), sourcePID: pid_t(windowID)
        )
    }

    private static let windowManager = item("windowManager", x: 988.5, width: 24, windowID: 1)
    private static let unread = item("timeMachine", x: 990.5, width: 22, windowID: 2)
    private static let input = item("input", x: 977.5, width: 35, windowID: 3)
    private static let output = item("output", x: 1018, width: 35, windowID: 4)
    private static let saved = [windowManager, unread, input, output].map(\.uniqueIdentifier)

    /// The order saved after a pass reads the bar on display.
    private static func savedOrder(afterReadingBarOn display: CGDirectDisplayID) -> [String]? {
        let visibleKey = MenuBarSectionName.visible.rawValue
        let manager = MenuBarItemManager()
        manager.savedSectionOrder = [visibleKey: saved]
        var cache = MenuBarItemCache(displayID: display)
        cache[.visible] = MenuBarItem.sortByLeadingEdge([windowManager, input, output])

        manager.mirrorSavedSectionOrderIfSettled(
            from: cache.orderingOverflowStack(savedOrder: manager.savedSectionOrder),
            displays: displays
        )
        return manager.savedSectionOrder[visibleKey]
    }

    /// Display IDs no Mac has, so a live bar can't answer for them.
    private static let displayWithArrow: CGDirectDisplayID = 987_001
    private static let displayWithoutArrow: CGDirectDisplayID = 987_002

    @Test("Folded items keep their saved order when the read that placed them also found the arrow")
    func arrowFromTheSameReadKeepsTheSavedOrder() {
        MenuBarItemAXProvider.noteOverflowControl(at: Self.arrow, on: Self.displayWithArrow)

        #expect(Self.savedOrder(afterReadingBarOn: Self.displayWithArrow) == Self.saved)
    }

    @Test("Without the arrow the folded items' frames would become the saved order")
    func withoutTheArrowTheFramesWin() {
        let expected = [Self.unread, Self.input, Self.windowManager, Self.output].map(\.uniqueIdentifier)

        #expect(Self.savedOrder(afterReadingBarOn: Self.displayWithoutArrow) == expected)
    }
}
