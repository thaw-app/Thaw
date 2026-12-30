//
//  ProfileUndoStep.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Undo values preserve profile data and apply shortcuts after the settings pane is torn down.
enum ProfileUndoStep {
    /// Puts back a profile the user deleted, at its old manifest position. `previousActiveID` passes
    /// through to the delete step this returns.
    case restore(profile: Profile, metadata: ProfileMetadata, at: Int, wasActive: Bool, shortcut: Data? = nil, previousActiveID: UUID? = nil)
    /// Removes a profile the user created or duplicated. If it is active, `previousActiveID` becomes
    /// active again when it still exists, keeping the layout Thaw holds for it.
    case delete(id: UUID, shortcut: Data? = nil, previousActiveID: UUID? = nil)
    case rename(id: UUID, to: String)
    /// Writes saved profile values back after a save or overwrite.
    case replace([Profile])

    /// Returns the inverse step for redo registration.
    func apply(to manager: ProfileManager) throws -> ProfileUndoStep {
        switch self {
        case let .restore(profile, metadata, index, wasActive, shortcut, previousActiveID):
            try manager.restoreProfile(profile, metadata: metadata, at: index, wasActive: wasActive)
            let adopted = ProfileApplyShortcuts().adopt(shortcut, for: metadata.id)
            if adopted {
                manager.rebuildProfileHotkeys()
            }
            // Once adopted, redo reads the live shortcut, so one cleared since stays cleared.
            return .delete(id: metadata.id, shortcut: adopted ? nil : shortcut, previousActiveID: previousActiveID)
        case let .delete(id, savedShortcut, previousActiveID):
            let profile = try manager.loadProfile(id: id)
            guard let index = manager.profiles.firstIndex(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
            let metadata = manager.profiles[index]
            let wasActive = manager.activeProfileID == id
            let shortcut = ProfileApplyShortcuts().shortcut(for: id) ?? savedShortcut
            try manager.deleteProfile(id: id)
            if wasActive {
                if let previousActiveID, manager.profiles.contains(where: { $0.id == previousActiveID }) {
                    manager.activeProfileID = previousActiveID
                } else {
                    manager.activeProfileID = nil
                    manager.appState?.itemManager.clearActiveProfileLayout()
                }
            }
            return .restore(
                profile: profile,
                metadata: metadata,
                at: index,
                wasActive: wasActive,
                shortcut: shortcut,
                previousActiveID: previousActiveID
            )
        case let .rename(id, to):
            let previousName = manager.profiles.first { $0.id == id }?.name ?? ""
            try manager.renameProfile(id: id, to: to)
            return .rename(id: id, to: previousName)
        case let .replace(profiles):
            let previous = try profiles.map { try manager.loadProfile(id: $0.id) }
            for (profile, replaced) in zip(profiles, previous) {
                try manager.replaceProfile(profile)
                // A layout save refreshed the order New Items placement reads, so taking the save back has to as well.
                if profile.menuBarLayout != replaced.menuBarLayout, let itemManager = manager.appState?.itemManager {
                    manager.rearmActiveLayoutIfNeeded(updatedID: profile.id, scope: .layoutOnly, layout: profile.menuBarLayout, itemManager: itemManager)
                }
            }
            return .replace(previous)
        }
    }
}
