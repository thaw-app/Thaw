//
//  PunktoOrderKeeperTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
@testable import PunktoApp
import Testing

/// An order table in memory. Negative weights are parked rows.
@MainActor
private final class FakeOrderTable: PunktoOrderTable {
    var positions: [String: Int]

    init(_ positions: [String: Int]) {
        self.positions = positions
    }

    func positionsDomainIsAccessible() -> Bool { true }
    func readPositions() -> [String: Int] { positions }
    func writePositions(_ positions: [String: Int]) { self.positions = positions }
    func isParkedWeight(_ weight: Int) -> Bool { weight < 0 }

    func parseStatusKey(_ key: String) -> PositionStatusKey? {
        let parts = key.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "status" else { return nil }
        return PositionStatusKey(owner: String(parts[1]), identifier: String(parts[3]))
    }

    /// Where macOS puts an app's item: parked while hidden, anywhere when shown.
    func move(_ app: String, item: Int = 0, to weight: Int) {
        positions[row(app, item)] = weight
    }

    subscript(app: String) -> Int? { positions[row(app)] }
}

private func row(_ app: String, _ item: Int = 0) -> String { "status:com.example.\(app)::Item-\(item)" }

private func id(_ app: String) -> String { "com.example.\(app)" }

@MainActor
struct PunktoOrderKeeperTests {
    /// Higher weights sit further left: c, a, Punkto, b.
    private let table = FakeOrderTable([row("c"): 50, row("a"): 40, row("me"): 30, row("b"): 20])
    private let keeper: PunktoOrderKeeper

    init() {
        keeper = PunktoOrderKeeper(store: table, own: id("me"), settleDelay: .zero)
    }

    private func hide(_ apps: [String], chosen: Set<String>, order: [String] = []) {
        keeper.remember(chosen: Set(chosen.map(id)), order: order.map(id))
        for app in apps {
            table.move(app, to: -1)
        }
    }

    /// macOS puts the apps back at the far right, then the keeper restores.
    private func show(_ apps: [String], chosen: Set<String>) async {
        for (offset, app) in apps.enumerated() {
            table.move(app, to: 1 + offset)
        }
        keeper.restoreSoon(showing: Set(apps.map(id)), chosen: Set(chosen.map(id)))
        await keeper.pendingRestore?.value
    }

    @Test
    func `apps shown by a click come back as one block left of the rest, in the saved order`() async {
        hide(["a", "b"], chosen: ["a", "b"], order: ["b", "a"])
        await show(["a", "b"], chosen: ["a", "b"])
        #expect(table.positions == [row("b"): 70, row("a"): 60, row("c"): 50, row("me"): 30])
    }

    @Test
    func `unchoosing one app while another stays hidden puts it back in its own place, not at the far left`() async {
        hide(["a"], chosen: ["a"])
        hide(["b"], chosen: ["a", "b"])

        await show(["a"], chosen: ["b"])
        #expect(table.positions == [row("c"): 50, row("a"): 40, row("me"): 30, row("b"): -1])
    }

    @Test
    func `quitting puts every hidden app's items back in their own order, leading the bar`() async {
        table.move("a", item: 1, to: 35)
        hide(["a", "b"], chosen: ["a", "b"], order: ["b", "a"])
        table.move("a", item: 1, to: -1)
        // macOS brings a's items back the other way round.
        table.move("a", to: 1)
        table.move("a", item: 1, to: 3)
        table.move("b", to: 2)

        await keeper.restoreAfterSettling(showingAll: true)
        #expect(table.positions == [row("b"): 80, row("a"): 70, row("a", 1): 60, row("c"): 50, row("me"): 30])
    }

    @Test
    func `nothing is written while Thaw runs`() async {
        keeper.standsAside = { true }
        hide(["a"], chosen: ["a"])
        await show(["a"], chosen: ["a"])
        #expect(table["a"] == 1)
    }

    @Test
    func `a panel order with nothing hidden is written at once, chosen apps leading`() async {
        await keeper.arrange(visible: [id("b"), id("c")], hidden: [id("a")])
        #expect(table.positions == [row("a"): 60, row("b"): 50, row("me"): 30, row("c"): 20])
    }

    @Test
    func `a panel order is not replayed at the next show over the bar the user changed since`() async {
        hide(["a"], chosen: ["a"])
        await keeper.arrange(visible: [id("b"), id("c")], hidden: [id("a")])
        #expect(table["b"] == 50)

        table.move("c", to: 50)
        table.move("b", to: 20)
        await show(["a"], chosen: ["a"])
        #expect(table.positions == [row("a"): 60, row("c"): 50, row("me"): 30, row("b"): 20])
    }

    @Test
    func `a panel order that lists an app being put back is placed again after the restore`() async {
        var rowReads = 0
        keeper.systemRows = {
            rowReads += 1
            return [:]
        }
        hide(["a"], chosen: ["a"])
        table.move("a", to: 1)
        keeper.restoreSoon(showing: [id("a")], chosen: [])
        let restore = keeper.pendingRestore

        await keeper.arrange(visible: [id("b"), id("c"), id("a")], hidden: [])
        await restore?.value
        #expect(table.positions == [row("b"): 50, row("c"): 40, row("me"): 30, row("a"): 20])
        // One snapshot for the panel order and one shared by both parts of the restore.
        #expect(rowReads == 2)
    }
}
