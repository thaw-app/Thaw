//
//  MenuBarOverlayShapeDrawingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// A 20 point square drawn red in the middle of a clear 60 point bitmap, read back pixel by pixel.
@MainActor
@Suite("Menu bar shape drawing")
struct MenuBarOverlayShapeDrawingTests {
    private static let bounds = CGRect(x: 0, y: 0, width: 60, height: 60)
    private static let shape = CGRect(x: 20, y: 20, width: 20, height: 20)

    /// Neither a shadow nor a border, so each test turns on only what it checks.
    private static var plain: MenuBarAppearancePartialConfiguration {
        var configuration = MenuBarAppearancePartialConfiguration.defaultConfiguration
        configuration.hasShadow = false
        configuration.hasBorder = false
        configuration.borderColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        configuration.borderWidth = 2
        return configuration
    }

    private func draw(_ configuration: MenuBarAppearancePartialConfiguration, fills: Bool = true) throws -> NSBitmapImageRep {
        try bitmap { context in
            MenuBarOverlayShapeDrawing.draw(path: NSBezierPath(rect: Self.shape), in: Self.bounds, context: context, configuration: configuration) {
                guard fills else { return }
                NSColor.red.setFill()
                Self.bounds.fill()
            }
        }
    }

    private func bitmap(_ body: (NSGraphicsContext) -> Void) throws -> NSBitmapImageRep {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 60, pixelsHigh: 60, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        body(context)
        context.flushGraphics()
        return bitmap
    }

    private func alpha(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> CGFloat {
        bitmap.colorAt(x: x, y: y)?.alphaComponent ?? -1
    }

    private func isBorder(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
        guard let color = bitmap.colorAt(x: x, y: y) else { return false }
        return color.greenComponent > color.redComponent
    }

    @Test("The fill stays inside the shape")
    func fillIsClipped() throws {
        let bitmap = try draw(Self.plain)
        #expect(alpha(bitmap, 30, 30) == 1)
        #expect(alpha(bitmap, 21, 21) == 1)
        #expect(alpha(bitmap, 18, 30) == 0)
        #expect(alpha(bitmap, 30, 42) == 0)
        #expect(!isBorder(bitmap, 20, 30), "no border unless it is on")
    }

    @Test("The shadow falls only outside the shape, so a see-through fill isn't darkened")
    func shadowStaysOutside() throws {
        var configuration = Self.plain
        configuration.hasShadow = true
        let bitmap = try draw(configuration, fills: false)
        #expect(alpha(bitmap, 18, 30) > 0)
        #expect(alpha(bitmap, 30, 30) == 0)
        #expect(alpha(bitmap, 22, 22) == 0)
    }

    @Test("The border lines the inside of the shape at its full width")
    func borderIsInside() throws {
        var configuration = Self.plain
        configuration.hasBorder = true
        let bitmap = try draw(configuration)
        #expect(isBorder(bitmap, 20, 30) && isBorder(bitmap, 21, 30), "two points wide")
        #expect(!isBorder(bitmap, 23, 30))
        #expect(alpha(bitmap, 19, 30) == 0, "nothing outside")
        #expect((22 ..< 38).allSatisfy { isBorder(bitmap, $0, 20) }, "a solid line has no gaps")
    }

    @Test("A dashed border leaves gaps that show the fill")
    func dashedBorderHasGaps() throws {
        var configuration = Self.plain
        configuration.hasBorder = true
        configuration.borderStyle = .dashed
        let bitmap = try draw(configuration)
        let edge = (22 ..< 38).map { isBorder(bitmap, $0, 20) }
        #expect(edge.contains(true) && edge.contains(false))
    }

    /// Bitmap rows count from the top, so the shape's lower edge at y 20 is row 40.
    @Test("The background's border sits on its lower edge and its shadow below it, each only when on")
    func backgroundEdges() throws {
        var configuration = Self.plain
        configuration.backgroundHasShadow = false
        configuration.backgroundHasBorder = false
        configuration.backgroundBorderColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        configuration.backgroundBorderWidth = 2
        func edges() throws -> NSBitmapImageRep {
            try bitmap { _ in
                MenuBarOverlayShapeDrawing.drawBackgroundShadow(in: Self.shape, configuration: configuration)
                MenuBarOverlayShapeDrawing.drawBackgroundBorder(in: Self.shape, configuration: configuration)
            }
        }
        let off = try edges()
        #expect(alpha(off, 30, 39) == 0 && alpha(off, 30, 40) == 0)

        configuration.backgroundHasShadow = true
        configuration.backgroundHasBorder = true
        let on = try edges()
        #expect(isBorder(on, 30, 38) && isBorder(on, 30, 39))
        #expect(alpha(on, 30, 37) == 0)
        #expect(alpha(on, 30, 40) > alpha(on, 30, 43))
        #expect(alpha(on, 30, 46) == 0)
    }

    @Test("Glass draws no border of its own")
    func glassHasNoBorder() throws {
        var configuration = Self.plain
        configuration.hasBorder = true
        configuration.tintKind = .glass
        #expect(try !isBorder(draw(configuration), 20, 30))
    }
}
