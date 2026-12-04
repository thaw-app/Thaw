//
//  PunktoInventoryTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import MenuBarModel
@testable import PunktoApp
import Testing

@MainActor
struct PunktoInventoryTests {
    private func app(_ bundleID: String?, _ name: String? = nil, background: Bool = false) -> PunktoInventory.Running {
        .init(bundleID: bundleID, name: name, isBackgroundOnly: background)
    }

    @Test
    func `lists other developers' apps by name and leaves out Punkto, Apple and background processes`() {
        let apps = PunktoInventory.candidates(
            running: [
                app("com.example.zeta", "Zeta"),
                app("com.apple.Safari", "Safari"),
                app("org.thaw.punkto", "Punkto"),
                app("com.example.daemon", "Daemon", background: true),
                app(nil, "Nameless"),
                app("com.example.alpha", "alpha"),
            ],
            tableKeys: nil,
            isOwn: { $0 == "org.thaw.punkto" }
        )
        #expect(apps.map(\.bundleID) == ["com.example.alpha", "com.example.zeta"])
    }

    @Test
    func `a running chosen app missing from the bar read still gets a row, once`() {
        let onBar = [HideableApp(bundleID: "com.example.a", name: "A")]
        let apps = PunktoInventory.adding(
            chosen: ["com.example.a", "com.example.hidden", "com.example.quit"],
            running: [app("com.example.a", "A"), app("com.example.hidden", "Hidden"), app("com.example.other", "Other")],
            to: onBar
        )
        #expect(apps.map(\.bundleID) == ["com.example.a", "com.example.hidden"])
        #expect(apps.last?.name == "Hidden")
    }

    @Test
    func `keeps only apps with a row in the order file when the file can be read`() {
        let apps = PunktoInventory.candidates(
            running: [app("com.example.withitem", "With"), app("com.example.noitem", "Without")],
            tableKeys: ["status:com.example.withitem::Item-0", "module:Clock"],
            isOwn: { _ in false }
        )
        #expect(apps.map(\.bundleID) == ["com.example.withitem"])
    }

    @Test
    func `lists an app once when it runs twice, under whichever name it has`() {
        let apps = PunktoInventory.candidates(
            running: [app("com.example.twice", nil), app("com.example.twice", "Twice"), app("com.example.bare", nil)],
            tableKeys: nil,
            isOwn: { _ in false }
        )
        #expect(apps == [
            HideableApp(bundleID: "com.example.bare", name: "com.example.bare"),
            HideableApp(bundleID: "com.example.twice", name: "Twice"),
        ])
    }

    @Test
    func `a higher weight sits further left, and an app sits where its leftmost item does`() {
        // As in the real file: the Clock at 0 on the right, an app with two items, a parked one.
        let positions = ["module:Clock": 0, "status:b::One": 300, "status:b::Two": 100, "status:a::One": 200, "status:parked::One": -5]
        let owner: (String) -> String? = { key in
            key.hasPrefix("status:") ? String(key.dropFirst(7).prefix { $0 != ":" }) : nil
        }
        let places = PunktoInventory.barPlaces(positions: positions, owner: owner, isParked: { $0 < 0 })
        #expect(places == ["b": 0, "a": 1])
    }

    @Test
    func `Thaw, its helpers and its modules are never offered`() {
        let apps = PunktoInventory.candidates(
            running: [
                app("com.stonerl.Thaw", "Thaw"),
                app("com.stonerl.Thaw.debug.extra.space", "Thaw Space"),
                app("com.stonerl.Thaw.debug.module.widgets", "Widgets"),
                app("com.example.other", "Other"),
            ],
            tableKeys: nil,
            isOwn: { _ in false }
        )
        #expect(apps.map(\.bundleID) == ["com.example.other"])
    }

    @Test
    func `an app counts when either record knows it, and when neither can be read every app does`() {
        let running = [app("com.example.table", "Table"), app("com.example.listed", "Listed"), app("com.example.none", "None")]
        let both = PunktoInventory.candidates(
            running: running,
            tableKeys: ["status:com.example.table::Item-0"],
            isListed: { $0 == "com.example.listed" },
            isOwn: { _ in false }
        )
        #expect(both.map(\.bundleID) == ["com.example.listed", "com.example.table"])

        let onlyList = PunktoInventory.candidates(running: running, tableKeys: nil, isListed: { $0 == "com.example.listed" }, isOwn: { _ in false })
        #expect(onlyList.map(\.bundleID) == ["com.example.listed"])

        let neither = PunktoInventory.candidates(running: running, tableKeys: nil, isListed: nil, isOwn: { _ in false })
        #expect(neither.count == 3)
    }

    @Test
    func `an app registered under its executable name counts too`() {
        let apps = PunktoInventory.candidates(
            running: [.init(bundleID: "com.example.tool", name: "Tool", isBackgroundOnly: false, executableName: "tool-agent")],
            tableKeys: ["status:tool-agent::Item-0"],
            isOwn: { _ in false }
        )
        #expect(apps.map(\.bundleID) == ["com.example.tool"])
    }

    @Test
    func `an app registered under its display name still counts as being on the bar`() {
        let apps = PunktoInventory.candidates(
            running: [app("com.openai.chat", "ChatGPT"), app("com.example.none", "None")],
            tableKeys: ["status:ChatGPT::Item-0"],
            isOwn: { _ in false }
        )
        #expect(apps.map(\.bundleID) == ["com.openai.chat"])
    }

    @Test
    func `the list follows the bar, and apps the bar doesn't place keep their order after it`() {
        let apps = ["x", "a", "y", "b"].map { HideableApp(bundleID: $0, name: $0) }
        let ordered = PunktoInventory.inBarOrder(apps, places: ["b": 0, "a": 1])
        #expect(ordered.map(\.bundleID) == ["b", "a", "x", "y"])
        #expect(PunktoInventory.inBarOrder(apps, places: [:]) == apps)
    }

    @Test
    func `maps each hidden app to an identifier the kit can conceal`() {
        let input = PunktoHider.input(hiding: ["com.example.b", "com.example.a"])
        #expect(input.assignment == ["punkto:com.example.a": .hidden, "punkto:com.example.b": .hidden])
        #expect(input.owners == ["punkto:com.example.a": "com.example.a", "punkto:com.example.b": "com.example.b"])
    }

    private func item(_ bundleID: String, x: CGFloat, title: String = "Item", index: Int = 0) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .string(bundleID), title: title, windowID: nil, instanceIndex: index),
            windowID: 1,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: x, y: 0, width: 24, height: 24),
            title: title,
            isOnScreen: true
        )
    }

    @Test
    func `assigns every item of a hidden app to the hidden section and the rest to visible`() {
        let items = [
            item("com.example.a", x: 10),
            item("com.example.a", x: 40, index: 1),
            item("com.example.b", x: 70),
        ]
        let assignment = PunktoHider.assignment(hiding: ["com.example.a"], items: items)
        #expect(assignment == [
            items[0].uniqueIdentifier: .hidden,
            items[1].uniqueIdentifier: .hidden,
            items[2].uniqueIdentifier: .visible,
        ])
    }

    @Test
    func `lists the apps on the bar left to right and leaves out Punkto, Apple and Thaw`() {
        let items = [
            item("com.example.right", x: 300),
            item("com.apple.Safari", x: 100),
            item("org.thaw.punkto", x: 120),
            item("com.example.left", x: 20),
            item("com.example.left", x: 200, index: 1),
        ]
        let apps = PunktoInventory.apps(from: items, name: { $0 == "com.example.left" ? "Left" : nil }, isOwn: { $0 == "org.thaw.punkto" })
        #expect(apps == [
            HideableApp(bundleID: "com.example.left", name: "Left"),
            HideableApp(bundleID: "com.example.right", name: "com.example.right"),
        ])
    }

    @Test
    func `Apple's own items are listed as rows of their own, in bar order, with their order-file key`() {
        let wifi = MenuBarItem(
            tag: MenuBarItemTag(namespace: .controlCenter, title: "WiFi", windowID: nil, instanceIndex: 0),
            windowID: 2,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: 200, y: 0, width: 24, height: 24),
            title: "WiFi",
            isOnScreen: true
        )
        let items = [item("com.example.right", x: 300), wifi, item("com.example.left", x: 20)]
        let apps = PunktoInventory.apps(
            from: items,
            name: { $0 },
            isOwn: { _ in false }
        )
        #expect(apps.map(\.isSystem) == [false, true, false])
        // macOS keeps this one on the bar, so its row is locked.
        #expect(apps.map(\.isLocked) == [false, true, false])
        #expect(apps[1].bundleID.hasPrefix(PunktoInventory.systemPrefix))
        #expect(apps.map(\.bundleID).filter { !$0.hasPrefix(PunktoInventory.systemPrefix) } == ["com.example.left", "com.example.right"])
    }

    private func agentItem(_ title: String, sourcePID: pid_t? = nil, x: CGFloat = 100) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .menuBarAgent, title: title, windowID: nil, instanceIndex: 0),
            windowID: 3,
            ownerPID: 1,
            sourcePID: sourcePID,
            bounds: CGRect(x: x, y: 0, width: 24, height: 24),
            title: title,
            isOnScreen: true
        )
    }

    /// The apps behind MenuBarAgent's items, by title, so the tests don't depend on which apps run.
    private let behind = ["Philips Hue": "com.example.hue", "Extra": "com.example.a", "Helper": "com.apple.helper", "live-activity-pill-1": "com.example.timer"]

    private func resolve(_ item: MenuBarItem) -> String? {
        item.tag.namespace == .menuBarAgent ? behind[item.tag.title] : PunktoHider.bundleID(of: item)
    }

    @Test
    func `one of Apple's items that is chosen keeps its row while macOS has it off the bar`() {
        let wifi = PunktoInventory.systemPrefix + "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
        let listed = [HideableApp(bundleID: "com.example.a", name: "A")]
        let apps = PunktoInventory.adding(chosen: [wifi, "com.example.gone"], running: [], to: listed)
        #expect(apps == listed + [HideableApp(bundleID: wifi, name: "WiFi")])
    }

    @Test
    func `an item MenuBarAgent draws for an app is that app's, and only Apple's modules are system rows`() {
        let notOwn: (String) -> Bool = { _ in false }
        // Any running app will do as the one behind the item.
        let app = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier != nil }
        let pid = app?.processIdentifier ?? getpid()
        #expect(PunktoInventory.isSystemRow(agentItem("WiFi", sourcePID: pid), isOwn: notOwn))
        #expect(!PunktoInventory.isSystemRow(agentItem("Philips Hue", sourcePID: pid), isOwn: notOwn))
    }

    @Test
    func `an item MenuBarAgent hosts for an app resolves to that app`() throws {
        let app = try #require(NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier != nil })
        #expect(PunktoHider.bundleID(of: agentItem("Philips Hue", sourcePID: app.processIdentifier)) == app.bundleIdentifier)
    }

    @Test
    func `the app behind an item MenuBarAgent hosts gets a row in bar order`() throws {
        let app = try #require(NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier != nil })
        let items = [item("com.example.b", x: 300), agentItem("Philips Hue", sourcePID: app.processIdentifier, x: 20)]
        let apps = PunktoInventory.apps(from: items, name: { _ in nil }, isOwn: { _ in false }, bundleID: resolve)
        #expect(apps.map(\.bundleID) == ["com.example.hue", "com.example.b"])
    }

    @Test
    func `hiding an app hides MenuBarAgent's item for it, but not Apple's items or a Live Activity`() {
        #expect(PunktoHider.hidesWithApp(agentItem("Philips Hue"), bundleID: resolve))
        #expect(!PunktoHider.hidesWithApp(agentItem("Helper"), bundleID: resolve))
        #expect(!PunktoHider.hidesWithApp(agentItem("live-activity-pill-1"), bundleID: resolve))
        #expect(!PunktoHider.hidesWithApp(agentItem("Battery"), bundleID: { _ in "com.example.hue" }))
    }

    @Test
    func `an app with only items MenuBarAgent hosts is hidden by bundle ID, as the kit won't assign them`() {
        let items = [agentItem("Philips Hue"), agentItem("Extra"), item("com.example.a", x: 10), item("com.example.b", x: 40)]
        let chosen: Set = ["com.example.hue", "com.example.a"]
        #expect(PunktoHider.appsHiddenByBundle(hiding: chosen, items: items, bundleID: resolve) == ["com.example.hue"])
        #expect(PunktoHider.assignment(hiding: chosen, items: items, bundleID: resolve) == [
            items[2].uniqueIdentifier: .hidden,
            items[3].uniqueIdentifier: .visible,
        ])
    }

    @Test
    func `a launched app is awaited until the bar has an item of it, one MenuBarAgent hosts too`() {
        let awaited = PunktoHider.awaitingItems(["com.example.hue", "com.example.late"], items: [agentItem("Philips Hue")], bundleID: resolve)
        #expect(awaited == ["com.example.late"])
    }
}
