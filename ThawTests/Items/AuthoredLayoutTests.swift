//
//  AuthoredLayoutTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@Suite("Authored layout")
struct AuthoredLayoutTests {
    @Test("Overflowed items the saved order has never seen go last, always in the same order")
    func unrecordedOverflowGoesLast() {
        let shown = ItemsFixture.item("Shown"), first = ItemsFixture.item("First"), second = ItemsFixture.item("Second")
        let order = AuthoredLayout.authoredCurrentIdentifiers(
            for: .visible,
            effective: [shown],
            persistableByIdentifier: Dictionary(uniqueKeysWithValues: [second, shown, first].map { ($0.uniqueIdentifier, $0) }),
            savedSectionOrder: [:],
            projection: AuthoredLayoutProjection(sectionAssignment: [:], sectionOrder: [.visible: [shown.uniqueIdentifier]])
        )
        #expect(order == [shown, first, second].map(\.uniqueIdentifier))
    }

    @Test("Thaw's icon keeps a saved place; the dividers and items without a known app don't")
    func savedPlaces() {
        #expect(AuthoredLayout.isPersistable(ItemsFixture.item("Visible", tag: .visibleControlItem)))
        #expect(!AuthoredLayout.isPersistable(ItemsFixture.item("Hidden", tag: .hiddenControlItem)))
        #expect(AuthoredLayout.isPersistable(ItemsFixture.item("App")))
        #expect(!AuthoredLayout.isPersistable(ItemsFixture.item("App", sourcePID: nil)))
    }
}
