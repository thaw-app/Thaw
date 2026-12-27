//
//  EscalatingPauseTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
import ThawConcurrency

@Suite("A pause that grows each time it is needed again")
struct EscalatingPauseTests {
    private let start = ContinuousClock.now
    private let fresh = EscalatingPause(initial: .seconds(120), maximum: .seconds(480), resetAfter: .seconds(300))

    @Test func endsOnItsOwn() {
        var pause = fresh
        #expect(pause.remaining(at: start) == nil)
        pause.start(at: start)
        #expect(pause.remaining(at: start + .seconds(30)) == .seconds(90))
        #expect(pause.remaining(at: start + .seconds(120)) == nil)
    }

    @Test func doublesUpToTheMaximumWhileTroubleReturns() {
        var pause = fresh
        var now = start
        var lengths = [Duration]()
        for _ in 0 ..< 4 {
            let length = pause.start(at: now)
            lengths.append(length)
            now += length + .seconds(10)
        }
        #expect(lengths == [.seconds(120), .seconds(240), .seconds(480), .seconds(480)])
    }

    @Test func quietAfterThePauseResetsIt() {
        var pause = fresh
        pause.start(at: start)
        let length = pause.start(at: start + .seconds(120 + 301))
        #expect(length == .seconds(120))
    }

    @Test func endingEarlyKeepsTheLongerNextPause() {
        var pause = fresh
        pause.start(at: start)
        pause.end(at: start + .seconds(5))
        #expect(pause.remaining(at: start + .seconds(5)) == nil)
        let length = pause.start(at: start + .seconds(6))
        #expect(length == .seconds(240))
    }
}
