//
//  OverrideIndicatorSectionsBefore.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// The section each override indicator icon was in before the setting moved it to Always Hidden,
/// by item identifier. Kept so that turning the setting off puts the icon back.
@MainActor
struct OverrideIndicatorSectionsBefore {
    private static let key = "OverrideIndicatorSectionsBefore"
    let defaults: UserDefaults

    private var noted: [String: String] {
        defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }

    /// Notes the section an icon is in, before it goes to Always Hidden. Only the first move is
    /// noted: after it the icon is in Always Hidden because Thaw put it there.
    func note(_ section: MenuBarSectionName, of identifier: String) {
        var noted = noted
        guard noted[identifier] == nil else { return }
        noted[identifier] = section.rawValue
        defaults.set(noted, forKey: Self.key)
    }

    /// Hands over the noted sections and forgets them.
    func take() -> [String: MenuBarSectionName] {
        defer { defaults.removeObject(forKey: Self.key) }
        return noted.compactMapValues(MenuBarSectionName.init(rawValue:))
    }
}
