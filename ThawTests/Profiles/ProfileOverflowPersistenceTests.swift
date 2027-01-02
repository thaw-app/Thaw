//
//  ProfileOverflowPersistenceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

/// A profile captured while the bar is tight must not record an
/// authored-Visible item as Hidden. Profile capture shares
/// MenuBarItemManager.computeSectionOrder, so the overflow projection is the
/// only thing that keeps the saved slot alive.
@MainActor
@Suite("Profile overflow persistence")
struct ProfileOverflowPersistenceTests {
    private let a = MenuBarItem.fixture("A", x: 10)
    private let b = MenuBarItem.fixture("B", x: 40)
    private let c = MenuBarItem.fixture("C", x: 70)

    /// A manager whose cache shows A and C Visible and B Hidden, whatever the authored layout says.
    private func manager(authored layout: AuthoredLayoutSource) -> MenuBarItemManager {
        let manager = MenuBarItemManager()
        manager.itemCache[.visible] = [a, c]
        manager.itemCache[.hidden] = [b]
        manager.authoredLayoutSourceOverride = layout
        return manager
    }

    @Test("Profile capture keeps an overflowed Visible item in Visible")
    func captureKeepsOverflowedItemVisible() throws {
        let manager = manager(authored: AuthoredLayoutSource(
            sectionAssignment: [:],
            sectionItemOrder: [.visible: [a, b, c].map(\.uniqueIdentifier)]
        ))

        try ProfileTestDirectory.withManager(seeding: []) { _, _ in
            let snapshot = ProfileLiveState.captureCurrentLayout(from: manager, groups: .empty)

            #expect(snapshot.itemOrder?[MenuBarSectionName.visible.rawValue] == [a, b, c].map(\.uniqueIdentifier))
            #expect(snapshot.savedSectionOrder[MenuBarSectionName.visible.rawValue] == [a, b, c].map(\.uniqueIdentifier))
            #expect(snapshot.itemSectionMap?[b.uniqueIdentifier] == MenuBarSectionName.visible.rawValue)
            #expect(snapshot.itemSectionMap?[a.uniqueIdentifier] == MenuBarSectionName.visible.rawValue)
            #expect(snapshot.itemSectionMap?[c.uniqueIdentifier] == MenuBarSectionName.visible.rawValue)
        }
    }

    @Test("Profile capture after overflow clears still keeps the item Visible")
    func captureAfterOverflowClearKeepsItemVisible() throws {
        // The controller cleared overflow but the cache still shows B Hidden.
        let manager = manager(authored: AuthoredLayoutSource(
            sectionAssignment: [:],
            sectionItemOrder: [.visible: [a, b, c].map(\.uniqueIdentifier)]
        ))

        try ProfileTestDirectory.withManager(seeding: []) { _, _ in
            let snapshot = ProfileLiveState.captureCurrentLayout(from: manager, groups: .empty)

            #expect(snapshot.itemOrder?[MenuBarSectionName.visible.rawValue] == [a, b, c].map(\.uniqueIdentifier))
            #expect(snapshot.itemSectionMap?[b.uniqueIdentifier] == MenuBarSectionName.visible.rawValue)
        }
    }

    @Test("Profile capture keeps an authored-Hidden item Hidden")
    func captureKeepsAuthoredHiddenItemHidden() throws {
        let manager = manager(authored: AuthoredLayoutSource(
            sectionAssignment: [b.uniqueIdentifier: .hidden],
            sectionItemOrder: [.visible: [a, c].map(\.uniqueIdentifier), .hidden: [b.uniqueIdentifier]]
        ))

        try ProfileTestDirectory.withManager(seeding: []) { _, _ in
            let snapshot = ProfileLiveState.captureCurrentLayout(from: manager, groups: .empty)

            #expect(snapshot.itemOrder?[MenuBarSectionName.visible.rawValue] == [a, c].map(\.uniqueIdentifier))
            #expect(snapshot.itemOrder?[MenuBarSectionName.hidden.rawValue] == [b.uniqueIdentifier])
            #expect(snapshot.itemSectionMap?[b.uniqueIdentifier] == MenuBarSectionName.hidden.rawValue)
        }
    }
}
