//
//  MenuBarEngineDefaults.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import os

/// Kept apart from Defaults so the engine needs no SwiftUI; Defaults.store keeps it pointed at the same store.
/// An app that keeps its settings in another suite assigns it once, before the engine starts.
nonisolated enum MenuBarEngineDefaults {
    // UserDefaults is thread-safe but not Sendable, so the lock only guards which store this is.
    private static let current = OSAllocatedUnfairLock(uncheckedState: UserDefaults.standard)

    static var store: UserDefaults {
        get { current.withLockUnchecked { $0 } }
        set { current.withLockUnchecked { $0 = newValue } }
    }
}
