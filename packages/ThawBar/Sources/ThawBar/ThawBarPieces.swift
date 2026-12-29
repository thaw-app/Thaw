//
//  ThawBarPieces.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// How the split arrangement divides the bar.
public nonisolated enum ThawBarPieces {
    /// Space between two pieces.
    public static let gap: CGFloat = 6

    /// The items of each piece, in the bar's order. Neighbors of one group share a piece, and so do the
    /// neighbors in no group, so a bar of single icons stays whole. An item away from the rest of its group
    /// counts as single. groups holds the places of each group's items.
    public static func ranges(count: Int, groups: [[Int]]) -> [Range<Int>] {
        var groupOfItem = [Int?](repeating: nil, count: count)
        for (group, places) in groups.enumerated() {
            for place in places where groupOfItem.indices.contains(place) {
                groupOfItem[place] = group
            }
        }
        let isBesideItsGroup = groupOfItem.indices.map { index in
            [index - 1, index + 1].contains { groupOfItem.indices.contains($0) && groupOfItem[$0] == groupOfItem[index] }
        }
        let pieceKeys = zip(groupOfItem, isBesideItsGroup).map { $1 ? $0 : nil }

        var ranges = [Range<Int>]()
        for index in pieceKeys.indices {
            if let last = ranges.last, pieceKeys[last.lowerBound] == pieceKeys[index] {
                ranges[ranges.count - 1] = last.lowerBound ..< index + 1
            } else {
                ranges.append(index ..< index + 1)
            }
        }
        return ranges
    }
}
