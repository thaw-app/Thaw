//
//  ThawBarLayout.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Layout modes for the Thaw Bar.
public enum ThawBarLayout: Int, CaseIterable, Codable, Identifiable, Sendable {
    /// Items are arranged in a single horizontal row.
    case horizontal = 0

    /// Items are stacked vertically in a single column.
    case vertical = 1

    /// Items are arranged in a grid with a configurable number of columns.
    case grid = 2

    /// One row, with each group and each app's items in a piece of their own.
    case split = 3

    /// One item per row, with its name and its reading.
    case list = 4

    public var id: Int {
        rawValue
    }

    var isRow: Bool {
        self == .horizontal || self == .split
    }

    /// Accepts exact case names or raw integer values.
    public static func fromString(_ value: String) -> ThawBarLayout? {
        switch value {
        case "horizontal", "0":
            return .horizontal
        case "vertical", "1":
            return .vertical
        case "grid", "2":
            return .grid
        case "split", "3":
            return .split
        case "list", "4":
            return .list
        default:
            return nil
        }
    }
}
