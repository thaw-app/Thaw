//
//  MenuBarEngineDefaultsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("The menu bar engine keeps its state in the store it is given", .scratchDefaults)
struct MenuBarEngineDefaultsTests {
    private let suites = ScratchSuites(prefix: "MenuBarEngineDefaultsTests")
    private static let pinnedKey = "MenuBarItemManager.pinnedHiddenBundleIDs"

    @Test("Pointing Thaw's settings somewhere new takes the engine along")
    func followsThawSettings() {
        #expect(MenuBarEngineDefaults.store === Defaults.store)
    }

    @Test("What one manager saves, the next loads from the same store, and Thaw's settings stay untouched")
    func savesAndLoadsThroughTheGivenStore() throws {
        let store = try #require(suites.make())
        let previous = MenuBarEngineDefaults.store
        MenuBarEngineDefaults.store = store
        defer { MenuBarEngineDefaults.store = previous }

        let saving = MenuBarItemManager()
        saving.pinnedHiddenBundleIDs = ["com.example.pinned"]
        saving.persistPinnedBundleIDs()
        saving.savedSectionOrder = ["visible": ["com.example.app:Item-0"]]
        saving.persistSavedSectionOrder()

        let loading = MenuBarItemManager()
        loading.loadPinnedBundleIDs()
        loading.loadSavedSectionOrder()

        #expect(loading.pinnedHiddenBundleIDs == ["com.example.pinned"])
        #expect(loading.savedSectionOrder == saving.savedSectionOrder)
        #expect(store.array(forKey: Self.pinnedKey) as? [String] == ["com.example.pinned"])
        #expect(Defaults.store.object(forKey: Self.pinnedKey) == nil)
        #expect(Defaults.store.object(forKey: SavedSectionOrderDefaults.key) == nil)
    }
}
