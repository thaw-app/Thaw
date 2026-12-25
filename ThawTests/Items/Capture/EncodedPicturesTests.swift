//
//  EncodedPicturesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Testing
@testable import Thaw

@Suite("PNG data kept between saves")
@MainActor
struct EncodedPicturesTests {
    @Test("Only a new picture is encoded, and a dropped one is encoded again")
    func encodesChangesOnly() throws {
        let (first, second) = try (MenuBarItemGlyphCapture.sample(width: 20).cgImage, MenuBarItemGlyphCapture.sample(width: 30).cgImage)
        var pictures = EncodedPictures()
        var encoded = [Int]()
        let encode: (CGImage) -> Data? = { encoded.append($0.width); return Data([UInt8($0.width)]) }

        #expect(pictures.png(of: first, for: "a", encode: encode) == Data([20]))
        #expect(pictures.png(of: first, for: "a", encode: encode) == Data([20]))
        #expect(encoded == [20])
        #expect(pictures.png(of: second, for: "a", encode: encode) == Data([30]))
        #expect(encoded == [20, 30])

        pictures.keepOnly([])
        #expect(pictures.png(of: second, for: "a", encode: encode) == Data([30]))
        #expect(encoded == [20, 30, 30])
        #expect(pictures.png(of: first, for: "b") { _ in nil } == nil)
    }
}
