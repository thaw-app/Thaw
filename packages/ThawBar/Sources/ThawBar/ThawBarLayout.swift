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

    public var id: Int {
        rawValue
    }

    /// Supports exact case names: "horizontal", "vertical", "grid"
    /// Or raw integer values: "0", "1", "2"
    public static func fromString(_ value: String) -> ThawBarLayout? {
        switch value {
        case "horizontal", "0":
            return .horizontal
        case "vertical", "1":
            return .vertical
        case "grid", "2":
            return .grid
        default:
            return nil
        }
    }
}
