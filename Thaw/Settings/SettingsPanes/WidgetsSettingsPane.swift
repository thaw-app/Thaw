//
//  WidgetsSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawModuleKit
import ThawUI

/// The widget icon, which runs in the Widgets module. The page leaves the sidebar with the module.
struct WidgetsSettingsPane: View {
    var body: some View {
        ThawForm {
            ThawSection {
                ModuleOpenRow(
                    module: .widgets,
                    title: "Widget icon",
                    detail: "One menu bar icon that combines battery, Wi-Fi and other readings. It runs in Thaw Widgets, a module that comes with \(Constants.displayName)."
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
