//
//  HelperChannels.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Which of Thaw's extra bundles it wants hidden. Must match Thaw's copy in
/// ExtraVisibilityChannel.
enum ExtraVisibilityChannel {
    static func folder(parent: String) -> URL {
        URL.applicationSupportDirectory.appending(path: parent).appending(path: "StandIns")
    }

    static func hiddenBundles(parent: String) -> Set<String> {
        let file = folder(parent: parent).appending(path: "hidden-extras.txt")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return Set(text.split(separator: "\n").map(String.init))
    }

    static func notification(parent: String) -> Notification.Name {
        Notification.Name("\(parent).extra.visibility")
    }
}

/// Asks Thaw to open the Character Viewer. Must match CharacterViewerRelay in Thaw.
enum CharacterViewerChannel {
    static func notification(parent: String) -> Notification.Name {
        Notification.Name("\(parent).extra.characterViewer")
    }
}
