//
//  NativeSiblingSeatsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Field 03:10: iStat Menus' rows, bigger weights to the left. Shown from the Thaw Bar the
/// readouts came up in row order with CPU and memory tied, not in the saved order.
@Suite("An app's rows follow the saved order before a reveal")
struct NativeSiblingSeatsTests {
    private static let rows = [
        "cpu": 733, "sensors": 416, "memory": 733, "network": 686, "weather": 560,
    ]
    private static let saved = ["cpu", "sensors", "memory", "network", "weather"]

    @Test("The rows are rewritten into the saved order, left to right, with no ties")
    func savedOrderWins() throws {
        let seats = try #require(NativeRevealSeats.siblingSeats(order: Self.saved, weights: Self.rows, ascending: false))
        let byWeightDescending = seats.sorted { $0.value > $1.value }.map(\.key)
        #expect(byWeightDescending == Self.saved)
        #expect(Set(seats.values).count == seats.count)
    }

    @Test("Only the app's own weights are used, so it keeps its place against other items")
    func reusesOwnWeights() throws {
        let seats = try #require(NativeRevealSeats.siblingSeats(order: Self.saved, weights: Self.rows, ascending: false))
        #expect(seats.values.min() == 416)
        #expect(seats.values.max() == 734)
    }

    @Test("Rows already in order are left alone")
    func alreadyOrdered() {
        let rows = ["a": 30, "b": 20, "c": 10]
        #expect(NativeRevealSeats.siblingSeats(order: ["a", "b", "c"], weights: rows, ascending: false) == nil)
        #expect(NativeRevealSeats.siblingSeats(order: ["c", "b", "a"], weights: rows, ascending: true) == nil)
    }

    @Test("A row with no weight is skipped, and one row alone needs nothing")
    func missingRows() {
        #expect(NativeRevealSeats.siblingSeats(order: ["a", "x"], weights: ["a": 5], ascending: true) == nil)
    }

    // MARK: Field 09:57: iStat Menus after a relaunch, CPU stray at 733 and absent from the cache

    private static let afterRelaunch = ["cpu": 733, "sensors": 272, "memory": 266, "network": 255, "weather": 250]
    private static let savedOrder = ["sensors", "memory", "cpu", "network", "weather"]

    @Test("The stray CPU row is seated with the others, and the order is the saved one")
    func strayRowJoinsTheCluster() throws {
        let seats = try #require(NativeRevealSeats.siblingSeats(order: Self.savedOrder, weights: Self.afterRelaunch, ascending: false))
        #expect(seats.sorted { $0.value > $1.value }.map(\.key) == Self.savedOrder)
        #expect(seats.values.max()! < 300)
        #expect(Set(seats.values).count == 5)
    }

    @Test("No seat lands on another app's row")
    func avoidsOtherAppsRows() throws {
        let busy: Set = [266, 267, 268, 272, 273]
        let seats = try #require(NativeRevealSeats.siblingSeats(order: Self.savedOrder, weights: Self.afterRelaunch, ascending: false, occupied: busy))
        #expect(Set(seats.values).isDisjoint(with: busy))
        #expect(seats.sorted { $0.value > $1.value }.map(\.key) == Self.savedOrder)
    }

    private func iStat(_ name: String, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item("com.bjango.istatmenus.\(name)", bundle: "com.bjango.istatmenus.status", x: 400, width: 40, windowID: windowID)
    }

    @Test("A readout only the saved order names is a sibling too, in saved order, once")
    func savedOnlyReadoutIsASibling() {
        let cached = [iStat("sensors", windowID: 1), iStat("memory", windowID: 2), iStat("network", windowID: 3), iStat("weather", windowID: 4)]
        let saved = ["com.stonerl.Thaw:Thaw.ControlItem.Visible"] + Self.savedOrder.map { "com.bjango.istatmenus.status:com.bjango.istatmenus.\($0)" }
            + ["com.1password.1password:Item-0", "com.bjango.istatmenus.status:com.bjango.istatmenus.sensors"]
        let siblings = MenuBarItemManager.appRowSiblings(of: cached[0].tag.namespace, cached: cached, saved: saved)
        #expect(siblings.count == 5)
        #expect(siblings.contains { $0.tag.title == "com.bjango.istatmenus.cpu" })
        #expect(!siblings.contains { $0.tag.namespace != cached[0].tag.namespace })
    }

    @Test("An app whose items all are cached gains nothing")
    func nothingToAdd() {
        let cached = [iStat("cpu", windowID: 1), iStat("memory", windowID: 2)]
        let saved = ["com.bjango.istatmenus.status:com.bjango.istatmenus.cpu", "com.bjango.istatmenus.status:com.bjango.istatmenus.memory"]
        #expect(MenuBarItemManager.appRowSiblings(of: cached[0].tag.namespace, cached: cached, saved: saved).count == 2)
    }

    @Test("An item kept in Visible is not seated beside the divider, where the saved order would move it back from")
    func bandItems() {
        let cached = [iStat("sensors", windowID: 1), iStat("memory", windowID: 2)]
        func items(for item: MenuBarItem, shown: Bool = false, visible: Bool) -> [String] {
            MenuBarItemManager.bandItems(for: item, cached: cached, isShown: { _ in shown }, isAuthoredVisible: { _ in visible }).map(\.tag.title)
        }
        #expect(items(for: cached[0], visible: true).isEmpty)
        #expect(items(for: cached[0], visible: false) == ["com.bjango.istatmenus.sensors", "com.bjango.istatmenus.memory"])
        // The clicked item counts even when the cache lacks it or files it under Visible.
        #expect(items(for: iStat("cpu", windowID: 3), visible: false).last == "com.bjango.istatmenus.cpu")
        #expect(items(for: cached[0], shown: true, visible: false) == ["com.bjango.istatmenus.sensors"])
    }
}
