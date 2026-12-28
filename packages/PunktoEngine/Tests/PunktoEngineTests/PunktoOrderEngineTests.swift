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

        @Test("Stopping cancels a pending post-drag membership read")
        func stopCancelsPendingMembershipRead() async throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            // The real drag-end path schedules the membership read after the settle delay.
            let manager = engine.state.itemManager
            manager.noteUserMenuBarDragEnded()
            let pending = try #require(manager.manualMembershipTask)
            defer { pending.cancel() }
            #expect(!pending.isCancelled)
            await engine.stop()
            #expect(pending.isCancelled)
        }

        @Test("Quit preparation cancels queued work from a completed drag")
        func quitPreparationCancelsDragWork() async throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            let manager = engine.state.itemManager
            defer { engine.prepareForQuit() }

            engine.userDragBegan()
            engine.userDragEnded()
            let membership = try #require(manager.manualMembershipTask)
            let cache = try #require(engine.postDragCacheTask)
            let normalization = try #require(manager.structuralNormalizationTask)
            let dragEnd = manager.lastUserMenuBarDragEnd
            #expect(manager.repairs.ledger.causesWaiting(for: .structuralNormalization).contains(.userDragEnded))

            engine.prepareForQuit()
            #expect(membership.isCancelled)
            #expect(cache.isCancelled)
            #expect(normalization.isCancelled)
            #expect(manager.repairs.ledger.causesWaiting(for: .structuralNormalization).isEmpty)
            await membership.value
            await cache.value
            await normalization.value

            engine.userDragBegan()
            #expect(!engine.state.isDraggingMenuBarItem)
            engine.userDragEnded()
            #expect(manager.lastUserMenuBarDragEnd == dragEnd)
            #expect(manager.manualMembershipTask?.isCancelled == true)
            #expect(manager.structuralNormalizationTask?.isCancelled == true)
            #expect(engine.postDragCacheTask == nil)
            await engine.stop()
        }

        @Test("The engine doesn't start once quitting began")
        func startAfterQuitPreparation() async throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            engine.prepareForQuit()
            await engine.start()
            #expect(!engine.state.itemManager.isStarted)
            #expect(engine.state.itemManager.initialCacheTask == nil)
        }

        @Test("Quit preparation preserves an active drag hold")
        func quitPreparationIgnoresDragEvents() throws {
            let scratch = try ScratchStore(install: false)
            let engine = makeEngine(scratch)
            engine.userDragBegan()
            engine.prepareForQuit()
            engine.userDragEnded()
            engine.userDragBegan()
            #expect(engine.state.isDraggingMenuBarItem)
            #expect(engine.state.itemManager.manualMembershipTask == nil)
            #expect(engine.postDragCacheTask == nil)
            #expect(engine.state.itemManager.structuralNormalizationTask == nil)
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
