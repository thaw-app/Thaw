//
//  HoverReadoutsRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawCapture
import ThawUI

/// What appears while the pointer rests on a menu bar item, as one row: its
/// name in a tooltip, and the details it reports in a readout below it. The
/// name needs Screen Recording, so a note asks for it while it is missing.
struct HoverReadoutsRow: View {
    @Environment(AppState.self) private var appState
    @Bindable var settings: VisibilitySettings

    var body: some View {
        ToggleButtonRow("On hover, show") {
            Toggle("Name", isOn: $settings.showMenuBarTooltips)
                .settingsSearchAnchor("general.showMenuBarTooltips")
                .help("A tooltip with the item's name.")
                .disabled(!ScreenCapture.hasCachedScreenRecordingPermission)
            Toggle("Details", isOn: $settings.enableMenuBarItemDescenders)
                .settingsSearchAnchor("lab.enableMenuBarItemDescenders")
                .help("A small readout below the item with what it reports, such as a temperature or a count.")
        }
        .annotation(
            "Shows an item's name, or what it reports, while the pointer rests on it in the menu bar.",
            more: "Details show what an item already reports in the space the menu bar has no room for; items that report nothing useful stay as they are. An item that shows details doesn’t show its name as well. To leave one item out, click it in Layout and turn off “Show name and details on hover”."
        )
        if !ScreenCapture.hasCachedScreenRecordingPermission {
            SettingsWarningPill(
                title: "Names need Screen Recording",
                message: "Turn it on to see an item's name when you hover over it.",
                systemImage: "eye.slash",
                actionTitle: "Grant Access",
                action: { appState.permissions.screenRecording.performRequest() }
            )
        }
    }
}
