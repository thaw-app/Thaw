//
//  PermittedPositionStoreTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("The permitted store passes every call to the store underneath")
struct PermittedPositionStoreTests {
    private func item(_ name: String) -> MenuBarItem {
        ItemsFixture.item(name, y: 3)
    }

    private func permit() -> StoreWritePermit { .unsequenced("permitted store test") }

    @Test("Reads go straight through, with no permit")
    func reads() {
        let spy = PositionStoreSpy()
        let store = PermittedPositionStore(wrapping: spy)

        #expect(store.currentPositions() == ["current": 1])
        #expect(store.readPositions() == ["read": 2])
        #expect(store.positionsDomainIsAccessible())
        #expect(store.resolveKey(for: item("A"), existingKeys: [], positions: [:], liveItems: []) == "status:A")
        #expect(store.parseStatusKey("status:A")?.identifier == "status:A")
        #expect(store.isParkedWeight(5000))
        #expect(!store.isParkedWeight(10))
        #expect(store.isProvenAbsent("gone"))
        #expect(!store.refusesOrdering)
        #expect(spy.calls == [
            "currentPositions", "readPositions", "positionsDomainIsAccessible", "resolveKey",
            "parseStatusKey status:A", "isParkedWeight", "isParkedWeight", "isProvenAbsent",
        ])
    }

    @Test("Each move reaches the matching move underneath and returns its answer")
    func moves() {
        let spy = PositionStoreSpy()
        let store = PermittedPositionStore(wrapping: spy)
        let a = item("A"), b = item("B")

        // A permit cannot be copied into the expectation macro, so each answer is taken first.
        let plain = store.move(item: a, to: .leftOfItem(b), liveItems: [a, b], experimentalSystemItemHiding: false, permit: permit())
        let rewriting = store.move(
            item: a, to: .rightOfItem(b), liveItems: [a, b], experimentalSystemItemHiding: true,
            mayRewriteAroundUnplaceableItems: true, permit: permit()
        )
        #expect(plain)
        #expect(!rewriting)
        #expect(spy.calls == ["move", "move rewrite=true"])
    }

    @Test("Reordering named items reaches the store underneath, and Manual's read-only store refuses it")
    func namedRows() {
        let spy = PositionStoreSpy()
        let store = PermittedPositionStore(wrapping: spy)
        let changed = store.reorderNamedRows(desiredOrder: ["b", "a"], liveItems: [], permit: permit())
        #expect(changed == ["b", "a"])

        let readOnly = PermittedPositionStore(wrapping: ReadOnlyPositionStore(wrapping: spy))
        let refused = readOnly.reorderNamedRows(desiredOrder: ["a", "b"], liveItems: [], permit: permit())
        #expect(refused.isEmpty)
        #expect(spy.calls == ["reorderNamedRows"])
    }

    @Test("Each ordering write reaches the matching write underneath and returns what it changed")
    func orderingWrites() {
        let spy = PositionStoreSpy()
        let store = PermittedPositionStore(wrapping: spy)
        let order = ["a", "b"]

        let applied = store.applyOrder(desiredOrder: order, liveItems: [], experimentalSystemItemHiding: false, permit: permit())
        let appliedRewriting = store.applyOrder(
            desiredOrder: order, liveItems: [], experimentalSystemItemHiding: false,
            mayRewriteAroundUnplaceableItems: false, permit: permit()
        )
        let respaced = store.respaceOrder(desiredOrder: order, liveItems: [], experimentalSystemItemHiding: false, permit: permit())
        let respacedRewriting = store.respaceOrder(
            desiredOrder: order, liveItems: [], experimentalSystemItemHiding: false,
            mayRewriteAroundUnplaceableItems: true, permit: permit()
        )
        let untied = store.breakTiedSiblingWeights(liveItems: [], permit: permit())
        let controls = store.applyControlItemOrder(desiredOrder: [], opaqueVisibleKeys: ["k"], liveItems: [], permit: permit())
        #expect(applied == order)
        #expect(appliedRewriting == ["b", "a"])
        #expect(respaced == order)
        #expect(respacedRewriting == ["b", "a"])
        #expect(untied == ["tied"])
        #expect(controls == ["k"])
        store.writePositions(["a": 1, "b": 2], permit: permit())

        #expect(spy.calls == [
            "applyOrder", "applyOrder rewrite=false", "respaceOrder", "respaceOrder rewrite=true",
            "breakTiedSiblingWeights", "applyControlItemOrder", "writePositions 2",
        ])
    }

    @Test("Every write is counted under the door it came through")
    func writesAreCounted() {
        let store = PermittedPositionStore(wrapping: PositionStoreSpy())
        let key = "unsequenced(permitted store test)"
        let before = StoreWriteAudit.unsequenced[key, default: 0]

        store.writePositions([:], permit: permit())
        _ = store.breakTiedSiblingWeights(liveItems: [], permit: permit())
        _ = store.applyOrder(desiredOrder: [], liveItems: [], experimentalSystemItemHiding: false, permit: permit())

        #expect(StoreWriteAudit.unsequenced[key] == before + 3)
    }

    @Test("A move the store refuses is not counted as a write")
    func refusedMoveIsNotCounted() {
        let store = PermittedPositionStore(wrapping: PositionStoreSpy())
        let permit = StoreWritePermit.unsequenced("permitted store move test")
        let key = "unsequenced(permitted store move test)"
        let before = StoreWriteAudit.unsequenced[key, default: 0]
        let a = item("A"), b = item("B")

        // The spy reports a write from the plain move and none from the rewriting one.
        store.move(item: a, to: .leftOfItem(b), liveItems: [a, b], experimentalSystemItemHiding: false, permit: permit)
        store.move(
            item: a, to: .leftOfItem(b), liveItems: [a, b], experimentalSystemItemHiding: false,
            mayRewriteAroundUnplaceableItems: true, permit: permit
        )

        #expect(StoreWriteAudit.unsequenced[key] == before + 1)
    }
}
