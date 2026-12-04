//
//  PunktoOrderTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import Testing

struct PunktoOrderTests {
    @Test
    func `a shown app's rows go back to where they were, and new rows stay where macOS put them`() {
        let table = PunktoOrder.restored(
            current: ["status:a::Item-0": 900, "status:b::Item-0": 100, "status:new::Item-0": 500],
            remembered: ["status:a::Item-0": 100, "status:b::Item-0": 200, "status:gone::Item-0": 300]
        )
        #expect(table == ["status:a::Item-0": 100, "status:b::Item-0": 200, "status:new::Item-0": 500])
    }

    @Test
    func `nothing is written when the bar is already in order`() {
        let order = ["status:a::Item-0": 100, "status:b::Item-0": 200]
        #expect(PunktoOrder.restored(current: order, remembered: order) == nil)
    }

    @Test
    func `a copy keeps the preferred positions and the rows only the other one has`() {
        let merged = PunktoOrder.merged(["status:a::Item-0": 1], over: ["status:a::Item-0": 9, "status:hidden::Item-0": 5])
        #expect(merged == ["status:a::Item-0": 1, "status:hidden::Item-0": 5])
    }

    @Test
    func `an app hidden earlier keeps its remembered place when another is hidden`() {
        // a was hidden first, so the bar now holds its parked weight, not its place.
        let parked = 1_000_000
        let current = ["status:a::Item-0": parked, "status:b::Item-0": 20]
        let remembered = ["status:a::Item-0": 40, "status:b::Item-0": 30]
        let merged = PunktoOrder.merged(PunktoOrder.unparked(current, isParked: { $0 >= parked }), over: remembered)
        #expect(merged == ["status:a::Item-0": 40, "status:b::Item-0": 20])
    }

    private func owner(_ key: String) -> String? {
        key.split(separator: ":").first.map(String.init)
    }

    @Test
    func `apps trade the slots they hold and nothing else on the bar moves`() {
        // Weights count from the right, so the highest sits furthest left: a, clock-side system item s, b, c.
        let table = ["a:1": 40, "s:1": 30, "b:1": 20, "c:1": 10]
        let result = PunktoOrder.arranged(["c", "a", "b"], in: table, owner: owner, isParked: { $0 < 0 })
        #expect(result == ["c:1": 40, "s:1": 30, "a:1": 20, "b:1": 10])
    }

    @Test
    func `an app's items end up side by side and keep their order`() {
        let table = ["a:1": 50, "b:1": 40, "a:2": 30]
        let result = PunktoOrder.arranged(["b", "a"], in: table, owner: owner, isParked: { $0 < 0 })
        #expect(result == ["b:1": 50, "a:1": 40, "a:2": 30])
    }

    @Test
    func `parked rows and apps left out of the order stay put, and an unchanged order writes nothing`() {
        let table = ["a:1": 30, "b:1": 20, "h:1": -900]
        #expect(PunktoOrder.arranged(["a", "b", "h"], in: table, owner: owner, isParked: { $0 < 0 }) == nil)
        let swapped = PunktoOrder.arranged(["b", "a", "h"], in: table, owner: owner, isParked: { $0 < 0 })
        #expect(swapped == ["a:1": 20, "b:1": 30, "h:1": -900])
    }

    @Test
    func `moving apps beside another puts them before or after it, in their own order`() {
        let list = ["a", "b", "c", "d"]
        #expect(PunktoOrder.moved(["d"], beside: "b", after: false, in: list) == ["a", "d", "b", "c"])
        #expect(PunktoOrder.moved(["a"], beside: "c", after: true, in: list) == ["b", "c", "a", "d"])
        #expect(PunktoOrder.moved(["c", "a"], beside: "d", after: false, in: list) == ["b", "a", "c", "d"])
        #expect(PunktoOrder.moved(["b"], beside: nil, after: false, in: list) == ["a", "c", "d", "b"])
        #expect(PunktoOrder.moved(["x"], beside: "a", after: true, in: list) == ["a", "x", "b", "c", "d"])
    }

    @Test
    func `a drop on one of the moving rows leaves them where that row was`() {
        let list = ["a", "b", "c", "d"]
        #expect(PunktoOrder.moved(["b"], beside: "b", after: false, in: list) == list)
        #expect(PunktoOrder.moved(["b"], beside: "b", after: true, in: list) == list)
        #expect(PunktoOrder.moved(["a", "c"], beside: "c", after: false, in: list) == ["b", "a", "c", "d"])
        #expect(PunktoOrder.moved(["a", "d"], beside: "d", after: false, in: list) == ["b", "c", "a", "d"])
        #expect(PunktoOrder.moved(["a", "c"], beside: "a", after: true, in: list) == ["a", "c", "b", "d"])
    }

    @Test
    func `entries missing from a list go back before their next neighbour, or after the last one`() {
        let saved = ["a", "b", "c", "d", "e"]
        let isKept: (String) -> Bool = { $0 != "e" }
        #expect(PunktoOrder.spliced(["d", "a", "c"], into: saved, keeping: isKept) == ["d", "a", "b", "c"])
        #expect(PunktoOrder.spliced(["b", "a"], into: saved, keeping: isKept) == ["b", "c", "d", "a"])
        #expect(PunktoOrder.spliced([], into: saved, keeping: isKept) == ["a", "b", "c", "d"])
    }

    private func hiddenFirst(_ hidden: [String], _ table: [String: Int]) -> [String: Int]? {
        PunktoOrder.hiddenFirst(
            hidden,
            own: "me",
            in: table,
            owner: owner,
            isParked: { $0 < 0 },
            isParticipant: { _ in true }
        )
    }

    @Test
    func `hidden apps that came back among the visible ones move to the left, and nothing else moves`() {
        // Left to right: a (hidden), b, Punkto, c (hidden), d, then apple, a system item at the far right.
        let table = ["a:1": 60, "b:1": 50, "me:1": 40, "c:1": 30, "d:1": 20, "apple:1": 10]
        #expect(hiddenFirst(["a", "c"], table) == ["a:1": 70, "c:1": 60, "b:1": 50, "me:1": 40, "d:1": 20, "apple:1": 10])
    }

    @Test
    func `the saved hidden order decides the order inside the block`() {
        let table = ["a:1": 60, "b:1": 50, "c:1": 40]
        #expect(hiddenFirst(["c", "a"], table) == ["c:1": 70, "a:1": 60, "b:1": 50])
    }

    @Test
    func `hidden apps that already lead are put in the saved order when they are out of it`() {
        let table = ["a:1": 60, "c:1": 50, "b:1": 40, "me:1": 30]
        #expect(hiddenFirst(["c", "a"], table) == ["c:1": 60, "a:1": 50, "b:1": 40, "me:1": 30])
    }

    @Test
    func `only the rows of the apps that were hidden are put back`() {
        let current = ["a:1": 900, "wifi:1": 500, "b:1": 100]
        let remembered = ["a:1": 100, "wifi:1": 300, "b:1": 200]
        let result = PunktoOrder.restored(current: current, remembered: remembered, isRestored: { $0.hasPrefix("a:") })
        #expect(result == ["a:1": 100, "wifi:1": 500, "b:1": 100])
    }

    @Test
    func `nothing changes when the hidden apps already lead, or none are on the bar`() {
        let table = ["a:1": 60, "c:1": 50, "b:1": 40, "me:1": 30]
        #expect(hiddenFirst(["a", "c"], table) == nil)
        #expect(hiddenFirst([], table) == nil)
        #expect(hiddenFirst(["gone"], table) == nil)
    }
}
