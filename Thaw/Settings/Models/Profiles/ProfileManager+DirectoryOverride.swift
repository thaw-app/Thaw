//
//  ProfileManager+DirectoryOverride.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension ProfileManager {
    /// Where a manager made without a directory keeps its profiles, when set. Tests scope a
    /// temporary folder here so an AppState they make never touches the user's profiles.
    @TaskLocal static var directoryOverride: URL?

    /// The folder a manager made without a directory uses: directoryOverride, else Thaw/Profiles in Application Support.
    static var defaultDirectory: URL {
        if let directoryOverride {
            return directoryOverride
        }
        // The search API is documented to return a URL but nothing
        // enforces it; derive the same directory from the home URL.
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent("Thaw/Profiles", isDirectory: true)
    }
}
