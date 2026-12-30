//
//  ProfileManager+EveryProfile.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension ProfileManager {
    /// Saves the current configuration into every profile, keeping each one's layout and script hooks.
    /// The list is published and the manifest written once, after the last profile, so the profile
    /// shortcuts are rebuilt once however many profiles there are.
    /// - Returns: The saved profiles as they were, for undo, and how many could not be saved.
    func updateConfigurationInEveryProfile(from appState: AppState) -> (previous: [Profile], failed: Int) {
        var staged = profiles
        var previous: [Profile] = []
        var failed = 0
        for index in staged.indices {
            do {
                let original = try loadProfile(id: staged[index].id)
                var profile = original
                applyCurrentConfiguration(to: &profile, from: appState)
                profile.modifiedAt = Date()
                try encoder.encode(profile).write(to: profileURL(for: profile.id), options: .atomic)
                staged[index].modifiedAt = profile.modifiedAt
                previous.append(original)
            } catch {
                failed += 1
            }
        }
        guard failed < staged.count else { return (previous, failed) }
        profiles = staged
        do {
            try saveManifest()
        } catch {
            failed = staged.count
        }
        return (previous, failed)
    }
}
