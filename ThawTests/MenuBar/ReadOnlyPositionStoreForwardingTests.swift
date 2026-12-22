//
//  ReadOnlyPositionStoreForwardingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("The read-only store reads through and refuses every ordering write")
struct ReadOnlyPositionStoreForwardingTests {
    private func item(_ name: String) -> MenuBarItem {
        ItemsFixture.item(name, y: 3)
    }

    @Test("Reads, the raw write and the absence ledger reach the live store with its answers")
    func readsGoThrough() {
        let spy = PositionStoreSpy()
        let store = ReadOnlyPositionStore(wrapping: spy)

        #expect(store.currentPositions() == ["current": 1])
        #expect(store.readPositions() == ["read": 2])
        #expect(store.positionsDomainIsAccessible())
        #expect(store.resolveKey(for: item("A"), existingKeys: [], positions: [:], liveItems: []) == "status:A")
        #expect(store.parseStatusKey("k")?.identifier == "k")
        #expect(store.isParkedWeight(5000))
        #expect(!store.isParkedWeight(10))
        #expect(store.isProvenAbsent("gone"))
        #expect(store.recordAbsenceEvidence(seen: ["s"], blank: []) == ["s"])
        store.resetAbsenceEvidence()
        store.writePositions(["a": 1, "b": 2])

        #expect(spy.calls == [
            "currentPositions", "readPositions", "positionsDomainIsAccessible", "resolveKey", "parseStatusKey k",
            "isParkedWeight", "isParkedWeight", "isProvenAbsent", "recordAbsenceEvidence", "resetAbsenceEvidence",
            "writePositions 2",
        ])
    }

    @Test("Moves and ordering writes report nothing done and never reach the live store")
    func orderingIsRefused() {
        let spy = PositionStoreSpy()
        let store = ReadOnlyPositionStore(wrapping: spy)
        let a = item("A"), b = item("B")

        #expect(!store.move(item: a, to: .leftOfItem(b), liveItems: [a, b], experimentalSystemItemHiding: false))
        #expect(store.applyOrder(desiredOrder: ["a", "b"], liveItems: [a, b], experimentalSystemItemHiding: false).isEmpty)
        #expect(store.respaceOrder(desiredOrder: ["a", "b"], liveItems: [a, b], experimentalSystemItemHiding: true).isEmpty)
        #expect(store.breakTiedSiblingWeights(liveItems: [a, b]).isEmpty)
        #expect(spy.calls.isEmpty, "a refused write reached the live store: \(spy.calls)")
    }

    @Test("Seating controls with fewer than two items or an empty table writes nothing")
    func seatingNeedsAnOrderAndATable() {
        let spy = PositionStoreSpy()
        let store = ReadOnlyPositionStore(wrapping: spy)

        #expect(store.applyControlItemOrder(desiredOrder: [item("A")], opaqueVisibleKeys: [], liveItems: []).isEmpty)
        #expect(spy.calls.isEmpty)
    }
}

@MainActor
@Suite("A stored weights table is read once from the store")
struct StoredWeightsTableTests {
    @Test("An accessible store is read for its current positions")
    func accessibleStoreIsRead() {
        let spy = PositionStoreSpy()
        let table = StoredWeights.Table.read(from: PermittedPositionStore(wrapping: spy))
        #expect(StoredWeights(among: [], table: table).isAvailable)
        #expect(spy.calls == ["positionsDomainIsAccessible", "currentPositions"])
    }

    @Test("An inaccessible store is not read and the table is unavailable")
    func inaccessibleStoreIsNotRead() {
        let spy = PositionStoreSpy()
        spy.isAccessible = false
        let table = StoredWeights.Table.read(from: PermittedPositionStore(wrapping: spy))
        #expect(!StoredWeights(among: [], table: table).isAvailable)
        #expect(spy.calls == ["positionsDomainIsAccessible"])
    }
}
