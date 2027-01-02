//
//  TablePositionStore.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
@testable import Thaw

/// A dictionary standing in for the live positions table. It keeps what is written and logs every write.
@MainActor
final class TablePositionStore: MenuBarPositionStoring {
    private(set) var positions: [String: Int]
    private(set) var writes: [[String: Int]] = []
    private var queuedReads: [[String: Int]]?
    private let acceptsOrders: Bool
    private let onControlItemOrder: () -> Void
    private let resolve: (_ item: MenuBarItem, _ existingKeys: [String]) -> String?

    var writeCount: Int {
        writes.count
    }

    /// - Parameters:
    ///   - queuedReads: What each readPositions() answers in turn, then an empty table; without them it answers the positions.
    ///   - acceptsOrders: Whether a move succeeds and an order call answers with the order it was given.
    ///   - onControlItemOrder: Runs when the control order is applied through this store.
    ///   - resolveKey: The table key of an item; none by default.
    init(
        positions: [String: Int] = [:],
        queuedReads: [[String: Int]]? = nil,
        acceptsOrders: Bool = false,
        onControlItemOrder: @escaping () -> Void = {},
        resolveKey: @escaping (_ item: MenuBarItem, _ existingKeys: [String]) -> String? = { _, _ in nil }
    ) {
        self.positions = positions
        self.queuedReads = queuedReads
        self.acceptsOrders = acceptsOrders
        self.onControlItemOrder = onControlItemOrder
        self.resolve = resolveKey
    }

    func currentPositions() -> [String: Int] {
        positions
    }

    func readPositions() -> [String: Int] {
        guard let next = queuedReads?.first else { return queuedReads == nil ? positions : [:] }
        queuedReads?.removeFirst()
        return next
    }

    func writePositions(_ positions: [String: Int]) {
        self.positions = positions
        writes.append(positions)
    }

    func resolveKey(
        for item: MenuBarItem, existingKeys: [String], positions _: [String: Int], liveItems _: [MenuBarItem]
    ) -> String? {
        resolve(item, existingKeys)
    }

    func parseStatusKey(_: String) -> PositionStatusKey? {
        nil
    }

    func isParkedWeight(_: Int) -> Bool {
        false
    }

    func isProvenAbsent(_: String) -> Bool {
        false
    }

    @discardableResult
    func move(
        item _: MenuBarItem, to _: MoveDestination, liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool
    ) -> Bool {
        acceptsOrders
    }

    func applyOrder(desiredOrder: [String], liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool) -> [String] {
        acceptsOrders ? desiredOrder : []
    }

    func respaceOrder(desiredOrder: [String], liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool) -> [String] {
        acceptsOrders ? desiredOrder : []
    }

    func breakTiedSiblingWeights(liveItems _: [MenuBarItem]) -> [String] {
        []
    }

    func applyControlItemOrder(desiredOrder _: [MenuBarItem], opaqueVisibleKeys _: [String], liveItems _: [MenuBarItem]) -> [String] {
        onControlItemOrder()
        return []
    }

    @discardableResult
    func recordAbsenceEvidence(seen _: Set<String>, blank _: Set<String>) -> Set<String> {
        []
    }

    func resetAbsenceEvidence() {}
}
