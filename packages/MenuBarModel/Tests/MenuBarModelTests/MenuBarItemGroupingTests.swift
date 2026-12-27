//
//  MenuBarItemGroupingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import MenuBarModel
import Testing

@Suite("Menu bar item grouping")
struct MenuBarItemGroupingTests {
    private func tag(_ bundle: String, _ title: String, instance: Int = 0) -> MenuBarItemTag {
        MenuBarItemTag(namespace: .string(bundle), title: title, windowID: nil, instanceIndex: instance)
    }

    // MARK: Groupability

    @Test
    func thirdPartyItemsAreGroupable() {
        #expect(MenuBarItemGrouping.isGroupable(tag("com.example.app", "Item-0")))
    }

    @Test
    func systemAndThawItemsAreNotGroupable() {
        // Every MenuBarAgent module shares one namespace, so they must never group.
        #expect(!MenuBarItemGrouping.isGroupable(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock")))
        #expect(!MenuBarItemGrouping.isGroupable(MenuBarItemTag(namespace: .menuBarAgent, title: "WiFi")))
        #expect(!MenuBarItemGrouping.isGroupable(MenuBarItemTag.visibleControlItem))
        // UUID / clone namespaces are not bundle strings.
        #expect(!MenuBarItemGrouping.isGroupable(MenuBarItemTag(namespace: .uuid(.init()), title: "x")))
    }

    // MARK: Group detection

    @Test
    func detectsContiguousSameBundleRun() {
        let tags = [
            tag("com.a", "1"),
            tag("com.a", "2"),
            tag("com.a", "3"),
            tag("com.b", "1"),
        ]
        let groups = MenuBarItemGrouping.groups(in: tags)
        #expect(groups.count == 1)
        #expect(groups.first?.namespace == .string("com.a"))
        #expect(groups.first?.memberIndices == [0, 1, 2])
        #expect(groups.first?.range == 0 ..< 3)
    }

    @Test
    func singleItemBundlesDoNotFormGroups() {
        let tags = [tag("com.a", "1"), tag("com.b", "1"), tag("com.c", "1")]
        #expect(MenuBarItemGrouping.groups(in: tags).isEmpty)
    }

    @Test
    func nonContiguousSameBundleItemsGroupByBundle() {
        // Bundle membership spans intervening items so all siblings can move together.
        let tags = [tag("com.a", "1"), tag("com.b", "1"), tag("com.a", "2")]
        let groups = MenuBarItemGrouping.groups(in: tags)
        #expect(groups.count == 1)
        #expect(groups.first?.namespace == .string("com.a"))
        #expect(groups.first?.memberIndices == [0, 2])
    }

    @Test
    func systemItemBetweenMembersDoesNotBreakTheBundle() {
        // An intervening system item neither splits nor joins the bundle group.
        let tags = [
            tag("com.a", "1"),
            MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"),
            tag("com.a", "2"),
        ]
        let groups = MenuBarItemGrouping.groups(in: tags)
        #expect(groups.count == 1)
        #expect(groups.first?.memberIndices == [0, 2])
    }

    @Test
    func detectsMultipleGroups() {
        let tags = [
            tag("com.a", "1"), tag("com.a", "2"),
            tag("com.b", "1"),
            tag("com.c", "1"), tag("com.c", "2"), tag("com.c", "3"),
        ]
        let groups = MenuBarItemGrouping.groups(in: tags)
        #expect(groups.count == 2)
        #expect(groups[0].memberIndices == [0, 1])
        #expect(groups[1].memberIndices == [3, 4, 5])
    }

    @Test
    func itemsOfABundleThatHidesThemSinglyDoNotGroup() {
        // A bundle no other test uses, as the setting is shared.
        let single = tag("com.example.single", "Card")
        let tags = [single, tag("com.example.single", "Other"), tag("com.a", "1"), tag("com.a", "2")]
        #expect(MenuBarItemGrouping.groups(in: tags).count == 2)
        MenuBarItemGrouping.setSinglyHiddenBundles(["com.example.single"])
        defer { MenuBarItemGrouping.setSinglyHiddenBundles([]) }
        #expect(!MenuBarItemGrouping.isGroupable(single))
        #expect(MenuBarItemGrouping.groups(in: tags).map(\.namespace) == [.string("com.a")])
    }

    @Test
    func groupsOrderedByFirstMember() {
        let tags = [
            tag("com.b", "1"),
            tag("com.a", "1"),
            tag("com.b", "2"),
            tag("com.a", "2"),
        ]
        let groups = MenuBarItemGrouping.groups(in: tags)
        #expect(groups.count == 2)
        #expect(groups[0].namespace == .string("com.b"))
        #expect(groups[0].memberIndices == [0, 2])
        #expect(groups[1].namespace == .string("com.a"))
        #expect(groups[1].memberIndices == [1, 3])
    }

    @Test
    func groupContainingIndexResolvesMembership() {
        let tags = [tag("com.a", "1"), tag("com.a", "2"), tag("com.b", "1")]
        #expect(MenuBarItemGrouping.group(containing: 1, in: tags)?.memberIndices == [0, 1])
        #expect(MenuBarItemGrouping.group(containing: 2, in: tags) == nil)
    }
}
