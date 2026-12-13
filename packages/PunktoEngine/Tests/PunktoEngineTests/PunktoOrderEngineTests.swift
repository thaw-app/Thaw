//
//  PunktoOrderEngineTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
@testable import PunktoEngine
import Testing

extension PunktoEngineTests {
    @Suite("The engine's facade before start", .timeLimit(.minutes(1)))
    @MainActor
    struct PunktoOrderEngineTests {
        private func makeItem(_ bundleID: String, windowID: CGWindowID) -> MenuBarItem {
            MenuBarItem(
                tag: MenuBarItemTag(namespace: .string(bundleID), title: "Item"),
                windowID: windowID,
                ownerPID: 1,
                sourcePID: 1,
                bounds: CGRect(x: 0, y: 0, width: 22, height: 22),
                title: "Item",
                isOnScreen: true
            )
        }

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

        @Test("Before start, a restriction change holds no reorder back")
        func restrictionChangeWaitsForStart() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            engine.noteRestrictionChange()
            #expect(engine.state.itemManager.barSettling.hold(for: .layoutReorder) == nil)
        }

        @Test("Before start, a reveal refresh asks for no nudge")
        func revealRefreshWaitsForStart() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            // The reveal is still laying out, so a nudge asked for now would wait in the slot.
            engine.noteRevealHideTransition(active: true)
            engine.refreshLayoutAfterReveal()
            #expect(!engine.state.itemManager.barSettling.heldNudge.isRunning)
        }

        @Test("Without a section controller, a user's order is not committed")
        func setSectionOrderNeedsAController() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            let before = scratch.snapshot
            engine.setSectionOrder([makeItem("com.example.a", windowID: 1), makeItem("com.example.b", windowID: 2)], for: .hidden)
            #expect(scratch.snapshot == before)
            #expect(engine.loadSavedSectionOrder().isEmpty)
        }

        @Test("A drag end without a drag start is ignored")
        func unmatchedDragEndIsIgnored() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            engine.userDragEnded()
            #expect(engine.state.itemManager.lastUserMenuBarDragEnd == nil)
        }
    }
}
