//
//  OverflowGroupOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// The field's bar: Thaw's icon, the five iStat Menus readouts (one automatic group), then the
/// rest, in the authored Visible order logged at 06:51 before the group overflowed.
private enum Field {
    static let istat = "com.bjango.istatmenus.status"
    static let readouts = ["cpu", "weather", "sensors", "memory", "network"]

    static func item(_ title: String, bundle: String? = nil, x: CGFloat) -> MenuBarItem {
        ItemsFixture.item(title, bundle: bundle, x: x, windowID: CGWindowID(x) + 1)
    }

    static var group: [MenuBarItem] {
        readouts.enumerated().map { item($1, bundle: istat, x: CGFloat(100 + $0 * 30)) }
    }

    static var thaw: MenuBarItem {
        item("thaw", x: 60)
    }

    static var rest: [MenuBarItem] {
        ["superwhisper", "dropbox", "1password", "kelvinshift", "aldente"].enumerated()
            .map { item($1, x: CGFloat(300 + $0 * 30)) }
    }

    static var tailscale: MenuBarItem {
        item("tailscale", x: 20)
    }

    static var authored: [String] {
        ([thaw] + group + rest).map(\.uniqueIdentifier)
    }

    static var groupIDs: [String] {
        group.map(\.uniqueIdentifier)
    }

    /// The record logged at 07:19:10 while the group was concealed: moved to the end, reordered.
    static var movedRecord: [String] {
        let ids = groupIDs
        return ([thaw] + rest).map(\.uniqueIdentifier) + [ids[1], ids[2], ids[0], ids[3], ids[4]]
    }
}

@Suite("A group keeps its order across automatic overflow")
struct OverflowGroupOrderPureTests {
    @Test("A concealed group goes back to its slot in its own order when the record moved it")
    func concealedGroupGoesBackInOrder() {
        let order = OverflowLaneOrder.slotted(
            recorded: Field.movedRecord,
            reference: Field.authored,
            concealed: Set(Field.groupIDs)
        )
        #expect(order == Field.authored)
    }

    @Test("A Visible lane commit that cannot show the concealed group keeps it in its slot")
    func visibleLaneCommitKeepsConcealedSlots() {
        // The user drags Dropbox ahead of superwhisper on the bar while the group is concealed.
        var lane = ([Field.thaw] + Field.rest).map(\.uniqueIdentifier)
        lane.swapAt(1, 2)
        let order = OverflowLaneOrder.visibleOrder(
            committed: lane,
            lane: lane,
            authored: Field.authored,
            concealed: Set(Field.groupIDs)
        )
        var expected = Field.authored
        expected.swapAt(6, 7)
        #expect(order == expected)
    }

    @Test("Reordering the group in the overflow area reorders it in Visible and nothing else")
    func overflowReorderPermutesWithinSlots() {
        let ids = Field.groupIDs
        // Network dragged ahead of CPU in the overflow area.
        let lane = [ids[4], ids[0], ids[1], ids[2], ids[3]]
        let order = OverflowLaneOrder.refilling(Field.authored, inOrderOf: lane)
        #expect(order == [Field.thaw.uniqueIdentifier] + lane + Field.rest.map(\.uniqueIdentifier))
    }

    @Test("The overflow area lists the concealed group in its authored order")
    func overflowAreaListsAuthoredOrder() {
        let ids = Field.groupIDs
        // The Hidden bucket as the field logged it at 07:19:50: memory and network first.
        let bucket = [Field.tailscale] + [3, 4, 0, 1, 2].map { Field.group[$0] }
        let shown = OverflowLaneOrder.displayed(
            bucket,
            identifier: \.uniqueIdentifier,
            authored: Field.authored,
            concealed: Set(ids)
        )
        #expect(shown.map(\.uniqueIdentifier) == [Field.tailscale.uniqueIdentifier] + ids)
    }
}

/// The paths the app runs: the persistence mirror and a lane commit, against a controller.
@MainActor
@Suite("Overflow keeps authored group order through the app's paths", .serialized)
struct OverflowGroupOrderManagerTests {
    private static let userGroupTitles = ["alpha", "beta", "gamma"]

    /// A user-authored group of three apps' items, which share no bundle namespace.
    private static var userGroup: [MenuBarItem] {
        userGroupTitles.enumerated().map { Field.item($1, x: CGFloat(500 + $0 * 30)) }
    }

    private static func controller(record: [String], concealed: [String]) -> RecordingSectionController {
        let controller = RecordingSectionController(order: [.visible: record])
        controller.overflowHiddenIdentifiers = Set(concealed)
        controller.sectionAssignment = [Field.tailscale.uniqueIdentifier: .hidden]
        controller.authoredSections = Dictionary(uniqueKeysWithValues: record.map { ($0, .visible) })
        controller.commitsOrders = true
        return controller
    }

    private static func manager(
        visible: [MenuBarItem],
        hidden: [MenuBarItem],
        controller: RecordingSectionController,
        groups: MenuBarItemGroupSet = .empty
    ) -> MenuBarItemManager {
        let manager = MenuBarItemManager()
        manager.itemCache[.visible] = visible
        manager.itemCache[.hidden] = hidden
        manager.host.sectionController = { controller }
        manager.host.isNativeHidingActive = { true }
        manager.host.groupSet = { groups }
        return manager
    }

    @Test("The saved Visible order keeps an automatic group in its slot and order while concealed")
    func automaticGroupPersistsInOrder() {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        OverflowSlotReference.notePlanned(Field.authored)
        let controller = Self.controller(record: Field.movedRecord, concealed: Field.groupIDs)
        let manager = Self.manager(
            visible: [Field.thaw] + Field.rest,
            hidden: [Field.tailscale] + Field.group.reversed(),
            controller: controller
        )

        let order = manager.computeSectionOrder(from: manager.itemCache)

        #expect(order[MenuBarSectionName.visible.rawValue] == Field.authored)
    }

    @Test("The saved Visible order keeps a user-authored group in its slot and order while concealed")
    func userGroupPersistsInOrder() {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let members = Self.userGroup
        let ids = members.map(\.uniqueIdentifier)
        let authored = ([Field.thaw] + members + Field.rest).map(\.uniqueIdentifier)
        let moved = ([Field.thaw] + Field.rest).map(\.uniqueIdentifier) + [ids[2], ids[0], ids[1]]
        OverflowSlotReference.notePlanned(authored)
        let controller = Self.controller(record: moved, concealed: ids)
        let groups = MenuBarItemGroupSet(groups: [MenuBarItemGroup(memberIdentifiers: ids)])
        let manager = Self.manager(visible: [Field.thaw] + Field.rest, hidden: [Field.tailscale] + members, controller: controller, groups: groups)

        let order = manager.computeSectionOrder(from: manager.itemCache)

        #expect(order[MenuBarSectionName.visible.rawValue] == authored)
    }

    @Test("A Visible lane commit while a group is concealed leaves the group in its slot")
    func visibleLaneCommitKeepsGroup() {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let controller = Self.controller(record: Field.authored, concealed: Field.groupIDs)
        var lane = [Field.thaw] + Field.rest
        lane.swapAt(1, 2)

        // What a plain lane commit did: the group drops out of Visible.
        controller.setSectionOrder(from: lane, for: .visible)
        #expect(Set(controller.sectionItemOrder[.visible] ?? []).isDisjoint(with: Field.groupIDs))

        controller.sectionItemOrder[.visible] = Field.authored
        controller.setLaneOrder(from: lane, for: .visible)
        var expected = Field.authored
        expected.swapAt(6, 7)
        #expect(controller.sectionItemOrder[.visible] == expected)
    }

    @Test("Reordering a concealed automatic group in the overflow lane carries into Visible")
    func overflowLaneReorderCarriesAutomaticGroup() {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let controller = Self.controller(record: Field.authored, concealed: Field.groupIDs)
        controller.authoredSections[Field.tailscale.uniqueIdentifier] = .hidden
        let ids = Field.groupIDs
        let lane = [Field.tailscale] + [4, 0, 1, 2, 3].map { Field.group[$0] }

        controller.setLaneOrder(from: lane, for: .hidden)

        #expect(controller.sectionItemOrder[.hidden] == [Field.tailscale.uniqueIdentifier])
        let expected = [Field.thaw.uniqueIdentifier] + [ids[4], ids[0], ids[1], ids[2], ids[3]] + Field.rest.map(\.uniqueIdentifier)
        #expect(controller.sectionItemOrder[.visible] == expected)
        // The overflow area and the planner read the edited order back.
        #expect(controller.overflowAuthoredVisibleOrder == expected)
        #expect(controller.overflowOrdered(lane).map(\.uniqueIdentifier) == lane.map(\.uniqueIdentifier))
        // Back on the bar, the order holds.
        controller.overflowHiddenIdentifiers = []
        #expect(controller.overflowAuthoredVisibleOrder == expected)
    }

    @Test("Reordering a concealed user-authored group in the overflow lane carries into Visible")
    func overflowLaneReorderCarriesUserGroup() {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let members = Self.userGroup
        let ids = members.map(\.uniqueIdentifier)
        let authored = ([Field.thaw] + Field.rest.prefix(2) + members + Field.rest.dropFirst(2)).map(\.uniqueIdentifier)
        let controller = Self.controller(record: authored, concealed: ids)
        controller.authoredSections[Field.tailscale.uniqueIdentifier] = .hidden

        controller.setLaneOrder(from: [members[2], Field.tailscale, members[0], members[1]], for: .hidden)

        let expected = ([Field.thaw] + Field.rest.prefix(2)).map(\.uniqueIdentifier) + [ids[2], ids[0], ids[1]]
            + Field.rest.dropFirst(2).map(\.uniqueIdentifier)
        #expect(controller.sectionItemOrder[.visible] == expected)
    }

    @Test("Without automatic overflow a lane commit is the plain commit")
    func noOverflowIsPlainCommit() {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let controller = Self.controller(record: Field.authored, concealed: [])
        controller.setLaneOrder(from: [Field.tailscale], for: .hidden)
        #expect(controller.sectionOrderCalls.count == 1)
        #expect(controller.identifierOrderCalls.isEmpty)
        #expect(controller.sectionItemOrder[.visible] == Field.authored)
    }
}
