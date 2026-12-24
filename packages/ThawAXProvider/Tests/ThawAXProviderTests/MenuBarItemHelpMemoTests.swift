//
//  MenuBarItemHelpMemoTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import ThawAXProvider

/// The walk remembers each item's AXHelp, so a concealed item that Accessibility no longer lists keeps it.
struct MenuBarItemHelpMemoTests {
    private let namespace = MenuBarItemTag.Namespace.string("com.example.helpmemo")

    @Test("A help read on the bar stays while the item is not read again")
    func remembersUntilReadAgain() {
        var store = MenuBarItemHelpStore()
        store.record("CPU", namespace: namespace, title: "cpu")
        store.record("GPU", namespace: namespace, title: "gpu")
        // A later walk that no longer lists cpu (concealed) leaves its entry alone.
        store.record("GPU", namespace: namespace, title: "gpu")
        #expect(store.help(namespace: namespace, title: "cpu") == "CPU")
        #expect(store.help(namespace: namespace, title: "gpu") == "GPU")
    }

    @Test("A read with no help forgets the old one, and a new help replaces it")
    func refreshesOnRead() {
        var store = MenuBarItemHelpStore()
        store.record("CPU", namespace: namespace, title: "cpu")
        store.record("CPU Load", namespace: namespace, title: "cpu")
        #expect(store.help(namespace: namespace, title: "cpu") == "CPU Load")
        store.record("  \n", namespace: namespace, title: "cpu")
        #expect(store.help(namespace: namespace, title: "cpu") == nil)
    }

    @Test("Help is trimmed onto one line")
    func cleansHelp() {
        #expect(MenuBarItemHelpStore.cleaned("  CPU\n 23% ") == "CPU 23%")
        #expect(MenuBarItemHelpStore.cleaned("\n") == nil)
    }

    @Test("The store stays bounded")
    func staysBounded() {
        var store = MenuBarItemHelpStore()
        for index in 0 ... MenuBarItemHelpStore.capacity {
            store.record("Help \(index)", namespace: namespace, title: "item\(index)")
        }
        #expect(store.count <= MenuBarItemHelpStore.capacity)
    }

    @Test("Items of one app that share a title are told apart by their place, left to right")
    func copies() {
        let items: [(namespace: MenuBarItemTag.Namespace, title: String, minX: CGFloat)] = [
            (namespace, "Item-0", 300), (namespace, "Item-0", 100), (namespace, "Item-1", 200),
        ]
        #expect(MenuBarItemHelpStore.copies(of: items) == [1, 0, 0])
        var store = MenuBarItemHelpStore()
        store.record("Left", namespace: namespace, title: "Item-0")
        store.record("Right", namespace: namespace, title: "Item-0", copy: 1)
        #expect(store.help(namespace: namespace, title: "Item-0") == "Left")
        #expect(store.help(namespace: namespace, title: "Item-0", copy: 1) == "Right")
    }
}
