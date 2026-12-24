//
//  HostingWindowOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawCapture

/// The two windows MenuBarAgent has while the bar is hidden, Dec 22, 20:49: 2988 with the items, 15580 empty.
@Suite("Which window holds the items")
struct HostingWindowOrderTests {
    @Test("The one at the bar's level comes before a newer one above it, and among those the newest")
    func order() {
        #expect(ScreenCapture.hostingOrder([(15580, 25), (2988, 24)]) == [2988, 15580])
        #expect(ScreenCapture.hostingOrder([(2988, 24), (15671, 24), (9, 25)]) == [15671, 2988, 9])
        #expect(ScreenCapture.hostingOrder([]).isEmpty)
    }

    @Test("An empty picture is told from one with a single faint glyph")
    func ink() throws {
        func picture(_ fill: CGRect?) throws -> CGImage {
            let context = try #require(CGContext(
                data: nil,
                width: 400,
                height: 66,
                bitsPerComponent: 8,
                bytesPerRow: 1600,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.3))
            if let fill { context.fill(fill) }
            return try #require(context.makeImage())
        }
        #expect(try !ScreenCapture.hasInk(picture(nil)))
        #expect(try ScreenCapture.hasInk(picture(CGRect(x: 300, y: 20, width: 6, height: 6))))
    }
}
