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

    @Test("A full store forgets only the help read longest ago")
    func forgetsOldest() {
        var store = MenuBarItemHelpStore()
        for index in 0 ..< MenuBarItemHelpStore.capacity {
            store.record("Help \(index)", namespace: namespace, title: "item\(index)")
        }
        store.record("Help 0", namespace: namespace, title: "item0")
        store.record("New", namespace: namespace, title: "new")
        #expect(store.count == MenuBarItemHelpStore.capacity)
        #expect(store.help(namespace: namespace, title: "item1") == nil)
        #expect(store.help(namespace: namespace, title: "item0") == "Help 0", "it was read again since")
        #expect(store.help(namespace: namespace, title: "item2") == "Help 2")
        #expect(store.help(namespace: namespace, title: "new") == "New")
    }

    @Test("A colon in a title doesn't mix it up with another item")
    func colonsInTitles() {
        var store = MenuBarItemHelpStore()
        store.record("Second copy", namespace: namespace, title: "cpu", copy: 1)
        store.record("Titled", namespace: namespace, title: "cpu:1")
        #expect(store.help(namespace: namespace, title: "cpu", copy: 1) == "Second copy")
        #expect(store.help(namespace: namespace, title: "cpu:1") == "Titled")
    }

    @Test("Items whose names read the same once joined keep their own help through assembly")
    func joinedNamesMatchAssembly() {
        let names = [("HelpMemo", "CPU:load"), ("HelpMemo:CPU", "load")]
        let raw = names.enumerated().map { index, name in
            MenuBarItemAXProvider.RawItem(
                namespace: .string(name.0),
                identityTitle: name.1,
                displayTitle: name.1,
                bounds: CGRect(x: 100 + 40 * index, y: 4, width: 30, height: 24),
                ownerPID: pid_t(500 + index)
            )
        }
        let items = MenuBarItemAXProvider.assemble(MenuBarItemHelpMemo.recording(["First", "Second"], for: raw))
        #expect(items.map { MenuBarItemHelpMemo.help(for: $0.tag) } == ["First", "Second"])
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
