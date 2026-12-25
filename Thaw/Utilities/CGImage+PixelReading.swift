//
//  CGImage+PixelReading.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

extension CGImage {
    /// Draws the image into a premultiplied RGBA8 scratch bitmap and hands
    /// its bytes and row stride to body, or returns nil when the image has no
    /// area or the bitmap cannot be made. Scaled down to maximumWidth; index by
    /// bytesPerRow / 4 and bytes.count / bytesPerRow, not the image size.
    ///
    /// The bitmap memory is only valid inside body: a context keeps using
    /// the buffer it was given, so an escaping &array argument must not be
    /// what it gets.
    nonisolated func withPremultipliedRGBA8<Result>(
        maximumWidth: Int = .max,
        _ body: (_ bytes: UnsafeBufferPointer<UInt8>, _ bytesPerRow: Int) -> Result
    ) -> Result? {
        guard width > 0, height > 0, maximumWidth > 0 else { return nil }
        let drawnWidth = min(width, maximumWidth)
        let drawnHeight = drawnWidth == width
            ? height
            : max(1, Int((Double(height) * Double(drawnWidth) / Double(width)).rounded()))
        let bytesPerRow = drawnWidth * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * drawnHeight)
        return pixels.withUnsafeMutableBytes { buffer -> Result? in
            guard let base = buffer.baseAddress, let context = CGContext(
                data: base,
                width: drawnWidth,
                height: drawnHeight,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return nil
            }
            context.draw(self, in: CGRect(x: 0, y: 0, width: drawnWidth, height: drawnHeight))
            return body(UnsafeBufferPointer(buffer.bindMemory(to: UInt8.self)), bytesPerRow)
        }
    }

    /// Whether the crop's outermost ring of pixels is (near) fully opaque.
    ///
    /// Tells a window's transparent background from an opaque slab. Drawn
    /// through an alpha context so an image without alpha reads opaque.
    ///
    /// - Parameter minimumOpaqueShare: Share of ring pixels that must be
    ///   opaque, loose enough that an anti-aliased glyph edge touching the
    ///   ring does not flip it.
    nonisolated func hasOpaquePerimeter(minimumOpaqueShare: Double = 0.95) -> Bool {
        withPremultipliedRGBA8 { bytes, bytesPerRow -> Bool in
            let bytesPerPixel = 4
            var ringPixels = 0
            var opaquePixels = 0
            func visit(x: Int, y: Int) {
                ringPixels += 1
                if bytes[y * bytesPerRow + x * bytesPerPixel + 3] > 250 {
                    opaquePixels += 1
                }
            }
            for x in 0 ..< width {
                visit(x: x, y: 0)
                if height > 1 {
                    visit(x: x, y: height - 1)
                }
            }
            if height > 2 {
                for y in 1 ..< height - 1 {
                    visit(x: 0, y: y)
                    if width > 1 {
                        visit(x: width - 1, y: y)
                    }
                }
            }
            guard ringPixels > 0 else { return false }
            return Double(opaquePixels) / Double(ringPixels) >= minimumOpaqueShare
        } ?? false
    }

    /// Whether the image is a single-ink glyph, one grey ink on
    /// transparency, rather than a colour icon.
    ///
    /// A single-ink crop can be re-inked as a mask; colour icons must keep
    /// their pixels. Tests the share of vivid pixels rather than all-grey,
    /// because a thin glyph's tinted anti-aliased fringe can be half its pixels.
    ///
    /// - Parameters:
    ///   - vividChroma: Channel spread, in 0...1, above which a pixel counts
    ///     as vivid colour rather than a tinted edge.
    ///   - maximumVividShare: Share of visible pixels allowed to be vivid.
    ///   - maximumCoverage: Share of the crop a glyph may cover. More is a
    ///     backplate, such as Now Playing's translucent capsule.
    nonisolated func isSingleInkGlyph(
        vividChroma: Double = 0.3,
        maximumVividShare: Double = 0.02,
        maximumCoverage: Double = 0.75
    ) -> Bool {
        withPremultipliedRGBA8 { bytes, _ -> Bool in
            let bytesPerPixel = 4
            var visible = 0
            var covered = 0
            var vivid = 0
            for offset in stride(from: 0, to: bytes.count, by: bytesPerPixel) {
                let alpha = Double(bytes[offset + 3]) / 255
                if alpha >= 0.1 {
                    covered += 1
                }
                // Faint edge pixels carry too little colour to judge.
                guard alpha >= 0.5 else { continue }
                visible += 1
                let red = Double(bytes[offset]) / 255 / alpha
                let green = Double(bytes[offset + 1]) / 255 / alpha
                let blue = Double(bytes[offset + 2]) / 255 / alpha
                if max(red, green, blue) - min(red, green, blue) > vividChroma {
                    vivid += 1
                }
            }
            // Nothing to judge, or a filled tile rather than a glyph on transparency.
            guard visible > 0, Double(covered) / Double(width * height) <= maximumCoverage else {
                return false
            }
            return Double(vivid) / Double(visible) <= maximumVividShare
        } ?? false
    }
}
