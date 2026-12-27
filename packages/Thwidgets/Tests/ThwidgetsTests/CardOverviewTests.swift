//
//  CardOverviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thwidgets

@MainActor
struct CardOverviewTests {
    @Test func `it reads each card once when taken, and again only when taken again`() async throws {
        let reader = CountingReader(missing: [.battery])
        let overview = CardOverview(cards: [.cpu, .memory, .battery], reader: reader, measuringTime: .milliseconds(10))
        #expect(overview.models.map(\.card) == [.cpu, .memory])
        #expect(await reader.asked.isEmpty)

        overview.take()
        try await wait { overview.models.allSatisfy { $0.content != nil } }
        try await Task.sleep(for: .milliseconds(100))
        #expect(await reader.asked == [.memory, .cpu])
        #expect(overview.models[0].content?.graphic == .gauge(50), "one reading makes no chart")

        overview.take()
        try await wait { await reader.asked == [.memory, .cpu, .memory, .cpu] }
    }
}
