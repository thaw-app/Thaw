//
//  MenuBarCardsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thwidgets

@MainActor
final class FakeHost: CardItemHost {
    var cards: [Card] = []
    var drawings: [Card: [BarContent]] = [:]
    var visible: Set<Card> = []
    var watchesPointer = false
    var panels: [OpenPanel?] = []

    func setWatchesPointer(_ isOn: Bool) {
        watchesPointer = isOn
    }

    func show(_ panel: OpenPanel?, of model: CardModel?) {
        #expect(panel?.card == model?.card)
        panels.append(panel)
    }

    func add(_ card: Card) {
        cards.insert(card, at: 0)
    }

    func remove(_ card: Card) {
        cards.removeAll { $0 == card }
    }

    func draw(_ content: BarContent, in card: Card, isComplete _: Bool) {
        drawings[card, default: []].append(content)
    }

    func setVisible(_ isVisible: Bool, _ card: Card) {
        if isVisible {
            visible.insert(card)
        } else {
            visible.remove(card)
        }
    }
}

@MainActor
struct MenuBarCardsTests {
    private let store: CardSettingsStore
    private let engine: CardEngine
    private let host = FakeHost()
    private let bar: MenuBarCards

    init() throws {
        store = try temporaryStore()
        engine = CardEngine(surface: .menuBar, store: store, reader: CountingReader(), firstReadingDelay: .zero)
        bar = MenuBarCards(engine: engine, store: store, host: host)
    }

    @Test func `each card is an item with its reading, in order`() async throws {
        bar.start()
        #expect(host.cards == Card.allCases)
        try await wait { host.drawings[.cpu]?.last?.text == "50%" }
        #expect(host.drawings[.memory]?.last?.text == "50%")
        #expect(host.drawings[.battery]?.count == 1)
    }

    @Test func `an item waits for the reason that was chosen`() throws {
        try store.setVisibility(.onlyWhen(.heat), of: .cpu)
        bar.reload()
        #expect(!host.visible.contains(.cpu))
        let cpu = try #require(engine.models.first { $0.card == .cpu })
        cpu.content = CardContent(.cpu(0.99), after: nil)
        cpu.onReading?()
        #expect(!host.visible.contains(.cpu))
        cpu.content = CardContent(.cpu(0.1), after: nil, condition: .hot)
        cpu.onReading?()
        #expect(host.visible.contains(.cpu))
    }

    @Test func `an item whose reason already holds stays when it is chosen`() throws {
        bar.reload()
        let audio = try #require(engine.placed.first { $0.card == .audio })
        audio.content = CardContent(.audio(output: "Speakers", volume: 0.5, isMuted: true), after: nil)
        try store.setVisibility(.onlyWhen(.usual), of: .audio)
        bar.reload()
        #expect(host.visible.contains(.audio))
    }

    @Test func `a reading that ends after its card was removed doesn't keep it from coming back`() throws {
        bar.reload()
        let ports = try #require(engine.placed.first { $0.card == .ports })
        try store.place(.ports, .off)
        bar.reload()
        ports.onReading?()
        try store.place(.ports, .menuBar)
        bar.reload()
        #expect(host.cards.contains(.ports))
    }

    @Test func `a choice changes the items at once`() async throws {
        bar.start()
        try store.place(.cpu, .window)
        try await wait { host.cards == [.memory, .network, .battery, .storage, .dock, .audio, .devices, .ports] }
        for card in Card.allCases {
            try store.place(card, .off)
        }
        try await wait { host.cards.isEmpty }
        #expect(!engine.isReading)
        try store.place(.cpu, .menuBar)
        try await wait { host.cards == [.cpu] }
        #expect(engine.isReading)
    }

    @Test func `nothing is read while the items can't be seen`() {
        bar.start()
        #expect(engine.isReading)
        bar.setAwake(false)
        #expect(!engine.isReading)
        bar.setAwake(true)
        #expect(engine.isReading)
    }

    @Test func `hiding every card hides every item`() {
        bar.start()
        bar.hiddenCards = Set(Card.allCases)
        #expect(host.visible.isEmpty)
        #expect(engine.quiet == Set(Card.allCases))
    }

    @Test func `an item that shows only when needed waits for a reason`() async throws {
        for card in [Card.cpu, .storage] {
            try store.setVisibility(.onlyWhen(.usual), of: card)
        }
        bar.start()
        try await wait { host.drawings[.memory]?.last?.text == "50%" }
        #expect(!host.visible.contains(.cpu))
        #expect(host.drawings[.cpu] == nil)
        #expect(host.visible.contains(.memory))
        try store.setVisibility(.always, of: .cpu)
        try await wait { host.visible.contains(.cpu) }
        #expect(!host.visible.contains(.storage))
    }
}

@MainActor
struct DrawingTests {
    @Test(arguments: [
        (CardSample.cpu(0.10), CardSample.cpu(0.14), false), (.cpu(0.10), .cpu(0.15), true), (.cpu(0.79), .cpu(0.81), true),
        (.memory(used: 50, total: 100), .memory(used: 51, total: 100), false), (.memory(used: 50, total: 100), .memory(used: 52, total: 100), true),
        (.network(down: 0, up: 0), .network(down: 40000, up: 0), false), (.network(down: 0, up: 0), .network(down: 0, up: 50000), true),
        (.network(down: 800_000, up: 0), .network(down: 900_000, up: 0), false), (.network(down: 800_000, up: 0), .network(down: 0, up: 0), true),
        (.audio(output: "Speakers", volume: 0.5, isMuted: false), .audio(output: "Speakers", volume: 0.51, isMuted: false), true),
    ])
    func `only a change worth seeing is drawn`(old: CardSample, new: CardSample, isWorth: Bool) {
        let drawn = CardContent(old, after: nil)
        #expect(CardContent(new, after: drawn).isWorthDrawing(after: drawn) == isWorth)
    }

    @Test(arguments: [(Duration.seconds(60), ["10%"]), (.zero, ["10%", "12%"])])
    func `small changes wait for the refresh`(interval: Duration, texts: [String]) throws {
        let store = try temporaryStore()
        for card in Card.allCases {
            try store.place(card, card == .cpu ? .menuBar : .off)
        }
        let engine = CardEngine(surface: .menuBar, store: store, reader: CountingReader(), firstReadingDelay: .seconds(60))
        let host = FakeHost()
        let bar = MenuBarCards(engine: engine, store: store, host: host, refreshInterval: interval)
        let model = try #require(engine.models.first)
        model.content = CardContent(.cpu(0.10), after: nil)
        bar.reload()
        model.content = CardContent(.cpu(0.12), after: model.content)
        model.onReading?()
        #expect(host.drawings[.cpu]?.map(\.text) == texts)
        bar.redraw(.cpu)
        #expect(host.drawings[.cpu]?.last?.text == "12%")
    }

    @Test func `the picture takes the menu bar's color`() throws {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.black.setFill()
            rect.fill()
            return true
        }
        let picture = try #require(BarItemView.picture(of: image, color: .white, scale: 2))
        #expect(picture.width == 8)
        let pixel = try #require(NSBitmapImageRep(cgImage: picture).colorAt(x: 4, y: 4))
        #expect(pixel.redComponent > 0.99 && pixel.alphaComponent > 0.99)
    }
}

struct CardAlertTests {
    @Test func `it comes after its delay and stays a while after the last reason`() {
        var alert = CardAlert()
        let start = ContinuousClock.now
        func update(_ isNeeded: Bool, at seconds: Int) -> Bool {
            alert.update(isNeeded: isNeeded, delay: .seconds(6), now: start + .seconds(seconds))
            return alert.isShown
        }
        #expect(!update(true, at: 0))
        #expect(!update(false, at: 2))
        #expect(!update(true, at: 4))
        #expect(!update(true, at: 8))
        #expect(update(true, at: 10))
        #expect(update(false, at: 20))
        #expect(update(true, at: 38))
        #expect(update(false, at: 60))
        #expect(!update(false, at: 68))
    }

    @Test func `it says when it goes, once nothing needs it any more`() {
        var alert = CardAlert()
        let start = ContinuousClock.now
        alert.update(isNeeded: true, delay: .zero, now: start)
        #expect(alert.goesAt == nil)
        alert.update(isNeeded: false, delay: .zero, now: start + .seconds(1))
        #expect(alert.isShown && alert.goesAt == start + CardAlert.linger)
        alert.update(isNeeded: false, delay: .zero, now: start + CardAlert.linger)
        #expect(!alert.isShown && alert.goesAt == nil)
    }

    @Test(arguments: [
        (CardSample.cpu(0.81), true), (.cpu(0.8), false),
        (.memory(used: 15, total: 16), false), (.memory(used: 8, total: 16, isLow: true), true),
        (.battery(level: 0.2, isCharging: false), true), (.battery(level: 0.2, isCharging: true), false),
        (.battery(level: 0.2, isCharging: false, isPluggedIn: true), false),
        (.storage(free: 9, total: 100), true), (.storage(free: 10, total: 100), false),
        (.network(down: 0, up: 2_000_000), true), (.network(down: 900_000, up: 900_000), false),
        (.dock(name: "TS4", monitors: 0, failing: "MSI"), true), (.dock(name: nil, monitors: 0, failing: nil), false),
        (.audio(output: "Speakers", volume: 0.5, isMuted: true), true), (.audio(output: "Speakers", volume: 0, isMuted: false), false),
    ])
    func `each card knows its reason`(sample: CardSample, isNeeded: Bool) {
        #expect(CardContent(sample, after: nil).needsAttention == isNeeded)
    }

    @Test func `heat and a lost connection are reasons of their own`() {
        let hot = CardContent(.cpu(0.1), after: nil, condition: .hot)
        #expect(hot.isNeeded(for: .heat) && !hot.isNeeded(for: .usual))
        #expect(hot.detail == "Running hot")
        #expect(CardContent(.cpu(0.1), after: nil, condition: .veryHot).isNeeded(for: .heat))
        #expect(hot.isWorthDrawing(after: CardContent(.cpu(0.1), after: nil)))

        let offline = CardContent(.network(down: 0, up: 0), after: nil, condition: .offline)
        #expect(offline.isNeeded(for: .offline) && !offline.isNeeded(for: .usual))
        #expect(!CardContent(.network(down: 9_000_000, up: 0), after: nil).isNeeded(for: .offline))
        let bar = BarContent(.network, offline)
        #expect(bar.text == "Offline" && bar.secondText == nil && bar.graphic == .symbol("network.slash"))
        #expect(NSImage(systemSymbolName: "network.slash", accessibilityDescription: nil) != nil)
    }

    @Test func `macOS decides what is hot`() {
        #expect([ProcessInfo.ThermalState.nominal, .fair, .serious, .critical].map(CardCondition.init) == [nil, nil, .hot, .veryHot])
    }
}

struct NetworkTests {
    @Test func `speed is measured per interface`() {
        var meter = NetworkMeter()
        let start = ContinuousClock.now
        #expect(meter.sample(["en0": .init(received: 1000, sent: 500)], now: start) == nil)
        // en5 was just plugged in with a total of its own, and only its next bytes count.
        #expect(meter.sample(["en0": .init(received: 5000, sent: 1500), "en5": .init(received: 9_000_000, sent: 0)], now: start + .seconds(2)) == .network(down: 2000, up: 500))
        #expect(meter.sample(["en0": .init(received: 0, sent: 0), "en5": .init(received: 9_000_100, sent: 0)], now: start + .seconds(3)) == .network(down: 100, up: 0))
    }

    @Test(arguments: [(3000.0, "↓ 0 KB/s"), (37000, "↓ 40 KB/s"), (999_000, "↓ 1.0 MB/s"), (1_240_000, "↓ 1.2 MB/s"), (112_400_000, "↓ 112 MB/s")])
    func `speeds are rounded to what is worth redrawing`(down: Double, text: String) {
        #expect(CardContent(.network(down: down, up: 0), after: nil).value == text)
    }

    @Test func `interfaces are named as the system names them`() {
        let names = NetworkReader.counters().keys
        #expect(!names.isEmpty)
        #expect(names.allSatisfy { if_nametoindex($0) != 0 })
    }

    @Test func `the chart is drawn to its peak`() {
        let first = CardContent(.network(down: 1_000_000, up: 0), after: nil)
        #expect(CardContent(.network(down: 4_000_000, up: 0), after: first).graphic == .chart([25, 100]))
        #expect(CardContent(.network(down: 20000, up: 0), after: nil).graphic == .chart([20]))
    }
}

@MainActor
struct BarContentTests {
    @Test func `the network item keeps its width`() {
        let widths = [0, 40000, 112_000_000].map { BarContent(.network, CardContent(.network(down: $0, up: 0), after: nil)).image().size.width }
        #expect(Set(widths).count == 1)
    }

    @Test func `the item keeps its width from one digit to two`() {
        let widths = [0.05, 0.42, 0.99].map { BarContent(.cpu, CardContent(.cpu($0), after: nil)).image().size.width }
        #expect(Set(widths).count == 1)
    }

    @Test(arguments: [(0.0, "battery.0percent"), (0.62, "battery.50percent"), (0.9, "battery.100percent")])
    func `the battery symbol follows the level`(level: Double, symbol: String) {
        let content = BarContent(.battery, CardContent(.battery(level: level, isCharging: false), after: nil))
        #expect(content.graphic == .symbol(symbol))
        #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
    }
}
