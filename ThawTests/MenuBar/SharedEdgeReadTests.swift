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
        var callers = 0
        private var waiting: [CheckedContinuation<CGFloat?, Never>] = []

        func read() async -> CGFloat? {
            started += 1
            return await withCheckedContinuation { waiting.append($0) }
        }

        func answer(_ value: CGFloat?) {
            waiting.removeFirst().resume(returning: value)
        }

        /// A caller joins the running read in the same turn it is counted in.
        func waitForCallers(_ count: Int) async {
            while callers < count { await Task.yield() }
        }

        func waitForReads(_ count: Int) async {
            while waiting.count < count { await Task.yield() }
        }
    }

    private let gate = Gate()
    private let reads = SharedEdgeRead<String>(isSame: ==)

    private func ask(_ element: String) -> Task<CGFloat?, Never> {
        Task {
            gate.callers += 1
            return await reads.value(for: element) { await gate.read() }
        }
    }

    @Test("Whoever asks during a read gets its answer, also after the first one to ask was cancelled")
    func readIsShared() async {
        let first = ask("clock")
        await gate.waitForReads(1)
        let second = ask("clock")
        await gate.waitForCallers(2)
        first.cancel()
        gate.answer(12)
        #expect(await second.value == 12)
        _ = await first.value
        #expect(gate.started == 1)

        let later = ask("clock")
        await gate.waitForReads(1)
        gate.answer(20)
        #expect(await later.value == 20)
        #expect(gate.started == 2)
    }

    @Test("A read from before the last follower left does not answer the next one")
    func forgottenReadIsNotShared() async {
        let old = ask("clock")
        await gate.waitForReads(1)
        reads.forget()
        let new = ask("clock")
        await gate.waitForReads(2)
        gate.answer(1)
        gate.answer(2)
        #expect(await old.value == 1)
        #expect(await new.value == 2)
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
