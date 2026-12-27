//
//  WidgetsSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawModuleKit
import ThawUI
import WidgetsCore

/// Everything the Widgets module offers. The module draws the icon and the cards, and reads what this page saves.
struct WidgetsSettingsPane: View {
    private static let settings = WidgetsSettings(moduleBundleIdentifier: ModuleItemHiding.bundleIdentifier)

    @Environment(AppState.self) private var appState

    var body: some View {
        WidgetsSettingsPage(Self.settings, isOn: appState.moduleHost.isEnabled(.widgets)) {
            ThawSection {
                ModuleOpenRow(
                    module: .widgets,
                    title: "Widget icon",
                    detail: "One menu bar icon that combines battery, Wi-Fi and other readings. It runs in Thaw Widgets, a module that comes with \(Constants.displayName).",
                    showsOpen: false
                )
            }
        }
    }
}

#if DEBUG
    /// The module's row as the Settings window draws it before the app has sent its modules: the preview
    /// link never answers, so the switch can't start or stop a module.
    #Preview("Widgets") {
        SettingsPagePreview { _ in
            WidgetsSettingsPane()
        }
    }
#endif
