//
//  ThawUIWords+Beam.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

// MARK: - Beam

nonisolated extension SearchFieldBeam {
    /// The set's name in the Beam picker on the Appearance page.
    var localized: LocalizedStringResource {
        switch self {
        case .off: LocalizedStringResource("Off", comment: "Appearance, Beam picker: no light along the shape's border.")
        case .colorful: LocalizedStringResource("Colorful", comment: "Appearance, Beam picker: a light along the shape's border in every color.")
        case .mono: LocalizedStringResource("Mono", comment: "Appearance, Beam picker: a light along the shape's border in grays alone.")
        case .ocean: LocalizedStringResource("Ocean", comment: "Appearance, Beam picker: a light along the shape's border in blues and violets.")
        case .sunset: LocalizedStringResource("Sunset", comment: "Appearance, Beam picker: a light along the shape's border in oranges, pinks and reds.")
        }
    }
}
