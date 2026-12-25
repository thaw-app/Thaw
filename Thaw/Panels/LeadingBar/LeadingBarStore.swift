//
//  LeadingBarStore.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

nonisolated struct LeadingBarContents: Codable, Equatable {
    var isEnabled = false
}

@MainActor
@Observable
final class LeadingBarStore {
    /// Exported with the settings, like the user's own menu bar items.
    static nonisolated let storeKey = "LeadingBar"

    var contents: LeadingBarContents {
        didSet {
            guard contents != oldValue, let data = try? JSONEncoder().encode(contents) else { return }
            Defaults.store.set(data, forKey: Self.storeKey)
        }
    }

    init() {
        contents = Defaults.store.data(forKey: Self.storeKey)
            .flatMap { try? JSONDecoder().decode(LeadingBarContents.self, from: $0) } ?? LeadingBarContents()
    }
}
