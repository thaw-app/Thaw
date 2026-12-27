//
//  SeamOverrideIndicator.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Seam: Punkto has no settings process. Its panel records the choice, and only the menu bar process keeps the switches.
nonisolated enum SettingsProcessApp {
    static let isRequested = false
}

extension PickedFileAccess {
    /// Seam: only a default argument names this. PunktoOverrideIndicator is handed Punkto's own, with Punkto's wording.
    static let overrideIndicatorSwitches = PickedFileAccess(
        fileURL: OverrideIndicatorQuiet.fileURL,
        bookmarkKey: "OverrideIndicatorSwitchesBookmark",
        title: "",
        message: "",
        prompt: ""
    )
}
