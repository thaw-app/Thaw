//
//  CardMenuReadingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thwidgets

/// Answers at once until told to hold, and then only when let go.
actor HoldingReader: CardReader {
    private(set) var waiting = 0
    private var isHolding = false
    private var held: [CheckedContinuation<Void, Never>] = []

    func hold() {
        isHolding = true
    }

    func letGo() {
        isHolding = false
        held.forEach { $0.resume() }
        held = []
    }

    func restart() {}

    nonisolated func has(_: Card) -> Bool {
        true
    }

    func samples(for cards: [Card]) async -> [Card: CardSample] {
        if isHolding {
            waiting += 1
            await withCheckedContinuation { held.append($0) }
        }
        return cards.contains(.cpu) ? [.cpu: .cpu(0.5)] : [:]
    }
}

/// The readings a card takes because its menu was opened.
extension CardEngineTests {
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

    @Test func `a menu's reading that comes after the cards are hidden is dropped`() async throws {
        let reader = HoldingReader()
        let engine = CardEngine(surface: .window, store: try temporaryStore(), reader: reader, firstReadingDelay: .zero)
        let cpu = try #require(engine.models.first { $0.card == .cpu })
        var readings = 0
        cpu.onReading = { readings += 1 }
        engine.isMounted = true
        engine.isPresented = true
        try await wait { readings == 1 }
        await reader.hold()
        engine.read(.cpu)
        try await wait { await reader.waiting == 1 }
        engine.isPresented = false
        let before = readings
        await reader.letGo()
        try await Task.sleep(for: .milliseconds(100))
        #expect(readings == before)
    }

    @Test func `a menu's reading that hasn't started when the cards are hidden asks for nothing`() async throws {
        let reader = HoldingReader()
        let engine = CardEngine(surface: .window, store: try temporaryStore(), reader: reader, firstReadingDelay: .zero)
        let cpu = try #require(engine.models.first { $0.card == .cpu })
        var readings = 0
        cpu.onReading = { readings += 1 }
        engine.isMounted = true
        engine.isPresented = true
        try await wait { readings == 1 }
        await reader.hold()
        // Without a pause between them, the reading is cancelled before it can begin.
        engine.read(.cpu)
        engine.isPresented = false
        try await Task.sleep(for: .milliseconds(100))
        let asked = await reader.waiting
        await reader.letGo()
        #expect(asked == 0)
    }
}
