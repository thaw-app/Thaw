//
//  LookConditionToggles.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// When the look applies: apart for Light and Dark Mode, and only while a window is at the menu bar.
struct LookConditionToggles: View {
    @Binding var configuration: MenuBarAppearanceConfigurationV2

    var body: some View {
        Toggle("Separate looks for Light and Dark Mode", isOn: $configuration.isDynamic)
            .settingsSearchAnchor("appearance.isDynamic")
            .annotation("Choose which one you're editing at the top of this pane.")
        Toggle(isOn: $configuration.showsOnlyWhenWindowTouches) { NewFeatureLabel("Only when a window touches the menu bar") }
            .settingsSearchAnchor("appearance.showsOnlyWhenWindowTouches")
            .annotation("The menu bar stays clear on a display until a window reaches it.")
    }
}
