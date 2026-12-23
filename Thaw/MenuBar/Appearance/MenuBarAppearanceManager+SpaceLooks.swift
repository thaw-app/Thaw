//
//  MenuBarAppearanceManager+SpaceLooks.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Which look a Space shows and how a Space's own look is stored, kept pure so they can be tested without Spaces.
extension MenuBarAppearanceManager {
    /// Resolves the configuration for a Space.
    static nonisolated func effectiveConfiguration(
        base: MenuBarAppearanceConfigurationV2,
        overrides: [String: MenuBarAppearanceConfigurationV2],
        activeSpaceID: CGSSpaceID,
        activeSpaceKey: String? = nil
    ) -> MenuBarAppearanceConfigurationV2 {
        activeSpaceKey.flatMap { overrides[$0] } ?? overrides[String(activeSpaceID)] ?? base
    }

    /// overrides with the Space's entry set or removed, dropping its raw-ID entry once a key exists.
    static nonisolated func overrides(
        _ overrides: [String: MenuBarAppearanceConfigurationV2],
        setting configuration: MenuBarAppearanceConfigurationV2?,
        spaceID: CGSSpaceID,
        key: String?
    ) -> [String: MenuBarAppearanceConfigurationV2] {
        var result = overrides
        if let key {
            result[String(spaceID)] = nil
            result[key] = configuration
        } else {
            result[String(spaceID)] = configuration
        }
        return result
    }
}
