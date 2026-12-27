//
//  BarEntriesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import PlatformRuntimeKit
import Testing
@testable import ThawAXProvider

struct BarEntriesTests {
    private static let host: pid_t = 10
    private static let frame = CGRect(x: 900, y: 0, width: 24, height: 30)

    @Test("Only an empty place the agent still holds counts as an item leaving", arguments: [
        (MenuBarReading.Slot(ownerPID: host, frame: .zero, identifier: nil), true),
        (MenuBarReading.Slot(ownerPID: host, frame: nil, identifier: nil), false),
        (MenuBarReading.Slot(ownerPID: nil, frame: .zero, identifier: nil), false),
        (MenuBarReading.Slot(ownerPID: 7, frame: frame, identifier: nil), false),
        (MenuBarReading.Slot(ownerPID: host, frame: .zero, identifier: "menu-bar-overflow-indicator"), false),
    ])
    func leavingItems(slot: MenuBarReading.Slot, isLeaving: Bool) throws {
        let entries = MenuBarItemAXProvider.entries(of: .init(hostPID: Self.host, slots: [slot]))
        let entry = try #require(entries.first)
        #expect(entry.isDepartingPlaceholder == isLeaving)
        #expect(entry.ownerPID == slot.ownerPID ?? Self.host)
        #expect(entry.frame == slot.frame ?? .zero)
        #expect(entry.isOverflowIndicator == slot.isOverflowControl)
    }
}
