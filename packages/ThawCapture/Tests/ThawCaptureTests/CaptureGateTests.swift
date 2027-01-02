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

    @Test(arguments: [CaptureServiceReply.Failure.captureHung, .captureFailed])
    func aReplyCountsAfterItsCallerGaveUp(failure: CaptureServiceReply.Failure) async throws {
        let (replies, answer) = AsyncStream<CaptureServiceReply>.makeStream()
        let (finished, finish) = AsyncStream<Void>.makeStream()
        let caller = Task {
            try await gate.reply(within: .seconds(5)) {
                defer { finish.finish() }
                for await reply in replies {
                    return reply
                }
                throw CancellationError()
            }
        }
        caller.cancel()
        await #expect(throws: CancellationError.self) { try await caller.value }
        #expect(gate.remaining == nil)

        answer.yield(CaptureServiceReply(frame: nil, generation: 0, failure: failure))
        for await _ in finished {}
        for _ in 0 ..< 100 where failure == .captureHung && gate.remaining == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect((gate.remaining != nil) == (failure == .captureHung))
    }

    @Test(arguments: [true, false])
    func aStartedScreenshotKeepsItsDeadlineAfterCancellation(hangs: Bool) async throws {
        let (started, start) = AsyncStream<Void>.makeStream()
        let (results, answer) = AsyncStream<Int>.makeStream()
        let (finished, finish) = AsyncStream<Void>.makeStream()

        let limit = Duration.seconds(1)
        let caller = Task {
            await gate.run(within: limit) {
                defer { finish.finish() }
                start.finish()
                for await result in results {
                    return result
                }
                return nil
            }
        }

        for await _ in started {}
        caller.cancel()
        #expect(await caller.value == nil)
        #expect(gate.remaining == nil)

        if hangs {
            for _ in 0 ..< 200 where gate.remaining == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
        } else {
            answer.yield(7)
            try await Task.sleep(for: limit + .milliseconds(100))
        }

        #expect((gate.remaining != nil) == hangs)
        answer.finish()
        for await _ in finished {}
    }

    @Test func aCancelledCallerIsNoHang() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await gate.run(within: .seconds(5)) { 7 }
        }
        #expect(await task.value == nil)
        #expect(gate.remaining == nil)
    }
}
