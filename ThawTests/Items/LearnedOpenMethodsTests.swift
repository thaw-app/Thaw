//
//  LearnedOpenMethodsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
struct LearnedOpenMethodsTests {
    private let suites = ScratchSuites(prefix: "LearnedOpenMethodsTests")
    private let identity = OpenMethodIdentity(key: "com.example.app:Item-0", appVersion: "12")

    private func makeStore() throws -> LearnedOpenMethods {
        try LearnedOpenMethods(defaults: #require(suites.make()))
    }

    @Test("a left click that opened the item is remembered for that app version")
    func remembersLeftClickMethod() throws {
        let store = try makeStore()
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == .revealAndPress)
        #expect(store.method(for: OpenMethodIdentity(key: identity.key, appVersion: "13")) == nil)
    }

    @Test("a left click that opened nothing forgets the item")
    func leftClickFailureForgets() throws {
        let store = try makeStore()
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        store.record(nil, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == nil)
    }

    @Test("a right click that opened the item keeps what left clicks learned")
    func rightClickKeepsLeftClickMethod() throws {
        let store = try makeStore()
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        store.record(.showMenuInPlace, for: identity, clickedWith: .right)
        #expect(store.method(for: identity) == .revealAndPress)
    }

    @Test("a right click that opened nothing keeps what left clicks learned")
    func rightClickFailureKeepsLeftClickMethod() throws {
        let store = try makeStore()
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        store.record(nil, for: identity, clickedWith: .right)
        #expect(store.method(for: identity) == .revealAndPress)
    }

    @Test("a click from another display neither teaches nor forgets what left clicks learned")
    func anotherDisplayKeepsLeftClickMethod() throws {
        let store = try makeStore()
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        store.record(.revealAndClick, for: identity, clickedWith: .left, fromAnotherDisplay: true)
        store.record(.revealAndClick, for: identity, clickedWith: .left, fromAnotherDisplay: true)
        #expect(store.method(for: identity) == .revealAndPress)
        store.record(nil, for: identity, clickedWith: .left, fromAnotherDisplay: true)
        #expect(store.method(for: identity) == .revealAndPress)
    }

    // MARK: The real click

    @Test("one real click is not learned, and keeps what was learned before")
    func oneRealClickIsNotLearned() throws {
        let store = try makeStore()
        store.record(.pressInPlace, for: identity, clickedWith: .left)
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == .pressInPlace)

        let fresh = OpenMethodIdentity(key: "com.example.other:Item-0", appVersion: "1")
        store.record(.revealAndClick, for: fresh, clickedWith: .left)
        #expect(store.method(for: fresh) == nil)
    }

    @Test("a real click needed twice in a row is learned, and kept while it keeps working")
    func twoRealClicksInARowAreLearned() throws {
        let store = try makeStore()
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == .revealAndClick)

        store.record(.revealAndClick, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == .revealAndClick)
    }

    @Test("a press that works, or an open that fails, between two real clicks starts the count again")
    func anythingElseResetsTheCount() throws {
        let store = try makeStore()
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == .revealAndPress)

        store.record(nil, for: identity, clickedWith: .left)
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == nil)
    }

    @Test("a real click from an older version of the app doesn't count toward the new one")
    func realClickCountIsPerVersion() throws {
        let store = try makeStore()
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        let updated = OpenMethodIdentity(key: identity.key, appVersion: "13")
        store.record(.revealAndClick, for: updated, clickedWith: .left)
        #expect(store.method(for: updated) == nil)
    }

    @Test("right clicks don't count toward the real click")
    func rightClicksDontCount() throws {
        let store = try makeStore()
        store.record(.revealAndClick, for: identity, clickedWith: .right)
        store.record(.revealAndClick, for: identity, clickedWith: .left)
        #expect(store.method(for: identity) == nil)
    }

    @Test("an item learned as reveal in place starts over from the press, real click included")
    func oldRevealInPlaceStartsOver() throws {
        let defaults = try #require(suites.make())
        defaults.set([identity.key: ["method": "revealInPlace", "version": identity.appVersion]], forKey: LearnedOpenMethods.defaultsKey)
        let learned = LearnedOpenMethods(defaults: defaults).method(for: identity)

        #expect(learned == nil)
        #expect(ConcealedItemOpenMethod.openAttempts(for: .left, learned: learned) == [[.pressInPlace], [.revealAndPress, .revealAndClick]])
    }

    // MARK: Shown items

    @Test("a shown item is pressed alone only after two quiet openings in a row")
    func twoQuietOpeningsTeachThePress() throws {
        let store = try makeStore()
        store.learn(.quietOpening, for: identity)
        #expect(store.method(for: identity) == nil)
        store.learn(.quietOpening, for: identity)
        #expect(store.method(for: identity) == .pressInPlace)
    }

    @Test("one quiet opening keeps the method learned so far")
    func oneQuietOpeningKeepsTheMethod() throws {
        let store = try makeStore()
        store.record(.revealAndPress, for: identity, clickedWith: .left)
        store.learn(.quietOpening, for: identity)
        #expect(store.method(for: identity) == .revealAndPress)
    }

    @Test("an opening seen working between two quiet ones ends their run")
    func seenOpeningEndsTheQuietRun() throws {
        let store = try makeStore()
        store.learn(.quietOpening, for: identity)
        store.learn(.endsRuns, for: identity)
        store.learn(.quietOpening, for: identity)
        #expect(store.method(for: identity) == nil)

        store.learn(.neededRealClick, for: identity)
        store.learn(.quietOpening, for: identity)
        #expect(store.method(for: identity) == nil)
    }

    @Test("a shown item's press that worked between two real clicks ends their run")
    func workingPressEndsTheRealClickRun() throws {
        let store = try makeStore()
        store.learn(.neededRealClick, for: identity)
        store.learn(.endsRuns, for: identity)
        store.learn(.neededRealClick, for: identity)
        #expect(store.method(for: identity) == nil)
        store.learn(.neededRealClick, for: identity)
        #expect(store.method(for: identity) == .revealAndClick)
    }

    @Test("a quiet opening between two real clicks ends their run")
    func quietOpeningEndsTheRealClickRun() throws {
        let store = try makeStore()
        store.learn(.neededRealClick, for: identity)
        store.learn(.quietOpening, for: identity)
        store.learn(.neededRealClick, for: identity)
        #expect(store.method(for: identity) == nil)
    }

    @Test("ending a run keeps the method learned so far, and leaves nothing for an unknown item")
    func endingARunKeepsTheMethod() throws {
        let store = try makeStore()
        store.learn(.endsRuns, for: identity)
        #expect(LearnedOpenMethods.entry(afterQuietOpening: false, current: nil, appVersion: identity.appVersion) == nil)
        store.learn(.neededRealClick, for: identity)
        store.learn(.neededRealClick, for: identity)
        store.learn(.endsRuns, for: identity)
        #expect(store.method(for: identity) == .revealAndClick)
        store.learn(.quietOpening, for: identity)
        store.learn(.quietOpening, for: identity)
        store.learn(.endsRuns, for: identity)
        #expect(store.method(for: identity) == .pressInPlace)
    }

    // MARK: A press that ends the app

    @Test("an app a press ended is remembered for that version, also after nothing opened the item")
    func pressEndedAppIsRemembered() throws {
        let store = try makeStore()
        #expect(!store.pressEndsApp(identity))
        store.recordPressEndedApp(identity)
        store.record(nil, for: identity, clickedWith: .left)
        #expect(store.pressEndsApp(identity))
        #expect(!store.pressEndsApp(OpenMethodIdentity(key: identity.key, appVersion: "13")))
    }

    @Test("only a pressed app quitting within the window counts, also after another app's press")
    func onlyAQuickQuitOfThePressedAppCounts() throws {
        let store = try makeStore()
        let other = OpenMethodIdentity(key: "com.example.other:Item", appVersion: "1")
        #expect(ItemPressWatch.begin(pid: 4242, identity: identity, store: store))
        ItemPressWatch.noteQuit(pid: 4242, store: store, now: .now + ClickAttemptPolicy.pressEndedAppWindow + .milliseconds(1))
        #expect(ItemPressWatch.begin(pid: 4242, identity: identity, store: store))
        #expect(ItemPressWatch.begin(pid: 4243, identity: other, store: store))
        ItemPressWatch.noteQuit(pid: 4242, store: store)
        #expect(!ItemPressWatch.begin(pid: 4242, identity: identity, store: store))
        #expect(!store.pressEndsApp(other))
    }
}
