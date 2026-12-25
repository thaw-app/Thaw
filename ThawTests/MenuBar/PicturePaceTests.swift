//
//  PicturePaceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@Suite("How often live pictures are tried for")
struct PicturePaceTests {
    @Test("They are never given up, only tried less often")
    func retryDelay() {
        #expect(PicturePace.retryDelay(afterTries: 1) == .milliseconds(500))
        #expect(PicturePace.retryDelay(afterTries: PicturePace.quickTries) == .milliseconds(500))
        #expect(PicturePace.retryDelay(afterTries: PicturePace.quickTries + 1) == .seconds(5))
    }

    @Test("None are taken while nobody sees the bar")
    func watched() {
        #expect(PicturePace.isWatched(mayRunIdleWork: true, isScreenLocked: false))
        #expect(!PicturePace.isWatched(mayRunIdleWork: true, isScreenLocked: true))
        #expect(!PicturePace.isWatched(mayRunIdleWork: false, isScreenLocked: false))
    }

    @Test("They start again when they refresh or were cut short, under Native hiding only")
    func startAgain() {
        #expect(PicturePace.startAgain(refreshes: true, wasCutShort: false, isNativeHiding: true))
        #expect(PicturePace.startAgain(refreshes: false, wasCutShort: true, isNativeHiding: true))
        #expect(!PicturePace.startAgain(refreshes: false, wasCutShort: false, isNativeHiding: true))
        #expect(!PicturePace.startAgain(refreshes: true, wasCutShort: true, isNativeHiding: false))
    }

    @Test("Once pictures stop changing they come 2 seconds apart, and no faster than the refresh setting")
    func pausesWhenQuiet() {
        let quiet = PicturePace.quietRounds
        #expect(PicturePace.pauses(unchanged: quiet - 1, pause: 0.5) == 1)
        #expect(PicturePace.pauses(unchanged: quiet, pause: 0.5) == 4)
        #expect(PicturePace.pauses(unchanged: quiet, pause: 5) == 1)
    }

    @Test("Apps that take turns slow down once each has been quiet, and one that changes brings the pace back")
    func quietAcrossTurns() {
        var quiet = PicturePace.Quiet(apps: ["one", "two", "gone"])
        func takeTurn(_ app: String) {
            for _ in 0 ..< 3 { quiet.note(app, isUnchanged: true) }
        }
        for _ in 0 ..< 4 { takeTurn("one") }
        for _ in 0 ..< 3 { takeTurn("two") }
        quiet.drop("gone")
        #expect(quiet.rounds == PicturePace.quietRounds - 1)
        takeTurn("two")
        #expect(quiet.rounds >= PicturePace.quietRounds)
        quiet.note("one", isUnchanged: false)
        #expect(quiet.rounds == 0)
    }

    @Test("Two pictures are the same when their pixels are, also when one was cropped from a larger one")
    func samePicture() throws {
        let ink = CGRect(x: 0, y: 0, width: 4, height: 4)
        let small = try ItemsFixture.image(width: 8, height: 4, ink: ink)
        let large = try ItemsFixture.image(width: 16, height: 4, ink: ink)
        let cropped = try #require(large.cropping(to: CGRect(x: 0, y: 0, width: 8, height: 4)))
        let blank = try ItemsFixture.image(width: 8, height: 4, color: nil)
        #expect(PictureComparison.isSame(small, cropped))
        #expect(!PictureComparison.isSame(small, blank))
        #expect(!PictureComparison.isSame(small, large))
    }
}
