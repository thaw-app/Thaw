//
//  ThawIconRightClickPicker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Chooses what a right click on the Thaw icon opens, in General and in What's New.
struct ThawIconRightClickPicker: View {
    @Bindable var general: GeneralSettings

    var body: some View {
        ThawPicker("Right-click", selection: $general.thawIconRightClick) {
            ForEach(ThawIconRightClick.choices) { choice in
                Text(choice.title).tag(choice)
            }
        }
    }
}
