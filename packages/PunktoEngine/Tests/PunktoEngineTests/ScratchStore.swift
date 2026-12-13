//
//  ScratchStore.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoEngine
import Testing

/// A throwaway defaults suite, removed when the test ends. While it's alive it is also the
/// engine's `Defaults.store`. Afterwards the newest installed store still alive takes over, or
/// the store from before the first one, so stores can be released in any order.
@MainActor
final class ScratchStore {
    /// `Defaults.store` from before the first scratch store.
    private static var original: UserDefaults?
    /// The suites of the installed stores still alive, newest last.
    private static var installed: [UserDefaults] = []

    let name = "org.thaw.punkto.engine.tests.\(UUID().uuidString)"
    let defaults: UserDefaults

    init(install: Bool = true) throws {
        guard let defaults = UserDefaults(suiteName: name) else {
            throw CocoaError(.featureUnsupported)
        }
        self.defaults = defaults
        if Self.original == nil { Self.original = Defaults.store }
        if install {
            Self.installed.append(defaults)
            Defaults.store = defaults
        }
    }

    /// The suite can be the store without being installed: an engine opened on it makes it one.
    isolated deinit {
        Self.installed.removeAll { $0 === defaults }
        if Defaults.store === defaults, let next = Self.installed.last ?? Self.original {
            Defaults.store = next
        }
        defaults.removePersistentDomain(forName: name)
    }

    /// What is stored in the suite itself, without the registered values.
    var persisted: [String: Any] {
        defaults.persistentDomain(forName: name) ?? [:]
    }

    /// The stored values as a comparable dictionary, to check that a call wrote nothing.
    var snapshot: NSDictionary {
        persisted as NSDictionary
    }
}

/// `Defaults.store` is shared by the whole module, so every suite that swaps it runs one at a
/// time under this parent rather than in parallel.
@Suite(.serialized)
enum PunktoEngineTests {}
