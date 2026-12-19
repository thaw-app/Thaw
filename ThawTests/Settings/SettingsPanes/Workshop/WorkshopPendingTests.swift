//
//  WorkshopPendingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop pending drops")
struct WorkshopPendingTests {
    private typealias Fixture = IconPaneFixture

    /// WiFi and Battery show; Other and the pair are hidden; Always Hidden is on and empty.
    private static let bar: [MenuBarSectionName: [MenuBarItem]] = [
        .visible: [Fixture.wifi, Fixture.battery],
        .hidden: [Fixture.divider, Fixture.other, Fixture.pairOne, Fixture.pairTwo],
        .alwaysHidden: [],
    ]

    private static let content = Fixture.content(bar)

    @Test("A pending drop is drawn where it went until content showing the move arrives")
    func pending() throws {
        let other = try Fixture.app("Other", in: Self.content)
        let pair = try Fixture.app("One+Two", in: Self.content)
        let sections: [MenuBarSectionName] = [.hidden, .alwaysHidden]
        let rows = { (pending: [WorkshopPending]) in
            WorkshopPending.rows(sections, content: Self.content, pending: pending).map(\.ids)
        }
        #expect(rows([WorkshopPending(app: pair.id, section: .hidden, before: other.id)]) == [[pair.id, other.id], []])
        #expect(rows([WorkshopPending(app: other.id, section: .alwaysHidden, before: nil)]) == [[pair.id], [other.id]])
        #expect(rows([WorkshopPending(app: other.id, section: .visible, before: nil)]) == [[pair.id], []])

        let drop = WorkshopPending(app: other.id, section: .alwaysHidden, before: nil)
        var moved = Self.bar
        moved[.hidden]?.removeAll { $0 == Fixture.other }
        moved[.alwaysHidden] = [Fixture.other]
        #expect(drop.isShown(in: Fixture.content(moved), after: Self.content))
        #expect(!drop.isShown(in: Self.content, after: Self.content))
        var unrelated = Self.bar
        unrelated[.visible] = [Fixture.battery, Fixture.wifi]
        #expect(!drop.isShown(in: Fixture.content(unrelated), after: Self.content))
    }
}
