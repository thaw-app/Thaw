//
//  TemporaryIconHoldTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@MainActor
@Suite("Temporary icon hold")
struct TemporaryIconHoldTests {
    @Test("An icon that stays holds moves off only until the limit")
    func waitEndsAtTheLimit() {
        let hold = TemporaryIconHold()
        let start = ContinuousClock.now

        #expect(hold.remainingWait(forIcons: [700], now: start) == .seconds(5))
        #expect(hold.remainingWait(forIcons: [700], now: start.advanced(by: .seconds(2))) == .seconds(3))
        #expect(hold.remainingWait(forIcons: [700], now: start.advanced(by: .seconds(5))) == nil)
        // A second icon starts its own wait beside the one that stayed.
        #expect(hold.remainingWait(forIcons: [700, 701], now: start.advanced(by: .seconds(60))) == .seconds(5))
    }

    @Test("Without an ownerless icon there is no wait")
    func noIconNoWait() {
        #expect(TemporaryIconHold().remainingWait(forIcons: []) == nil)
    }

    @Test("A postponed apply is rechecked after the wait", .timeLimit(.minutes(1)))
    func recheckRunsAfterTheWait() async {
        let hold = TemporaryIconHold()
        await withCheckedContinuation { continuation in
            hold.postpone(for: .milliseconds(10)) { continuation.resume() }
        }
        #expect(hold.isPostponed)
    }

    @Test("Only the latest postponement is rechecked, and none once it has finished", .timeLimit(.minutes(1)))
    func outdatedRechecksAreSkipped() async throws {
        let hold = TemporaryIconHold()
        var rechecks = [String]()

        hold.postpone(for: .milliseconds(10)) { rechecks.append("first") }
        hold.postpone(for: .milliseconds(10)) { rechecks.append("second") }
        try await Task.sleep(for: .milliseconds(200))
        #expect(rechecks == ["second"])

        hold.postpone(for: .milliseconds(10)) { rechecks.append("third") }
        #expect(hold.finish())
        try await Task.sleep(for: .milliseconds(200))
        #expect(rechecks == ["second"])
        #expect(!hold.finish())
    }
}
