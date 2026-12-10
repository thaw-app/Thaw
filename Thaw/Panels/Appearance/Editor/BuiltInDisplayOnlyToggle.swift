//
//  BuiltInDisplayOnlyToggle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// Keeps the look to the built-in display, where NSScreen.offersBuiltInDisplayOnly(isOn:) offers it.
struct BuiltInDisplayOnlyToggle: View {
    @Bindable var settings: AppearanceSettings

    var body: some View {
        if NSScreen.offersBuiltInDisplayOnly(isOn: settings.showLookOnBuiltInDisplayOnly) {
            Toggle("Built-in display only", isOn: $settings.showLookOnBuiltInDisplayOnly)
                .settingsSearchAnchor("appearance.showLookOnBuiltInDisplayOnly")
                .annotation("Other displays keep the standard menu bar.")
        }
    }
}
