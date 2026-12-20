//
//  DrawnOnlyItems+SavedIdentity.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

public nonisolated extension DrawnOnlyItems {
    /// The saved title each app's drawn item takes, by bundle ID, so the item lands in its saved section.
    /// An app with a saved title never gets a new one here, since each saved title can come back as an
    /// item of its own.
    ///
    /// With several, a name the app gave its item comes before a generic Item-N, since that is the name
    /// the item is read under once the app answers Accessibility again. Between equals, the first in bar
    /// order wins, each section left to right. Titles with an instance are never handed out, and an app
    /// with only those is left out.
    ///
    /// - Parameter order: Identifiers by section, each `bundleID:title` with an optional `:instance`.
    static func savedIdentityTitles(in order: [String: [String]]) -> [String: String] {
        var titles: [String: [String]] = [:]
        for section in PlaceholderIdentityAdoption.barOrder {
            for identifier in (order[section.rawValue] ?? []).map(MenuBarItemTag.canonicalPersistentIdentifier) {
                // A trailing :<number> may name a second instance, whose window ID and store key a stand-in cannot give.
                guard let (bundleID, title) = MenuBarItemTag.persistentIdentifierParts(identifier), !title.isEmpty,
                      !MenuBarItemTag.hasInstanceSuffix(title)
                else { continue }
                titles[bundleID, default: []].append(title)
            }
        }
        return titles.compactMapValues { candidates in
            candidates.first { !MenuBarItemTag.isGenericItemTitle($0) } ?? candidates.first
        }
    }
}
