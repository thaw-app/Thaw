//
//  RetiredItemNamesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Retired item names", .scratchDefaults)
struct RetiredItemNamesTests {
    private static let app = "com.example.alpha"
    private let start = ContinuousClock.now

    private func item(_ title: String, bundle: String = app, isOnScreen: Bool = true) -> MenuBarItem {
        ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: .string(bundle), title: title, instanceIndex: 0),
            ownerPID: 42, sourcePID: 42, isOnScreen: isOnScreen
        )
    }

    /// Two reads far enough apart to confirm a name.
    private func retired(listed: [MenuBarItem], onBar live: [MenuBarItem], by names: RetiredItemNames) -> Set<String> {
        names.note(onBar: live, listed: listed, now: start)
        return names.note(onBar: live, listed: listed, now: start + RetiredItemNames.confirmationInterval)
    }

    @Test("A placeholder and an old capitalization are retired once the app is on the bar without them", arguments: [
        ("Item-0", "AlphaApp"),
        ("Beta server running", "Beta Server running"),
    ])
    func oldNamesAreRetired(old: String, current: String) {
        let names = RetiredItemNames()
        let ghost = item(old, isOnScreen: false)
        #expect(retired(listed: [ghost, item(current)], onBar: [item(current)], by: names) == [ghost.canonicalIdentifier])
        #expect(RetiredItemNames().retired == [ghost.canonicalIdentifier], "kept for the next launch")
    }

    @Test("One read retires nothing, and a read that shows the item starts over")
    func needsTwoReads() {
        let names = RetiredItemNames()
        let listed = [item("Item-0"), item("AlphaApp")]
        let later = start + RetiredItemNames.confirmationInterval
        #expect(names.note(onBar: [item("AlphaApp")], listed: listed, now: start).isEmpty)
        #expect(names.note(onBar: listed, listed: listed, now: start + .seconds(1)).isEmpty)
        #expect(names.note(onBar: [item("AlphaApp")], listed: listed, now: later).isEmpty)
    }

    @Test("An app that left the bar in between needs two reads again")
    func absenceStartsOver() {
        let names = RetiredItemNames()
        let listed = [item("Item-0"), item("AlphaApp")]
        let back = start + .seconds(60)
        names.note(onBar: [item("AlphaApp")], listed: listed, now: start)
        names.note(onBar: [], listed: listed, now: start + .seconds(1))
        #expect(names.note(onBar: [item("AlphaApp")], listed: listed, now: back).isEmpty)
        #expect(!names.note(onBar: [item("AlphaApp")], listed: listed, now: back + RetiredItemNames.confirmationInterval).isEmpty)
    }

    @Test("Items an app may really have are kept", arguments: [
        ("Upload", ["Download"]),
        ("Item-1", ["Item-0"]),
        ("Item-1", ["AlphaApp", "Item-0"]),
        ("Item-0", []),
    ] as [(String, [String])])
    func realItemsAreKept(missing: String, onBar: [String]) {
        #expect(retired(listed: [item(missing)], onBar: onBar.map { item($0) }, by: RetiredItemNames()).isEmpty)
    }

    @Test("Another app on the bar, or the app read without a place on it, says nothing")
    func otherReadsSayNothing() {
        let names = RetiredItemNames()
        #expect(retired(listed: [item("Item-0")], onBar: [item("Beta", bundle: "com.example.beta")], by: names).isEmpty)
        #expect(retired(listed: [item("Item-0")], onBar: [item("AlphaApp", isOnScreen: false)], by: names).isEmpty)
    }

    @Test("A retired name comes back when the app uses it again")
    func returningNameIsListed() {
        let names = RetiredItemNames()
        _ = retired(listed: [item("Item-0")], onBar: [item("AlphaApp")], by: names)
        names.note(onBar: [item("Item-0")], listed: [])
        #expect(names.retired.isEmpty)
    }

    @Test("Only the old name leaves the lists, and never an app's last item")
    func leavesOutOnlyTheOldName() {
        let ghost = item("Item-0"), current = item("AlphaApp")
        let retired: Set = [ghost.canonicalIdentifier]
        var cache = MenuBarItemCache(displayID: nil)
        cache[.hidden] = [ghost, current]
        #expect(cache.leavingOut(retired: retired)[.hidden] == [current])
        cache[.hidden] = [ghost]
        #expect(cache.leavingOut(retired: retired)[.hidden] == [ghost])
    }
}
