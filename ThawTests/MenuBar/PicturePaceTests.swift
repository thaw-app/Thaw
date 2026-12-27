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

    @Test("They start again when they were cut short, under Native hiding only")
    func startAgain() {
        #expect(PicturePace.startAgain(wasCutShort: true, isNativeHiding: true))
        #expect(!PicturePace.startAgain(wasCutShort: false, isNativeHiding: true))
        #expect(!PicturePace.startAgain(wasCutShort: true, isNativeHiding: false))
    }

    @Test("An app photographed less than a minute ago is not shown for another picture")
    func freshPictures() {
        let start = ContinuousClock.now
        var taken = PicturePace.Taken()
        #expect(taken.isDue("one", at: start))
        taken.note("one", at: start)
        #expect(!taken.isDue("one", at: start + PicturePace.freshFor - .nanoseconds(1)))
        #expect(taken.isDue("one", at: start + PicturePace.freshFor))
        #expect(taken.isDue("two", at: start))
    }

    @Test("An open Thaw Bar waits for its oldest picture, and never tries again without a pause")
    func renewalWait() {
        let start = ContinuousClock.now
        var taken = PicturePace.Taken()
        #expect(taken.wait(for: ["one"], at: start) == nil)
        taken.note("one", at: start)
        taken.note("two", at: start + .seconds(20))
        #expect(taken.wait(for: ["one", "two"], at: start + .seconds(20)) == .seconds(40))
        #expect(taken.wait(for: ["two"], at: start + .seconds(20)) == PicturePace.freshFor)
        #expect(taken.wait(for: ["one"], at: start + .seconds(300)) == PicturePace.Taken.shortestWait)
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
