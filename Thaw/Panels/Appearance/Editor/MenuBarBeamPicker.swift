//
//  MenuBarBeamPicker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The shape's beam, beside its border. Simple Mode leaves it out.
struct MenuBarBeamPicker: View {
    @Binding var beam: SearchFieldBeam
    /// The Thaw Bar's own look, whose beam the menu bar doesn't use.
    var isThawBarLook = false

    var body: some View {
        ThawPicker("Beam", selection: $beam) {
            ForEach(SearchFieldBeam.allCases) { beam in
                Text(beam.localized).tag(beam)
            }
        }
        .settingsSearchAnchor("appearance.beam")
        .annotation(isThawBarLook ? "Light that circles the \(Constants.displayName) Bar while it's open." : "Light that circles the \(Constants.displayName) Bar and the search field while they're open, and runs along the menu bar's shape while you show hidden items.")
        .fullModeOnly()
    }
}
