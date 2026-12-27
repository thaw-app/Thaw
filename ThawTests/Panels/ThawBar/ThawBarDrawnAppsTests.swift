//
//  ThawBarDrawnAppsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Under Native hiding an app shown from the Thaw Bar is drawn whole, so the Thaw Bar leaves it out.
@Suite("Thaw Bar leaves out apps the menu bar draws")
struct ThawBarDrawnAppsTests {
    private static func item(_ identifier: String) throws -> MenuBarItem {
        try #require(LayoutAbsentItems.standIn(for: identifier))
    }

    private static let cpu = "com.bjango.istatmenus.status:com.bjango.istatmenus.cpu"
    private static let weather = "com.bjango.istatmenus.status:com.bjango.istatmenus.weather"
    private static let onePassword = "com.1password.1password:Item-0"
    private static let dropbox = "com.getdropbox.dropbox:Item-0"

    private static func ids(_ items: [MenuBarItem]) -> [String] {
        items.map(\.uniqueIdentifier)
    }

    @Test("A click shows one iStat item: all of iStat leaves the Thaw Bar, the rest stays")
    func revealedAppLeavesWhole() throws {
        let items = try [Self.cpu, Self.weather, Self.onePassword, Self.dropbox].map(Self.item)
        let listed = ThawBarItems.excludingDrawnApps(items) { $0.uniqueIdentifier != Self.weather }
        #expect(Self.ids(listed) == [Self.onePassword, Self.dropbox])
    }

    @Test("Everything concealed: the list is unchanged")
    func allConcealedKeepsAll() throws {
        let items = try [Self.cpu, Self.weather, Self.onePassword].map(Self.item)
        #expect(Self.ids(ThawBarItems.excludingDrawnApps(items) { _ in true }) == Self.ids(items))
    }

    @Test("Nothing concealed yet: the list is unchanged rather than emptied")
    func nothingConcealedKeepsAll() throws {
        let items = try [Self.cpu, Self.onePassword].map(Self.item)
        #expect(Self.ids(ThawBarItems.excludingDrawnApps(items) { _ in false }) == Self.ids(items))
    }

    @Test("The only app in its section leaves the Thaw Bar once it is shown, while others are hidden elsewhere")
    func onlyAppInItsSection() throws {
        let items = try [Self.onePassword].map(Self.item)
        #expect(ThawBarItems.excludingDrawnApps(items, hidesOthers: true) { _ in false }.isEmpty)
    }

    @Test("A single-item app shown leaves only itself out")
    func singleItemApp() throws {
        let items = try [Self.cpu, Self.weather, Self.onePassword].map(Self.item)
        let listed = ThawBarItems.excludingDrawnApps(items) { $0.uniqueIdentifier != Self.onePassword }
        #expect(Self.ids(listed) == [Self.cpu, Self.weather])
    }

    @MainActor
    @Test("One reading of what is hidden answers for every item")
    func concealmentIsReadOnce() throws {
        let items = try [Self.cpu, Self.weather, Self.onePassword, Self.dropbox].map(Self.item)
        let controller = RecordingSectionController()
        controller.effectivelyConcealedIdentifiers = [Self.cpu, Self.dropbox]
        let isConcealed = controller.concealmentCheck()
        #expect(Self.ids(items.filter(isConcealed)) == [Self.cpu, Self.dropbox])
        #expect(controller.concealmentReads == 1)
    }
}
