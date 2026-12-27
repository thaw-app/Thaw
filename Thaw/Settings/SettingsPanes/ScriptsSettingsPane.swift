//
//  ScriptsSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawModuleKit
import ThawUI

/// Scripts that run before and after a profile switch. They live in the
/// Scripts module; this pane switches it on or off and opens it.
struct ScriptsSettingsPane: View {
    var body: some View {
        ThawForm {
            scriptsSection
        }
    }

    private var scriptsSection: some View {
        ThawSection {
            ModuleOpenRow(
                module: .scripts,
                title: "Before and after a profile switches",
                detail: "Scripts run in the Scripts module, which comes with \(Constants.displayName)."
            )
            .settingsSearchAnchor("scripts.profileSwitch")
        }
    }
}

#if DEBUG
    /// The module's row as the Settings window draws it before the app has sent its modules: the preview
    /// link never answers, so the switch can't start or stop a module.
    #Preview("Scripts") {
        SettingsPagePreview { _ in
            ScriptsSettingsPane()
        }
    }
#endif
