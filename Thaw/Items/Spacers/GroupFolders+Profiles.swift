//
//  GroupFolders+Profiles.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Which groups are folders and how each looks, as saved in defaults and in profiles.
nonisolated struct GroupFolderState: Codable, Equatable {
    var folders: [String]
    var styles: [String: [String: String]]

    /// Read from defaults, so it is current in the settings process too.
    static func saved() -> Self {
        Self(
            folders: Defaults.store.stringArray(forKey: GroupFolders.foldersKey) ?? [],
            styles: Defaults.store.dictionary(forKey: GroupFolders.stylesKey) as? [String: [String: String]] ?? [:]
        )
    }
}

extension GroupFolders {
    /// The folders as they are stored.
    var state: GroupFolderState {
        var stored: [String: [String: String]] = [:]
        for (id, style) in styles where folderIDs.contains(id) {
            stored[id.uuidString] = style.storedEntry
        }
        return GroupFolderState(folders: folderIDs.map(\.uuidString).sorted(), styles: stored)
    }

    /// Applies a profile's groups and folders. A profile from before folders stores none: a folder stays while its group does.
    func apply(_ layout: MenuBarLayoutSnapshot, to groupManager: MenuBarItemGroupManager) {
        // The groups first: a folder without its group is dropped.
        groupManager.apply(layout.itemGroups)
        if let folders = layout.folders {
            restore(folders)
        }
    }
}

nonisolated extension MenuBarLayoutSnapshot {
    func including(_ folders: GroupFolderState) -> Self {
        var layout = self
        layout.folders = folders
        return layout
    }
}
