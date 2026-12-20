//
//  OverflowExpansionGateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawAXCore

struct OverflowExpansionGateTests {
    @Test
    func `an expansion is called off once every caller waiting for it is cancelled, and not before`() async {
        let gate = OverflowExpansionGate()
        let (started, starting) = AsyncStream<Void>.makeStream()
        var starts = started.makeAsyncIterator()

        let (aloneGo, aloneRelease) = AsyncStream<Void>.makeStream()
        let alone = Task {
            await gate.expand(on: 1) {
                starting.yield()
                var go = aloneGo.makeAsyncIterator()
                _ = await go.next()
                return !Task.isCancelled
            }
        }
        _ = await starts.next()
        alone.cancel()
        while await gate.waiters(on: 1) > 0 {
            await Task.yield()
        }
        aloneRelease.yield()
        #expect(await alone.value == false)

        let (sharedGo, sharedRelease) = AsyncStream<Void>.makeStream()
        let first = Task {
            await gate.expand(on: 2) {
                starting.yield()
                var go = sharedGo.makeAsyncIterator()
                _ = await go.next()
                return !Task.isCancelled
            }
        }
        _ = await starts.next()
        let second = Task {
            await gate.expand(on: 2) {
                Issue.record("a second press while one is in flight")
                return false
            }
        }
        while await gate.waiters(on: 2) < 2 {
            await Task.yield()
        }
        first.cancel()
        while await gate.waiters(on: 2) > 1 {
            await Task.yield()
        }
        sharedRelease.yield()
        #expect(await second.value)
        #expect(await first.value == false)
    }

    @Test
    func `a cancelled caller stops waiting while the press goes on for the others`() async {
        let gate = OverflowExpansionGate()
        let events = Events()
        let (started, starting) = AsyncStream<Void>.makeStream()
        var starts = started.makeAsyncIterator()
        let (go, release) = AsyncStream<Void>.makeStream()

        let leaving = Task {
            let expanded = await gate.expand(on: 4) {
                starting.yield()
                var next = go.makeAsyncIterator()
                _ = await next.next()
                return !Task.isCancelled
            }
            await events.add("left")
            return expanded
        }
        _ = await starts.next()
        let staying = Task {
            await gate.expand(on: 4) { false }
        }
        while await gate.waiters(on: 4) < 2 {
            await Task.yield()
        }
        leaving.cancel()

        let deadline = ContinuousClock.now + .seconds(2)
        while await events.list.isEmpty, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(await events.list == ["left"], "the cancelled caller is still waiting on the press")
        #expect(await gate.waiters(on: 4) == 1)

        release.yield()
        #expect(await staying.value)
        #expect(await leaving.value == false)
    }

    private actor Events {
        var list: [String] = []
        func add(_ event: String) { list.append(event) }
    }

    @Test
    func `a caller after every waiter left gets its own press, once the cancelled one has ended`() async {
        let gate = OverflowExpansionGate()
        let events = Events()
        let (started, starting) = AsyncStream<Void>.makeStream()
        var starts = started.makeAsyncIterator()
        let (go, release) = AsyncStream<Void>.makeStream()

        let cancelled = Task {
            await gate.expand(on: 3) {
                starting.yield()
                await Task.detached {
                    var next = go.makeAsyncIterator()
                    _ = await next.next()
                }.value
                await events.add("cancelled press ended")
                return !Task.isCancelled
            }
        }
        _ = await starts.next()
        cancelled.cancel()
        while await gate.waiters(on: 3) > 0 {
            await Task.yield()
        }

        let fresh = Task {
            await gate.expand(on: 3) {
                await events.add("fresh press")
                return true
            }
        }
        while await gate.waiters(on: 3) < 1 {
            await Task.yield()
        }
        #expect(await events.list.isEmpty)
        release.yield()

        #expect(await fresh.value)
        #expect(await cancelled.value == false)
        #expect(await events.list == ["cancelled press ended", "fresh press"])
    }
}
