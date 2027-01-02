//
//  HiddenCardTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thwidgets

/// Answers when told to, with a reading that can change and be announced.
private actor StubReader: CardReader {
    private(set) var passes: [[Card]] = []
    private var isStuck = false
    private var stored: [Card: CardSample] = [.memory: .memory(used: 8, total: 16), .storage: .storage(free: 1, total: 4), .cpu: .cpu(0.5)]
    private let (stream, announcer) = AsyncStream.makeStream(of: Void.self)

    func restart() {}

    nonisolated func has(_: Card) -> Bool {
        true
    }

    nonisolated func announcements(for card: Card) -> AsyncStream<Void>? {
        card == .battery ? stream : nil
    }

    func announce(battery level: Double) {
        stored[.battery] = .battery(level: level, isCharging: false)
        announcer.yield()
    }

    func set(_ card: Card, _ sample: CardSample) {
        stored[card] = sample
    }

    func setStuck(_ isStuck: Bool) {
        self.isStuck = isStuck
    }

    func samples(for cards: [Card]) async -> [Card: CardSample] {
        passes.append(cards)
        while isStuck, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(5))
        }
        return stored.filter { cards.contains($0.key) }
    }
}

@MainActor
struct HiddenCardTests {
    private let store: CardSettingsStore
    private let engine: CardEngine
    private let reader = StubReader()
    private let host = FakeHost()
    private let bar: MenuBarCards

    init() throws {
        store = try temporaryStore()
        engine = CardEngine(surface: .menuBar, store: store, reader: reader, firstReadingDelay: .zero)
        engine.quietInterval = .seconds(1)
        bar = MenuBarCards(engine: engine, store: store, host: host)
    }

    private func start(with cards: Set<Card>, hidden: Set<Card>) throws {
        for card in Card.allCases {
            try store.place(card, cards.contains(card) ? .menuBar : .off)
        }
        bar.hiddenCards = hidden
        bar.start()
    }

    @Test func `one card is hidden and its neighbours stay as they are`() async throws {
        try start(with: [.cpu, .memory, .storage], hidden: [])
        try await wait { host.visible == [.cpu, .memory, .storage] }
        let drawings = host.drawings[.cpu]?.count
        bar.hiddenCards = [.memory]
        #expect(host.visible == [.cpu, .storage])
        #expect(host.drawings[.cpu]?.count == drawings)
        #expect(host.cards.contains(.memory))
    }

    @Test func `hidden cards are read slowly, together, and not drawn`() async throws {
        try start(with: [.memory, .storage, .cpu, .battery], hidden: [.memory, .storage, .cpu, .battery])
        try await wait { await reader.passes.count == 1 }
        #expect(await reader.passes.first.map(Set.init) == [.memory, .storage, .battery])
        await reader.set(.memory, .memory(used: 12, total: 16))
        try await Task.sleep(for: .milliseconds(1700))
        let passes = await reader.passes.dropFirst()
        #expect(!passes.isEmpty && passes.count <= 2)
        #expect(passes.allSatisfy { Set($0) == [.memory, .storage, .cpu] })
        #expect(engine.placed.first { $0.card == .memory }?.content?.graphic == .gauge(75))
        #expect(host.drawings.isEmpty && host.visible.isEmpty)
    }

    @Test func `a hidden card is read when the system announces it`() async throws {
        try start(with: [.battery], hidden: [.battery])
        try await wait { await reader.passes.count == 1 }
        await reader.announce(battery: 0.5)
        try await wait { engine.placed.first?.content?.value == "50%" }
        #expect(await reader.passes.count == 2)
        #expect(host.drawings.isEmpty)
    }

    @Test func `a card is read before it shows`() async throws {
        try start(with: [.memory], hidden: [.memory])
        try await wait { engine.placed.first?.content != nil }
        try await Task.sleep(for: .milliseconds(50))
        await reader.set(.memory, .memory(used: 12, total: 16))
        bar.hiddenCards = []
        #expect(host.visible.isEmpty)
        try await wait { host.visible == [.memory] }
        #expect(host.drawings[.memory]?.map(\.text) == ["75%"])
    }

    @Test func `a reading that takes long doesn't hold a card back`() async throws {
        try start(with: [.memory], hidden: [.memory])
        try await wait { engine.placed.first?.content != nil }
        try await Task.sleep(for: .milliseconds(50))
        await reader.setStuck(true)
        bar.hiddenCards = []
        try await wait { host.visible == [.memory] }
        #expect(host.drawings[.memory]?.map(\.text) == ["50%"])
        await reader.setStuck(false)
    }

    @Test func `a card hidden again before it showed stays hidden`() async throws {
        try start(with: [.memory], hidden: [.memory])
        try await wait { engine.placed.first?.content != nil }
        await reader.setStuck(true)
        bar.hiddenCards = []
        bar.hiddenCards = [.memory]
        try await Task.sleep(for: .milliseconds(350))
        #expect(host.visible.isEmpty && host.drawings.isEmpty)
        await reader.setStuck(false)
    }

    @Test(arguments: [true, false])
    func `a hidden card asks to be shown only when that is chosen`(isOn: Bool) async throws {
        var asked: [String] = []
        bar.onAttention = { asked.append("\($0.rawValue) \($1)") }
        try store.set(.asksForAttention, isOn)
        try start(with: [.battery], hidden: [.battery])
        try await wait { await reader.passes.count == 1 }
        await reader.announce(battery: 0.1)
        try await wait { engine.placed.first?.content?.value == "10%" }
        #expect(asked == (isOn ? ["battery true"] : []))
        try store.set(.asksForAttention, false)
        bar.reload()
        #expect(asked == (isOn ? ["battery true", "battery false"] : []))
    }
}

struct CardAttentionTests {
    private let start = ContinuousClock.now

    private func isAsking(_ attention: inout CardAttention, _ isNeeded: Bool, isHidden: Bool = true, at seconds: Int) -> Bool {
        attention.update(isNeeded: isNeeded, isHidden: isHidden, delay: .zero, now: start + .seconds(seconds))
        return attention.isAsking
    }

    @Test func `it asks once, lets go after a few minutes and rests`() {
        var attention = CardAttention(reason: .usual)
        #expect(isAsking(&attention, true, at: 0))
        #expect(attention.changesAt(delay: .zero) == start + CardAttention.longest)
        #expect(isAsking(&attention, true, isHidden: false, at: 299))
        #expect(!isAsking(&attention, true, at: 300))
        #expect(!isAsking(&attention, true, at: 2000))
        #expect(attention.changesAt(delay: .zero) == nil)
    }

    @Test func `it lets go once the problem is over, and a new one waits its turn`() {
        var attention = CardAttention(reason: .usual)
        #expect(isAsking(&attention, true, at: 0))
        #expect(isAsking(&attention, false, isHidden: false, at: 10))
        #expect(!isAsking(&attention, false, isHidden: false, at: 30))
        #expect(!isAsking(&attention, true, at: 60))
        #expect(attention.changesAt(delay: .zero) == start + CardAttention.rest)
        #expect(isAsking(&attention, true, at: 600))
    }

    @Test func `what the person saw before hiding the card is no news`() {
        var attention = CardAttention(reason: .usual)
        #expect(!isAsking(&attention, true, isHidden: false, at: 0))
        #expect(!isAsking(&attention, true, at: 1))
        #expect(!isAsking(&attention, false, at: 40))
        #expect(isAsking(&attention, true, at: 50))
    }

    @Test func `a reason that has to last is looked at again in time`() {
        var attention = CardAttention(reason: .offline)
        attention.update(isNeeded: true, isHidden: true, delay: .seconds(6), now: start)
        #expect(!attention.isAsking && attention.changesAt(delay: .seconds(6)) == start + .seconds(6))
    }

    @Test func `only a problem undoes the choice to hide a card`() {
        #expect(Card.allCases.filter { $0.attentionReason(chosen: nil) == nil } == [.audio, .ports])
        #expect(Card.cpu.attentionReason(chosen: nil) == .heat)
        #expect(Card.cpu.attentionReason(chosen: .usual) == .usual)
        #expect(Card.ports.attentionReason(chosen: .usual) == .usual)
    }
}
