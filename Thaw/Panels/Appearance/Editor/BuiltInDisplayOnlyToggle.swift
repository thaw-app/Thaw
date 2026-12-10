//
//  BuiltInDisplayOnlyToggle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// Keeps the look to the built-in display. A Mac without one sees the toggle
/// only while it is on, so it can be turned off again.
struct BuiltInDisplayOnlyToggle: View {
    @Bindable var settings: AppearanceSettings

    var body: some View {
        if settings.showLookOnBuiltInDisplayOnly || !NSScreen.screensShowingLook(builtInOnly: true).isEmpty {
            Toggle("Built-in display only", isOn: $settings.showLookOnBuiltInDisplayOnly)
                .settingsSearchAnchor("appearance.showLookOnBuiltInDisplayOnly")
                .annotation("Other displays keep the standard menu bar.")
        }
    }
}
