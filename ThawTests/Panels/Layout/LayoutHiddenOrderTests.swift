//
//  LayoutHiddenOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// A Hidden lane under Native hiding, where the cache lists items by the seats they last had.
@MainActor
@Suite("A Hidden lane under Native hiding follows the authored order")
struct LayoutHiddenOrderTests {
    private static func iStat(_ name: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item("com.bjango.istatmenus.\(name)", bundle: "com.bjango.istatmenus.status", x: x, width: 40, windowID: windowID)
    }

    private let cpu = iStat("cpu", x: 400, windowID: 1)
    private let memory = iStat("memory", x: 440, windowID: 2)
    private let network = iStat("network", x: 480, windowID: 3)
    private let other = ItemsFixture.item("Item-0", bundle: "org.cryptomator", x: 520, width: 20, windowID: 4)

    @Test("A dropped order shows at once, not the seats the items last had")
    func droppedOrderShows() {
        let authored = [network, cpu, memory, other].map(\.uniqueIdentifier)
        let shown = LayoutDisplayedItems.authoredOrdered([cpu, memory, network, other], own: authored, visible: [])
        #expect(shown.map(\.uniqueIdentifier) == authored)
    }

    @Test("Items the authored order does not know keep their slots")
    func unknownItemsKeepSlots() {
        let authored = [memory, cpu].map(\.uniqueIdentifier)
        let shown = LayoutDisplayedItems.authoredOrdered([cpu, other, memory], own: authored, visible: [])
        #expect(shown.map(\.uniqueIdentifier) == [memory, other, cpu].map(\.uniqueIdentifier))
    }

    @Test("Visible items overflow put in Hidden follow the Visible order, and Hidden's own keep theirs")
    func overflowedFollowVisible() {
        // The field lane: Cryptomator is Hidden's own; the iStat group is Visible, switched off by overflow.
        let shown = LayoutDisplayedItems.authoredOrdered(
            [other, cpu, memory, network],
            own: [other.uniqueIdentifier],
            visible: [network, cpu, memory].map(\.uniqueIdentifier)
        )
        #expect(shown.map(\.uniqueIdentifier) == [other, network, cpu, memory].map(\.uniqueIdentifier))
    }
}
