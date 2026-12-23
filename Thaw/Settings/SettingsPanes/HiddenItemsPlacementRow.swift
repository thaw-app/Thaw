//
//  HiddenItemsPlacementRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Where hidden items appear, on the display Settings is on or on the one the Displays overview opened it for.
struct HiddenItemsPlacementRow: View {
    @Environment(AppState.self) private var appState
    @State private var requestedDisplayUUID: String?

    var body: some View {
        let displaySettings = appState.settings.displaySettings
        let displays = displaySettings.displays
        let settingsDisplayID = NSScreen.main?.displayID
        Group {
            if let display = Self.editedDisplay(requested: requestedDisplayUUID, settingsDisplayID: settingsDisplayID, in: displays) {
                LabeledContent {
                    ThawBarPlacementPicker(
                        usesThawBar: displaySettings.binding(for: .display(display.id), \.useThawBar) { $0.withUseThawBar($1) }
                    )
                } label: {
                    Text("Where hidden items appear")
                }
                .settingsSearchAnchor("displays.useThawBar")
                .annotation {
                    Text(ThawBarPlacementPicker.note(
                        usesThawBar: displaySettings.configuration(forUUID: display.id).useThawBar,
                        on: Self.noteTarget(for: display, settingsDisplayID: settingsDisplayID, displayCount: displays.count)
                    ))
                }
            }
        }
        .onChange(of: appState.navigationState.requestedSettingsSelection, initial: true) {
            let requested = SettingsSearchNavigation.consumeSelection(navigationState: appState.navigationState) { selection in
                if case let .display(uuid) = selection { uuid } else { nil }
            }
            if let requested {
                requestedDisplayUUID = requested
            }
        }
    }

    /// The display asked for, else the one Settings is on, else the first connected one.
    static func editedDisplay(
        requested: String?,
        settingsDisplayID: CGDirectDisplayID?,
        in displays: [DisplaySettingsManager.DisplayInfo]
    ) -> DisplaySettingsManager.DisplayInfo? {
        displays.first { $0.id == requested }
            ?? displays.first { $0.isConnected && $0.displayID == settingsDisplayID }
            ?? displays.first(where: \.isConnected)
            ?? displays.first
    }

    /// "This display" while it's the one Settings is on or the only one, else the display's name.
    static func noteTarget(
        for display: DisplaySettingsManager.DisplayInfo,
        settingsDisplayID: CGDirectDisplayID?,
        displayCount: Int
    ) -> ThawBarPlacementPicker.NoteTarget {
        let isSettingsDisplay = display.isConnected && display.displayID == settingsDisplayID
        return isSettingsDisplay || displayCount == 1 ? .thisDisplay : .display(display.name)
    }
}
