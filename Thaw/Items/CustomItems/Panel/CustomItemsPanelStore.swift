//
//  CustomItemsPanelStore.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Keeps the Your Items panel. It has a key of its own because a build without the panel drops items that
/// have no menu bar slot, and would save the list without them.
@MainActor
@Observable
final class CustomItemsPanelStore {
    /// Exported with the settings, like the items in the menu bar.
    static nonisolated let storeKey = "CustomItemsPanel"

    private(set) var contents: CustomItemsPanelContents

    /// Set in the settings process, where the app saves the panel.
    @ObservationIgnored var remote: LayoutRemote?

    init() {
        contents = Defaults.store.data(forKey: Self.storeKey)
            .flatMap { try? JSONDecoder().decode(CustomItemsPanelContents.self, from: $0) } ?? CustomItemsPanelContents()
    }

    func apply(_ edit: CustomItemsPanelEdit) {
        var changed = contents
        changed.apply(edit)
        guard changed != contents else { return }
        contents = changed
        if let remote {
            remote.send(.customItems(.panel(edit)))
        } else if let data = try? JSONEncoder().encode(changed) {
            Defaults.store.set(data, forKey: Self.storeKey)
        }
    }

    /// In the settings process, shows the panel as the app has it.
    func mirror(_ shown: CustomItemsPanelContents) {
        if contents != shown {
            contents = shown
        }
    }
}
