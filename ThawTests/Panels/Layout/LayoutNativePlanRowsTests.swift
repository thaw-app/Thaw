//
//  LayoutNativePlanRowsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Field 16:14: with iStat Menus switched off by overflow, Layout listed network and weather in Visible and
/// the other three readouts in Hidden, splitting the group.
@Suite("Layout lists overflowed Visible items in Visible under Native")
struct LayoutNativePlanRowsTests {
    private static let ids = ["sensors", "memory", "cpu", "network", "weather"].map { "com.bjango.istatmenus.status:com.bjango.istatmenus.\($0)" }
    private static let others = ["com.1password.1password:Item-0", "com.getdropbox.dropbox:Item-0"]
    private static let order: [MenuBarSectionName: [String]] = [
        .visible: ids + others,
        .hidden: ["org.cryptomator:Item-0"],
    ]

    private func rows(
        in section: MenuBarSectionName,
        present: Set<String>,
        nativeHiding: Bool,
        items: [MenuBarItem] = []
    ) -> [String] {
        LayoutAbsentItems.adding(
            to: items,
            in: section,
            context: .init(
                order: Self.order,
                concealed: Set(Self.ids),
                allowsAlwaysHidden: true,
                present: present,
                runningBundleIDs: ["com.bjango.istatmenus.status", "com.1password.1password", "com.getdropbox.dropbox", "org.cryptomator"],
                nativeHiding: nativeHiding
            )
        ).map(\.uniqueIdentifier)
    }

    private var presentOnly: Set<String> {
        Set(Self.others + Self.ids.suffix(2))
    }

    @Test("Native: the three readouts missing from the inventory are listed in Visible, with the app's others, in saved order")
    func nativeListsAllFiveInVisible() throws {
        let present = try Self.ids.suffix(2).map { try #require(LayoutAbsentItems.standIn(for: $0)) }
        let listed = rows(in: .visible, present: presentOnly, nativeHiding: true, items: present)
        #expect(Self.ids.allSatisfy(listed.contains))
        #expect(listed.filter { Self.ids.contains($0) } == Self.ids)
    }

    @Test("Native: none of them is listed in Hidden")
    func nativeLeavesHiddenAlone() {
        let listed = rows(in: .hidden, present: presentOnly, nativeHiding: true)
        #expect(Self.ids.allSatisfy { !listed.contains($0) })
    }

    @Test("Standard hiding is unchanged: the overflowed ones go to Hidden, as upstream lists them")
    func standardUnchanged() {
        let hidden = rows(in: .hidden, present: presentOnly, nativeHiding: false)
        #expect(Self.ids.prefix(3).allSatisfy(hidden.contains))
        let visible = rows(in: .visible, present: presentOnly, nativeHiding: false)
        #expect(Self.ids.prefix(3).allSatisfy { !visible.contains($0) })
    }
}
