//
//  ProfileManager+Activation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension ProfileManager {
    /// Whether a Focus filter's profile is in charge, so a Space or display switch yields to it.
    var focusFilterActive: Bool {
        activationState.focusProfileID != nil
    }

    /// Makes the profile active and records why, for the Profiles page and, when a Focus, Space or
    /// display applied it, for the Modules page's Recently list.
    func activate(_ id: UUID, by source: ProfileActivation.Source, restoredAtLaunch: Bool = false, log: AutomationLog = .shared) {
        activeProfileID = id
        activationState.activation = ProfileActivation(profileID: id, source: source, restoredAtLaunch: restoredAtLaunch)
        log.noteActivation(activationState.activation, profiles: profiles)
    }

    /// The Focus filter's profile wins from now on, and one already active counts as the Focus's. It keeps
    /// whether it was restored at launch.
    func holdForFocus(_ id: UUID) {
        activationState.focusProfileID = id
        guard activeProfileID == id else { return }
        let restored = activationState.activation.map { $0.profileID == id && $0.restoredAtLaunch } ?? false
        activationState.activation = ProfileActivation(profileID: id, source: .focus, restoredAtLaunch: restored)
    }
}
