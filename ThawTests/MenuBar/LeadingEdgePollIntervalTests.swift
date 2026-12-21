//
//  LeadingEdgePollIntervalTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Leading edge poll interval")
struct LeadingEdgePollIntervalTests {
    private let now = ContinuousClock.now

    @Test("The Thaw icon anchors on its width alone; other items must be on screen in the visible section")
    func anchoring() {
        typealias Watcher = MenuBarLeadingEdgeWatcher
        #expect(Watcher.anchorsEdge(width: 20, isVisibleControlItem: true, isOnScreen: false, isInVisibleSection: false))
        #expect(!Watcher.anchorsEdge(width: 0, isVisibleControlItem: true, isOnScreen: true, isInVisibleSection: true))
        #expect(Watcher.anchorsEdge(width: 20, isVisibleControlItem: false, isOnScreen: true, isInVisibleSection: true))
        #expect(!Watcher.anchorsEdge(width: 20, isVisibleControlItem: false, isOnScreen: false, isInVisibleSection: true))
        #expect(!Watcher.anchorsEdge(width: 20, isVisibleControlItem: false, isOnScreen: true, isInVisibleSection: false))
    }

    @Test("An idle bar is polled at the idle interval")
    func idleWithoutAWindow() {
        let interval = MenuBarLeadingEdgeWatcher.pollInterval(now: now, fastUntil: nil)
        #expect(interval == MenuBarLeadingEdgeWatcher.pollInterval)
    }

    @Test("Inside the window after a change the bar is polled fast")
    func fastInsideTheWindow() {
        let interval = MenuBarLeadingEdgeWatcher.pollInterval(now: now, fastUntil: now + .seconds(1))
        #expect(interval == MenuBarLeadingEdgeWatcher.fastPollInterval)
    }

    @Test("Once the window has passed polling returns to idle")
    func idleAfterTheWindow() {
        let interval = MenuBarLeadingEdgeWatcher.pollInterval(now: now, fastUntil: now - .milliseconds(1))
        #expect(interval == MenuBarLeadingEdgeWatcher.pollInterval)
    }

    @MainActor
    @Test("Expecting a change opens the fast window, and expecting another extends it")
    func expectChangeOpensAndExtendsTheWindow() throws {
        let watcher = MenuBarLeadingEdgeWatcher()
        #expect(watcher.fastPollUntil == nil, "A watcher nobody warned polls at the idle interval")

        let before = ContinuousClock.now
        watcher.expectChange()
        let after = ContinuousClock.now
        let first = try #require(watcher.fastPollUntil)
        #expect(first >= before + MenuBarLeadingEdgeWatcher.fastPollWindow)
        #expect(first <= after + MenuBarLeadingEdgeWatcher.fastPollWindow)
        #expect(MenuBarLeadingEdgeWatcher.pollInterval(now: after, fastUntil: first) == MenuBarLeadingEdgeWatcher.fastPollInterval)

        watcher.expectChange()
        let second = try #require(watcher.fastPollUntil)
        #expect(second >= first, "A later sign of change must never shorten the window")
        #expect(watcher.leadingEdge == nil, "Expecting a change is not itself a reading")
    }

    @MainActor
    @Test("A followed edge stops polling while the displays sleep and starts again when they wake")
    func pollingRestsWhileAsleep() {
        let gate = IdleGate(center: NotificationCenter())
        let watcher = MenuBarLeadingEdgeWatcher(idleGate: gate)
        gate.note(.displaysSlept)
        let follow = watcher.follow { _ in /* No reading is expected without an app state. */ }
        #expect(!watcher.isPolling, "A follower that arrives while asleep waits for the wake")
        gate.note(.displaysWoke)
        #expect(watcher.isPolling)
        gate.note(.sessionResigned)
        #expect(!watcher.isPolling)
        gate.note(.sessionBecameActive)
        #expect(watcher.isPolling)
        follow.cancel()
        #expect(!watcher.isPolling)
        gate.note(.displaysSlept)
        gate.note(.displaysWoke)
        #expect(!watcher.isPolling, "Waking does not poll an edge nobody follows")
    }
}

@Suite("Leading edge followers")
struct LeadingEdgeFollowersTests {
    @Test("The first follower starts polling and the last one stops it")
    func firstStartsLastStops() {
        var followers = LeadingEdgeFollowers()
        let first = UUID()
        let second = UUID()
        #expect(!followers.isFollowed)
        #expect(followers.add(first) == .start)
        #expect(followers.add(second) == .none)
        #expect(followers.remove(first) == .none)
        #expect(followers.isFollowed)
        #expect(followers.remove(second) == .stop)
        #expect(!followers.isFollowed)
    }

    @Test("A follower removed twice, or never added, cannot stop polling for the others")
    func repeatedRemovalIsIgnored() {
        var followers = LeadingEdgeFollowers()
        let staying = UUID()
        let leaving = UUID()
        _ = followers.add(staying)
        _ = followers.add(leaving)
        #expect(followers.remove(leaving) == .none)
        #expect(followers.remove(leaving) == .none)
        #expect(followers.remove(UUID()) == .none)
        #expect(followers.isFollowed)
    }

    @Test("Adding a follower that is already following changes nothing")
    func repeatedAddIsIgnored() {
        var followers = LeadingEdgeFollowers()
        let id = UUID()
        #expect(followers.add(id) == .start)
        #expect(followers.add(id) == .none)
        #expect(followers.remove(id) == .stop)
    }

    @MainActor
    @Test("Without a follower the edge is not polled, even when a change is expected")
    func noFollowerNoPolling() {
        let watcher = MenuBarLeadingEdgeWatcher()
        #expect(!watcher.isPolling)
        watcher.expectChange()
        #expect(!watcher.isPolling)
        #expect(watcher.fastPollUntil != nil, "The window is still noted for a follower that arrives inside it")
        watcher.expectChange(resending: true)
        #expect(!watcher.isPolling, "Handing the reading again to nobody starts nothing")
    }

    @MainActor
    @Test("Polling runs while any follower holds its token, in the fast window from the start")
    func pollingFollowsTheTokens() throws {
        let watcher = MenuBarLeadingEdgeWatcher()
        let before = ContinuousClock.now
        let first = watcher.follow { _ in }
        #expect(watcher.isPolling)
        let fastUntil = try #require(watcher.fastPollUntil)
        #expect(fastUntil >= before + MenuBarLeadingEdgeWatcher.fastPollWindow, "A new follower gets fast reads")

        var second: AnyCancellable? = watcher.follow { _ in }
        first.cancel()
        #expect(watcher.isPolling && second != nil, "One follower leaving does not stop the other's polling")
        first.cancel()
        #expect(watcher.isPolling, "Cancelling a token twice must not count as a second follower leaving")

        second = nil
        #expect(!watcher.isPolling, "A released token stops polling like a cancelled one")
        #expect(watcher.leadingEdge == nil)

        watcher.expectChange()
        #expect(!watcher.isPolling, "Expecting a change after the last follower left does not restart polling")

        let again = watcher.follow { _ in }
        #expect(watcher.isPolling, "A follower arriving later starts polling again")
        again.cancel()
        #expect(!watcher.isPolling)
    }

    @MainActor
    @Test("A follow holds its token only while wanted and while there is a watcher")
    func followHoldsItsTokenOnlyWhileWanted() {
        let watcher = MenuBarLeadingEdgeWatcher()
        let follow = LeadingEdgeFollow { _ in }
        follow.update(watcher, wanted: false)
        #expect(!watcher.isPolling, "A shape that spans the bar asks no app for the edge")

        follow.update(watcher, wanted: true)
        follow.update(watcher, wanted: true)
        #expect(watcher.isPolling)

        follow.update(watcher, wanted: false)
        #expect(!watcher.isPolling, "Wanting twice took one token, so one release stops polling")

        follow.update(watcher, wanted: true)
        follow.update(nil, wanted: true)
        #expect(!watcher.isPolling, "A panel that left its window stops following")
    }
}

@MainActor
@Suite("Leading edge anchor", .scratchDefaults)
struct LeadingEdgeAnchorTests {
    @MainActor
    private final class Searches {
        var count = 0
        /// Set to hold every search open until release().
        var isHeld = false
        /// What a search finds, when it should find something.
        var found: LeadingEdgeAnchor?
        private var held = [CheckedContinuation<Void, Never>]()

        var isHolding: Bool { !held.isEmpty }

        func run() async {
            count += 1
            if isHeld {
                await withCheckedContinuation { held.append($0) }
            }
        }

        func release() {
            isHeld = false
            held.forEach { $0.resume() }
            held = []
        }
    }

    private let gate = IdleGate(center: NotificationCenter())
    private let searches = Searches()

    /// A watcher over a bar with one visible item, whose searches for the element to poll find nothing.
    private func watcher(over appState: AppState) throws -> MenuBarLeadingEdgeWatcher {
        try place(on: appState, atOffset: 100)
        let watcher = MenuBarLeadingEdgeWatcher(idleGate: gate) { [searches] _, _, _ in
            await searches.run()
            return searches.found
        }
        watcher.performSetup(with: appState)
        return watcher
    }

    private func place(on appState: AppState, atOffset offset: CGFloat) throws {
        let screen = try #require(NSScreen.screens.first).cgFrame
        var cache = MenuBarItemCache(displayID: CGMainDisplayID())
        cache[.visible] = [ItemsFixture.item("Alpha", x: screen.minX + offset, y: screen.minY + 3)]
        appState.itemManager.itemCache = cache
    }

    /// Moves the item once the watcher has seen the first cache, and waits until it has seen the move.
    private func moveItem(on appState: AppState, under watcher: MenuBarLeadingEdgeWatcher) async throws {
        await waitUntil { watcher.fastPollUntil != nil }
        let seen = watcher.fastPollUntil
        try place(on: appState, atOffset: 140)
        await waitUntil { watcher.fastPollUntil != seen }
    }

    private func waitUntil(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition(), sourceLocation: sourceLocation)
    }

    @Test("Items that change while nobody follows the edge ask no app for it, and the first follower does")
    func searchWaitsForAFollower() async throws {
        let appState = AppState()
        let watcher = try watcher(over: appState)
        try await moveItem(on: appState, under: watcher)
        #expect(searches.count == 0)
        let follow = watcher.follow { _ in }
        await waitUntil { searches.count > 0 }
        follow.cancel()
    }

    @Test("A search slower than the poll interval is left to finish, not started again by each poll")
    func slowSearchIsNotRestarted() async throws {
        let appState = AppState()
        let watcher = try watcher(over: appState)
        searches.isHeld = true
        let follow = watcher.follow { _ in }
        await waitUntil { searches.count == 1 }
        try await Task.sleep(for: .milliseconds(300))
        #expect(searches.count == 1, "several polls passed while the one search was in flight")
        searches.release()
        follow.cancel()
    }

    @Test("A search for an element that stopped answering is left to finish too")
    func staleAnchorSearchIsNotRestarted() async throws {
        let appState = AppState()
        let watcher = try watcher(over: appState)
        // An application element has no position, so every read of it fails.
        searches.found = try LeadingEdgeAnchor(element: AXUIElementCreateApplication(getpid()), screen: #require(NSScreen.screens.first).cgFrame)
        let follow = watcher.follow { _ in }
        await waitUntil { searches.count > 0 }
        searches.isHeld = true
        await waitUntil { searches.isHolding }
        let inFlight = searches.count
        try await Task.sleep(for: .milliseconds(400))
        #expect(searches.count == inFlight, "several polls passed while the one search was in flight")
        searches.release()
        follow.cancel()
    }

    @Test("Items that change while the displays sleep ask no app for the edge, and waking does")
    func searchWaitsForTheDisplays() async throws {
        gate.note(.displaysSlept)
        let appState = AppState()
        let watcher = try watcher(over: appState)
        let follow = watcher.follow { _ in }
        try await moveItem(on: appState, under: watcher)
        #expect(searches.count == 0)
        gate.note(.displaysWoke)
        await waitUntil { searches.count > 0 }
        follow.cancel()
    }
}
