//
//  ProfileApplyFixture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

extension AppState {
    /// Starts from the spacing on disk and only ever writes it, so an apply's spacing step has nothing to
    /// write and restarts no app.
    func keepSpacingOnDisk() throws {
        let offset = (DisplaySettingsManager.currentSystemSpacing() ?? 16) - 16
        try #require(spacingManager.isOnDisk(offset: offset), "spacing and padding on disk differ, so an apply would rewrite them")
        spacingManager.offset = offset
        spacingManager.spacingApplyMode = .writeOnly
    }
}

/// An app state that was never set up, with a profile saved from it in directory. Spacing is only ever
/// written and already matches the one on disk, so applying the profile changes nothing on this Mac.
@MainActor
func appStateWithSavedProfile(named name: String, in directory: URL) throws -> (appState: AppState, profileID: UUID) {
    let appState = ProfileManager.$directoryOverride.withValue(directory) { AppState() }
    try appState.keepSpacingOnDisk()
    appState.settings.displaySettings.spacingApplyMode = .writeOnly
    return try (appState, appState.profileManager.saveProfile(name: name, from: appState))
}
