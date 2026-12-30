//
//  PunktoItemOpenerTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
@testable import PunktoApp
import Testing

/// Stands in for the kit, the app list and Accessibility, and records the opener's steps in order.
@MainActor
final class PunktoOpenerFake {
    var calls: [String] = []
    var pid: pid_t = 42
    var drawn = true
    var pressLands = true
    var switchOnError: (any Error)?
    var found: MenuBarItem?
    /// Runs inside the drawn wait, to cancel the open at that step.
    var whileWaiting: () -> Void = {}
    /// Runs while the pressed item's menu is open.
    var whileMenuOpen: () async -> Void = {}

    func makeOpener() -> PunktoItemOpener {
        let fake = self
        return PunktoItemOpener(environment: .init(
            reveal: { fake.calls.append("reveal \($0)") },
            conceal: { fake.calls.append("conceal \($0)") },
            switchOn: {
                fake.calls.append("switch on \($0)")
                if let error = fake.switchOnError { throw error }
            },
            switchOff: { fake.calls.append("switch off \($0)") },
            pid: { _, _ in fake.pid },
            noteOpenMenus: { fake.calls.append("note menus") },
            waitUntilDrawn: { _, timeout in
                fake.calls.append("wait drawn \(timeout)")
                fake.whileWaiting()
                return fake.drawn
            },
            findItem: { _ in
                fake.calls.append("find")
                return fake.found
            },
            press: { item, _, secondary in
                fake.calls.append(secondary ? "show menu \(item?.uniqueIdentifier ?? "-")" : "press \(item?.uniqueIdentifier ?? "-")")
                return fake.pressLands
            },
            waitForMenuToClose: { _, _ in
                fake.calls.append("wait menu closed")
                await fake.whileMenuOpen()
            },
            sleep: { fake.calls.append("sleep \($0)") }
        ))
    }
}

private struct WriteRefused: Error {}

private func item(_ bundleID: String, x: CGFloat = 10, index: Int = 0) -> MenuBarItem {
    MenuBarItem(
        tag: MenuBarItemTag(namespace: .string(bundleID), title: "Item", windowID: nil, instanceIndex: index),
        windowID: 1,
        ownerPID: 7,
        sourcePID: nil,
        bounds: CGRect(x: x, y: 0, width: 24, height: 24),
        title: "Item",
        isOnScreen: true
    )
}

private func fullEntry(_ item: MenuBarItem) -> PunktoHiddenItem {
    PunktoHiddenItem(id: item.uniqueIdentifier, bundleID: "com.example.a", name: "A", method: .full, item: item)
}

private let nativeEntry = PunktoHiddenItem(id: "punkto-app:com.example.a", bundleID: "com.example.a", name: "A", method: .native, item: nil)

/// Opening a hidden item: the steps under Full and Native, and what each does when a step fails.
@MainActor
struct PunktoItemOpenerTests {
    @Test
    func `full shows the item, presses it once drawn, and hides it after its menu`() async {
        let fake = PunktoOpenerFake()
        let shown = item("com.example.a")
        let id = shown.uniqueIdentifier

        let opened = await fake.makeOpener().open(fullEntry(shown))

        #expect(opened)
        #expect(fake.calls == [
            "note menus",
            "reveal \(id)",
            "sleep \(PunktoItemOpener.revealSettle)",
            "wait drawn \(PunktoItemOpener.drawnWait)",
            "press \(id)",
            "sleep \(PunktoItemOpener.postPressSettle)",
            "wait menu closed",
            "conceal \(id)",
        ])
    }

    @Test(arguments: [
        (lands: false, reacts: true, presses: 1, opens: true),
        (lands: true, reacts: false, presses: 1, opens: true),
        (lands: false, reacts: false, presses: 2, opens: false),
    ])
    func `a slow app is given time, and pressed again only when it did nothing`(lands: Bool, reacts: Bool, presses: Int, opens: Bool) async {
        var pressed = 0
        var waits = 0
        let press: () async -> Bool = {
            pressed += 1
            return lands
        }
        let opened = await PunktoItemOpener.press(trying: [press, press]) {
            waits += 1
            return reacts
        }
        #expect(opened == opens)
        #expect(pressed == presses)
        #expect(waits == presses)
    }

    @Test
    func `full never presses an item the bar doesn't draw, and hides it at once`() async {
        let fake = PunktoOpenerFake()
        fake.drawn = false
        let shown = item("com.example.a")

        let opened = await fake.makeOpener().open(fullEntry(shown))

        #expect(!opened)
        #expect(!fake.calls.contains { $0.hasPrefix("press") })
        #expect(fake.calls.last == "conceal \(shown.uniqueIdentifier)")
    }

    @Test
    func `full hides the item at once when the press doesn't land`() async {
        let fake = PunktoOpenerFake()
        fake.pressLands = false
        let shown = item("com.example.a")

        let opened = await fake.makeOpener().open(fullEntry(shown))

        #expect(!opened)
        #expect(fake.calls.suffix(2) == ["press \(shown.uniqueIdentifier)", "conceal \(shown.uniqueIdentifier)"])
    }

    @Test
    func `full hides the item at once when the open is cancelled`() async {
        let fake = PunktoOpenerFake()
        let shown = item("com.example.a")
        let opener = fake.makeOpener()
        let task = Task { await opener.open(fullEntry(shown)) }
        fake.whileWaiting = { task.cancel() }

        #expect(await !task.value)
        #expect(!fake.calls.contains { $0.hasPrefix("press") })
        #expect(fake.calls.last == "conceal \(shown.uniqueIdentifier)")
    }

    @Test
    func `a second open waits until the one under way has hidden its item again`() async {
        let fake = PunktoOpenerFake()
        let shown = item("com.example.a")
        let opener = fake.makeOpener()
        var second: Task<Bool, Never>?
        fake.whileMenuOpen = {
            fake.whileMenuOpen = {}
            second = Task { await opener.open(fullEntry(shown)) }
            for _ in 0 ..< 10 { await Task.yield() }
        }

        #expect(await opener.open(fullEntry(shown)))
        #expect(await second?.value == true)
        let id = shown.uniqueIdentifier
        #expect(fake.calls.filter { $0.hasPrefix("reveal") || $0.hasPrefix("conceal") } == ["reveal \(id)", "conceal \(id)", "reveal \(id)", "conceal \(id)"])
    }

    @Test
    func `a right click opens the item's menu instead of pressing it`() async {
        let fake = PunktoOpenerFake()
        let shown = item("com.example.a")

        #expect(await fake.makeOpener().open(fullEntry(shown), secondary: true))
        #expect(fake.calls.contains("show menu \(shown.uniqueIdentifier)"))
    }

    @Test
    func `a stand-in fails without showing anything`() async {
        let fake = PunktoOpenerFake()
        let standIn = PunktoHiddenItem(
            id: PunktoHider.standInIdentifier(for: "com.example.a"), bundleID: "com.example.a", name: "A", method: .full, item: nil
        )

        #expect(await !fake.makeOpener().open(standIn))
        #expect(fake.calls.isEmpty)
    }

    @Test
    func `an app that isn't running fails without showing anything`() async {
        let fake = PunktoOpenerFake()
        fake.pid = 0

        #expect(await !fake.makeOpener().open(fullEntry(item("com.example.a"))))
        #expect(await !fake.makeOpener().open(nativeEntry))
        #expect(fake.calls.isEmpty)
    }

    @Test
    func `native switches the app on alone, presses its first item, and off again after the menu`() async {
        let fake = PunktoOpenerFake()
        let first = item("com.example.a")
        fake.found = first

        let opened = await fake.makeOpener().open(nativeEntry)

        #expect(opened)
        #expect(fake.calls == [
            "note menus",
            "switch on com.example.a",
            "sleep \(PunktoItemOpener.revealSettle)",
            "wait drawn \(PunktoItemOpener.nativeDrawnWait)",
            "find",
            "press \(first.uniqueIdentifier)",
            "sleep \(PunktoItemOpener.postPressSettle)",
            "wait menu closed",
            "switch off com.example.a",
        ])
    }

    @Test
    func `native switches the app off again when the press doesn't land`() async {
        let fake = PunktoOpenerFake()
        fake.pressLands = false

        #expect(await !fake.makeOpener().open(nativeEntry))
        #expect(!fake.calls.contains("wait menu closed"))
        #expect(fake.calls.last == "switch off com.example.a")
    }

    @Test
    func `native switches the app off again when it isn't drawn, without pressing`() async {
        let fake = PunktoOpenerFake()
        fake.drawn = false

        #expect(await !fake.makeOpener().open(nativeEntry))
        #expect(!fake.calls.contains { $0.hasPrefix("press") })
        #expect(fake.calls.last == "switch off com.example.a")
    }

    @Test
    func `native writes the hidden set back when the app list refuses the switch`() async {
        let fake = PunktoOpenerFake()
        fake.switchOnError = WriteRefused()

        #expect(await !fake.makeOpener().open(nativeEntry))
        #expect(fake.calls == ["note menus", "switch on com.example.a", "switch off com.example.a"])
    }

    @Test
    func `native switches the app off again when the open is cancelled`() async {
        let fake = PunktoOpenerFake()
        let opener = fake.makeOpener()
        let task = Task { await opener.open(nativeEntry) }
        fake.whileWaiting = { task.cancel() }

        #expect(await !task.value)
        #expect(!fake.calls.contains { $0.hasPrefix("press") })
        #expect(fake.calls.last == "switch off com.example.a")
    }
}

/// What the Punkto Bar lists under each hiding method.
struct PunktoHiddenItemsTests {
    private let names = ["com.example.a": "Alpha", "com.example.b": "Beta"]

    @Test
    func `full lists the hidden apps' items, in the hidden order and left to right`() {
        let items = [
            item("com.example.b", x: 10),
            item("com.example.a", x: 80, index: 1),
            item("com.example.c", x: 50),
            item("com.example.a", x: 30),
        ]
        let entries = PunktoHiddenItems.entries(
            method: .full,
            hidden: ["com.example.a", "com.example.b"],
            order: ["com.example.b", "com.example.a"],
            items: items,
            isRunning: { _ in true },
            name: { names[$0] }
        )
        #expect(entries.map(\.id) == [items[0], items[3], items[1]].map(\.uniqueIdentifier))
        #expect(entries.map(\.item) == [items[0], items[3], items[1]])
        #expect(entries.map(\.name) == ["Beta", "Alpha", "Alpha"])
    }

    @Test
    func `full without a read of the bar lists a stand-in per running app`() {
        let entries = PunktoHiddenItems.entries(
            method: .full,
            hidden: ["com.example.a", "com.example.b"],
            order: [],
            items: nil,
            isRunning: { $0 == "com.example.a" },
            name: { names[$0] }
        )
        #expect(entries == [PunktoHiddenItem(id: "punkto:com.example.a", bundleID: "com.example.a", name: "Alpha", method: .full, item: nil)])
    }

    @Test
    func `native lists each running hidden app, since a switched-off app has no item`() {
        let entries = PunktoHiddenItems.entries(
            method: .native,
            hidden: ["com.example.a", "com.example.b", "com.example.gone"],
            order: [],
            items: [item("com.example.a")],
            isRunning: { $0 != "com.example.gone" },
            name: { names[$0] }
        )
        #expect(entries.map(\.id) == ["punkto-app:com.example.a", "punkto-app:com.example.b"])
        #expect(entries.allSatisfy { $0.item == nil && $0.method == .native })
    }
}
