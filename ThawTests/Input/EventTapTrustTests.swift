//
//  EventTapTrustTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import Foundation
import notify
import os.lock
import Testing
@testable import Thaw

@Suite("Event tap trust", .serialized)
struct EventTapTrustTests {
    @Test("An active tap stops filtering when Accessibility is lost and resumes when it returns")
    func revocation() {
        let trusted = OSAllocatedUnfairLock(initialState: true)
        let pass = EventTapTrust.Pass { trusted.withLock { $0 } }
        pass.renew()
        var standDowns = 0

        #expect(pass.holds(for: .defaultTap) { standDowns += 1 })
        trusted.withLock { $0 = false }
        #expect(!pass.holds(for: .defaultTap) { standDowns += 1 })
        #expect(standDowns == 1)
        trusted.withLock { $0 = true }
        #expect(pass.holds(for: .defaultTap))
    }

    @Test("After a permission change an active tap stays out until its port is reopened, even while trust reads true")
    func staleTrust() {
        let pass = EventTapTrust.Pass { true }
        pass.renew()

        EventTapTrust.noteAccessChange()
        #expect(!pass.holds(for: .defaultTap))
        pass.renew()
        #expect(pass.holds(for: .defaultTap))
    }

    @Test("A listen-only tap is never stood down")
    func listenOnly() {
        let pass = EventTapTrust.Pass { false }
        pass.renew()

        EventTapTrust.noteAccessChange()
        #expect(pass.holds(for: .listenOnly))
    }

    @Test("A permission change notice lapses passes before each handler call", .timeLimit(.minutes(1)))
    @MainActor
    func changeNotice() async {
        let notice = "com.stonerl.Thaw.tests.\(UUID().uuidString)"
        let pass = EventTapTrust.Pass { true }
        pass.renew()
        let (calls, continuation) = AsyncStream.makeStream(of: Bool.self)
        let subscription = EventTapTrust.onAccessChange(notice: notice, delays: [.zero, .zero]) {
            continuation.yield(pass.holds(for: .defaultTap))
            pass.renew()
        }
        defer { subscription.cancel() }

        notify_post(notice)
        var held = calls.makeAsyncIterator()
        #expect(await held.next() == false)
        #expect(await held.next() == false)
    }
}
