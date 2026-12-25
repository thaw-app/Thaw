//
//  EditPictureRunRulesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("Edit pictures: when to stop, and what to put back")
struct EditPictureRunRulesTests {
    private let listed = "com.example.one:a"
    private let gone = "com.example.one:b"

    private func reading(arrowUp: Bool = false) -> EditPictureTargets.Reading {
        .init(listed: [listed], drawnApps: ["com.example.one"], fullyDrawnApps: ["com.example.one"], arrowUp: arrowUp)
    }

    @Test("An item its app no longer lists is waited for only until the app has settled")
    func goneItemIsGivenUp() {
        let start = ContinuousClock.now
        var tally = EditPictureTargets.Tally()
        tally.note(reading(), targets: [gone], pictured: [], at: start)
        #expect(tally.waiting(targets: [gone], pictured: []) == [gone])
        tally.note(reading(), targets: [gone], pictured: [], at: start + .seconds(6))
        #expect(tally.waiting(targets: [gone], pictured: []).isEmpty)
    }

    @Test("With the arrow up it may be behind it, so it is still waited for")
    func arrowKeepsWaiting() {
        let start = ContinuousClock.now
        var tally = EditPictureTargets.Tally()
        for look in 0 ..< 4 {
            tally.note(reading(arrowUp: true), targets: [gone], pictured: [], at: start + .seconds(3 * look))
        }
        #expect(tally.waiting(targets: [gone], pictured: []) == [gone])
        #expect(tally.waiting(targets: [gone], pictured: [gone]).isEmpty)
    }

    @Test("An item drawn all along whose picture never comes is given up as well")
    func unreadableItemIsGivenUp() {
        let start = ContinuousClock.now
        var tally = EditPictureTargets.Tally()
        for look in 0 ..< EditPictureTargets.Tally.unreadableLimit {
            tally.note(reading(), targets: [listed], pictured: [], at: start + .seconds(3 * look))
        }
        #expect(tally.waiting(targets: [listed], pictured: []).isEmpty)
    }

    @Test("An app that never draws is given up after a few seconds, and an arrow that is up starts the wait over")
    func undrawnAppIsGivenUp() {
        let start = ContinuousClock.now
        let off = "com.example.off:a"
        func undrawn(arrowUp: Bool = false) -> EditPictureTargets.Reading {
            .init(listed: [listed, off], drawnApps: ["com.example.one"], fullyDrawnApps: ["com.example.one"], arrowUp: arrowUp)
        }
        var tally = EditPictureTargets.Tally()
        tally.note(undrawn(), targets: [off], pictured: [], at: start)
        tally.note(undrawn(arrowUp: true), targets: [off], pictured: [], at: start + .seconds(3))
        tally.note(undrawn(), targets: [off], pictured: [], at: start + .seconds(4))
        tally.note(undrawn(), targets: [off], pictured: [], at: start + .seconds(6))
        #expect(tally.waiting(targets: [off], pictured: []) == [off])
        #expect(tally.failed(targets: [off], pictured: [], ranToEnd: false).isEmpty)
        tally.note(undrawn(), targets: [off], pictured: [], at: start + .seconds(9))
        #expect(tally.waiting(targets: [off], pictured: []).isEmpty)
        #expect(tally.failed(targets: [off], pictured: [], ranToEnd: false) == [off])
    }

    @Test("A run to the end fails what it still waited for, unless it never read the bar")
    func whatFails() {
        var tally = EditPictureTargets.Tally()
        tally.note(nil, targets: [gone], pictured: [])
        #expect(tally.failed(targets: [gone], pictured: [], ranToEnd: true).isEmpty)
        tally.note(reading(arrowUp: true), targets: [gone, listed], pictured: [listed])
        #expect(tally.failed(targets: [gone, listed], pictured: [listed], ranToEnd: true) == [gone])
        #expect(tally.failed(targets: [gone, listed], pictured: [listed], ranToEnd: false).isEmpty)
    }

    @Test("An app overflow had switched off fails only once it has drawn")
    func switchedOffAppIsTriedAgain() {
        let start = ContinuousClock.now
        let slow = "com.example.slow:a"
        var tally = EditPictureTargets.Tally()
        for seconds in [0, 6, 12] {
            tally.note(reading(), targets: [slow, gone], pictured: [], at: start + .seconds(seconds))
        }
        func failed(ranToEnd: Bool) -> Set<String> {
            tally.failed(targets: [slow, gone], pictured: [], ranToEnd: ranToEnd, switchedOffApps: ["com.example.slow", "com.example.one"])
        }
        #expect(failed(ranToEnd: false) == [gone])
        #expect(failed(ranToEnd: true) == [gone])
    }

    @MainActor
    @Test("What failed without being drawn is tried again once its app draws, and what was drawn is not")
    func drawnAppIsTriedAgain() {
        let run = EditPictureRun()
        let undrawn = "com.example.off:a"
        run.noteFailed([undrawn, gone], undrawn: [undrawn])
        run.noteDrawn(apps: ["com.example.one"])
        #expect(run.failed == [undrawn, gone])
        run.noteDrawn(apps: ["com.example.one", "com.example.off"])
        #expect(run.failed == [gone])
    }

    @MainActor
    @Test("The next Edit does not try again what a run gave up on")
    func failedTargetsAreRemembered() {
        let world = LayoutEditorWorld()
        let item = LayoutEditorWorld.item("Undrawn")
        world.seat([item])
        // Set only by performSetup(with:), which these tests leave out.
        world.appState.imageCache.appState = world.appState
        let cache = world.appState.imageCache
        #expect(cache.visibleKeysMissingPictures() == [item.canonicalIdentifier])
        world.appState.itemManager.editPictureRun.noteFailed([item.canonicalIdentifier])
        #expect(cache.visibleKeysMissingPictures().isEmpty)
    }

    @Test("What was hidden comes back as it was, less the room handed back and plus the room made meanwhile")
    func restored() {
        let saved: Set = ["com.example.one:a", "com.example.two:a"]
        #expect(EditPictureTargets.restored(saved, roomAtStart: [], roomNow: []) == saved)
        #expect(EditPictureTargets.restored(saved, roomAtStart: ["com.example.one:a"], roomNow: []) == ["com.example.two:a"])
        #expect(EditPictureTargets.restored(saved, roomAtStart: [], roomNow: ["com.example.three:a"]) == saved.union(["com.example.three:a"]))
    }

    @Test("A pass that chose anew since is not overruled, and pictures stop when nobody else holds the edit")
    func newerChoice() {
        let start = ContinuousClock.now
        func keeps(passNow: ContinuousClock.Instant?, current: Set<String>) -> Bool {
            EditPictureTargets.keepsNewerChoice(passAtStart: start, passNow: passNow, lastWritten: ["com.example.one:a"], current: current)
        }
        #expect(keeps(passNow: start + .seconds(1), current: []))
        #expect(!keeps(passNow: start + .seconds(1), current: ["com.example.one:a"]))
        #expect(!keeps(passNow: start, current: []))
        #expect(EditPictureTargets.isStillWanted(holders: 2))
        #expect(!EditPictureTargets.isStillWanted(holders: 1))
    }
}
