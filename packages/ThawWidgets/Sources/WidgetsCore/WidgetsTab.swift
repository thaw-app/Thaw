//
//  WidgetsTab.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

/// The page's two halves: the widgets that are menu bar items of their own, and the icon that combines readings.
nonisolated enum WidgetsTab: CaseIterable, ThawTab {
    case widgets
    case icon

    var title: LocalizedStringResource {
        switch self {
        case .widgets: "Widgets"
        case .icon: "Unified Icon"
        }
    }

    var systemImage: String {
        switch self {
        case .widgets: "square.grid.2x2"
        case .icon: "circle.hexagongrid"
        }
    }
}
