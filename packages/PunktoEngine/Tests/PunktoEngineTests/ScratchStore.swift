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
/// engine's `Defaults.store`; the store it replaced comes back afterwards.
@MainActor
final class ScratchStore {
    let name = "org.thaw.punkto.engine.tests.\(UUID().uuidString)"
    let defaults: UserDefaults
    private let previous: UserDefaults

    init(install: Bool = true) throws {
        guard let defaults = UserDefaults(suiteName: name) else {
            throw CocoaError(.featureUnsupported)
        }
        self.defaults = defaults
        previous = Defaults.store
        if install { Defaults.store = defaults }
    }

    isolated deinit {
        if Defaults.store === defaults { Defaults.store = previous }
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
