//
//  DoubledItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// A saved second copy of an item its app has once is dropped, and a real second item is not.
@Suite("Saved entries for an item listed twice")
struct DoubledItemsTests {
    private static func istat(_ readout: String) -> String {
        "com.bjango.istatmenus.status:com.bjango.istatmenus.\(readout)"
    }

    private static let readouts = ["sensors", "memory", "cpu", "network", "weather"].map(istat)
    private static let copy = istat("sensors:1")
    private static let clock = "com.apple.MenuBarAgent:com.apple.menuextra.clock"
    /// The saved Visible order from the field, shortened.
    private static let saved = readouts + ["com.1password.1password:Item-0", clock, copy]

    @Test("Field: the copy goes after two whole answers without it, and nothing else does")
    func fieldCase() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        let first = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start)
        let soon = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(1))
        let later = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(first.isEmpty)
        #expect(soon.isEmpty)
        #expect(later == [Self.copy])
    }

    @Test("An answer that lacks another of the app's items proves nothing")
    func partialAnswer() {
        #expect(DoubledItems.doubtful(saved: Self.saved, fresh: Set(Self.readouts.dropLast())).isEmpty)
        #expect(DoubledItems.doubtful(saved: Self.saved, fresh: []).isEmpty)
    }

    @Test("An incomplete answer in between starts the wait over")
    func partialAnswerBetween() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start)
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts.dropLast()), now: start + .seconds(3))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(after.isEmpty)
    }

    @Test("Field: a copy listed for a moment while its app is switched on goes in the same session")
    func listedForAMoment() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        let switchingOn = Set(["sensors", "sensors:1", "cpu", "network"].map(Self.istat))
        _ = items.confirmed(saved: Self.readouts, fresh: switchingOn, now: start)
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .milliseconds(350))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(after == [Self.copy])
    }

    @Test("A second item listed for some seconds is real, however long it stays away")
    func realTwin() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts + [Self.copy]), now: start)
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts + [Self.copy]), now: start + .seconds(5))
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(60))
        #expect(after.isEmpty)
    }

    @Test("An answer from other apps in between keeps the wait running")
    func otherAppsAnswer() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start)
        _ = items.confirmed(saved: Self.saved, fresh: ["com.1password.1password:Item-0"], now: start + .seconds(3))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(after == [Self.copy])
    }

    @Test("A title that ends in a number is no copy unless the title without it is an item too", arguments: [
        ("com.example.timer:Break 5:30", nil),
        ("com.example.app:Item-1", nil),
        ("com.example.app:Status:0", nil),
        ("com.example.app:Status:2", "com.example.app:Status"),
    ] as [(String, String?)])
    func originals(identifier: String, expected: String?) {
        let original = DoubledItems.original(of: identifier)
        let dropped = DoubledItems.doubtful(saved: [identifier], fresh: ["com.example.app:Other"])
        #expect(dropped.isEmpty)
        if let expected { #expect(original == expected) }
        if identifier.hasSuffix("Item-1") || identifier.hasSuffix(":0") { #expect(original == nil) }
    }
}
