//
//  NativeRevealSeats.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Where a Native-hidden app's item goes when it is shown: next to Thaw's icon, on its section's side.
///
/// When a reveal switches an app back on, MenuBarAgent seats its items by the position table as it
/// stands at that moment, and ignores writes made afterwards. While the app was hidden, nothing kept
/// its row inside its section's band: a ⌘-drag, a reset of the menu bar or a renumbering can leave
/// it on the far side of Thaw's icon, so the shown icon turns up among the visible items or by the
/// clock, and one place in the Thaw Bar is another on the menu bar. So before a reveal, a row that
/// is outside its band is written back into it, into the gap right beside the divider: the hidden
/// section's items sit left of Thaw's icon, the always-hidden ones beyond the Always Hidden divider.
/// A row already inside its band is left alone, which is what keeps the user's order.
nonisolated enum NativeRevealSeats {
    /// How far from the divider a seat is put when the band has no other item to measure against.
    static let step = 22

    /// The weight to write for an item of `section` whose row is `weight`, or nil when the row already
    /// sits inside its band or the band has no free weight left. `ascending` says whether weights
    /// grow toward the right of the bar.
    /// `divider` is the Hidden divider's weight and `farDivider` the Always Hidden divider's, when
    /// that section exists; `bandWeights` are the rows of the items already in the section's band.
    static func bandSeat(
        weight: Int?,
        section: MenuBarSectionName,
        divider: Int,
        farDivider: Int?,
        bandWeights: [Int],
        ascending: Bool,
        isParked: (Int) -> Bool
    ) -> Int? {
        // The hidden side of a divider: lower weights when weights ascend to the right.
        let hiddenSide: (Int, Int) -> Bool = ascending ? { $0 < $1 } : { $0 > $1 }
        // An Always Hidden divider stranded on the visible side of the Hidden divider bounds nothing;
        // StrandedAlwaysHiddenDivider puts it back, and until then the Hidden divider alone is used.
        let beyond = farDivider.flatMap { hiddenSide($0, divider) ? $0 : nil }
        let near: Int
        let far: Int?
        switch section {
        case .hidden:
            near = divider
            far = beyond
        case .alwaysHidden:
            near = beyond ?? divider
            far = nil
        case .visible:
            return nil
        }
        func inBand(_ weight: Int) -> Bool {
            hiddenSide(weight, near) && (far.map { hiddenSide($0, weight) } ?? true)
        }
        if let weight, !isParked(weight), inBand(weight) {
            return nil
        }
        // The gap beside the divider: halfway to the nearest item in the band, else one step out,
        // kept short of the far divider.
        let taken = Set(bandWeights.filter(inBand))
        let outward = ascending ? -1 : 1
        let nearest = taken.min { abs($0 - near) < abs($1 - near) }
        var seat = if let nearest, abs(nearest - near) > 1 { (near + nearest) / 2 } else { near + outward * step }
        if !inBand(seat), let far {
            seat = (near + far) / 2
        }
        if inBand(seat), !taken.contains(seat) {
            return seat
        }
        // No gap there: the first free weight going out from the divider. A seat on a sibling's
        // weight lets the two swap places, and one on a divider's is outside the band, so a band
        // with no free weight is left as it is.
        seat = near + outward
        while inBand(seat) {
            if !taken.contains(seat) {
                return seat
            }
            seat += outward
        }
        return nil
    }

    /// Rows that must stay put and weights already held by other items.
    struct ReturnConstraints: Sendable {
        var fixed: Set<String> = []
        var occupied: Set<Int> = []
    }

    /// Nil when the rows already sit right or no seat is free. Only `returning` rows move, or one pushed along to make a gap.
    /// siblingSeats can't reunite an app split around Thaw's icon, since it only trades the app's own weights.
    static func returnSeats(
        order: [String],
        returning: Set<String>,
        weights: [String: Int],
        divider: Int,
        ascending: Bool,
        constraints: ReturnConstraints = .init(),
        isParked: (Int) -> Bool = { _ in false }
    ) -> [String: Int]? {
        // Depth grows toward the left of the bar whichever way the weights run.
        let depth: (Int) -> Int = { ascending ? -$0 : $0 }
        let rows = order.compactMap { key in
            weights[key].flatMap { isParked($0) && !returning.contains(key) ? nil : (key: key, depth: depth($0), parked: isParked($0)) }
        }
        // Rows out of order count too: they are not moved, so a seat on one would be a tie.
        let taken = Set(constraints.occupied.map(depth)).union(rows.filter { !returning.contains($0.key) }.map(\.depth))
        var written: [String: Int] = [:]
        // Without the seats written here, to tell a row this pushes aside from one already out of order.
        var previous = depth(divider)
        var previousUntouched = previous
        for (index, row) in rows.enumerated() {
            if returning.contains(row.key) {
                let next = rows[(index + 1)...].first { !returning.contains($0.key) && $0.depth < previous }
                if !row.parked, row.depth < previous, next.map({ row.depth > $0.depth }) ?? true {
                    previous = row.depth
                    continue
                }
            } else {
                guard row.depth < previousUntouched else { continue }
                previousUntouched = row.depth
                if row.depth < previous {
                    previous = row.depth
                    continue
                }
                guard !constraints.fixed.contains(row.key) else { return nil }
            }
            var seat = previous - 1
            while taken.contains(seat) {
                seat -= 1
            }
            written[row.key] = seat
            previous = seat
        }
        let seats = written.mapValues { ascending ? -$0 : $0 }
        guard !seats.isEmpty, seats.values.allSatisfy({ $0 > 0 }) else { return nil }
        return seats
    }

    /// Empty when the rows stand in the hidden band in that order, nil when the band has no room for them.
    static func leftSeats(
        order: [String],
        weights: [String: Int],
        divider: Int,
        farDivider: Int?,
        ascending: Bool,
        isParked: (Int) -> Bool = { _ in false }
    ) -> [String: Int]? {
        // Depth grows toward the left of the bar whichever way the weights run.
        let depth: (Int) -> Int = { ascending ? -$0 : $0 }
        let near = depth(divider)
        // A stranded Always Hidden divider bounds nothing; see bandSeat.
        let far = farDivider.map(depth).flatMap { $0 > near ? $0 : nil }
        let inBand: (Int) -> Bool = { $0 > near && (far ?? .max) > $0 }
        // A second copy of an item, read while its app was being shown, resolves to the same row.
        var seen = Set<String>()
        let order = order.filter { weights[$0] != nil && seen.insert($0).inserted }
        let held = order.compactMap { key in weights[key].flatMap { isParked($0) ? nil : depth($0) } }
        if held.count == order.count, held.allSatisfy(inBand), zip(held, held.dropFirst()).allSatisfy({ $0 > $1 }) {
            return [:]
        }
        let members = Set(order)
        let taken = Set(weights.filter { !members.contains($0.key) }.values.map(depth))
        var seats = [String: Int]()
        var seat = near
        for key in order.reversed() {
            repeat { seat += 1 } while taken.contains(seat)
            guard inBand(seat) else { return nil }
            seats[key] = ascending ? -seat : seat
        }
        return seats.values.allSatisfy { $0 > 0 } ? seats : nil
    }

    /// Reuses the weights the rows hold, so the app keeps its place. Nil when they already follow `order`.
    /// A row beyond `maxSpread` is a stray and is seated with the rest; none lands on an `occupied` weight, since macOS draws a tie in either order.
    /// Two items can resolve to one row, which is seated where `order` names it first.
    static func siblingSeats(
        order: [String],
        weights: [String: Int],
        ascending: Bool,
        occupied: Set<Int> = [],
        maxSpread: Int = 400
    ) -> [String: Int]? {
        var seen = Set<String>()
        let keys = order.filter { weights[$0] != nil && seen.insert($0).inserted }
        guard keys.count > 1 else { return nil }
        let held = keys.compactMap { weights[$0] }.sorted()
        let median = held[held.count / 2]
        var values = held.map { abs($0 - median) > maxSpread ? median : $0 }.sorted()
        for index in values.indices {
            while occupied.contains(values[index]) || (index > 0 && values[index] <= values[index - 1]) {
                values[index] += 1
            }
        }
        if !ascending {
            values.reverse()
        }
        let seats = Dictionary(uniqueKeysWithValues: zip(keys, values))
        return seats.allSatisfy { weights[$0.key] == $0.value } ? nil : seats
    }
}
