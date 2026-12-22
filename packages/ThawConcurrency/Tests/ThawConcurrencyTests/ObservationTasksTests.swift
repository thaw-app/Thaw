//
//  ObservationTasksTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import ThawConcurrency

@MainActor
struct ObservationTasksTests {
    enum Ending: CaseIterable {
        case cancelAll, release
    }

    @Test(.timeLimit(.minutes(1)), arguments: Ending.allCases)
    func `Every sequence is followed until the tasks end`(ending: Ending) async {
        var observations: ObservationTasks? = ObservationTasks()
        let (received, sink) = AsyncStream.makeStream(of: Int.self)
        let sources = (0 ..< 2).map { _ in AsyncStream.makeStream(of: Int.self) }
        let (ended, end) = AsyncStream.makeStream(of: Void.self)
        for source in sources {
            source.continuation.onTermination = { _ in end.yield() }
            observations?.observe(source.stream) { sink.yield($0) }
        }

        var values = received.makeAsyncIterator()
        sources[0].continuation.yield(1)
        #expect(await values.next() == 1)
        sources[1].continuation.yield(2)
        #expect(await values.next() == 2)

        switch ending {
        case .cancelAll: observations?.cancelAll()
        case .release: observations = nil
        }
        var endings = ended.makeAsyncIterator()
        await endings.next()
        await endings.next()
    }
}
