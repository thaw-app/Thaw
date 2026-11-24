//
//  SeamMenuBarAllowState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Seam: Thaw's MenuBarAllowState reads Control Center's per-app switch through a granted file.
/// Punkto reports "cannot be told", which the engine treats as no information.
@MainActor
enum MenuBarAllowState {
    static func ofThaw() -> Bool? { nil }
    static func switchedOff(among _: Set<String>) -> Set<String> { [] }
}
