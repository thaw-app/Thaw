//
//  MenuBarEngineDefaults.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Kept apart from Defaults so the engine needs no SwiftUI; Defaults.store keeps it pointed at the same store.
/// An app that keeps its settings in another suite assigns it once, before the engine starts.
nonisolated enum MenuBarEngineDefaults {
    /// Unchecked because only launch, test and preview setup reassign it.
    static nonisolated(unsafe) var store: UserDefaults = .standard
}
