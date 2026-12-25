//
//  SharedEdgeReadTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@MainActor
struct SharedEdgeReadTests {
    private final class Gate {
        var started = 0
        private var waiting: [CheckedContinuation<CGFloat?, Never>] = []

        func read() async -> CGFloat? {
            started += 1
            return await withCheckedContinuation { waiting.append($0) }
        }

        func answer(_ value: CGFloat?) {
            waiting.removeFirst().resume(returning: value)
        }

        func waitForReads(_ count: Int) async {
            while waiting.count < count { await Task.yield() }
        }
    }

    private let gate = Gate()
    private let reads = SharedEdgeRead<String>(isSame: ==)

    private func ask(_ element: String) -> Task<CGFloat?, Never> {
        Task { await reads.value(for: element) { await gate.read() } }
    }

    @Test("Whoever asks during a read gets its answer, also after the first one to ask was cancelled")
    func readIsShared() async {
        let first = ask("clock")
        await gate.waitForReads(1)
        let second = ask("clock")
        await Task.yield()
        first.cancel()
        gate.answer(12)
        #expect(await second.value == 12)
        #expect(gate.started == 1)

        let later = ask("clock")
        await gate.waitForReads(1)
        gate.answer(20)
        #expect(await later.value == 20)
        #expect(gate.started == 2)
    }

    @Test("Another element is read on its own")
    func otherElementIsNotShared() async {
        let clock = ask("clock")
        await gate.waitForReads(1)
        let battery = ask("battery")
        await gate.waitForReads(2)
        gate.answer(1)
        gate.answer(2)
        #expect(await clock.value == 1)
        #expect(await battery.value == 2)
    }
}
