//
//  AutomaticHiddenItemCaptureTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Automatic hidden item capture")
struct AutomaticHiddenItemCaptureTests {
    /// The app as the automatic capture reads it, past the launch delay and left alone, and what it did.
    @MainActor
    private final class World {
        var isEnabled = true
        var needing: Set<String> = ["a"]
        /// Pictures a load brings in, so their items stop needing one.
        var savedOnDisk: Set<String> = []
        /// Items a pass photographs.
        var photographed: Set<String> = ["a"]
        var secondsSinceInput: TimeInterval = 600
        var isMenuOpen = false
        var isScreenShared = false
        var now = ContinuousClock.now
        /// Runs inside the pass, before it photographs anything.
        var duringPass: @MainActor () async -> Void = {}

        var loads = 0
        var releases = 0
        var passes = 0
        var isTimerArmed = false

        private(set) lazy var capture = AutomaticHiddenItemCapture(environment: .init(
            isEnabled: { self.isEnabled },
            usesAppIcons: { false },
            mayReveal: { true },
            itemsNeedingPictures: { self.needing },
            displaysAwake: { true },
            isCaptureRunning: { false },
            isScreenLocked: { false },
            isPanelOpen: { false },
            isZenModeActive: { false },
            isMenuBarHidden: { false },
            isMenuBarFull: { false },
            secondsSinceInput: { self.secondsSinceInput },
            isMenuOpen: { self.isMenuOpen },
            isScreenShared: { self.isScreenShared },
            loadSavedPictures: {
                self.loads += 1
                self.needing.subtract(self.savedOnDisk)
            },
            capture: {
                self.passes += 1
                await self.duringPass()
                guard !Task.isCancelled else { return }
                self.needing.subtract(self.photographed)
            },
            releasePictures: { self.releases += 1 },
            now: { self.now },
            repeating: { _ in
                self.isTimerArmed = true
                return AnyCancellable { self.isTimerArmed = false }
            },
            inputPollInterval: .milliseconds(1)
        ))

        /// A world whose launch delay is over.
        static func started() -> World {
            let world = World()
            _ = world.capture
            world.now += AutomaticCaptureRules.startDelay
            return world
        }
    }

    @Test("It waits for nothing while the setting is off or no picture is missing")
    func staysIdleWithoutWork() async {
        let off = World.started()
        off.isEnabled = false
        off.capture.noteChange()
        #expect(!off.isTimerArmed)

        let pictured = World.started()
        pictured.needing = []
        pictured.capture.noteChange()
        await pictured.capture.tick()
        #expect(!pictured.isTimerArmed && pictured.passes == 0 && pictured.loads == 0)
    }

    @Test("It waits for a quiet moment, takes the missing picture once and stops waiting")
    func capturesWhenQuiet() async {
        let world = World.started()
        world.secondsSinceInput = 1
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.isTimerArmed && world.passes == 0, "someone is at the Mac")

        world.secondsSinceInput = AutomaticCaptureRules.quietInterval
        await world.capture.tick()
        #expect(world.passes == 1 && world.needing.isEmpty)
        #expect(world.loads == 1 && world.releases == 1)
        #expect(!world.isTimerArmed, "nothing is left to wait for")
    }

    @Test("A picture saved by an earlier run is loaded, not taken again")
    func savedPicturesSpareThePass() async {
        let world = World.started()
        world.savedOnDisk = ["a"]
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.loads == 1 && world.passes == 0 && world.releases == 1)
        #expect(!world.isTimerArmed)
    }

    @Test("An item no pass could photograph is tried once, until the setting is turned on again")
    func triesEachItemOnce() async {
        let world = World.started()
        world.photographed = []
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.passes == 1 && !world.isTimerArmed)

        world.now += AutomaticCaptureRules.spacing
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.passes == 1)

        world.capture.forgetTries()
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.passes == 2)
    }

    @Test("Passes keep their distance, so a new item waits for the next one")
    func spacesPasses() async {
        let world = World.started()
        world.capture.noteChange()
        await world.capture.tick()

        world.needing = ["b"]
        world.photographed = ["b"]
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.passes == 1 && world.isTimerArmed)

        world.now += AutomaticCaptureRules.spacing
        await world.capture.tick()
        #expect(world.passes == 2)
    }

    @Test("Input during a pass ends it and leaves its items due")
    func inputEndsThePass() async {
        let world = World.started()
        world.duringPass = {
            world.now += .seconds(1)
            world.secondsSinceInput = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1))
            }
        }
        world.capture.noteChange()
        await world.capture.tick()
        #expect(world.passes == 1 && world.needing == ["a"])
        #expect(world.isTimerArmed, "the item is still due")

        world.duringPass = {}
        world.secondsSinceInput = 600
        world.now += AutomaticCaptureRules.spacing
        await world.capture.tick()
        #expect(world.passes == 2 && world.needing.isEmpty)
    }

    @Test("An open menu or a shared screen holds the pass without spending the try")
    func lastLooksHoldThePass() async {
        let world = World.started()
        world.isMenuOpen = true
        world.capture.noteChange()
        await world.capture.tick()
        world.isMenuOpen = false
        world.isScreenShared = true
        await world.capture.tick()
        #expect(world.passes == 0 && world.loads == 0 && world.isTimerArmed)

        world.isScreenShared = false
        await world.capture.tick()
        #expect(world.passes == 1)
    }
}

@MainActor
@Suite("Automatic hidden item capture over the app", .serialized, .scratchDefaults)
struct AutomaticCaptureWiringTests {
    @Test("It reads the setting, the app-icon preference and the open Thaw Bar from the app")
    func readsTheApp() {
        let appState = LayoutEditorWorld().appState
        let environment = appState.imageCache.automaticCaptureEnvironment(for: appState)
        #expect(!environment.isEnabled() && !environment.usesAppIcons())
        appState.settings.layout.captureHiddenItemsAutomatically = true
        appState.settings.layout.alwaysUseAppIconForMenuBarItems = true
        #expect(environment.isEnabled() && environment.usesAppIcons())

        #expect(!environment.isPanelOpen())
        appState.navigationState.isThawBarPresented = true
        #expect(environment.isPanelOpen())
        appState.navigationState.isThawBarPresented = false

        #expect(environment.itemsNeedingPictures().isEmpty)
        #expect(!environment.isCaptureRunning() && !environment.isZenModeActive())
        #expect(!environment.isMenuBarHidden() && !environment.isMenuBarFull())
        #expect(environment.secondsSinceInput() >= 0)
    }
}
