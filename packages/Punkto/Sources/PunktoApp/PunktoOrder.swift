//
//  PunktoOrder.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Keeps the menu bar's order across hiding. macOS puts a shown app's items back at slots it
/// remembers, not where they were, so Punkto copies the order table before it hides and writes
/// the copy back once the apps are shown again. Used only with the `UseOrderEngine` flag off;
/// delete it with PunktoOrderKeeper once the engine is the only path.
nonisolated enum PunktoOrder {
    /// Both tables' positions, taking `preferred`'s where both have a row.
    static func merged(_ preferred: [String: Int], over fallback: [String: Int]) -> [String: Int] {
        preferred.merging(fallback) { kept, _ in kept }
    }

    /// The table to write once hidden apps are back: `current` with every row `remembered` also
    /// has moved back. Nil when nothing needs to move.
    /// Only the rows `isRestored` accepts move: the shown apps', since the rest of the bar was never
    /// parked and macOS keeps those in place.
    static func restored(
        current: [String: Int],
        remembered: [String: Int],
        isRestored: (String) -> Bool = { _ in true }
    ) -> [String: Int]? {
        var table = current
        for (key, position) in remembered where table[key] != nil && isRestored(key) {
            table[key] = position
        }
        return table == current ? nil : table
    }

    /// The table with these apps in this order, left to right. The apps trade the slots they
    /// already occupy, so everything else on the bar, and every parked row, stays where it is. An
    /// app's own items stay in their order and end up side by side. Higher weights sit further
    /// left. Nil when nothing moves.
    /// - Parameter owner: The app a key belongs to, or nil for a key that isn't an app's item.
    static func arranged(
        _ sequence: [String],
        in table: [String: Int],
        owner: (String) -> String?,
        isParked: (Int) -> Bool
    ) -> [String: Int]? {
        var keysByApp = [String: [String]]()
        for (key, weight) in table where !isParked(weight) {
            guard let app = owner(key), sequence.contains(app) else { continue }
            keysByApp[app, default: []].append(key)
        }
        func leftToRight(_ keys: [String]) -> [String] {
            keys.sorted { (table[$0] ?? 0, $1) > (table[$1] ?? 0, $0) }
        }
        let slots = keysByApp.values.flatMap(\.self).compactMap { table[$0] }.sorted(by: >)
        var result = table
        var next = slots.makeIterator()
        for app in sequence {
            for key in leftToRight(keysByApp[app] ?? []) {
                result[key] = next.next()
            }
        }
        return result == table ? nil : result
    }

    /// `list` with `ids` taken out and put back beside `target`, or at the end without one. The
    /// moved apps keep the order they had in the list, and any of them that weren't in it come last.
    static func moved(_ ids: [String], beside target: String?, after: Bool, in list: [String]) -> [String] {
        let moving = list.filter(ids.contains) + ids.filter { !list.contains($0) }
        var rest = list.filter { !ids.contains($0) }
        guard let target, let index = rest.firstIndex(of: target) else { return rest + moving }
        rest.insert(contentsOf: moving, at: after ? index + 1 : index)
        return rest
    }

    /// The gap between the weights the hidden block is given.
    private static let blockStep = 10

    /// The table with the hidden apps as one block to the left of every other app and of Punkto's
    /// own item, or nil when they already are: hidden | visible, as in Thaw. Only the hidden apps'
    /// rows get new weights, above every other row, so nothing visible moves, Wi-Fi and Bluetooth
    /// included. A stopgap until the order engine copied from Thaw replaces it.
    /// - Parameters:
    ///   - hidden: The hidden apps, left to right as the panel lists them.
    ///   - isParticipant: Whether an app's items count as visible ones the block must lead. Apple's
    ///     own items do, one entry each. Thaw's don't.
    static func hiddenFirst(
        _ hidden: [String],
        own: String,
        in table: [String: Int],
        owner: (String) -> String?,
        isParked: (Int) -> Bool,
        isParticipant: (String) -> Bool
    ) -> [String: Int]? {
        var hiddenKeys = [String: [String]]()
        var otherTop: Int?
        var hiddenEdge: Int?
        for (key, weight) in table where !isParked(weight) {
            guard let app = owner(key) else { continue }
            if hidden.contains(app) {
                hiddenKeys[app, default: []].append(key)
                hiddenEdge = min(hiddenEdge ?? weight, weight)
            } else if app == own || isParticipant(app) {
                otherTop = max(otherTop ?? weight, weight)
            }
        }
        guard let hiddenEdge, let otherTop, otherTop > hiddenEdge else { return nil }
        let rows = hidden.flatMap { app in
            (hiddenKeys[app] ?? []).sorted { (table[$0] ?? 0, $1) > (table[$1] ?? 0, $0) }
        }
        var result = table
        for (index, key) in rows.enumerated() {
            result[key] = otherTop + (rows.count - index) * blockStep
        }
        return result
    }
}
