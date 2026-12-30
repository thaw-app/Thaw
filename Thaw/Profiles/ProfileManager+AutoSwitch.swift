//
//  ProfileManager+AutoSwitch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension ProfileManager {
    /// Applies the profile a settled display change resolved to. See DisplayProfileSwitch.
    func applyResolvedDisplayProfile(id: UUID, display: String) {
        guard let appState, let meta = profiles.first(where: { $0.id == id }) else { return }
        switchAutomatically(to: meta, on: appState, by: .display(uuid: display), relaunchesApps: false)
    }

    /// Makes an automatic switch's profile active and starts applying it, unless the launch gate keeps
    /// the live layout. The apply's layout task is in place on return, so a settle that ends meanwhile
    /// finds it pending instead of applying the profile again.
    /// A display-driven switch writes the profile's spacing without relaunching apps, so docking never restarts them.
    /// Every automatic path ends here, so this is where Profiles being off stops them.
    func switchAutomatically(to meta: ProfileMetadata, on appState: AppState, by source: ProfileActivation.Source, relaunchesApps: Bool = true) {
        guard ProfilesFeature.isOnInDefaults, !keepsLiveLayoutAtLaunch(meta, by: source) else { return }
        diagLog.info("Auto-switching to profile \(meta.name) for \(source)")
        do {
            try switchToProfile(id: meta.id, on: appState, relaunchesApps: relaunchesApps, by: source)
        } catch {
            diagLog.error("Auto-switch for \(source) failed: \(error)")
        }
    }

    /// Returns the profile associated with the given Space key, if any.
    func profile(forSpaceKey key: String) -> ProfileMetadata? {
        profiles.first { $0.associatedSpaceKey == key }
    }
}
