//
//  ThawBarReorderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Rearranging the Thaw Bar")
struct ThawBarReorderTests {
    private func items(_ names: String...) -> [MenuBarItem] {
        names.enumerated().map { ItemsFixture.item($1, x: CGFloat(100 + $0 * 30), windowID: CGWindowID($0 + 1)) }
    }

    private func names(_ items: [MenuBarItem]?) -> [String]? {
        items?.map(\.tag.title)
    }

    @Test("A Command-drag places the item before or after its target, and nothing moves when it stays where it is")
    func single() {
        let all = items("a", "b", "c")
        let ids = all.map(\.uniqueIdentifier)
        #expect(names(ThawBarItemSource.reordered(all, moving: ids[2], nextTo: ids[0], after: false)) == ["c", "a", "b"])
        #expect(names(ThawBarItemSource.reordered(all, moving: ids[0], nextTo: ids[1], after: true)) == ["b", "a", "c"])
        #expect(ThawBarItemSource.reordered(all, moving: ids[1], nextTo: ids[0], after: true) == nil)
        #expect(ThawBarItemSource.reordered(all, moving: ids[1], nextTo: ids[1], after: true) == nil)
        #expect(ThawBarItemSource.reordered(all, moving: "com.example.gone:a", nextTo: ids[1], after: true) == nil)
    }

    @Test("A group moves whole past other items, its members trade places inside it, and nothing lands between them")
    func groups() {
        let all = items("x", "a", "b", "y")
        let ids = all.map(\.uniqueIdentifier)
        let past = ThawBarItemSource.reordered(all, moving: ids[1], nextTo: ids[3], after: true, members: [1, 2])
        #expect(names(past) == ["x", "y", "a", "b"])
        let within = ThawBarItemSource.reordered(all, moving: ids[1], nextTo: ids[2], after: true, members: [1, 2], targetMembers: [1, 2])
        #expect(names(within) == ["x", "b", "a", "y"])
        let onto = ThawBarItemSource.reordered(all, moving: ids[0], nextTo: ids[1], after: true, targetMembers: [1, 2])
        #expect(names(onto) == ["a", "b", "x", "y"])
    }
}
