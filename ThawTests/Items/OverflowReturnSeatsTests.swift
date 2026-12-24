//
//  OverflowReturnSeatsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("An app back from overflow is held until its rows are seated")
struct OverflowReturnSeatsTests {
    @Test("A pass inside the settle keeps holding the app")
    @MainActor
    func heldWhileSettling() {
        let seats = OverflowReturnSeats()
        let start = ContinuousClock.now
        seats.noteSeated(["a"], now: start)
        #expect(seats.settling(["a", "b"], settle: .milliseconds(700), now: start + .milliseconds(300)) == ["a"])
        #expect(seats.settling(["a", "b"], settle: .milliseconds(700), now: start + .milliseconds(700)).isEmpty)
    }

    @Test("The return is asked for again until a pass answers")
    @MainActor
    func asksUntilAnswered() async {
        let seats = OverflowReturnSeats()
        var asked = 0
        seats.ask(after: .milliseconds(1), every: .milliseconds(1)) {
            asked += 1
            if asked == 3 { seats.answered() }
        }
        for _ in 0 ..< 1000 where asked < 3 {
            try? await Task.sleep(for: .milliseconds(1))
        }
        try? await Task.sleep(for: .milliseconds(30))
        #expect(asked == 3)
    }

    @Test("Only what the plan lets go of counts as returning")
    func returningItems() {
        #expect(OverflowReturnSeats.returning(concealed: ["a:Item-0", "b:Item-0"], planned: ["b:Item-0"]) == ["a:Item-0"])
        #expect(OverflowReturnSeats.returning(concealed: [], planned: ["b:Item-0"]).isEmpty)
    }

    @Test("An app is held once, then let back even when macOS rewrites its rows")
    @MainActor
    func heldOnlyOnce() {
        let seats = OverflowReturnSeats()
        let start = ContinuousClock.now
        #expect(seats.due(["a", "b"], now: start) == ["a", "b"])
        seats.noteSeated(["a"], now: start)
        #expect(seats.due(["a", "b"], now: start + .seconds(1)) == ["b"])
        #expect(seats.due(["a"], now: start + OverflowReturnSeats.retryAfter) == ["a"])
        // A click moved its rows left of Thaw's icon meanwhile, so they have to be seated again.
        seats.forget("a")
        #expect(seats.due(["a", "b"], now: start + .seconds(1)) == ["a", "b"])
    }

    @Test("An app that can return while another one settles waits for its rows too")
    @MainActor
    func secondAppWaitsForItsRows() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        controller.overflowHiddenIdentifiers = ["com.example.a:Item-0", "com.example.b:Item-0"]
        let seats: OverflowReturnSeats = manager.overflowPassState.part()
        func held() -> Set<String> {
            RepairOrchestrator().writeNow(.overflowRebalance, cause: .cachePublished) { permit in
                manager.overflowReturnsHeldForSeating(planned: [], controller: controller, permit: permit)
            }
        }
        seats.noteSeated(["com.example.a"])
        #expect(held() == controller.overflowHiddenIdentifiers)
        // b was seated a while ago, so only a is waited for.
        seats.noteSeated(["com.example.b"], now: .now - .seconds(2))
        #expect(held() == ["com.example.a:Item-0"])
    }
}
