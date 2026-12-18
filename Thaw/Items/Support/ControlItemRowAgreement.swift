//
//  ControlItemRowAgreement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import MenuBarModel

/// Makes every row of a control item say the same weight.
///
/// MenuBarAgent keys a status item by its owner's bundle identifier or by its name, and a table that
/// has seen both spellings carries two rows for each of Thaw's control items. The agent sorts by one;
/// a write that reaches the other leaves the two apart, and whoever reads the second finds the
/// dividers out of order and the icon between the wrong neighbors. Which row the agent sorts by is
/// read off the bar: the row whose weight agrees with where the item sits among the items on screen.
/// When the bar cannot tell them apart, the row the store resolves is taken. Rows are never added,
/// only aligned, and a parked row is never copied.
nonisolated enum ControlItemRowAgreement {
    private static let diagLog = DiagLog(category: "ControlItemRowAgreement")

    /// A row of a control item: its key and weight.
    typealias Row = (key: String, weight: Int)

    /// The writes that bring every spelling of each control item to its chosen row's weight.
    ///
    /// - Parameters:
    ///   - positions: the position table.
    ///   - owners: the owner spellings Thaw's rows may carry (bundle identifier, bundle name, display name).
    ///   - chosenKeys: the key that holds the weight to keep, for each control item it was found for.
    static func writes(
        in positions: [String: Int],
        owners: [String],
        chosenKeys: [ControlItemIdentifier: String]
    ) -> [String: Int] {
        var writes: [String: Int] = [:]
        for identifier in ControlItemIdentifier.allCases {
            guard let chosen = chosenKeys[identifier], let weight = positions[chosen] else { continue }
            for owner in owners {
                let key = "status:\(owner)::\(identifier.rawValue)"
                guard key != chosen, let other = positions[key], other != weight else { continue }
                writes[key] = weight
            }
        }
        return writes
    }

    /// The row the bar says the agent sorts by: the one whose weight puts the item, at `itemX`, on the
    /// same side of each on-screen member as the member's weight does. A tie goes to `fallback` when
    /// it is among the tied rows, else to the first of them. One row needs no evidence.
    static func sortedRow(
        among rows: [Row],
        itemX: CGFloat,
        members: [(x: CGFloat, weight: Int)],
        ascending: Bool,
        fallback: String?
    ) -> String? {
        guard rows.count > 1 else { return rows.first?.key ?? fallback }
        func agreement(_ weight: Int) -> Int {
            members.count(where: { member in
                let leftOfItem = member.x < itemX
                let lighter = ascending ? member.weight < weight : member.weight > weight
                return leftOfItem == lighter
            })
        }
        let scored = rows.map { (key: $0.key, score: agreement($0.weight)) }
        guard let best = scored.map(\.score).max() else { return fallback }
        let tied = scored.filter { $0.score == best }.map(\.key)
        if tied.count == 1 { return tied[0] }
        return fallback.flatMap { tied.contains($0) ? $0 : nil } ?? tied.first
    }

    /// Reads the table, chooses each control item's row among `items` and writes the aligning rows.
    /// `members` are the on-screen items' (x, weight) pairs the choice is read against. Returns the
    /// aligned control items' identifiers.
    @MainActor
    static func align(
        among items: [MenuBarItem],
        members: [(x: CGFloat, weight: Int)],
        ascending: Bool,
        owners: [String],
        store: PermittedPositionStore,
        permit: borrowing StoreWritePermit
    ) -> [String] {
        let positions = store.readPositions()
        guard !positions.isEmpty else { return [] }
        let existingKeys = Array(positions.keys)
        let controls: [(ControlItemIdentifier, MenuBarItem)] = items.compactMap { item in
            guard item.tag.isThawOwnedNamespace, let identifier = ControlItemIdentifier(rawValue: item.tag.title) else { return nil }
            return (identifier, item)
        }
        var chosen: [ControlItemIdentifier: String] = [:]
        for (identifier, item) in controls {
            let rows: [Row] = owners.map { "status:\($0)::\(identifier.rawValue)" }
                .compactMap { key in positions[key].map { (key: key, weight: $0) } }
                .filter { !store.isParkedWeight($0.weight) }
            let resolved = store.resolveKey(for: item, existingKeys: existingKeys, positions: positions, liveItems: items)
                .flatMap { key in positions[key].map { !store.isParkedWeight($0) } == true ? key : nil }
            let evidence = item.isOnScreen ? members : []
            if let key = sortedRow(among: rows, itemX: item.bounds.midX, members: evidence, ascending: ascending, fallback: resolved) {
                chosen[identifier] = key
            }
        }
        let aligning = writes(in: positions, owners: owners, chosenKeys: chosen)
        guard !aligning.isEmpty else { return [] }
        store.writePositions(positions.merging(aligning) { $1 }, permit: permit)
        diagLog.info("control item rows aligned to the sorted spelling: \(aligning)")
        return controls
            .filter { identifier, _ in aligning.keys.contains { $0.hasSuffix("::\(identifier.rawValue)") } }
            .map(\.1.uniqueIdentifier)
    }
}
