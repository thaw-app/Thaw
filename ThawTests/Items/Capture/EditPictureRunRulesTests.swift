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
