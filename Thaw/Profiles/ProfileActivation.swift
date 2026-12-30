//
//  ProfileActivation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Why the active profile is active, as the step that made it active recorded it.
nonisolated struct ProfileActivation: Codable, Equatable, Sendable {
    enum Source: Codable, Equatable, Sendable {
        /// Picked in Thaw, by a shortcut, Shortcuts or a link, or saved from the menu bar.
        case you
        case focus
        case space(key: String)
        case display(uuid: String)
    }

    var profileID: UUID
    var source: Source
    /// Thaw started with the profile that was active when it quit, and kept the menu bar as it was.
    var restoredAtLaunch = false
}

/// What the app knows about the automatic switches, for the Profiles page.
nonisolated struct ProfileActivationState: Codable, Equatable, Sendable {
    var activation: ProfileActivation?
    /// The profile the active Focus filter asks for, while one is on.
    var focusProfileID: UUID?
}
