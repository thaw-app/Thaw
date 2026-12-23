//
//  PunktoBarTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
@testable import PunktoApp
import Testing
import ThawBar

private func item(_ bundleID: String, x: CGFloat, index: Int = 0) -> MenuBarItem {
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

/// What a click on Punkto's item does with the bar setting on and off.
@MainActor
struct PunktoBarClickTests {
    @Test
    func `with the bar off a click shows and hides the hidden apps, as before`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        #expect(model.clicked(secondary: false) == .toggled)
        #expect(model.isShowingHidden)
        #expect(model.clicked(secondary: false) == .toggled)
        #expect(!model.isShowingHidden)
    }

    @Test
    func `with the bar on a click opens the bar and leaves the apps hidden`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.showsBar = true
        let model = fake.makeModel()
        let hides = fake.hides.count

        #expect(model.clicked(secondary: false) == .toggleBar)
        #expect(model.clicked(secondary: false) == .toggleBar)
        #expect(!model.isShowingHidden)
        #expect(fake.hides.count == hides)
    }

    @Test
    func `with the bar on a right click, or nothing hidden, still opens the panel`() {
        let fake = PunktoFake()
        fake.showsBar = true
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        #expect(model.clicked(secondary: true) == .openPanel)

        model.setHidden(false, for: .exampleA)
        #expect(model.clicked(secondary: false) == .openPanel)
    }

    @Test
    func `with the bar on a click hides apps that were shown another way`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.toggleHiding()
        model.setShowsBar(true)

        #expect(model.clicked(secondary: false) == .toggled)
        #expect(!model.isShowingHidden)
        #expect(model.clicked(secondary: false) == .toggleBar)
    }

    @Test
    func `the setting is saved, and the menu bar process reads the panel's change on refresh`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        #expect(!model.showsBar)

        model.setShowsBar(true)
        #expect(fake.showsBar)
        #expect(model.showsBar)

        fake.showsBar = false
        model.refresh()
        #expect(model.clicked(secondary: false) == .toggled)
    }
}

/// The bar's entries, pictures, empty state and opening.
@MainActor
struct PunktoBarSourceTests {
    private let names = ["com.example.a": "Alpha", "com.example.b": "Beta"]
    private let icons = ["com.example.a": NSImage(size: NSSize(width: 16, height: 16)), "com.example.b": NSImage(size: NSSize(width: 16, height: 16))]

    private func source(
        method: PunktoHidingMethod,
        hidden: Set<String>,
        items: [MenuBarItem]?,
        opener: PunktoOpenerFake = PunktoOpenerFake(),
        badge: @escaping (String) -> String? = { _ in nil }
    ) -> PunktoBarSource {
        let entries = PunktoHiddenItems.entries(
            method: method,
            hidden: hidden,
            order: ["com.example.b", "com.example.a"],
            items: items,
            isRunning: { _ in true },
            name: { names[$0] }
        )
        return PunktoBarSource(entries: entries, opener: opener.makeOpener(), icon: { icons[$0.bundleID] }, badge: badge)
    }

    private func icon(of picture: MenuBarItemDisplayImage?) -> NSImage? {
        guard case let .icon(image) = picture else { return nil }
        return image
    }

    @Test
    func `full lists the hidden apps' items by app name with each app's icon`() {
        let items = [item("com.example.a", x: 30), item("com.example.b", x: 10), item("com.example.c", x: 50)]
        let source = source(method: .full, hidden: ["com.example.a", "com.example.b"], items: items)

        let entries = source.entries(on: 1)
        #expect(entries.map(\.item) == [items[1], items[0]])
        #expect(entries.map { source.name(for: $0) } == ["Beta", "Alpha"])
        #expect(entries.map { icon(of: source.picture(for: $0)) } == [icons["com.example.b"], icons["com.example.a"]])
        #expect(source.canShowPictures)
        #expect(source.menu(for: entries[0]) == nil)
    }

    @Test
    func `each entry shows its app's Dock badge`() {
        let items = [item("com.example.a", x: 30), item("com.example.b", x: 10)]
        let source = source(method: .full, hidden: ["com.example.a", "com.example.b"], items: items) { $0 == "com.example.a" ? "3" : nil }
        #expect(source.entries(on: 1).map { source.badge(for: $0) } == [nil, "3"])
    }

    @Test
    func `full lists an item MenuBarAgent hosts under the app behind it`() {
        let hosted = MenuBarItem(
            tag: MenuBarItemTag(namespace: .menuBarAgent, title: "Philips Hue", windowID: nil, instanceIndex: 0),
            windowID: 2,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: 20, y: 0, width: 24, height: 24),
            title: "Philips Hue",
            isOnScreen: true
        )
        let entries = PunktoHiddenItems.entries(
            method: .full,
            hidden: ["com.example.a"],
            order: [],
            items: [hosted, item("com.example.b", x: 50)],
            isRunning: { _ in true },
            name: { names[$0] },
            bundleID: { $0.tag.namespace == .menuBarAgent ? "com.example.a" : PunktoHider.bundleID(of: $0) }
        )
        #expect(entries.map(\.item) == [hosted])
        #expect(entries.map(\.name) == ["Alpha"])
    }

    @Test
    func `native lists each hidden app once, with distinct entries though it has no item`() {
        let source = source(method: .native, hidden: ["com.example.a", "com.example.b"], items: nil)

        let entries = source.entries(on: 1)
        #expect(entries.map { source.name(for: $0) } == ["Beta", "Alpha"])
        #expect(Set(entries.map(\.id)).count == 2)
        #expect(entries.map { icon(of: source.picture(for: $0)) } == [icons["com.example.b"], icons["com.example.a"]])
    }

    @Test(arguments: [PunktoHidingMethod.full, .native])
    func `with nothing hidden the bar says how to choose apps`(method: PunktoHidingMethod) {
        let source = source(method: method, hidden: [], items: [item("com.example.a", x: 10)])

        #expect(source.entries(on: 1).isEmpty)
        let message = String(localized: source.emptyState?.message ?? "")
        #expect(message.contains("Right-click Punkto's icon"))
        #expect(source.failureAction == nil)
    }

    @Test
    func `full opens the clicked item, with a right click its menu`() async throws {
        let opener = PunktoOpenerFake()
        let items = [item("com.example.a", x: 30)]
        let source = source(method: .full, hidden: ["com.example.a"], items: items, opener: opener)
        let entry = try #require(source.entries(on: 1).first)
        let identifier = items[0].uniqueIdentifier

        #expect(await source.open(entry, with: .left, on: 1))
        #expect(opener.calls.contains("press \(identifier)"))

        opener.calls = []
        #expect(await source.open(entry, with: .right, on: 1))
        #expect(opener.calls.contains("show menu \(identifier)"))
    }

    @Test
    func `native switches the clicked app on to open it, and reports a press that doesn't land`() async throws {
        let opener = PunktoOpenerFake()
        let source = source(method: .native, hidden: ["com.example.a"], items: nil, opener: opener)
        let entry = try #require(source.entries(on: 1).first)

        #expect(await source.open(entry, with: .left, on: 1))
        #expect(opener.calls.first { $0.hasPrefix("switch on") } == "switch on com.example.a")

        opener.pressLands = false
        #expect(!(await source.open(entry, with: .left, on: 1)))
    }
}

struct PunktoBarAnchorTests {
    @Test
    func `a window number too large for a window ID anchors by frame instead of crashing`() {
        #expect(PunktoBarHost.windowID(for: 42) == 42)
        #expect(PunktoBarHost.windowID(for: Int(UInt32.max) + 1) == 0)
    }
}
