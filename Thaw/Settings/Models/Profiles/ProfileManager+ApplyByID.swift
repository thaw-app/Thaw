//
//  ProfileManager+ApplyByID.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension ProfileManager {
    /// Applies the profile and waits for its layout task, for the Shortcuts intent and thaw://apply-profile.
    /// layoutDidNotRun is this apply's own answer; see layoutDidNotRun(since:).
    /// Pass spacingRelaunchApproved only after the user agreed to restart apps for this apply.
    @discardableResult
    func applyProfileAwaitingLayout(
        id: UUID, to appState: AppState, spacingRelaunchApproved: Bool = false
    ) async throws -> (profile: Profile, layoutDidNotRun: Bool) {
        let loaded = try switchToProfile(id: id, on: appState, spacingRelaunchApproved: spacingRelaunchApproved)
        let generation = layoutGeneration
        await layoutTask?.value
        return (loaded, layoutDidNotRun(since: generation))
    }

    /// Whether the apply of that generation went without its layout, whatever later applies did.
    /// A caller that waited for an apply reads this: layoutDidNotRun answers for the apply in force by the time it wakes.
    func layoutDidNotRun(since generation: UInt) -> Bool {
        layoutFailedGenerations.contains(generation)
    }

    /// Loads the profile, makes it active and starts applying it. Nothing changes when the load fails.
    /// The source is what asked for the switch; the Profiles page says it.
    @discardableResult
    func switchToProfile(
        id: UUID,
        on appState: AppState,
        relaunchesApps: Bool = true,
        spacingRelaunchApproved: Bool = false,
        by source: ProfileActivation.Source = .you
    ) throws -> Profile {
        let loaded = try loadProfile(id: id)

        // Capture the outgoing ID before assignment so hooks receive the correct THAW_PREVIOUS_PROFILE_ID.
        let previousID = activeProfileID
        activate(id, by: source)
        applyProfile(loaded, to: appState, previousProfileID: previousID, relaunchesApps: relaunchesApps, spacingRelaunchApproved: spacingRelaunchApproved)
        return loaded
    }
}
