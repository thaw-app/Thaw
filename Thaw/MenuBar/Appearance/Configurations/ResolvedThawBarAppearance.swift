//
//  ResolvedThawBarAppearance.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Resolves inheritance once so the renderer uses one consistent appearance.
@dynamicMemberLookup
nonisolated struct ResolvedThawBarAppearance: Hashable {
    var cornerRoundness: Double
    var fillConfiguration: MenuBarAppearancePartialConfiguration

    /// Reads a fill value, such as tintKind, straight off the resolved look.
    subscript<Value>(dynamicMember keyPath: KeyPath<MenuBarAppearancePartialConfiguration, Value>) -> Value {
        fillConfiguration[keyPath: keyPath]
    }
}
