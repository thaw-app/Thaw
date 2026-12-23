//
//  ThawBarLocation+Localized.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

extension ThawBarLocation {
    nonisolated var localized: LocalizedStringResource {
        switch self {
        case .dynamic: "Pointer or \(Constants.displayName) icon"
        case .mousePointer: "Under the pointer"
        case .thawIcon: "Under the \(Constants.displayName) icon"
        case .leftAligned: "Left edge"
        case .rightAligned: "Right edge"
        case .menuBar: "In the menu bar, on the left"
        }
    }

    /// Simple Mode leaves the menu bar out, unless it is already chosen.
    nonisolated static func choices(isSimpleMode: Bool, current: ThawBarLocation) -> [ThawBarLocation] {
        allCases.filter { $0 != .menuBar || !isSimpleMode || current == .menuBar }
    }
}
