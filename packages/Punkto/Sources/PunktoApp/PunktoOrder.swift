//
//  PunktoOrder.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// macOS puts a shown app's items back at remembered slots, so Punkto copies the order table before
/// hiding and writes it back after. Only with `UseOrderEngine` off; delete with PunktoOrderKeeper.
nonisolated enum PunktoOrder {
    /// Both tables' positions, taking `preferred`'s where both have a row.
    static func merged(_ preferred: [String: Int], over fallback: [String: Int]) -> [String: Int] {
        preferred.merging(fallback) { kept, _ in kept }
    }

    /// `table` without the rows of apps hidden now: their weight is where they're parked, not their
    /// place on the bar, so it must never replace a remembered one.
    static func unparked(_ table: [String: Int], isParked: (Int) -> Bool) -> [String: Int] {
        table.filter { !isParked($0.value) }
    }

    /// The table to write once hidden apps are back, or nil when nothing moves. Only `isRestored` rows
    /// move (the shown apps'): the rest of the bar was never parked, so macOS keeps it in place.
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

    /// These apps in this order, left to right (higher weight is further left), or nil when nothing moves.
    /// They trade the slots they hold, so the rest of the bar and parked rows stay; an app's items stay together.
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

    /// `list` with `ids` moved beside `target`, or to the end without one. A target that is itself
    /// moving stands for the place it had, so a row dropped on itself stays.
    static func moved(_ ids: [String], beside target: String?, after: Bool, in list: [String]) -> [String] {
        let moving = list.filter(ids.contains) + ids.filter { !list.contains($0) }
        var rest = list.filter { !ids.contains($0) }
        guard let target else { return rest + moving }
        if ids.contains(target), let place = list.firstIndex(of: target) {
            // Before the first row after it that stays, or after the last one before it.
            let neighbour = after
                ? list[..<place].last { !ids.contains($0) }
                : list[(place + 1)...].first { !ids.contains($0) }
            guard let neighbour, let index = rest.firstIndex(of: neighbour) else {
                return after ? moving + rest : rest + moving
            }
            rest.insert(contentsOf: moving, at: after ? index + 1 : index)
            return rest
        }
        guard let index = rest.firstIndex(of: target) else { return rest + moving }
        rest.insert(contentsOf: moving, at: after ? index + 1 : index)
        return rest
    }

    /// `list` with the entries of `saved` it lacks put back beside their old neighbours: before the
    /// next one `list` has, or after the last one placed. Only entries `keeping` picks come back. Thaw
    /// splices closed apps back into a saved section order by the same rule.
    static func spliced(_ list: [String], into saved: [String], keeping: (String) -> Bool) -> [String] {
        var result = list
        var lastPlaced: String?
        for (index, id) in saved.enumerated() {
            if result.contains(id) {
                lastPlaced = id
                continue
            }
            guard keeping(id) else { continue }
            if let next = saved[(index + 1)...].first(where: list.contains), let place = result.firstIndex(of: next) {
                result.insert(id, at: place)
            } else if let lastPlaced, let place = result.firstIndex(of: lastPlaced) {
                result.insert(id, at: place + 1)
            } else {
                result.append(id)
            }
            lastPlaced = id
        }
        return result
    }

    /// The gap between the weights the hidden block is given.
    private static let blockStep = 10

    /// The hidden apps as one block, in the order given, left of every other app and Punkto's own item
    /// (hidden | visible, as in Thaw), or nil when already so. Only their rows get new weights.
    static func hiddenFirst(
        _ hidden: [String],
        own: String,
        in table: [String: Int],
        owner: (String) -> String?,
        isParked: (Int) -> Bool,
        isParticipant: (String) -> Bool
    ) -> [String: Int]? {
        var hiddenKeys = [String: [String]]()
        // The block must lead Punkto and every participant: Apple's items, one entry each, but not Thaw's.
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
        guard let hiddenEdge, let otherTop else { return nil }
        let leftToRight = { (keys: [String]) in keys.sorted { (table[$0] ?? 0, $1) > (table[$1] ?? 0, $0) } }
        let rows = hidden.flatMap { leftToRight(hiddenKeys[$0] ?? []) }
        guard otherTop > hiddenEdge || leftToRight(rows) != rows else { return nil }
        var result = table
        for (index, key) in rows.enumerated() {
            result[key] = otherTop + (rows.count - index) * blockStep
        }
        return result
    }
}
