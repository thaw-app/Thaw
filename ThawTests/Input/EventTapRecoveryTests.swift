//
//  EventTapRecoveryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import Foundation
import notify
import Testing
@testable import Thaw

@Suite("Event tap recovery")
struct EventTapRecoveryTests {
    private let start = ContinuousClock.now

    private func allows(_ recovery: inout EventTapRecovery, _ instant: ContinuousClock.Instant, trusted: Bool) -> Bool {
        recovery.allowsReenable(afterTimeoutAt: instant, isTrusted: trusted)
    }

    @Test("One timeout while trusted is re-enabled")
    func singleTimeout() {
        var recovery = EventTapRecovery()
        #expect(allows(&recovery, start, trusted: true))
        #expect(!recovery.isSuspended(at: start))
    }

    @Test("A timeout without trust is never re-enabled")
    func untrusted() {
        var recovery = EventTapRecovery()
        #expect(!allows(&recovery, start, trusted: false))
    }

    @Test("The second timeout inside the window suspends the tap, then lets it back")
    func repeatedTimeouts() {
        var recovery = EventTapRecovery()
        #expect(allows(&recovery, start, trusted: true))
        let second = start + .seconds(20.7)
        #expect(!allows(&recovery, second, trusted: true))
        #expect(recovery.isSuspended(at: second + .seconds(59)))
        #expect(!recovery.isSuspended(at: second + .seconds(60)))
        #expect(allows(&recovery, second + .seconds(61), trusted: true))
    }

    @Test("Timeouts further apart than the window do not add up")
    func sparseTimeouts() {
        var recovery = EventTapRecovery()
        for step in 0 ..< 5 {
            #expect(allows(&recovery, start + .seconds(61 * step), trusted: true))
        }
    }

    @Test("The 18 December 2026 lockout stops at the second notice even if trust is misreported")
    func recordedLockout() {
        let hotkey: [Duration] = [.seconds(0), .seconds(20.681), .seconds(26.061), .seconds(150.052)]
        var recovery = EventTapRecovery()
        let answers = hotkey.prefix(2).map { allows(&recovery, start + $0, trusted: true) }
        #expect(answers == [true, false])
        #expect(recovery.isSuspended(at: start + hotkey[2]))
    }
}

@Suite("Event tap privilege")
struct EventTapPrivilegeTests {
    @Test("A change notice reaches the handler once per delay", .timeLimit(.minutes(1)))
    @MainActor
    func changeNotice() async {
        let notice = "com.stonerl.Thaw.tests.\(UUID().uuidString)"
        let (calls, continuation) = AsyncStream.makeStream(of: Void.self)
        let subscription = EventTapPrivilege.onChange(of: notice, delays: [.zero, .zero]) {
            continuation.yield()
        }
        notify_post(notice)
        var received = calls.makeAsyncIterator()
        await received.next()
        await received.next()
        subscription.cancel()
    }
}
