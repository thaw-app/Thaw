//
//  PunktoOrderPlanTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit
@testable import PunktoApp
import Testing

@MainActor
struct PunktoOrderPlanTests {
    private func item(_ bundleID: String, x: CGFloat, index: Int = 0) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .string(bundleID), title: "Item", windowID: nil, instanceIndex: index),
            windowID: 1,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: x, y: 0, width: 24, height: 24),
            title: "Item",
            isOnScreen: true
        )
    }

    private func wifi(x: CGFloat) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .controlCenter, title: "WiFi", windowID: nil, instanceIndex: 0),
            windowID: 2,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: x, y: 0, width: 24, height: 24),
            title: "WiFi",
            isOnScreen: true
        )
    }

    private let kitRules: (MenuBarItem, MenuBarSectionName) -> Bool = { item, section in
        RuntimeSectionController.canAssign(item, to: section, experimentalSystemItemHiding: false)
    }

    @Test
    func `Apple's own items are never in the assignment, hidden or visible`() {
        let items = [item("com.example.a", x: 10), wifi(x: 40), item("com.example.b", x: 70)]
        let assignment = PunktoOrderPlan.assignment(hiding: ["com.example.a"], items: items, canAssign: kitRules)
        #expect(assignment == [items[0].uniqueIdentifier: .hidden, items[2].uniqueIdentifier: .visible])
    }

    @Test
    func `one of Apple's items the kit lets go is hidden when its row is chosen`() {
        let wifi = MenuBarItem(
            tag: MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.wifi", windowID: nil, instanceIndex: 0),
            windowID: 2,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: 40, y: 0, width: 24, height: 24),
            title: "com.apple.menuextra.wifi",
            isOnScreen: true
        )
        let items = [item("com.example.a", x: 10), wifi]
        let choiceID: (MenuBarItem) -> String? = { PunktoHider.choiceID(of: $0, isOwn: { _ in false }) }
        let row = PunktoInventory.systemPrefix + wifi.canonicalIdentifier

        #expect(PunktoInventory.apps(from: items, name: { $0 }, isOwn: { _ in false }, canHide: { kitRules($0, .hidden) }).map(\.isLocked) == [false, false])
        let chosen = PunktoOrderPlan.assignment(hiding: [row], items: items, choiceID: choiceID, canAssign: kitRules)
        #expect(chosen == [items[0].uniqueIdentifier: .visible, wifi.uniqueIdentifier: .hidden])
        let entries = PunktoHiddenItems.entries(method: .full, hidden: [row], order: [], items: items, isRunning: { _ in true }, name: { $0 }, bundleID: choiceID)
        #expect(entries.map(\.name) == [wifi.autoDetectedName])
    }

    @Test(arguments: ["com.apple.menuextra.clock", "com.apple.menuextra.controlcenter"])
    func `Full hiding hides Clock and Control Center when their rows are chosen, as Thaw does`(title: String) {
        let pinned = MenuBarItem(
            tag: MenuBarItemTag(namespace: .menuBarAgent, title: title, windowID: nil, instanceIndex: 0),
            windowID: 2,
            ownerPID: 1,
            sourcePID: nil,
            bounds: CGRect(x: 40, y: 0, width: 24, height: 24),
            title: title,
            isOnScreen: true
        )
        let row = PunktoInventory.systemPrefix + pinned.canonicalIdentifier
        let full: (MenuBarItem, MenuBarSectionName) -> Bool = { item, section in
            RuntimeSectionController.canAssign(item, to: section, experimentalSystemItemHiding: true)
        }

        #expect(PunktoInventory.apps(from: [pinned], name: { $0 }, isOwn: { _ in false }).map(\.isLocked) == [false])
        let chosen = PunktoOrderPlan.assignment(
            hiding: [row],
            items: [pinned],
            choiceID: { PunktoHider.choiceID(of: $0, isOwn: { _ in false }) },
            canAssign: full
        )
        #expect(chosen == [pinned.uniqueIdentifier: .hidden])
    }

    @Test
    func `an item the kit refuses to hide is left out even when its app is chosen`() {
        let items = [item("com.example.a", x: 10), item("com.example.b", x: 40)]
        let assignment = PunktoOrderPlan.assignment(
            hiding: ["com.example.a", "com.example.b"],
            items: items,
            canAssign: { item, _ in item.tag.namespace != .string("com.example.b") }
        )
        #expect(assignment == [items[0].uniqueIdentifier: .hidden])
    }

    @Test
    func `the hidden rows follow the panel's order, then the apps it hasn't placed`() {
        let rows = PunktoOrderPlan.hiddenRows(order: ["c", "gone", "a"], hidden: ["a", "c", "z", "b"])
        #expect(rows == ["c", "a", "b", "z"])
    }

    @Test
    func `a section order follows the rows, keeping each app's items together in their own order`() {
        let items = [
            item("com.example.a", x: 10),
            item("com.example.b", x: 40),
            item("com.example.a", x: 70, index: 1),
            item("org.thaw.punkto", x: 100),
        ]
        let order = PunktoOrderPlan.sectionOrder(
            rows: ["com.example.b", "com.example.a", "com.example.b"],
            items: items,
            rowID: { PunktoOrderPlan.rowID(of: $0, isOwn: { $0 == "org.thaw.punkto" }) }
        )
        #expect(order.map(\.uniqueIdentifier) == [items[1], items[0], items[2]].map(\.uniqueIdentifier))
    }

    @Test
    func `a system row keeps its key, and Apple's items are never mistaken for an app`() {
        let system = wifi(x: 10)
        let own: (String) -> Bool = { $0 == "org.thaw.punkto" }
        #expect(PunktoOrderPlan.rowID(of: system, isOwn: own) == "system:" + system.canonicalIdentifier)
        #expect(PunktoOrderPlan.rowID(of: item("com.example.a", x: 10), isOwn: own) == "com.example.a")
    }

    @Test
    func `the order hooks reach the engine only when one is set`() async {
        let context = PunktoSectionContext()
        #expect(context.loadSavedSectionOrder().isEmpty)
        let engine = DrivingSpy()
        context.order = engine
        context.prepareRevealedOrder()
        await context.synchronizeVisibleItemGeometry(revealing: .hidden)
        await context.reconcileSectionOrderAfterRecovery(revealing: .hidden)
        context.mirrorSectionOrder(["x"], for: .visible)
        #expect(context.loadSavedSectionOrder() == [.hidden: ["saved"]])
        #expect(engine.calls == ["prepare", "restore hidden", "reconcile hidden", "mirror visible x"])
    }

    @MainActor
    private final class DrivingSpy: PunktoOrderDriving {
        var calls: [String] = []
        func prepareReveal() { calls.append("prepare") }
        func restoreRevealedOrder(revealing section: MenuBarSectionName) async { calls.append("restore \(section.rawValue)") }
        func reconcileBoundaries(revealing section: MenuBarSectionName) async { calls.append("reconcile \(section.rawValue)") }
        func mirrorSectionOrder(_ identifiers: [String], for section: MenuBarSectionName) {
            calls.append("mirror \(section.rawValue) \(identifiers.joined(separator: ","))")
        }

        func loadSavedSectionOrder() -> [MenuBarSectionName: [String]] { [.hidden: ["saved"]] }
    }

    @Test(arguments: [
        (live: ["a", "own", "b", "c"], order: ["b", "c", "a"], kept: ["own", "b", "c", "a"]),
        (live: ["a", "b", "own", "c"], order: ["c", "a", "b"], kept: ["c", "a", "b", "own"]),
        (live: ["own", "a", "b"], order: ["b", "a"], kept: ["own", "b", "a"]),
        (live: ["a", "b", "own"], order: ["b", "a"], kept: ["b", "a", "own"]),
        (live: ["a", "own", "other", "b", "c"], order: ["c", "a", "b"], kept: ["c", "a", "own", "other", "b"]),
    ])
    func `an item without a row keeps its place when its neighbour moves`(live: [String], order: [String], kept: [String]) {
        #expect(PunktoOrderPlan.keepingPlaces(in: order, live: live) == kept)
    }

    @Test
    func `an item without a row stays beside the neighbour that wasn't dragged`() {
        let live = ["a", "own", "b", "c"]
        #expect(PunktoOrderPlan.keepingPlaces(in: ["b", "a", "c"], live: live, moved: ["b"]) == ["b", "a", "own", "c"])
    }
}
