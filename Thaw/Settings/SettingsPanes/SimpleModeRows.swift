//
//  SimpleModeRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension EnvironmentValues {
    /// Whether the settings window shows Simple Mode's pages and rows.
    @Entry var settingsSimpleMode = false
}

/// Leaves a row out of Simple Mode. The setting keeps working as set; only the full settings show it.
private struct FullModeOnly: ViewModifier {
    @Environment(\.settingsSimpleMode) private var isSimpleMode

    func body(content: Content) -> some View {
        if !isSimpleMode {
            content
        }
    }
}

extension View {
    func fullModeOnly() -> some View {
        modifier(FullModeOnly())
    }
}

/// Opens Layout in Simple Mode: the Accessibility warning when hiding can't work, then how hiding works.
struct SimpleModeLayoutIntro: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if !appState.permissions.accessibility.hasPermission {
            SettingsWarningPill(
                title: "Accessibility is off",
                message: "\(Constants.displayName) needs Accessibility to hide and show menu bar items.",
                systemImage: "lock",
                actionTitle: "Grant Access",
                action: { appState.permissions.accessibility.performRequest() }
            )
        }
        ThawSection {
            Label {
                Text(SimpleModeHowItWorks.text(
                    showsIcon: appState.settings.general.showThawIcon,
                    showsOnClick: appState.settings.visibility.showOnClick
                ))
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "hand.draw")
                    .foregroundStyle(ThawInk.supporting)
            }
        }
    }
}
