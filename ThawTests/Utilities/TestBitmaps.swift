//
//  TestBitmaps.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing

extension NSBitmapImageRep {
    /// A transparent RGBA bitmap of the given pixel size, eight bits a sample.
    static func rgba(width: Int, height: Int) -> NSBitmapImageRep? {
        NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )
    }
}

/// Images drawn and read back by tests that measure what an image draws.
@MainActor
enum TestImages {
    /// A PNG of the given pixel size, filled opaque in color.
    static func png(width: Int, height: Int, color: NSColor = .red) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep.rgba(width: width, height: height))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        color.setFill()
        CGRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    /// Image drawn at 2x into a transparent bitmap of at least one pixel a side.
    static func bitmap(of image: NSImage) throws -> NSBitmapImageRep {
        let width = max(1, Int(image.size.width * 2))
        let height = max(1, Int(image.size.height * 2))
        let bitmap = try #require(NSBitmapImageRep.rgba(width: width, height: height))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    /// The colour of image at point, in image points from the bottom-leading corner, drawn at 2x.
    static func color(of image: NSImage, at point: CGPoint) throws -> NSColor {
        let bitmap = try bitmap(of: image)
        return try #require(bitmap.colorAt(x: Int(point.x * 2), y: bitmap.pixelsHigh - Int(point.y * 2)))
    }
}
