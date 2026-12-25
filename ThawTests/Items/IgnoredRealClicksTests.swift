//
//  IgnoredRealClicksTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Items whose app ignores a real click")
struct IgnoredRealClicksTests {
    private let suites = ScratchSuites(prefix: "IgnoredRealClicksTests")
    private let identity = OpenMethodIdentity(key: "com.example.one:Item-0", appVersion: "12")

    private func makeStore() throws -> LearnedOpenMethods {
        try LearnedOpenMethods(defaults: #require(suites.make()))
    }

    @Test("One missed click proves nothing, two in a row do, for that item alone")
    func twoInARow() throws {
        let store = try makeStore()
        #expect(!store.ignoresClick(identity))
        store.recordIgnoredClick(identity)
        #expect(!store.ignoresClick(identity))
        store.recordIgnoredClick(identity)
        #expect(store.ignoresClick(identity))
        #expect(!store.ignoresClick(OpenMethodIdentity(key: "com.example.two:Item-0", appVersion: "12")))
    }

    @Test("A click that worked in between starts the count over")
    func successClears() throws {
        let store = try makeStore()
        store.recordIgnoredClick(identity)
        store.forgetIgnoredClicks(identity)
        store.recordIgnoredClick(identity)
        #expect(!store.ignoresClick(identity))
        store.recordIgnoredClick(identity)
        store.forgetIgnoredClicks(identity)
        #expect(!store.ignoresClick(identity))
    }

    @Test("On a shown item, only a click that went out and was followed by a press that opened it counts as ignored")
    func shownItemClicks() throws {
        let store = try makeStore()
        store.noteShownClick(reacted: nil, pressOpened: true, for: identity)
        store.noteShownClick(reacted: false, pressOpened: false, for: identity)
        store.noteShownClick(reacted: false, pressOpened: true, for: identity)
        #expect(!store.ignoresClick(identity))
        store.noteShownClick(reacted: false, pressOpened: true, for: identity)
        #expect(store.ignoresClick(identity))
        store.noteShownClick(reacted: true, pressOpened: false, for: identity)
        #expect(!store.ignoresClick(identity))
    }

    @Test("A new version of the app is given real clicks again")
    func newVersionClears() throws {
        let store = try makeStore()
        store.recordIgnoredClick(identity)
        store.recordIgnoredClick(identity)
        let updated = OpenMethodIdentity(key: identity.key, appVersion: "13")
        #expect(!store.ignoresClick(updated))
        store.recordIgnoredClick(updated)
        #expect(!store.ignoresClick(updated), "a miss of the old version does not count for the new one")
    }
}
