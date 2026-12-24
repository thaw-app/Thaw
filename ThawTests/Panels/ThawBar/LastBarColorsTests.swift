//
//  LastBarColorsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("The menu bar color kept across launches")
struct LastBarColorsTests {
    private let suites = ScratchSuites(prefix: "LastBarColorsTests")
    private let red = CGColor(srgbRed: 1, green: 0, blue: 0.2, alpha: 1)
    private let blue = CGColor(srgbRed: 0, green: 0.4, blue: 1, alpha: 1)

    private func components(_ color: CGColor?) -> [Int]? {
        color?.components?.map { Int(($0 * 255).rounded()) }
    }

    @Test("With nothing stored there is no color")
    func nothingStored() throws {
        let colors = try LastBarColors(defaults: #require(suites.make()))
        #expect(colors.color(for: 1) == nil)
    }

    @Test("A color is there again after a relaunch, each display with its own")
    func survivesRelaunch() throws {
        let defaults = try #require(suites.make())
        var colors = LastBarColors(defaults: defaults)
        colors.remember(red, for: 1)
        colors.remember(blue, for: 2)
        let relaunched = LastBarColors(defaults: defaults)
        #expect(components(relaunched.color(for: 1)) == [255, 0, 51, 255])
        #expect(components(relaunched.color(for: 2)) == [0, 102, 255, 255])
        #expect(relaunched.color(for: 3) == nil)
    }

    @Test("A sample that failed keeps the color from before")
    func nilIsIgnored() throws {
        var colors = try LastBarColors(defaults: #require(suites.make()))
        colors.remember(nil, for: 1)
        #expect(colors.color(for: 1) == nil)
        colors.remember(red, for: 1)
        colors.remember(nil, for: 1)
        #expect(components(colors.color(for: 1)) == [255, 0, 51, 255])
    }
}
