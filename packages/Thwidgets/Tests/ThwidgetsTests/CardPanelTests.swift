//
//  CardPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thwidgets

struct CardHoverTests {
    private let start = ContinuousClock.now

    private func at(_ milliseconds: Int) -> ContinuousClock.Instant {
        start + .milliseconds(milliseconds)
    }

    /// Resting on the CPU's item until its panel opens.
    private func opened() -> CardHover {
        var hover = CardHover()
        hover.enter(.cpu, now: at(0))
        hover.advance(now: at(400))
        return hover
    }

    @Test func `it opens once the pointer has rested, and passing by opens nothing`() {
        var hover = CardHover()
        hover.enter(.cpu, now: at(0))
        hover.advance(now: at(399))
        #expect(hover.shown == nil && hover.deadline == at(400))
        hover.leave(.cpu, now: at(399))
        hover.enter(.memory, now: at(399))
        hover.advance(now: at(500))
        #expect(hover.shown == nil)
        hover.advance(now: at(799))
        #expect(hover.shown == .memory && hover.deadline == nil)
    }

    @Test func `it stays while the pointer crosses to the panel, and closes when it has left both`() {
        var hover = opened()
        hover.leave(.cpu, now: at(1000))
        hover.advance(now: at(1200))
        #expect(hover.shown == .cpu)
        hover.setOverPanel(true, now: at(1200))
        #expect(hover.deadline == nil)
        hover.advance(now: at(9000))
        #expect(hover.shown == .cpu)
        hover.setOverPanel(false, now: at(9000))
        hover.advance(now: at(9250))
        #expect(hover.shown == nil && hover.deadline == nil)
    }

    @Test func `the next item takes over, in whichever order the pointer's moves are told`() {
        var hover = opened()
        hover.enter(.memory, now: at(1000))
        hover.leave(.cpu, now: at(1001))
        hover.advance(now: at(1250))
        #expect(hover.shown == .memory)
    }

    @Test func `a click closes it, and it stays closed until the pointer comes back`() {
        var hover = opened()
        hover.click(.cpu)
        #expect(hover.shown == nil && hover.deadline == nil)
        hover.enter(.cpu, now: at(2000))
        #expect(hover.deadline == nil)
        hover.leave(.cpu, now: at(3000))
        hover.enter(.cpu, now: at(4000))
        hover.advance(now: at(4400))
        #expect(hover.shown == .cpu)
    }
}

struct CardPeekTests {
    private let start = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        start + .seconds(seconds)
    }

    private func sound(_ percent: Int, _ output: String = "Speakers") -> PeekState {
        .sound(output: output, percent: percent, isMuted: false)
    }

    @Test func `the first reading is no news, and a change shows for a few seconds`() {
        var peek = CardPeek()
        peek.update(.battery, .charger(isConnected: false), now: at(0))
        #expect(peek.shown == nil)
        peek.update(.battery, .charger(isConnected: true), now: at(60))
        #expect(peek.shown == .battery && peek.deadline == at(63))
        peek.advance(now: at(62))
        #expect(peek.shown == .battery)
        peek.advance(now: at(63))
        #expect(peek.shown == nil && peek.deadline == nil)
    }

    @Test func `turning the volume keeps one card open`() {
        var peek = CardPeek()
        peek.update(.audio, sound(10), now: at(0))
        for step in 1 ... 10 {
            peek.update(.audio, sound(10 + step), now: at(Double(step)))
            peek.advance(now: at(Double(step)))
            #expect(peek.shown == .audio)
        }
        peek.advance(now: at(13))
        #expect(peek.shown == nil)
        peek.update(.audio, sound(20), now: at(14))
        #expect(peek.shown == nil, "nothing changed")
        peek.update(.audio, sound(20, "AirPods Pro"), now: at(14))
        #expect(peek.shown == .audio)
    }

    @Test func `a change during the pause is told later, and not at all when it went back`() {
        var peek = CardPeek()
        peek.update(.battery, .charger(isConnected: false), now: at(0))
        peek.update(.battery, .charger(isConnected: true), now: at(1))
        peek.advance(now: at(4))
        peek.update(.battery, .charger(isConnected: false), now: at(5))
        #expect(peek.shown == nil)
        var other = peek
        peek.update(.battery, .charger(isConnected: false), now: at(11))
        #expect(peek.shown == .battery)
        other.update(.battery, .charger(isConnected: true), now: at(11))
        #expect(other.shown == nil)
    }

    @Test func `a connection that drops for a moment is no news`() {
        var peek = CardPeek()
        for second in stride(from: 0.0, through: 6, by: 2) {
            peek.update(.network, .connection(isOffline: false), now: at(second))
        }
        peek.update(.network, .connection(isOffline: true), now: at(8))
        peek.update(.network, .connection(isOffline: false), now: at(12))
        peek.update(.network, .connection(isOffline: true), now: at(20))
        #expect(peek.shown == nil)
        peek.update(.network, .connection(isOffline: true), now: at(26))
        #expect(peek.shown == .network)
    }

    @Test func `a battery is news as it gets low, not as it recovers`() {
        var peek = CardPeek()
        peek.update(.devices, .lowBatteries(["case"]), now: at(0))
        #expect(peek.shown == nil, "it was low before")
        peek.update(.devices, .lowBatteries([]), now: at(1))
        #expect(peek.shown == nil)
        peek.update(.devices, .lowBatteries(["mouse"]), now: at(2))
        #expect(peek.shown == .devices)
        peek.advance(now: at(5))
        peek.update(.devices, .lowBatteries([]), now: at(6))
        peek.update(.devices, .lowBatteries(["mouse"]), now: at(7))
        #expect(peek.shown == nil, "a level that wavers is told once")
    }

    @Test func `two changes at once take turns`() {
        var peek = CardPeek()
        for (card, state) in [(Card.audio, sound(1)), (.devices, .lowBatteries([]))] {
            peek.update(card, state, now: at(0))
        }
        peek.update(.audio, sound(2), now: at(1))
        peek.update(.devices, .lowBatteries(["mouse"]), now: at(2))
        #expect(peek.shown == .audio)
        peek.advance(now: at(4))
        #expect(peek.shown == .devices && peek.deadline == at(7))
        peek.forget(.devices, now: at(5))
        peek.advance(now: at(5))
        #expect(peek.shown == nil)
    }

    @Test func `each reading knows what its card is shown for`() {
        #expect(CardContent(.network(down: 0, up: 0), after: nil, condition: .offline).peekState == .connection(isOffline: true))
        #expect(CardContent(.battery(level: 0.5, isCharging: false, isPluggedIn: true), after: nil).peekState == .charger(isConnected: true))
        #expect(CardContent(.audio(output: "MSI", volume: 0.5, isMuted: true), after: nil).peekState == .sound(output: "MSI", percent: 50, isMuted: true))
        #expect(CardContent(.cpu(1), after: nil).peekState == nil)
    }
}

@MainActor
struct CardPanelsTests {
    private let hovering = OpenPanel(card: .cpu, reason: .hover)

    @Test func `hovering opens the panel and leaving closes it, but only when it was chosen`() async throws {
        var shown: [OpenPanel?] = []
        let panels = CardPanels { shown.append($0) }
        panels.handle(.entered(.cpu))
        try await Task.sleep(for: .milliseconds(500))
        #expect(shown.isEmpty)
        panels.opensOnHover = true
        panels.handle(.entered(.cpu))
        try await wait { shown == [hovering] }
        panels.handle(.left(.cpu))
        panels.handle(.enteredPanel)
        try await Task.sleep(for: .milliseconds(350))
        #expect(shown == [hovering])
        panels.handle(.leftPanel)
        try await wait { shown == [hovering, nil] }
    }

    @Test func `an open panel or menu keeps changes from showing over it`() async throws {
        var shown: [OpenPanel?] = []
        let panels = CardPanels { shown.append($0) }
        panels.opensOnHover = true
        panels.peeks = true
        panels.absorb(.charger(isConnected: false), of: .battery)
        panels.absorb(.lowBatteries([]), of: .devices)
        panels.handle(.entered(.cpu))
        try await wait { shown == [hovering] }
        panels.absorb(.charger(isConnected: true), of: .battery)
        #expect(shown == [hovering])
        panels.handle(.openedMenu(.cpu))
        #expect(shown == [hovering, nil])
        panels.absorb(.lowBatteries(["mouse"]), of: .devices)
        #expect(shown.count == 2)
        panels.handle(.closedMenu(.cpu, isOverItem: false))
        #expect(shown.count == 2)
    }

    @Test func `a change shows its card, and going to sleep closes it`() {
        var shown: [OpenPanel?] = []
        let panels = CardPanels { shown.append($0) }
        panels.absorb(.charger(isConnected: false), of: .battery)
        panels.absorb(.charger(isConnected: true), of: .battery)
        #expect(shown.isEmpty, "off until chosen")
        panels.peeks = true
        panels.absorb(.charger(isConnected: false), of: .battery)
        panels.absorb(.charger(isConnected: true), of: .battery)
        #expect(shown == [OpenPanel(card: .battery, reason: .peek)])
        panels.close()
        #expect(shown.count == 2 && shown.last == .some(nil))
        panels.absorb(.charger(isConnected: false), of: .battery)
        #expect(shown.count == 2, "what changed meanwhile is no news")
    }

    @Test func `the choice reaches the items at once`() async throws {
        let store = try temporaryStore()
        let engine = CardEngine(surface: .menuBar, store: store, reader: CountingReader(), firstReadingDelay: .zero)
        let host = FakeHost()
        let bar = MenuBarCards(engine: engine, store: store, host: host)
        bar.start()
        #expect(!host.watchesPointer)
        try store.set(.openOnHover, true)
        try store.set(.peek, true)
        try await wait { host.watchesPointer }
        let audio = try #require(engine.models.first { $0.card == .audio })
        for volume in [0.1, 0.2] {
            audio.content = CardContent(.audio(output: "Speakers", volume: volume, isMuted: false), after: nil)
            audio.onReading?()
        }
        #expect(host.panels == [OpenPanel(card: .audio, reason: .peek)])
        bar.hiddenCards = Set(Card.allCases)
        #expect(host.panels.last == .some(nil))
    }

    @Test func `the panel stays below its item and on the screen`() {
        let screen = NSRect(x: 0, y: 0, width: 1000, height: 975)
        let size = CGSize(width: 260, height: 100)
        func origin(_ x: CGFloat) -> NSPoint {
            CardPanelWindow.origin(of: size, below: NSRect(x: x, y: 976, width: 40, height: 24), in: screen)
        }
        #expect(origin(500) == NSPoint(x: 390, y: 871))
        #expect(origin(980).x == 732)
        #expect(origin(0).x == 8)
        #expect(CardPanelWindow.origin(of: size, below: nil, in: screen) == NSPoint(x: 732, y: 871))
    }
}

struct CardOptionTests {
    private let store = CardSettingsStore(file: URL.temporaryDirectory.appending(path: "ThwidgetsTests-\(UUID().uuidString).json"))

    /// The entries as the version before the options read and wrote them.
    private struct OldEntry: Codable {
        var card: String
        var placement: String
        var onlyWhenNeeded: Bool?
        var alert: String?
    }

    @Test func `options are off until chosen, and a file from before keeps its meaning`() throws {
        #expect(!store.load().isOn(.openOnHover) && !store.load().isOn(.peek))
        try Data(#"[{"card":"audio","placement":"menuBar","onlyWhenNeeded":true}]"#.utf8).write(to: URL(filePath: store.path))
        try store.set(.peek, true)
        let settings = store.load()
        #expect(settings.isOn(.peek) && !settings.isOn(.openOnHover))
        #expect(settings.cards(on: .menuBar) == [.audio] && settings.showsOnlyWhenNeeded(.audio))
        try store.set(.peek, false)
        #expect(!store.load().isOn(.peek))
    }

    @Test func `a save by the version before keeps the options and the new card`() throws {
        try store.set(.openOnHover, true)
        try store.place(.devices, .menuBar)
        try store.setVisibility(.onlyWhen(.usual), of: .devices)
        let file = URL(filePath: store.path)
        let old = try JSONDecoder().decode([OldEntry].self, from: Data(contentsOf: file))
        try JSONEncoder().encode(old).write(to: file)
        #expect(store.load().isOn(.openOnHover))
        #expect(store.load().cards(on: .menuBar) == [.devices])
        #expect(store.load().alertReason(for: .devices) == .usual)
    }

    @Test func `only the cards that measure a rate slow down`() {
        #expect(Card.cpu.interval(readsRatesSlowly: false) == .seconds(2) && Card.network.interval(readsRatesSlowly: false) == .seconds(2))
        #expect(Card.cpu.interval(readsRatesSlowly: true) == .seconds(4) && Card.network.interval(readsRatesSlowly: true) == .seconds(4))
        for card in Card.allCases where !card.isRate {
            #expect(card.interval(readsRatesSlowly: true) == card.interval)
        }
    }

    @Test @MainActor func `the pace is offered only with a widget it changes`() throws {
        try store.place(.memory, .menuBar)
        #expect(!CardChoices(store: store, reader: CountingReader()).hasMenuBarRates)
        try store.place(.network, .menuBar)
        #expect(CardChoices(store: store, reader: CountingReader()).hasMenuBarRates)
    }

    @Test @MainActor func `a chosen pace reaches a running engine and survives a restart`() async throws {
        let store = try temporaryStore()
        let engine = CardEngine(surface: .menuBar, store: store, reader: CountingReader(), firstReadingDelay: .zero)
        let bar = MenuBarCards(engine: engine, store: store, host: FakeHost())
        bar.start()
        #expect(!engine.readsRatesSlowly)
        CardChoices(store: store, reader: CountingReader()).set(.readsRatesSlowly, true)
        try await wait { engine.readsRatesSlowly }
        #expect(CardEngine(surface: .menuBar, store: store, reader: CountingReader()).readsRatesSlowly)
    }

    @Test func `a state only a newer version knows reads as off`() throws {
        try Data(#"[{"card":"option.peek","placement":"sometimes"}]"#.utf8).write(to: URL(filePath: store.path))
        #expect(!store.load().isOn(.peek))
    }
}
