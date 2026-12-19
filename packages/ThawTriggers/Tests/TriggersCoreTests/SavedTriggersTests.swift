//
//  SavedTriggersTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
import ThawModuleKit
import ThawModuleTestSupport
@testable import TriggersCore

@MainActor
@Suite("Thaw reads the rules the Triggers module saves")
struct SavedTriggersTests {
    private let suites = ScratchSuites(prefix: "SavedTriggersTests")

    @Test("A saved rule reads back with its app, items and switch")
    func roundTrip() throws {
        let store = try #require(suites.make())
        let manager = AppRunningTriggersManager(store: store)
        let rule = AppRunningTrigger(
            appBundleID: "test.chat",
            appName: "Chat",
            targets: [.init(id: "test.chat:Item", name: "Chat"), .init(id: "test.chat:Other", name: "Chat Calls")],
            isEnabled: false
        )
        #expect(manager.save(rule))

        #expect(AppRunningTriggersManager.storageKey == SavedTriggers.rulesKey)
        #expect(SavedTriggers.read(moduleDefaults: store) == .rules([
            SavedTriggers.Rule(
                appName: "Chat",
                targets: [.init(id: "test.chat:Item", name: "Chat"), .init(id: "test.chat:Other", name: "Chat Calls")],
                isEnabled: false
            ),
        ]))
    }

    @Test("Nothing saved reads as no rules, and a damaged save as unreadable")
    func emptyAndDamaged() throws {
        let store = try #require(suites.make())
        #expect(SavedTriggers.read(moduleDefaults: store) == .none)
        #expect(SavedTriggers.read(moduleDefaults: nil) == .none)

        store.set(Data("not json".utf8), forKey: SavedTriggers.rulesKey)
        #expect(SavedTriggers.read(moduleDefaults: store) == .unreadable)
        #expect(!AppRunningTriggersManager(store: store).canEdit, "the module also refuses it")
    }
}
