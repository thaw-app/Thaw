//
//  ThawBarLocation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Locations where the Thaw Bar can appear.
/// Raw values and case names are stored and used by thaw:// links, so only the labels may change.
public nonisolated enum ThawBarLocation: Int, CaseIterable, Codable, Identifiable, Sendable {
    /// Under the pointer when it is on an empty part of the menu bar as the bar opens,
    /// otherwise under the Thaw icon.
    case dynamic = 0

    /// The Thaw Bar will appear centered below the mouse pointer.
    case mousePointer = 1

    /// The Thaw Bar will appear centered below the Thaw icon.
    case thawIcon = 2

    /// The Thaw Bar will appear aligned to the left edge of the display.
    case leftAligned = 3

    /// The Thaw Bar will appear aligned to the right edge of the display.
    case rightAligned = 4

    /// Inside the menu bar, over the front app's menus. Without room there, aligned to the left edge below it.
    case menuBar = 5

    public var id: Int {
        rawValue
    }

    /// Accepts exact case names or raw integer values.
    public static func fromString(_ value: String) -> ThawBarLocation? {
        switch value {
        case "dynamic", "0":
            return .dynamic
        case "mousePointer", "1":
            return .mousePointer
        // "iceIcon" is the Ice-era spelling, kept for script compatibility.
        case "thawIcon", "iceIcon", "2":
            return .thawIcon
        case "leftAligned", "3":
            return .leftAligned
        case "rightAligned", "4":
            return .rightAligned
        case "menuBar", "5":
            return .menuBar
        default:
            return nil
        }
    }
}
