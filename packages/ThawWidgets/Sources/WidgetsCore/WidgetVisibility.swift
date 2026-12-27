//
//  WidgetVisibility.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Thwidgets

/// What Thaw wants hidden of this module's items. Native hiding never switches off a bundle under
/// Thaw's own identifier, so Thaw lists what to hide in a file and announces each change.
/// Must match ExtraVisibilityChannel in Thaw.
///
/// Any app of the user can write the file, so all it can do is hide or show the items named here.
struct WidgetVisibility: Equatable {
    var hidesIcon = false
    var hiddenCards: Set<Card> = []

    private static let fileName = "hidden-extras.txt"
    /// Thaw's list takes a few hundred bytes. A file past this is not Thaw's.
    static let maximumFileSize = 64 * 1024

    static func folder(host: String) -> URL {
        URL.applicationSupportDirectory.appending(path: host).appending(path: "StandIns")
    }

    static func notification(host: String) -> Notification.Name {
        Notification.Name("\(host).extra.visibility")
    }

    /// Reads the folder's file. A missing or unreadable file hides nothing.
    init(of bundleID: String, in folder: URL) {
        self.init(of: bundleID, listed: Self.lines(in: folder.appending(path: Self.fileName)))
    }

    /// A line with bundleID hides everything, and one with an item's name after it hides that item.
    /// Any other line belongs to another module or a newer Thaw.
    init(of bundleID: String, listed lines: Set<String>) {
        let hidesAll = lines.contains(bundleID)
        hidesIcon = hidesAll || lines.contains("\(bundleID):\(MenuBarItemTag.thawWidgetIdentifier)")
        hiddenCards = Set(Card.allCases.filter { hidesAll || lines.contains(Self.itemID(of: $0, bundleID: bundleID)) })
    }

    /// The card's item as Thaw names it, in this file and in thaw:// links.
    static func itemID(of card: Card, bundleID: String) -> String {
        "\(bundleID):\(card.itemIdentifier)"
    }

    private static func lines(in file: URL) -> Set<String> {
        guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, let size = values.fileSize, size <= maximumFileSize,
              let text = try? String(contentsOf: file, encoding: .utf8)
        else { return [] }
        return Set(text.split(separator: "\n").map(String.init))
    }
}
