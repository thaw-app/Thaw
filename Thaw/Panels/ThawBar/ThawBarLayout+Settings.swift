//
//  ThawBarLayout+Settings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// The arrangement's name and symbol in Settings.
extension ThawBarLayout {
    var localized: LocalizedStringResource {
        switch self {
        case .horizontal: "Horizontal"
        case .vertical: "Vertical"
        case .grid: "Grid"
        case .split: "Split"
        case .list: "List"
        }
    }

    /// The symbol beside the name in the arrangement pills.
    var systemImage: String {
        switch self {
        case .horizontal: "rectangle.split.3x1"
        case .vertical: "rectangle.split.1x2"
        case .grid: "square.grid.2x2"
        case .split: "capsule.lefthalf.filled"
        case .list: "list.bullet"
        }
    }
}
