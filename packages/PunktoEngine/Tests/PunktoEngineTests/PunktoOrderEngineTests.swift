//
//  PunktoOrderEngineTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoEngine
import Testing

extension PunktoEngineTests {
    @Suite("The engine's facade before start", .timeLimit(.minutes(1)))
    struct PunktoOrderEngineTests {
        private func makeEngine(_ scratch: ScratchStore) -> PunktoOrderEngine {
            PunktoOrderEngine(configuration: .init(
                ownBundleID: "org.thaw.punkto.tests",
                defaults: scratch.defaults
            ))
        }

        @Test("The engine uses the suite it was given")
        func usesTheGivenSuite() throws {
            let scratch = try ScratchStore(install: false)
            _ = makeEngine(scratch)
            #expect(Defaults.store === scratch.defaults)
        }

        @Test("Before start, a restriction change and a reveal refresh do nothing")
        func guardedCallsDoNothingBeforeStart() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            let before = scratch.snapshot
            engine.noteRestrictionChange()
            engine.refreshLayoutAfterReveal()
            #expect(scratch.snapshot == before)
            #expect(engine.loadSavedSectionOrder().isEmpty)
        }

        @Test("Without a section controller, a user's order is not committed")
        func setSectionOrderNeedsAController() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            let before = scratch.snapshot
            engine.setSectionOrder([], for: .hidden)
            #expect(scratch.snapshot == before)
        }

        @Test("A drag end without a drag start is ignored")
        func unmatchedDragEndIsIgnored() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            let before = scratch.snapshot
            engine.userDragEnded()
            #expect(scratch.snapshot == before)
        }
    }
}
