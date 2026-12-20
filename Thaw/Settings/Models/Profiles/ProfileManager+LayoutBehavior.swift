//
//  ProfileManager+LayoutBehavior.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension ProfileManager {
    /// Makes the profile active without applying it when Thaw starts with the
    /// profile that was active when it quit. See ProfileLaunchGate.
    /// The source is what chose the profile at launch.
    func keepsLiveLayoutAtLaunch(_ meta: ProfileMetadata, by source: ProfileActivation.Source) -> Bool {
        guard launchGate.keepsLiveLayout(meta, activeProfileID: activeProfileID) else { return false }
        diagLog.info("Keeping the live layout: \(meta.name) was active when Thaw quit")
        activate(meta.id, by: source, restoredAtLaunch: true)
        return true
    }

    /// keepsLiveLayoutAtLaunch(_:by:) for the profile with this ID, false when there is none.
    func keepsLiveLayoutAtLaunch(profileID: UUID, by source: ProfileActivation.Source) -> Bool {
        guard let meta = profiles.first(where: { $0.id == profileID }) else { return false }
        return keepsLiveLayoutAtLaunch(meta, by: source)
    }
}
