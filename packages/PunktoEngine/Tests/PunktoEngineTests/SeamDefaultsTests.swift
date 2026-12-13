//
//  SeamDefaultsTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoEngine
import Testing

extension PunktoEngineTests {
    @Suite("The engine's defaults store and its registered values")
    @MainActor
    struct SeamDefaultsTests {
        @Test("A new store reads Punkto's registered values before anything is saved")
        func registeredValuesOnANewStore() throws {
            let scratch = try ScratchStore()
            #expect(Defaults.string(forKey: .newItemsSection) == "visible")
            #expect(Defaults.integer(forKey: .inputPauseThresholdMs) == 50)
            // Registered, not written: the suite itself stays empty.
            #expect(scratch.persisted.isEmpty)
        }

        @Test("A stored value wins over the registered one")
        func storedValueWins() throws {
            let scratch = try ScratchStore()
            Defaults.set("hidden", forKey: .newItemsSection)
            Defaults.set(120, forKey: .inputPauseThresholdMs)
            #expect(Defaults.string(forKey: .newItemsSection) == "hidden")
            #expect(Defaults.integer(forKey: .inputPauseThresholdMs) == 120)
            #expect(scratch.persisted["NewItemsSection"] as? String == "hidden")
        }

        @Test("Removing a stored value falls back to the registered one")
        func removalFallsBack() throws {
            let scratch = try ScratchStore()
            Defaults.set("hidden", forKey: .newItemsSection)
            Defaults.removeObject(forKey: .newItemsSection)
            #expect(Defaults.string(forKey: .newItemsSection) == "visible")
            #expect(scratch.persisted["NewItemsSection"] == nil)
        }

        @Test("Keys without a registered value read as unset")
        func unregisteredKeysReadUnset() throws {
            let scratch = try ScratchStore()
            withExtendedLifetime(scratch) {
                #expect(Defaults.object(forKey: .menuBarArrangementMode) == nil)
                #expect(!Defaults.bool(forKey: .debugSimulateNotch))
                #expect(Defaults.dictionary(forKey: .unresponsiveMenuBarItems) == nil)
                #expect(Defaults.data(forKey: .newItemsPlacementData) == nil)
            }
        }

        @Test("Swapping the store takes the engine's shared defaults along")
        func swappingTheStoreUpdatesTheEngine() throws {
            let scratch = try ScratchStore()
            #expect(Defaults.store === scratch.defaults)
            #expect(MenuBarEngineDefaults.store === scratch.defaults)
        }

        @Test("Writes go to the engine's suite under the same raw keys as Thaw")
        func writesUseThawsRawKeys() throws {
            let scratch = try ScratchStore()
            Defaults.set(true, forKey: .enableExperimentalRevealSystemExtras)
            #expect(scratch.persisted["EnableExperimentalRevealSystemExtras"] as? Bool == true)
            #expect(Defaults.Key.debugSimulateNotch.rawValue == "Thaw.debugSimulateNotch")
        }
    }
}
