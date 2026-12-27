//
//  CardOverviewMenuTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Synchronization
import Testing
@testable import Thwidgets

/// Says which card it was asked about, so each row's menu can be told apart.
private final class NamingActions: CardActions {
    private let state = Mutex<[Card]>([])
    private let found: Slowdown?

    init(_ found: Slowdown? = nil) {
        self.found = found
    }

    var asked: [Card] {
        state.withLock(\.self)
    }

    func sections(for card: Card) async -> [CardMenuSection] {
        state.withLock { $0.append(card) }
        return [CardMenuSection(items: [CardMenuItem(line: "More about \(card.title)")])]
    }

    func slowdown() async -> Slowdown? {
        found
    }

    func perform(_: CardAction) async -> Bool {
        true
    }
}

@MainActor
struct CardOverviewMenuTests {
    private let actions = NamingActions()

    private func overview(_ cards: [Card], _ reader: CountingReader, measuringTime: Duration = .milliseconds(10)) -> CardOverviewMenu {
        CardOverviewMenu(cards: cards, reader: reader, actions: actions, measuringTime: measuringTime)
    }

    @Test func `the rows go below what is there, for the cards this Mac has`() async {
        let reader = CountingReader(missing: [.battery])
        let menu = NSMenu()
        menu.addItem(withTitle: "Icon", action: nil, keyEquivalent: "")
        overview([.cpu, .battery, .memory], reader).add(to: menu)
        #expect(menu.items.map(\.title) == ["Icon", Slowdown.placeholder, "CPU", "Memory"])
        #expect(await reader.asked.isEmpty, "a menu that isn't open reads nothing")
        #expect(actions.asked.isEmpty)
    }

    @Test func `opening reads each card once and then leaves the rows alone`() async throws {
        let reader = CountingReader()
        let menu = NSMenu()
        let overview = overview([.cpu, .memory, .storage], reader)
        overview.add(to: menu)
        overview.open()
        let expected = [
            Slowdown.placeholder,
            BarContent(.cpu, CardContent(.cpu(0.5), after: nil)).description,
            BarContent(.memory, CardContent(.memory(used: 8, total: 16), after: nil)).description,
            BarContent(.storage, CardContent(.storage(free: 1, total: 4), after: nil)).description,
        ]
        try await wait { menu.items.map(\.title) == expected }
        try await Task.sleep(for: .milliseconds(100))
        #expect(await reader.asked == [.memory, .storage, .cpu], "a rate comes last, as it takes two moments")
        #expect(await reader.restarts == 1)
        #expect(actions.asked.isEmpty, "nothing is looked up for a row nobody opened")
    }

    @Test func `closing stops a reading that takes two moments`() async throws {
        let reader = CountingReader()
        let menu = NSMenu()
        let overview = overview([.cpu, .memory], reader, measuringTime: .milliseconds(200))
        overview.add(to: menu)
        overview.open()
        try await wait { await reader.asked == [.memory] }
        overview.close()
        try await Task.sleep(for: .milliseconds(300))
        #expect(await reader.asked == [.memory])
        #expect(menu.items[1].title == "CPU")
    }

    @Test func `a row opens its own card's menu, also when the system prepares them all first`() async throws {
        let menu = NSMenu()
        let overview = overview([.memory, .storage], CountingReader())
        overview.add(to: menu)
        let submenus = menu.items.compactMap(\.submenu)
        submenus.forEach(overview.menuNeedsUpdate)
        overview.menuWillOpen(submenus[0])
        try await wait { submenus[0].items.last?.title == "More about Memory" }
        #expect(submenus[1].items.map(\.title) == ["Storage"])
        #expect(actions.asked == [.memory])
    }

    @Test func `the first row says what slows the Mac down, with the rest behind it`() async throws {
        let mail = RunningApp(pid: 7, name: "Mail", path: "/Applications/Mail.app")
        let slowdown = Slowdown(Slowdown.Signs(isMemoryLow: true, memory: .init(name: "Mail", use: 1_073_741_824, app: mail), isLowPowerMode: true))
        let menu = NSMenu()
        let overview = CardOverviewMenu(cards: [.memory], reader: CountingReader(), actions: NamingActions(slowdown))
        overview.add(to: menu)
        overview.open()
        try await wait { menu.items[0].submenu != nil }
        #expect(menu.items[0].title == slowdown.headline && menu.items[0].isEnabled)
        #expect(menu.items[0].submenu?.items.map(\.title) == [slowdown.headline, "", "Low Power Mode is on", "", "Quit Mail"])
        #expect(menu.numberOfItems == 2, "the rows below stay where they are")
    }

    @Test func `with nothing wrong the first row only says so`() async throws {
        let menu = NSMenu()
        let overview = CardOverviewMenu(cards: [], reader: CountingReader(), actions: NamingActions(Slowdown(Slowdown.Signs())))
        overview.add(to: menu)
        overview.open()
        try await wait { menu.items[0].title != Slowdown.placeholder }
        #expect(menu.items[0].submenu == nil && !menu.items[0].isEnabled)
    }
}
