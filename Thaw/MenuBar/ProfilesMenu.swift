//
//  ProfilesMenu.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// The Profiles submenu in both of Thaw's right-click menus.
@MainActor
enum ProfilesMenu {
    private static nonisolated let diagLog = DiagLog(category: "ProfilesMenu")

    /// The profiles with the active one checked, or nil when there are none. They have no symbols, since each is
    /// a named destination and not one common action.
    static func item(appState: AppState, profileManager: ProfileManager? = nil) -> NSMenuItem? {
        let profileManager = profileManager ?? appState.profileManager
        guard appState.profilesFeature.isOn, !profileManager.profiles.isEmpty else {
            return nil
        }

        let submenu = NSMenu()
        for metadata in profileManager.profiles {
            let entry = ClosureMenuItem(title: metadata.name) { [weak appState] in
                apply(metadata.id, appState: appState)
            }
            entry.state = metadata.id == profileManager.activeProfileID ? .on : .off
            submenu.addItem(entry)
        }

        let item = NSMenuItem(title: String(localized: "Profiles"), action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private static func apply(_ profileID: UUID, appState: AppState?) {
        guard
            let appState,
            appState.profileManager.layoutTask == nil,
            profileID != appState.profileManager.activeProfileID
        else {
            return
        }
        Task {
            // The menu is already closed, so a silent failure would look like
            // success. Report it the way the Profiles pane does.
            do {
                try appState.profileManager.switchToProfile(id: profileID, on: appState)
            } catch {
                diagLog.error("Could not apply profile \(profileID) from a menu: \(error)")
                NSAlert(error: error).runModal()
            }
        }
    }
}
