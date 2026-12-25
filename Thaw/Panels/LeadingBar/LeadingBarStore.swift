//
//  LeadingBarStore.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The user's profiles and shortcuts shown after the front app's menus.
nonisolated struct LeadingBarContents: Codable, Equatable {
    var isEnabled = false
    var showsProfiles = true
    var shortcuts: [CustomItemAction] = []

    init(isEnabled: Bool = false, showsProfiles: Bool = true, shortcuts: [CustomItemAction] = []) {
        self.isEnabled = isEnabled
        self.showsProfiles = showsProfiles
        self.shortcuts = shortcuts
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        showsProfiles = try container.decodeIfPresent(Bool.self, forKey: .showsProfiles) ?? true
        shortcuts = try container.decodeIfPresent([Lenient<CustomItemAction>].self, forKey: .shortcuts)?
            .compactMap(\.value) ?? []
    }

    /// The shortcuts that have something to open.
    var runnableShortcuts: [CustomItemAction] {
        shortcuts.filter(\.isComplete)
    }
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

    func addShortcut() {
        contents.shortcuts.append(CustomItemAction(kind: .app))
    }

    func removeShortcut(id: UUID) {
        contents.shortcuts.removeAll { $0.id == id }
    }

    func replaceShortcut(_ shortcut: CustomItemAction) {
        guard let index = contents.shortcuts.firstIndex(where: { $0.id == shortcut.id }) else { return }
        contents.shortcuts[index] = shortcut
    }
}
