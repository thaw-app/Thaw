//
//  CaptureGateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import os.lock
import Testing
@testable import ThawCapture

@Suite("Screenshots pause after one hangs")
struct CaptureGateTests {
    private let gate = CaptureGate()

    @Test func anAnswerPassesThrough() async {
        #expect(await gate.run(within: .seconds(5)) { 7 } == 7)
        #expect(await gate.run(within: .seconds(5)) { Int?.none } == nil)
        #expect(gate.remaining == nil)
    }

    @Test func aHangGivesUpAndHoldsBackTheNext() async {
        let hung = await gate.run(within: .milliseconds(20)) { () -> Int? in
            await withUnsafeContinuation { (_: UnsafeContinuation<Int?, Never>) in }
        }
        #expect(hung == nil)
        #expect(gate.remaining != nil)

        let asked = OSAllocatedUnfairLock(initialState: false)
        let next = await gate.run(within: .seconds(5)) { () -> Int? in
            asked.withLock { $0 = true }
            return 7
        }
        #expect(next == nil)
        #expect(!asked.withLock { $0 })
    }

    @Test func hangsThatArriveTogetherStartOnePause() throws {
        gate.noteHang()
        gate.noteHang()
        #expect(try #require(gate.remaining) <= .seconds(120))
    }

    @Test func aCancelledCallerIsNoHang() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await gate.run(within: .seconds(5)) { 7 }
        }
        _ = await task.value
        #expect(gate.remaining == nil)
    }
}
