//
//  ProfileApplyFixture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// An app state that was never set up, with a profile saved from it in directory. Spacing is only ever
/// written and already matches the one on disk, so applying the profile changes nothing on this Mac.
@MainActor
func appStateWithSavedProfile(named name: String, in directory: URL) throws -> (appState: AppState, profileID: UUID) {
    let appState = ProfileManager.$directoryOverride.withValue(directory) { AppState() }
    let offset = (DisplaySettingsManager.currentSystemSpacing() ?? 16) - 16
    try #require(appState.spacingManager.isOnDisk(offset: offset))
    appState.spacingManager.offset = offset
    appState.spacingManager.spacingApplyMode = .writeOnly
    appState.settings.displaySettings.spacingApplyMode = .writeOnly
    return try (appState, appState.profileManager.saveProfile(name: name, from: appState))
}
