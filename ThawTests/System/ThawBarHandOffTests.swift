//
//  ThawBarHandOffTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Thaw Bar hand-off")
struct ThawBarHandOffTests {
    private static let app = "com.example.notch"

    @MainActor
    private final class World {
        var running: Set<String> = [ThawBarHandOffTests.app]
        var posted = [MenuBarSection.Name]()
        var time = ContinuousClock.now
        var openedBar = false
    }

    private let world = World()

    private func handOff(answerWait: Duration = .milliseconds(30)) -> ThawBarHandOff {
        ThawBarHandOff(
            answerWait: answerWait,
            isRunning: { [world] in world.running.contains($0) },
            post: { [world] in world.posted.append($0) },
            now: { [world] in world.time }
        )
    }

    /// Whether the reveal was handed to an app, with a fallback that does nothing.
    private func asks(_ handOff: ThawBarHandOff, _ section: MenuBarSection.Name) -> Bool {
        handOff.present(section) {}
    }

    @Test("The Thaw Bar opens as usual until a running app has said it presents the items")
    func needsARunningPresenter() {
        let handOff = handOff()
        #expect(!asks(handOff, .hidden))

        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: false)
        #expect(!asks(handOff, .hidden))

        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        world.running = []
        #expect(!asks(handOff, .hidden))
        #expect(world.posted.isEmpty)

        world.running = [Self.app]
        #expect(asks(handOff, .alwaysHidden))
        #expect(world.posted == [.alwaysHidden])

        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: false)
        #expect(handOff.presenters.isEmpty, "an app that stops saying so is no longer asked")
    }

    @Test("A fetch that presents answers the notice, and the Thaw Bar stays closed")
    func answeredNoticeKeepsTheBarClosed() async throws {
        let handOff = handOff()
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        let handedOff = handOff.present(.hidden) { [world] in world.openedBar = true }
        #expect(handedOff)
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)

        try await Task.sleep(for: .milliseconds(120))
        #expect(!world.openedBar)
        #expect(handOff.presenters == [Self.app])
    }

    @Test("A fetch of another section doesn't answer the notice, so the Thaw Bar opens")
    func otherSectionIsNoAnswer() async {
        let handOff = handOff()
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        let (opened, openBar) = AsyncStream.makeStream(of: Void.self)
        #expect(handOff.present(.alwaysHidden) { openBar.finish() })
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        for await _ in opened { /* Ends when the bar opens. */ }
    }

    @Test("Hiding the section before an answer keeps the Thaw Bar closed, and the next reveal is asked anew")
    func hidingWithdrawsTheNotice() async throws {
        let handOff = handOff()
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        let handedOff = handOff.present(.hidden) { [world] in world.openedBar = true }
        #expect(handedOff)
        #expect(handOff.isWaiting(for: .hidden) && !handOff.isWaiting(for: .alwaysHidden))
        handOff.withdraw()
        #expect(!handOff.isWaiting(for: .hidden))

        try await Task.sleep(for: .milliseconds(120))
        #expect(!world.openedBar)
        #expect(asks(handOff, .hidden))
        #expect(world.posted == [.hidden, .hidden])

        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        handOff.withdraw()
        #expect(asks(handOff, .hidden), "an answered notice ends with the hide too")
    }

    @Test("With no answer the Thaw Bar opens, and no app is asked again until one fetches")
    func unansweredNoticeOpensTheBar() async {
        let handOff = handOff()
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        await withCheckedContinuation { opened in
            let handedOff = handOff.present(.hidden) { opened.resume() }
            if !handedOff {
                Issue.record("the notice was not posted")
                opened.resume()
            }
        }
        #expect(handOff.presenters.isEmpty)
        #expect(!asks(handOff, .hidden))

        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        #expect(asks(handOff, .hidden))
        #expect(world.posted == [.hidden, .hidden])
    }

    @Test("A burst of reveals for one section posts one notice")
    func burstPostsOnce() {
        let handOff = handOff(answerWait: .seconds(60))
        handOff.noteItemsRequest(from: Self.app, for: .hidden, presents: true)
        #expect(asks(handOff, .hidden))
        #expect(asks(handOff, .hidden))
        #expect(world.posted == [.hidden])

        #expect(asks(handOff, .alwaysHidden))
        #expect(world.posted == [.hidden, .alwaysHidden])

        world.time += .seconds(61)
        #expect(asks(handOff, .alwaysHidden))
        #expect(world.posted == [.hidden, .alwaysHidden, .alwaysHidden])
    }
}
