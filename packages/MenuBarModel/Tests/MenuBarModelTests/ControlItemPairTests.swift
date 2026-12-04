//
//  ControlItemPairTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
@testable import MenuBarModel
import Testing

@Suite("Control item pair resolution")
struct ControlItemPairTests {
    private static let ourPID = ProcessInfo.processInfo.processIdentifier

    private static let hiddenTitle = ControlItemIdentifier.hidden.rawValue
    private static let alwaysHiddenTitle = ControlItemIdentifier.alwaysHidden.rawValue

    private static func app(_ title: String, windowID: CGWindowID) -> MenuBarItem {
        .fixture(MenuBarItemTag(namespace: .string("com.example.app"), title: title), windowID: windowID, ownerPID: 700)
    }

    /// A control item whose tag no longer reads as Thaw's, which is how macOS 26 can present it.
    private static func untagged(_ title: String, windowID: CGWindowID, ownerPID: pid_t) -> MenuBarItem {
        .fixture(MenuBarItemTag(namespace: .string("com.apple.controlcenter"), title: title), windowID: windowID, ownerPID: ownerPID)
    }

    @Test("Controls found by their tags are taken out of the list, and the other items stay in order")
    func resolvesByTag() throws {
        let first = Self.app("First", windowID: 1)
        let hidden = MenuBarItem.fixture(.hiddenControlItem, windowID: 2)
        let alwaysHidden = MenuBarItem.fixture(.alwaysHiddenControlItem, windowID: 3)
        let last = Self.app("Last", windowID: 4)
        var items = [first, hidden, alwaysHidden, last]

        let pair = try #require(ControlItemPair(items: &items))

        #expect(pair.hidden == hidden)
        #expect(pair.alwaysHidden == alwaysHidden)
        #expect(items == [first, last])
    }

    @Test("Without an Always Hidden control the pair holds only the Hidden one")
    func resolvesHiddenAlone() throws {
        let hidden = MenuBarItem.fixture(.hiddenControlItem, windowID: 2)
        var items = [Self.app("App", windowID: 1), hidden]

        let pair = try #require(ControlItemPair(items: &items))

        #expect(pair.hidden == hidden)
        #expect(pair.alwaysHidden == nil)
        #expect(items.count == 1)
    }

    @Test("An Always Hidden control with no Hidden one is not enough to make a pair")
    func alwaysHiddenAloneIsNoPair() {
        var items = [MenuBarItem.fixture(.alwaysHiddenControlItem, windowID: 3)]
        #expect(ControlItemPair(items: &items) == nil)
        #expect(items.count == 1)
    }

    @Test("Controls whose tags are unreliable are found by this process and their titles")
    func resolvesByOwnPIDAndTitle() throws {
        let hidden = Self.untagged(Self.hiddenTitle, windowID: 2, ownerPID: Self.ourPID)
        let alwaysHidden = Self.untagged(Self.alwaysHiddenTitle, windowID: 3, ownerPID: Self.ourPID)
        let other = Self.app("Other", windowID: 1)
        var items = [other, hidden, alwaysHidden]

        let pair = try #require(ControlItemPair(items: &items))

        #expect(pair.hidden == hidden)
        #expect(pair.alwaysHidden == alwaysHidden)
        #expect(items == [other])
    }

    @Test("A Hidden control found by title may stand alone")
    func resolvesHiddenByTitleAlone() throws {
        var items = [Self.untagged(Self.hiddenTitle, windowID: 2, ownerPID: Self.ourPID)]
        let pair = try #require(ControlItemPair(items: &items))
        #expect(pair.alwaysHidden == nil)
        #expect(items.isEmpty)
    }

    @Test("Another process's item with a control title is not adopted")
    func ignoresOtherProcessesTitles() {
        var items = [Self.untagged(Self.hiddenTitle, windowID: 2, ownerPID: Self.ourPID &+ 1)]
        #expect(ControlItemPair(items: &items) == nil)
        #expect(items.count == 1)
    }

    @Test("When tags and titles fail the known window IDs find the controls")
    func resolvesByWindowID() throws {
        let hidden = Self.untagged("Renamed", windowID: 20, ownerPID: 700)
        let alwaysHidden = Self.untagged("Renamed Too", windowID: 30, ownerPID: 700)
        let other = Self.app("Other", windowID: 1)
        var items = [other, hidden, alwaysHidden]

        let pair = try #require(ControlItemPair(items: &items, hiddenControlItemWindowID: 20, alwaysHiddenControlItemWindowID: 30))

        #expect(pair.hidden == hidden)
        #expect(pair.alwaysHidden == alwaysHidden)
        #expect(items == [other])
    }

    @Test("A known Hidden window ID alone gives a pair without an Always Hidden control")
    func resolvesHiddenByWindowIDAlone() throws {
        var items = [Self.untagged("Renamed", windowID: 20, ownerPID: 700)]

        let withoutAlwaysHiddenID = try #require(ControlItemPair(items: &items, hiddenControlItemWindowID: 20))
        #expect(withoutAlwaysHiddenID.alwaysHidden == nil)

        var again = [Self.untagged("Renamed", windowID: 20, ownerPID: 700)]
        let missingAlwaysHidden = try #require(ControlItemPair(items: &again, hiddenControlItemWindowID: 20, alwaysHiddenControlItemWindowID: 99))
        #expect(missingAlwaysHidden.alwaysHidden == nil)
    }

    @Test("Without a match by tag, title or window ID there is no pair and the list is left alone")
    func resolvesNothing() {
        let original = [Self.app("One", windowID: 1), Self.app("Two", windowID: 2)]
        var items = original

        #expect(ControlItemPair(items: &items) == nil)
        #expect(ControlItemPair(items: &items, hiddenControlItemWindowID: 50, alwaysHiddenControlItemWindowID: 60) == nil)
        #expect(ControlItemPair(items: &items, alwaysHiddenControlItemWindowID: 2) == nil, "an Always Hidden ID alone finds nothing")
        #expect(items == original)
    }
}

@Suite("Menu bar item cache lookups")
struct MenuBarItemCacheLookupTests {
    private func item(_ title: String, windowID: CGWindowID) -> MenuBarItem {
        .fixture(MenuBarItemTag(namespace: .string("com.example.app"), title: title), windowID: windowID)
    }

    @Test("The managed items run through the sections in their own order, whichever order they were filled in")
    func managedItemsFollowSectionOrder() {
        let sections = MenuBarSectionName.allCases
        let items = sections.enumerated().map { index, section in item(section.rawValue, windowID: CGWindowID(index + 1)) }
        var cache = MenuBarItemCache(displayID: nil)
        for (section, item) in zip(sections, items).reversed() {
            cache[section] = [item]
        }

        #expect(cache.managedItems == items)
        for (section, item) in zip(sections, items) {
            #expect(cache.managedItems(for: section) == [item])
        }
    }

    @Test("A cache is empty until a section holds an item, and a section set to nothing does not count")
    func emptiness() {
        var cache = MenuBarItemCache(displayID: 1)
        #expect(cache.isEmpty)
        cache[.hidden] = []
        #expect(cache.isEmpty)
        #expect(cache.managedItems.isEmpty)
        cache[.hidden] = [item("A", windowID: 1)]
        #expect(!cache.isEmpty)
    }

    @Test("An item is found by tag or window ID in the first section that holds it, and a missing one is nil")
    func lookups() {
        let early = item("Same", windowID: 1)
        let late = item("Same", windowID: 2)
        let only = item("Only", windowID: 3)
        var cache = MenuBarItemCache(displayID: nil)
        cache[.alwaysHidden] = [late]
        cache[.visible] = [early]
        cache[.hidden] = [only]

        #expect(cache.item(withTag: early.tag) == early, "the visible section is searched first")
        #expect(cache.item(withTag: only.tag) == only)
        #expect(cache.item(withWindowID: 2) == late)
        #expect(cache.item(withWindowID: 3) == only)
        #expect(cache.item(withTag: item("Missing", windowID: 9).tag) == nil)
        #expect(cache.item(withWindowID: 9) == nil)
    }

    @Test("A window ID held by two sections is found in the first one, as a tag is")
    func windowIDSearchFollowsSectionOrder() {
        let visible = item("Visible copy", windowID: 4)
        let parked = item("Parked copy", windowID: 4)
        var cache = MenuBarItemCache(displayID: nil)
        cache[.alwaysHidden] = [parked]
        cache[.visible] = [visible]

        #expect(cache.item(withWindowID: 4) == visible)
    }

    @Test("The visible control is found by its tag among other items")
    func findsTheVisibleControl() {
        let control = MenuBarItem.fixture(.visibleControlItem, windowID: 5)
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = [item("App", windowID: 1), control]
        #expect(cache.item(withTag: .visibleControlItem) == control)
    }
}
