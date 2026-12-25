//
//  PositionStoreSpy.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import PlatformRuntimeKit
@testable import Thaw

/// Records each call by name and answers with values a test can tell apart.
@MainActor
final class PositionStoreSpy: MenuBarPositionStoring, NamedRowReordering {
    var calls: [String] = []
    var isAccessible = true

    func currentPositions() -> [String: Int] {
        calls.append("currentPositions"); return ["current": 1]
    }

    func readPositions() -> [String: Int] {
        calls.append("readPositions"); return ["read": 2]
    }

    func positionsDomainIsAccessible() -> Bool {
        calls.append("positionsDomainIsAccessible"); return isAccessible
    }

    func writePositions(_ positions: [String: Int]) {
        calls.append("writePositions \(positions.count)")
    }

    func resolveKey(
        for item: MenuBarItem, existingKeys _: [String], positions _: [String: Int], liveItems _: [MenuBarItem]
    ) -> String? {
        calls.append("resolveKey")
        return "status:\(item.title ?? "")"
    }

    func parseStatusKey(_ key: String) -> PositionStatusKey? {
        calls.append("parseStatusKey \(key)")
        return PositionStatusKey(owner: "com.example", identifier: key)
    }

    func isParkedWeight(_ weight: Int) -> Bool {
        calls.append("isParkedWeight"); return weight > 1000
    }

    func reorderNamedRows(desiredOrder: [String], liveItems _: [MenuBarItem]) -> [String] {
        calls.append("reorderNamedRows"); return desiredOrder
    }

    func isProvenAbsent(_ key: String) -> Bool {
        calls.append("isProvenAbsent"); return key == "gone"
    }

    func move(
        item _: MenuBarItem, to _: MoveDestination, liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool
    ) -> Bool {
        calls.append("move"); return true
    }

    func move(
        item _: MenuBarItem, to _: MoveDestination, liveItems _: [MenuBarItem],
        experimentalSystemItemHiding _: Bool, mayRewriteAroundUnplaceableItems: Bool
    ) -> Bool {
        calls.append("move rewrite=\(mayRewriteAroundUnplaceableItems)"); return false
    }

    func applyOrder(desiredOrder: [String], liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool) -> [String] {
        calls.append("applyOrder"); return desiredOrder
    }

    func applyOrder(
        desiredOrder: [String], liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool,
        mayRewriteAroundUnplaceableItems: Bool
    ) -> [String] {
        calls.append("applyOrder rewrite=\(mayRewriteAroundUnplaceableItems)"); return desiredOrder.reversed()
    }

    func respaceOrder(desiredOrder: [String], liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool) -> [String] {
        calls.append("respaceOrder"); return desiredOrder
    }

    func respaceOrder(
        desiredOrder: [String], liveItems _: [MenuBarItem], experimentalSystemItemHiding _: Bool,
        mayRewriteAroundUnplaceableItems: Bool
    ) -> [String] {
        calls.append("respaceOrder rewrite=\(mayRewriteAroundUnplaceableItems)"); return desiredOrder.reversed()
    }

    func breakTiedSiblingWeights(liveItems _: [MenuBarItem]) -> [String] {
        calls.append("breakTiedSiblingWeights"); return ["tied"]
    }

    func applyControlItemOrder(desiredOrder _: [MenuBarItem], opaqueVisibleKeys: [String], liveItems _: [MenuBarItem]) -> [String] {
        calls.append("applyControlItemOrder"); return opaqueVisibleKeys
    }

    func recordAbsenceEvidence(seen: Set<String>, blank _: Set<String>) -> Set<String> {
        calls.append("recordAbsenceEvidence")
        return seen
    }

    func resetAbsenceEvidence() {
        calls.append("resetAbsenceEvidence")
    }
}
