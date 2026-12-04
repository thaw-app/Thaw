//
//  SavedSectionOrderDefaults.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Where the saved section order is kept in defaults: identifiers by section name.
public nonisolated enum SavedSectionOrderDefaults {
    public static let key = "MenuBarItemManager.savedSectionOrder"

    public static func read() -> [String: [String]] {
        read(from: .standard)
    }

    public static func read(from defaults: UserDefaults) -> [String: [String]] {
        defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }
}
