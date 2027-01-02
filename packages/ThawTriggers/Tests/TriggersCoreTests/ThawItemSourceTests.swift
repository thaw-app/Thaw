//
//  ThawItemSourceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation
import Testing
@testable import TriggersCore

@MainActor
@Suite("Thaw item source")
struct ThawItemSourceTests {
    private let item = ThawItem(id: "com.example:Item-0", name: "Example", section: "hidden", bundleId: "com.example")

    /// A source whose requests are recorded, so a test can answer them.
    private func makeSource(replyTimeout: Duration = .seconds(10)) -> (ThawItemSource, () -> String?) {
        let source = ThawItemSource(replyTimeout: replyTimeout)
        var lastRequest: String?
        source.request = { lastRequest = $0 }
        return (source, { lastRequest })
    }

    @Test("A reply to the latest request fills the list")
    func acceptsTheLatestReply() throws {
        let (source, lastRequest) = makeSource()
        source.refresh()
        let requestID = try #require(lastRequest())

        source.receive(ThawItemList.Reply(requestID: requestID, items: .success([item])))

        #expect(source.items == [item])
        #expect(source.problem == nil)
    }

    @Test("Only the first reply to a request counts")
    func ignoresDuplicateReplies() throws {
        let (source, lastRequest) = makeSource()
        source.refresh()
        let requestID = try #require(lastRequest())
        source.receive(ThawItemList.Reply(requestID: requestID, items: .success([item])))
        source.receive(ThawItemList.Reply(requestID: requestID, items: .failure(.thaw(code: "unavailable", details: "Late error"))))

        #expect(source.items == [item])
        #expect(source.problem == nil)
    }

    @Test("A reply to an older or unknown request is ignored")
    func ignoresStaleReplies() throws {
        let (source, lastRequest) = makeSource()
        source.refresh()
        let older = try #require(lastRequest())
        source.refresh()

        source.receive(ThawItemList.Reply(requestID: older, items: .success([item])))
        source.receive(ThawItemList.Reply(requestID: nil, items: .success([item])))

        #expect(source.items.isEmpty)
    }

    @Test("A reply before any request is ignored, even one with no request ID")
    func ignoresRepliesWithNoRequestPending() {
        let (source, _) = makeSource()

        source.receive(ThawItemList.Reply(requestID: nil, items: .success([item])))
        source.receive(ThawItemList.Reply(requestID: nil, items: .failure(.thaw(code: "x", details: "Forged"))))

        #expect(source.items.isEmpty)
        #expect(source.problem == nil)
    }

    @Test("A missing reply reports a timeout, preserves the last list and allows retry", .timeLimit(.minutes(1)))
    func missingReply() async throws {
        let (source, lastRequest) = makeSource(replyTimeout: .zero)
        source.refresh()
        try source.receive(ThawItemList.Reply(requestID: #require(lastRequest()), items: .success([item])))
        source.refresh()
        let expired = try #require(lastRequest())
        #expect(source.isRefreshing)

        let (changes, change) = AsyncStream<Void>.makeStream()
        withObservationTracking {
            _ = source.problem
        } onChange: {
            change.yield(())
            change.finish()
        }
        var iterator = changes.makeAsyncIterator()
        _ = await iterator.next()
        #expect(!source.isRefreshing)
        #expect(source.problem == String(localized: "Thaw did not send the menu bar item list. Try Refresh again."))
        #expect(source.items == [item])

        source.receive(ThawItemList.Reply(requestID: expired, items: .success([])))
        #expect(source.items == [item])

        source.refresh()
        #expect(source.problem == nil)
        #expect(source.isRefreshing)
        #expect(source.items == [item])
        try source.receive(ThawItemList.Reply(requestID: #require(lastRequest()), items: .success([])))
        #expect(!source.isRefreshing)
        #expect(source.items.isEmpty)
        #expect(source.problem == nil)
    }

    @Test("Thaw's error keeps the last list and says what went wrong")
    func reportsThawErrors() throws {
        let (source, lastRequest) = makeSource()
        source.refresh()
        try source.receive(ThawItemList.Reply(requestID: #require(lastRequest()), items: .success([item])))
        source.refresh()

        let requestID = try #require(lastRequest())
        source.receive(ThawItemList.Reply(requestID: requestID, items: .failure(.thaw(code: "unavailable", details: "Thaw isn't ready"))))
        source.receive(ThawItemList.Reply(requestID: requestID, items: .success([])))

        #expect(source.items == [item])
        #expect(source.problem == "Thaw isn't ready")
    }
}
