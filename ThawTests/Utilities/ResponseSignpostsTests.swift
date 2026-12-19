//
//  ResponseSignpostsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// The intervals the latency benchmark reads. Other suites can end intervals while these wait, so they
/// check what they recorded themselves rather than everything recorded.
@MainActor
@Suite("Response signposts", .serialized)
struct ResponseSignpostsTests {
    @MainActor
    private final class Recorded {
        var intervals: [ResponseSignposts.Interval] = []

        func start() {
            ResponseSignposts.recorder = { [self] interval, _ in intervals.append(interval) }
        }
    }

    @Test("An interval ended at the next frame reaches the recorder only after the run loop's pass")
    func endsAtNextFrame() async throws {
        let recorded = Recorded()
        recorded.start()
        defer { ResponseSignposts.recorder = nil }

        ResponseSignposts.endAtNextFrame(ResponseSignposts.begin(.sectionHide))
        #expect(!recorded.intervals.contains(.sectionHide))
        for _ in 0 ..< 200 where !recorded.intervals.contains(.sectionHide) {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(recorded.intervals.contains(.sectionHide))
    }

    @Test("MenuBarAgent's interval runs from the first active report to the next inactive one, and a stray end records nothing")
    func agentTransition() {
        // Ends any transition another suite left open, before anything is recorded.
        ResponseSignposts.agentTransition(active: false)
        let recorded = Recorded()
        recorded.start()
        defer { ResponseSignposts.recorder = nil }

        ResponseSignposts.agentTransition(active: false)
        ResponseSignposts.agentTransition(active: true)
        ResponseSignposts.agentTransition(active: true)
        #expect(recorded.intervals.isEmpty)
        ResponseSignposts.agentTransition(active: false)
        ResponseSignposts.agentTransition(active: false)
        #expect(recorded.intervals == [.agentTransition])
    }
}
