//
//  BarBackgroundTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("The menu bar without its items")
struct BarBackgroundTests {
    /// One row of greys.
    private func row(_ values: [UInt8]) -> BarBackground.Pixels {
        BarBackground.Pixels(width: values.count, height: 1, bytes: values.flatMap { [$0, $0, $0, 255] })
    }

    private func greys(_ pixels: BarBackground.Pixels?) -> [UInt8]? {
        pixels.map { pixels in stride(from: 0, to: pixels.bytes.count, by: 4).map { pixels.bytes[$0] } }
    }

    @Test("An item is filled in from both sides, so a gradient goes on through it")
    func filled() {
        #expect(greys(BarBackground.cleared(row([10, 20, 255, 0, 255, 60, 70]), of: [2 ..< 5])) == [10, 20, 30, 40, 50, 60, 70])
        #expect(BarBackground.cleared(row([10, 255, 20]), of: [1 ..< 2])?.bytes[7] == 255)
    }

    @Test("At an end only one side is known, and items that touch count as one")
    func ends() {
        #expect(greys(BarBackground.cleared(row([255, 255, 30, 40]), of: [-5 ..< 2])) == [30, 30, 30, 40])
        #expect(greys(BarBackground.cleared(row([10, 20, 255, 255]), of: [2 ..< 3, 3 ..< 9])) == [10, 20, 20, 20])
        #expect(BarBackground.cleared(row([255, 255]), of: [0 ..< 2]) == nil)
    }

    @Test("An item pictured on a lighter part of the bar gets the background of its own place")
    func matched() {
        let live = row([60, 60, 200, 66, 66]), still = row([40, 41, 255, 43, 44])
        #expect(greys(BarBackground.matched(live, to: still)) == [40, 40, 179, 45, 44])
        // Edges that are no background, or another size, leave it alone.
        #expect(greys(BarBackground.matched(live, to: row([200, 0, 0, 0, 44]))) == [60, 60, 200, 66, 66])
        #expect(greys(BarBackground.matched(live, to: row([1, 2]))) == [60, 60, 200, 66, 66])
    }

    @Test("What is still above the display's edge continues the first row in sight")
    func above() {
        let pixels = BarBackground.extended(row([10, 20]), above: 2)
        #expect(pixels.height == 3)
        #expect(greys(pixels) == [10, 20, 10, 20, 10, 20])
        #expect(BarBackground.extended(row([10]), above: 0).height == 1)
    }

    @Test("Pixels survive the way through an image")
    func roundTrip() throws {
        let image = try #require(row([10, 120, 250]).image)
        #expect(greys(BarBackground.Pixels(image)) == [10, 120, 250])
    }
}
