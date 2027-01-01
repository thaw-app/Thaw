//
//  CardTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thwidgets

/// Answers every card and counts what it was asked for.
actor CountingReader: CardReader {
    private(set) var asked: [Card] = []
    private(set) var restarts = 0

    private let missing: Set<Card>
    private var devices: [DeviceBattery]?
    private let (stream, announcer) = AsyncStream.makeStream(of: Void.self)

    init(missing: Set<Card> = []) {
        self.missing = missing
    }

    /// Connects them and says so, as the system does.
    func connect(_ devices: [DeviceBattery]) {
        self.devices = devices
        announcer.yield()
    }

    nonisolated func announcements(for card: Card) -> AsyncStream<Void>? {
        card == .devices ? stream : nil
    }

    func restart() {
        restarts += 1
    }

    nonisolated func has(_ card: Card) -> Bool {
        !missing.contains(card)
    }

    func samples(for cards: [Card]) -> [Card: CardSample] {
        asked += cards
        var all: [Card: CardSample] = [.cpu: .cpu(0.5), .memory: .memory(used: 8, total: 16), .storage: .storage(free: 1, total: 4)]
        all[.devices] = devices.map { .devices($0) }
        return all.filter { cards.contains($0.key) }
    }
}

/// A store with every card in both places.
func temporaryStore() throws -> CardSettingsStore {
    let store = CardSettingsStore(file: URL.temporaryDirectory.appending(path: "ThwidgetsTests/\(UUID().uuidString)/Cards.json"))
    for card in Card.allCases {
        try store.place(card, .both)
    }
    return store
}

@MainActor
func wait(until condition: () async -> Bool) async throws {
    for _ in 0 ..< 200 where await !condition() {
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(await condition())
}

@MainActor
struct CardEngineTests {
    @Test func `reads only while presented and mounted`() async throws {
        let reader = CountingReader()
        let engine = CardEngine(surface: .window, store: try temporaryStore(), reader: reader, firstReadingDelay: .zero)
        engine.isPresented = true
        #expect(!engine.isReading)
        engine.isMounted = true
        #expect(engine.isReading)
        try await wait { await reader.asked.contains(.cpu) }

        engine.isPresented = false
        #expect(!engine.isReading)
        try await Task.sleep(for: .milliseconds(50))
        let count = await reader.asked.count
        try await Task.sleep(for: .milliseconds(2500))
        #expect(await reader.asked.count == count)
    }

    @Test func `keeps the last reading while hidden and measures anew when shown`() async throws {
        let reader = CountingReader()
        let engine = CardEngine(surface: .window, store: try temporaryStore(), reader: reader, firstReadingDelay: .zero)
        let cpu = try #require(engine.models.first { $0.card == .cpu })
        engine.isMounted = true
        engine.isPresented = true
        try await wait { cpu.content != nil }
        engine.isPresented = false
        #expect(cpu.content?.value == "50%")
        engine.isPresented = true
        try await wait { await reader.asked.count(where: { $0 == .cpu }) == 2 }
        #expect(await reader.restarts == 2)
        #expect(cpu.content?.graphic == .chart([50]))
    }

    @Test func `reads nothing for a card placed elsewhere`() async throws {
        let store = try temporaryStore()
        try store.place(.storage, .menuBar)
        let reader = CountingReader()
        let engine = CardEngine(surface: .window, store: store, reader: reader, firstReadingDelay: .zero)
        engine.isMounted = true
        engine.isPresented = true
        try await wait { await reader.asked.contains(.cpu) }
        #expect(await !reader.asked.contains(.storage))
    }

    @Test func `takes over a change made elsewhere when shown again`() throws {
        let store = try temporaryStore()
        let engine = CardEngine(surface: .menuBar, store: store, reader: CountingReader())
        let memory = try #require(engine.models.first { $0.card == .memory })
        try store.place(.cpu, .window)
        engine.isPresented = true
        #expect(engine.models.map(\.card) == [.memory, .network, .battery, .storage, .dock, .audio, .devices, .ports])
        #expect(engine.models.first === memory)
    }
}

extension CardEngineTests {
    @Test func `a card this Mac has nothing for is left out`() throws {
        let engine = CardEngine(surface: .window, store: try temporaryStore(), reader: CountingReader(missing: [.battery]))
        #expect(engine.models.map(\.card) == [.cpu, .memory, .network, .storage, .dock, .audio, .devices, .ports])
    }

    @Test func `opening a card's menu adds to its chart`() async throws {
        let reader = CountingReader()
        let engine = CardEngine(surface: .window, store: try temporaryStore(), reader: reader, firstReadingDelay: .zero)
        let cpu = try #require(engine.models.first { $0.card == .cpu })
        var charts: [CardContent.Graphic?] = []
        cpu.onReading = { charts.append(cpu.content?.graphic) }
        engine.isMounted = true
        engine.isPresented = true
        try await wait { charts.count == 1 }
        // The pass that took the first reading notes the card as charted right after it.
        await Task.yield()
        engine.read(.cpu)
        try await wait { charts.count >= 2 }
        #expect(charts.prefix(2) == [.chart([50]), .chart([50, 50])])
        // The regular readings ask for every card, and the menu only for its own.
        let asked = await reader.asked
        #expect(asked.count(where: { $0 == .cpu }) > asked.count(where: { $0 == .memory }))
        engine.isPresented = false
    }
}

struct CardSettingsTests {
    @Test(arguments: [
        (CardPlacement.off, false, false), (.menuBar, true, false), (.window, false, true), (.both, true, true),
    ])
    func `a placement shows where it says`(placement: CardPlacement, menuBar: Bool, window: Bool) {
        #expect(placement.shows(on: .menuBar) == menuBar)
        #expect(placement.shows(on: .window) == window)
    }

    @Test(arguments: [
        (CardPlacement.off, CardPlacement.off), (.menuBar, .menuBar), (.window, .off), (.both, .menuBar),
    ])
    func `the settings show a saved choice they no longer offer`(saved: CardPlacement, shown: CardPlacement) {
        var settings = CardSettings()
        settings.place(.cpu, saved)
        #expect(settings.offeredPlacement(of: .cpu) == shown)
    }

    @Test func `cards are off until chosen`() {
        #expect(CardSettings().cards(on: .menuBar).isEmpty)
        #expect(CardSettings().cards(on: .window).isEmpty)
    }

    @Test func `a save keeps what only a newer version knows`() throws {
        let file = URL.temporaryDirectory.appending(path: "ThwidgetsTests-\(UUID().uuidString).json")
        try Data(#"[{"card":"weather","placement":"both"},{"card":"cpu","placement":"dock"}]"#.utf8).write(to: file)
        let store = CardSettingsStore(file: file)
        #expect(store.load().placement(of: .cpu) == .off)
        try store.place(.memory, .menuBar)
        let entries = store.load().entries
        #expect(entries.contains(.init(card: "weather", placement: "both")))
        #expect(entries.contains(.init(card: "cpu", placement: "dock")))
        #expect(entries.contains(.init(card: "memory", placement: "menuBar")))
    }
}

struct CardSettingsSavingTests {
    @Test func `saves at the same moment all stay`() {
        let file = URL.temporaryDirectory.appending(path: "ThwidgetsTests/\(UUID().uuidString)/Cards.json")
        for _ in 0 ..< 10 {
            try? FileManager.default.removeItem(at: file)
            DispatchQueue.concurrentPerform(iterations: Card.allCases.count) { index in
                // A store of its own, as another process has.
                _ = try? CardSettingsStore(file: file).place(Card.allCases[index], .menuBar)
            }
            #expect(CardSettingsStore(file: file).load().cards(on: .menuBar) == Card.allCases)
        }
    }
}

struct CardAlertSettingsTests {
    private let store = CardSettingsStore(file: URL.temporaryDirectory.appending(path: "ThwidgetsTests-\(UUID().uuidString).json"))

    @Test func `one choice says where a card is and what it waits for`() throws {
        #expect(store.load().visibility(of: .cpu) == .off)
        for choice in [CardVisibility.onlyWhen(.heat), .always, .onlyWhen(.usual), .off] {
            try store.setVisibility(choice, of: .cpu)
            #expect(store.load().visibility(of: .cpu) == choice)
            #expect(store.load().placement(of: .cpu) == (choice == .off ? .off : .menuBar))
        }
    }

    @Test func `a card that also shows elsewhere stays there when its reason changes`() throws {
        try store.place(.cpu, .both)
        #expect(store.load().visibility(of: .cpu) == .always)
        try store.setVisibility(.onlyWhen(.heat), of: .cpu)
        #expect(store.load().placement(of: .cpu) == .both)
    }

    private func write(_ json: String) throws {
        try Data(json.utf8).write(to: URL(filePath: store.path))
    }

    @Test @MainActor func `a Mac without a battery isn't offered one, but devices can still be connected`() {
        let cards = CardChoices(store: store, reader: CountingReader(missing: [.battery, .devices])).cards
        #expect(cards == Card.allCases.filter { $0 != .battery })
    }

    @Test func `a file that makes no sense is kept beside the new one`() throws {
        let damaged = #"[{"card":"cpu","placement":7}]"#
        try write(damaged)
        try store.place(.memory, .menuBar)
        #expect(store.load().placement(of: .memory) == .menuBar)
        #expect(try String(contentsOf: URL(filePath: store.path + ".damaged"), encoding: .utf8) == damaged)
    }

    @Test func `each file that makes no sense is kept`() throws {
        let damaged = ["first", "second", "third"]
        for text in damaged {
            try write(text)
            try store.place(.memory, .menuBar)
        }
        let kept = try [".damaged", ".damaged-2", ".damaged-3"].map { try String(contentsOf: URL(filePath: store.path + $0), encoding: .utf8) }
        #expect(kept == damaged)
    }

    @Test func `a file from before there was a choice keeps its meaning`() throws {
        try write(#"[{"card":"network","placement":"menuBar","onlyWhenNeeded":true},{"card":"cpu","placement":"both"}]"#)
        let settings = store.load()
        #expect(settings.placement(of: .network) == .menuBar)
        #expect(settings.alertReason(for: .network) == .usual)
        #expect(settings.placement(of: .cpu) == .both)
        #expect(settings.alertReason(for: .cpu) == nil)
    }

    @Test func `the chosen reason is saved, and turning it off forgets it`() throws {
        try store.place(.network, .menuBar)
        try store.setVisibility(.onlyWhen(.offline), of: .network)
        #expect(store.load().alertReason(for: .network) == .offline)
        #expect(store.load().showsOnlyWhenNeeded(.network))
        try store.setVisibility(.always, of: .network)
        #expect(store.load().alertReason(for: .network) == nil)
        #expect(store.load().entries == [.init(card: "network", placement: "menuBar", onlyWhenNeeded: false)])
    }

    @Test func `a reason this version doesn't know, or the card doesn't have, reads as the usual one and is kept`() throws {
        try write(#"[{"card":"cpu","placement":"both","onlyWhenNeeded":true,"alert":"noise"},{"card":"battery","placement":"both","onlyWhenNeeded":true,"alert":"heat"}]"#)
        #expect(store.load().alertReason(for: .cpu) == .usual)
        #expect(store.load().alertReason(for: .battery) == .usual)
        try store.place(.memory, .menuBar)
        #expect(store.load().entries.first?.alert == "noise")
    }
}

struct BatteryTests {
    private func source(_ state: String, charging: Bool = false, _ more: [String: Any] = [:]) -> [String: Any] {
        ["Type": "InternalBattery", "Current Capacity": 80, "Max Capacity": 100, "Power Source State": state, "Is Charging": charging].merging(more) { $1 }
    }

    private func lines(_ source: [String: Any], _ details: [String: Any] = [:]) -> [String] {
        BatteryReader.section(source, details: details)?.items.map(\.title) ?? []
    }

    @Test func `a charger that is connected isn't running on battery`() {
        func detail(_ source: [String: Any]) -> String? {
            BatteryReader.sample(source).map { CardContent($0, after: nil).detail }
        }
        #expect(detail(source("AC Power", charging: true)) == "Charging")
        #expect(detail(source("AC Power")) == "Plugged in")
        #expect(detail(source("Battery Power")) == "On battery")
        #expect(BatteryReader.sample(["Type": "InternalBattery"]) == nil)
    }

    @Test func `the menu tells the time in the direction the battery moves`() {
        let times: [String: Any] = ["Time to Empty": 200, "Time to Full Charge": 65]
        func text(_ minutes: Int) -> String {
            Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        }
        #expect(lines(source("Battery Power", times)) == ["\(text(200)) left"])
        #expect(lines(source("AC Power", charging: true, times)) == ["\(text(65)) until full"])
        #expect(lines(source("AC Power", times)).isEmpty)
        #expect(lines(source("Battery Power", ["Time to Empty": -1])).isEmpty, "the system is still working it out")
    }

    @Test func `health and cycles are left out when the Mac doesn't tell`() {
        let details: [String: Any] = ["CycleCount": 342, "AppleRawMaxCapacity": 4350, "DesignCapacity": 5000]
        let percent = 0.87.formatted(.percent.precision(.fractionLength(0)))
        #expect(lines(source("AC Power", ["BatteryHealth": "Good"]), details) == ["Health: Good, \(percent) of its original capacity", "Cycle count: 342"])
        #expect(lines(source("AC Power"), ["BatteryData": ["FullChargeCapacity": 4350, "DesignCapacity": 5000]]) == ["Health: \(percent) of its original capacity"])
        #expect(lines(source("AC Power", ["BatteryHealth": "Fair"]), ["DesignCapacity": 5000]) == ["Health: Fair"])
        #expect(lines(source("AC Power")).isEmpty)
    }
}

struct CardContentTests {
    @Test func `the chart grows and keeps its length`() {
        var content: CardContent?
        for step in 0 ..< 40 {
            content = CardContent(.cpu(Double(step) / 100), after: content)
        }
        #expect(content?.graphic == .chart(Array(10 ..< 40)))
    }

    @Test func `readings that look the same are equal`() {
        #expect(CardContent(.battery(level: 0.801, isCharging: false), after: nil) == CardContent(.battery(level: 0.804, isCharging: false), after: nil))
        #expect(CardContent(.battery(level: 0.8, isCharging: true), after: nil) != CardContent(.battery(level: 0.8, isCharging: false), after: nil))
    }

    @Test(arguments: [(UInt64(56_543_000_000), "56.5 GB"), (494_350_000_000, "494 GB"), (1_996_000_000_000, "2 TB")])
    func `sizes keep three digits`(free: UInt64, text: String) {
        #expect(CardContent(.storage(free: free, total: free), after: nil).value == text)
    }

    @Test func `odd readings stay in range`() {
        #expect(CardContent(.cpu(.nan), after: nil).value == "0%")
        #expect(CardContent(.memory(used: 5, total: 0), after: nil).graphic == .gauge(0))
        #expect(CardContent(.storage(free: 9, total: 4), after: nil).graphic == .gauge(0))
    }

    @Test func `this Mac answers`() async throws {
        let reader = SystemReader()
        await reader.restart()
        try await Task.sleep(for: .milliseconds(100))
        let samples = await reader.samples(for: Card.allCases)
        #expect(samples[.cpu] != nil)
        #expect(samples[.storage] != nil)
        #expect(samples[.network] != nil)
        guard case let .memory(used, total, _) = samples[.memory] else {
            Issue.record("no memory reading")
            return
        }
        #expect(used > 0 && used <= total)
    }
}
