//
//  AlphabeticalItemOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Alphabetical item order")
@MainActor
struct AlphabeticalItemOrderTests {
    private func item(_ title: String, index: Int = 0) -> MenuBarItem {
        ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: .string("test.sort.\(title)"), title: title, instanceIndex: index),
            x: 0, width: 0, height: 0, windowID: UInt32(index + 1), ownerPID: -1, sourcePID: nil
        )
    }

    @Test func sortsBothDirectionsWithoutChangingMembership() {
        let items = [item("Zulu"), item("Alpha"), item("Beta")]
        let ascending = MenuBarItemAlphabeticalOrder.sorted(items, groups: [], direction: .ascending)
        let descending = MenuBarItemAlphabeticalOrder.sorted(items, groups: [], direction: .descending)
        #expect(ascending.map(\.title) == ["Alpha", "Beta", "Zulu"])
        #expect(descending.map(\.title) == ["Zulu", "Beta", "Alpha"])
        #expect(Set(ascending.map(\.uniqueIdentifier)) == Set(items.map(\.uniqueIdentifier)))
    }

    @Test func keepsGroupMembersInTheirOriginalOrder() {
        let items = [item("Zulu"), item("Beta"), item("Alpha")]
        let group = ResolvedGroup(origin: .user(UUID()), displayName: "A group", isCollapsed: false, memberIndices: [0, 2])
        let sorted = MenuBarItemAlphabeticalOrder.sorted(items, groups: [group], direction: .ascending)
        #expect(sorted.map(\.title) == ["Zulu", "Alpha", "Beta"])
    }

    @Test func equalNamesKeepTheirOrderInBothDirections() {
        let items = [item("Same", index: 1), item("Same", index: 2)]
        for direction in [MenuBarItemSortDirection.ascending, .descending] {
            #expect(MenuBarItemAlphabeticalOrder.sorted(items, groups: [], direction: direction).map(\.uniqueIdentifier) == items.map(\.uniqueIdentifier))
        }
    }

    @Test func fixedAnchorSeparatesSortableRuns() {
        let anchor = MenuBarItem(
            tag: MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.clock"),
            windowID: 90, ownerPID: -1, sourcePID: nil, bounds: .zero,
            title: "Clock", isOnScreen: true
        )
        let items = [item("Zulu"), item("Beta"), anchor, item("Delta"), item("Alpha")]
        let sorted = MenuBarItemAlphabeticalOrder.sorted(items, groups: [], direction: .ascending)
        #expect(sorted.map(\.title) == ["Beta", "Zulu", "Clock", "Alpha", "Delta"])
    }

    @Test("Sorting by name keeps a stand-in for a folded item and sorts it with the rest")
    func sortKeepsStandIns() throws {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let mike = try #require(LayoutAbsentItems.standIn(for: "test.sort.Mike:Mike"))
        let items = [item("Zulu"), mike, item("Alpha")]
        let controller = RecordingSectionController(order: [.visible: items.map(\.uniqueIdentifier)])
        controller.commitsOrders = true

        let changed = MenuBarItemManager.commitSorted(items, in: .visible, direction: .ascending, groups: [], controller: controller)

        #expect(changed)
        #expect(controller.sectionItemOrder[.visible] == [items[2], mike, items[0]].map(\.uniqueIdentifier))
    }
}
