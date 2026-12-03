//
//  main.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppIntents
import PunktoApp

/// The Shortcuts actions live in PunktoApp; this tells the build to read them from there.
struct PunktoAppIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [PunktoAppIntentsPackage.self]
    }
}

/// Spotlight and Siri phrases. A phrase without the app's name is dropped at build time.
struct PunktoShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor {
        .grayBlue
    }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ShowHiddenAppsIntent(),
            phrases: ["Show hidden apps in \(.applicationName)", "Show \(.applicationName) apps"],
            shortTitle: "Show Hidden Apps",
            systemImageName: "eye"
        )
        AppShortcut(
            intent: HideAppsIntent(),
            phrases: ["Hide apps with \(.applicationName)", "Hide \(.applicationName) apps"],
            shortTitle: "Hide Apps",
            systemImageName: "eye.slash"
        )
        AppShortcut(
            intent: ToggleHiddenAppsIntent(),
            phrases: ["Toggle hidden apps in \(.applicationName)"],
            shortTitle: "Toggle Hidden Apps",
            systemImageName: "eye.circle"
        )
    }
}

PunktoMain.run()
