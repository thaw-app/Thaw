//
//  CGImage+ImageProcessing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension CGImage {
    // MARK: Average Color

    /// Returns roughly the average color of the image.
    ///
    /// The image is scaled down to at most 10×10 pixels before its pixels are
    /// summed, so the result is an approximation, cheap enough to recompute
    /// whenever the image changes.
    ///
    /// - Parameters:
    ///   - colorSpace: An RGB color space to average in, which is also the
    ///     color space of the returned color. Ignored unless it is an RGB
    ///     space, in which case a suitable space is chosen automatically.
    ///   - alphaThreshold: Pixels whose alpha component falls below this value
    ///     are left out of the average entirely.
    ///   - option: Adjustments to how the average is computed.
    ///
    /// - Returns: The average color, or nil if the image could not be read.
    nonisolated func averageColor(using colorSpace: CGColorSpace? = nil, alphaThreshold: CGFloat = 0.5, option: ColorAveragingOption = []) -> CGColor? {
        let space = averagingColorSpace(preferring: colorSpace)

        // Sampling a handful of pixels is close enough, and far cheaper.
        let sampleWidth = min(width, 10)
        let sampleHeight = min(height, 10)

        guard let pixels = downsampledPixels(width: sampleWidth, height: sampleHeight, in: space) else {
            return nil
        }

        // Components arrive as bytes, so the threshold is lifted onto the same
        // 0...255 scale rather than the components being pushed down onto its.
        let minimumAlpha = UInt64((alphaThreshold.clamped(to: 0 ... 1) * 255).rounded(.toNearestOrAwayFromZero))

        var sampleCount = UInt64(sampleWidth * sampleHeight)
        var sums = (red: UInt64(0), green: UInt64(0), blue: UInt64(0), alpha: UInt64(0))

        for pixel in pixels {
            let (alpha, red, green, blue) = Self.unpackARGB(pixel)
            guard alpha >= minimumAlpha else {
                sampleCount -= 1 // Too faint to count towards the average.
                continue
            }
            sums.red += red
            sums.green += green
            sums.blue += blue
            sums.alpha += alpha
        }

        guard sampleCount > 0 else {
            return nil // Every pixel fell below the alpha threshold.
        }

        // Every sum totals byte-sized components, so scaling the pixel count up
        // by 255 lands the quotients straight in the 0...1 range CGColor wants.
        let divisor = CGFloat(sampleCount * 255)
        func normalized(_ sum: UInt64) -> CGFloat {
            CGFloat(sum) / divisor
        }
        var components = [
            normalized(sums.red),
            normalized(sums.green),
            normalized(sums.blue),
            option.contains(.ignoreAlpha) ? 1 : normalized(sums.alpha),
        ]

        return CGColor(colorSpace: space, components: &components)
    }

    /// Draws the image into a scratch bitmap of the given size and hands back
    /// its pixels, one packed ARGB word each.
    private nonisolated func downsampledPixels(width: Int, height: Int, in colorSpace: CGColorSpace) -> [UInt32]? {
        guard width > 0, height > 0 else {
            return nil
        }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(alpha: .premultipliedFirst, byteOrder: .order32Little)
            ) else {
                return false
            }
            context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? pixels : nil
    }

    /// Picks the RGB color space to average in: the caller's choice if it is an
    /// RGB space, otherwise the image's own, otherwise Display P3.
    private nonisolated func averagingColorSpace(preferring requested: CGColorSpace?) -> CGColorSpace {
        for candidate in [requested, colorSpace] {
            if let candidate, candidate.model == .rgb {
                return candidate
            }
        }
        return CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
    }

    /// Splits a packed ARGB word into its four byte-sized channels, each
    /// widened to UInt64 so they can be summed without overflow.
    private static nonisolated func unpackARGB(_ pixel: UInt32) -> (alpha: UInt64, red: UInt64, green: UInt64, blue: UInt64) {
        (
            alpha: UInt64(pixel >> 24 & 0xFF),
            red: UInt64(pixel >> 16 & 0xFF),
            green: UInt64(pixel >> 8 & 0xFF),
            blue: UInt64(pixel & 0xFF)
        )
    }

    // MARK: Trimming Transparency

    /// A bounds-validated, read-only view over the alpha channel of
    /// row-major pixel data.
    ///
    /// The failable initializer bounds-checks the geometry so scans cannot
    /// read out of bounds. Must not outlive the memory it wraps.
    private nonisolated struct AlphaChannelView {
        private let bytes: UnsafeRawBufferPointer
        private let rowStride: Int
        private let pixelStride: Int
        private let alphaOffset: Int

        /// The byte value above which a pixel counts as opaque.
        private let threshold: UInt8

        /// The image width, in pixels.
        let width: Int

        /// The image height, in pixels.
        let height: Int

        /// Creates a view if every alpha byte addressed by the given
        /// geometry lies within bytes.
        ///
        /// - Parameters:
        ///   - bytes: The pixel data.
        ///   - width: The image width, in pixels.
        ///   - height: The image height, in pixels.
        ///   - rowStride: The number of bytes per row, including padding.
        ///   - pixelStride: The number of bytes per pixel.
        ///   - alphaOffset: The offset of the alpha byte within each pixel.
        ///   - alphaThreshold: The maximum alpha value (0...1) to consider
        ///     transparent.
        init?(
            bytes: UnsafeRawBufferPointer,
            width: Int,
            height: Int,
            rowStride: Int,
            pixelStride: Int,
            alphaOffset: Int,
            alphaThreshold: CGFloat
        ) {
            guard
                width > 0,
                height > 0,
                pixelStride > 0,
                (0 ..< pixelStride).contains(alphaOffset),
                rowStride >= width * pixelStride,
                bytes.count >= (height - 1) * rowStride + (width - 1) * pixelStride + alphaOffset + 1
            else {
                return nil
            }
            self.bytes = bytes
            self.width = width
            self.height = height
            self.rowStride = rowStride
            self.pixelStride = pixelStride
            self.alphaOffset = alphaOffset
            self.threshold = UInt8((alphaThreshold * 255).clamped(to: 0 ... 255))
        }

        func isPixelOpaque(row: Int, column: Int) -> Bool {
            bytes[(row * rowStride) + (column * pixelStride) + alphaOffset] > threshold
        }

        func isRowTransparent(_ row: Int) -> Bool {
            !(0 ..< width).contains { isPixelOpaque(row: row, column: $0) }
        }

        func isColumnTransparent(_ column: Int) -> Bool {
            !(0 ..< height).contains { isPixelOpaque(row: $0, column: column) }
        }

        func isTransparent() -> Bool {
            (0 ..< height).allSatisfy(isRowTransparent)
        }

        func firstOpaqueRow(in rows: some Sequence<Int>) -> Int? {
            rows.first { !isRowTransparent($0) }
        }

        func firstOpaqueColumn(in columns: some Sequence<Int>) -> Int? {
            columns.first { !isColumnTransparent($0) }
        }
    }

    /// A scratch alpha-channel rendering of an image, used to find where its
    /// transparent margins end.
    private nonisolated struct AlphaMask {
        private let image: CGImage
        /// Retained to keep the memory backing alphaView alive.
        private let cgContext: CGContext
        private let alphaView: AlphaChannelView

        /// Renders image into an alpha-only bitmap and wraps it in a view
        /// that can be scanned for opaque pixels.
        ///
        /// Fails when the image has no area, when alphaThreshold is high
        /// enough that nothing could ever count as opaque, or when the scratch
        /// bitmap cannot be allocated.
        ///
        /// - Parameters:
        ///   - image: The image to scan.
        ///   - alphaThreshold: The alpha value at or below which a pixel is
        ///     treated as fully see-through.
        init?(of image: CGImage, alphaThreshold: CGFloat) {
            guard image.width > 0, image.height > 0, alphaThreshold < 1 else {
                return nil
            }

            guard
                let cgContext = CGContext(
                    data: nil,
                    width: image.width,
                    height: image.height,
                    bitsPerComponent: 8,
                    bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGBitmapInfo(alpha: .alphaOnly)
                ),
                let data = cgContext.data
            else {
                return nil
            }

            cgContext.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))

            // The context owns data for the lifetime of cgContext, which
            // this struct retains, so the view can't outlive its memory.
            guard let alphaView = AlphaChannelView(
                bytes: UnsafeRawBufferPointer(
                    start: data,
                    count: cgContext.bytesPerRow * cgContext.height
                ),
                width: image.width,
                height: image.height,
                rowStride: cgContext.bytesPerRow,
                pixelStride: 1,
                alphaOffset: 0,
                alphaThreshold: alphaThreshold
            ) else {
                return nil
            }

            self.image = image
            self.cgContext = cgContext
            self.alphaView = alphaView
        }

        /// Returns the mask's image with its transparent margins cut away from
        /// the given edges.
        ///
        /// Edges not requested are never scanned.
        ///
        /// - Returns: The cropped image, the original image when every
        ///   requested edge is already tight, or nil when no pixel anywhere
        ///   is opaque.
        func croppingTransparentMargins(from edges: Set<CGRectEdge>) -> CGImage? {
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            var box = bounds

            for edge in edges {
                // A nil depth means the scan crossed the whole image without
                // hitting an opaque pixel, so nothing would survive the crop.
                guard let depth = transparencyDepth(at: edge) else {
                    return nil
                }
                let inset = CGFloat(depth)
                switch edge {
                case .minXEdge:
                    box.origin.x += inset
                    box.size.width -= inset
                case .maxXEdge:
                    box.size.width -= inset
                case .minYEdge:
                    box.origin.y += inset
                    box.size.height -= inset
                case .maxYEdge:
                    box.size.height -= inset
                }
            }

            if box == bounds {
                return image // Already tight against its content.
            }
            return image.cropping(to: box)
        }

        /// Whether every pixel of the mask's image counts as transparent.
        func isTransparent() -> Bool {
            alphaView.isTransparent()
        }

        /// How deep the transparency resting against one edge runs, measured
        /// in rows or columns from that edge to the first opaque pixel.
        ///
        /// - Returns: nil when the image holds no opaque pixel at all.
        private func transparencyDepth(at edge: CGRectEdge) -> Int? {
            let rows = 0 ..< image.height
            let columns = 0 ..< image.width
            return switch edge {
            case .minXEdge:
                alphaView.firstOpaqueColumn(in: columns)
            case .maxXEdge:
                alphaView.firstOpaqueColumn(in: columns.reversed()).map { columns.upperBound - 1 - $0 }
            case .minYEdge:
                alphaView.firstOpaqueRow(in: rows)
            case .maxYEdge:
                alphaView.firstOpaqueRow(in: rows.reversed()).map { rows.upperBound - 1 - $0 }
            }
        }
    }

    /// Returns a copy of the image with its transparent margins cut away from
    /// the given edges.
    ///
    /// Each edge is cut in as far as the first row or column holding a pixel
    /// whose alpha component rises above the threshold.
    ///
    /// - Parameters:
    ///   - edges: The edges to cut in from.
    ///   - alphaThreshold: The highest alpha value that still counts as
    ///     transparent.
    ///
    /// - Returns: The cropped image, or nil when nothing opaque remains.
    func trimmingTransparency(
        around edges: Set<CGRectEdge> = [.minXEdge, .minYEdge, .maxXEdge, .maxYEdge],
        alphaThreshold: CGFloat = 0
    ) -> CGImage? {
        guard let mask = AlphaMask(of: self, alphaThreshold: alphaThreshold) else {
            return self
        }
        return mask.croppingTransparentMargins(from: edges)
    }

    /// Returns a copy that owns its own pixel buffer.
    ///
    /// cropping(to:) returns an image sharing the parent's data provider, so a
    /// small cached crop pins the entire multi-MB composite it was cut from.
    /// Redrawing into a fresh bitmap context detaches it.
    nonisolated func detachedCopy() -> CGImage {
        guard width > 0, height > 0 else { return self }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return self
        }
        context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? self
    }

    /// Whether no pixel in the image rises above the given alpha threshold.
    ///
    /// Reads alpha bytes straight from the data provider for 32-bit images
    /// with a known byte order; other formats fall back to AlphaMask.
    ///
    /// - Parameter alphaThreshold: The alpha value at or below which a pixel is
    ///   treated as fully see-through.
    nonisolated func isTransparent(alphaThreshold: CGFloat = 0) -> Bool {
        guard width > 0, height > 0 else { return true }
        guard alphaThreshold < 1 else { return false }

        let bytesPerPixel = bitsPerPixel / 8

        guard bytesPerPixel == 4 else {
            return isTransparentSlow(alphaThreshold: alphaThreshold)
        }

        // No alpha channel, image is fully opaque.
        switch alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        case .premultipliedFirst, .first, .premultipliedLast, .last, .alphaOnly:
            break
        @unknown default:
            return isTransparentSlow(alphaThreshold: alphaThreshold)
        }

        // Screen captures are usually byteOrder32Little + premultipliedFirst,
        // stored as BGRA (alpha at byte 3).
        let byteOrder = CGBitmapInfo(rawValue: bitmapInfo.rawValue).intersection(.byteOrderMask)

        let isLittleEndian: Bool
        switch byteOrder {
        case .byteOrder32Little:
            isLittleEndian = true
        case .byteOrder32Big:
            isLittleEndian = false
        default:
            // byteOrderDefault or 16-bit orders, fall back for safety.
            return isTransparentSlow(alphaThreshold: alphaThreshold)
        }

        let alphaOffset: Int
        switch (alphaInfo, isLittleEndian) {
        case (.premultipliedFirst, true), (.first, true):
            alphaOffset = 3 // Logical ARGB stored as BGRA
        case (.premultipliedLast, true), (.last, true):
            alphaOffset = 0 // Logical RGBA stored as ABGR
        case (.premultipliedFirst, false), (.first, false):
            alphaOffset = 0 // Big-endian: ARGB as-is
        case (.premultipliedLast, false), (.last, false):
            alphaOffset = 3 // Big-endian: RGBA as-is
        default:
            // .alphaOnly is excluded by the bytesPerPixel == 4 guard above.
            return isTransparentSlow(alphaThreshold: alphaThreshold)
        }

        // Keeps cfData, and so the byte pointer, alive for the whole scan.
        guard let cfData = dataProvider?.data,
              let dataPointer = CFDataGetBytePtr(cfData)
        else {
            return isTransparentSlow(alphaThreshold: alphaThreshold)
        }

        return withExtendedLifetime(cfData) {
            // A buffer too short for the scan falls back to the slow path.
            guard let alphaView = AlphaChannelView(
                bytes: UnsafeRawBufferPointer(start: dataPointer, count: CFDataGetLength(cfData)),
                width: width,
                height: height,
                rowStride: bytesPerRow,
                pixelStride: bytesPerPixel,
                alphaOffset: alphaOffset,
                alphaThreshold: alphaThreshold
            ) else {
                return isTransparentSlow(alphaThreshold: alphaThreshold)
            }
            return alphaView.isTransparent()
        }
    }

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
    nonisolated func isSingleInkGlyph(
        vividChroma: Double = 0.3,
        maximumVividShare: Double = 0.02
    ) -> Bool {
        withPremultipliedRGBA8 { bytes, _ -> Bool in
            let bytesPerPixel = 4
            var visible = 0
            var opaque = 0
            var vivid = 0
            for offset in stride(from: 0, to: bytes.count, by: bytesPerPixel) {
                let alpha = Double(bytes[offset + 3]) / 255
                // Faint edge pixels carry too little colour to judge.
                guard alpha >= 0.5 else { continue }
                visible += 1
                if alpha > 0.98 {
                    opaque += 1
                }
                let red = Double(bytes[offset]) / 255 / alpha
                let green = Double(bytes[offset + 1]) / 255 / alpha
                let blue = Double(bytes[offset + 2]) / 255 / alpha
                if max(red, green, blue) - min(red, green, blue) > vividChroma {
                    vivid += 1
                }
            }
            // Nothing to judge, or an opaque tile (an unknocked background)
            // rather than a glyph on transparency.
            guard visible > 0, Double(opaque) / Double(width * height) < 0.9 else {
                return false
            }
            return Double(vivid) / Double(visible) <= maximumVividShare
        } ?? false
    }

    /// Slow path for isTransparent using AlphaMask.
    private nonisolated func isTransparentSlow(alphaThreshold: CGFloat) -> Bool {
        AlphaMask(of: self, alphaThreshold: alphaThreshold)?.isTransparent() ?? false
    }

    // MARK: Palette Derivation

    /// Returns the image's dominant colors, most-covering first.
    ///
    /// Samples coarsely for WallpaperPalette.derive. The grid is larger than
    /// averageColor's 10×10 so a small subject survives bucketing.
    ///
    /// - Parameters:
    ///   - maximumCount: The most colors to return.
    ///   - alphaThreshold: Pixels whose alpha falls below this are ignored.
    nonisolated func dominantColors(maximumCount: Int = 5, alphaThreshold: CGFloat = 0.5) -> WallpaperPalette {
        let sampleWidth = min(width, 48)
        let sampleHeight = min(height, 48)
        guard let pixels = downsampledPixels(width: sampleWidth, height: sampleHeight, in: averagingColorSpace(preferring: nil)) else {
            return WallpaperPalette(swatches: [])
        }

        let minimumAlpha = UInt64((alphaThreshold.clamped(to: 0 ... 1) * 255).rounded(.up))
        var samples = [WallpaperPalette.Sample]()
        samples.reserveCapacity(pixels.count)
        for pixel in pixels {
            let (alpha, red, green, blue) = Self.unpackARGB(pixel)
            guard alpha >= minimumAlpha else { continue }
            samples.append(WallpaperPalette.Sample(
                red: Double(red) / 255,
                green: Double(green) / 255,
                blue: Double(blue) / 255
            ))
        }
        return WallpaperPalette.derive(from: samples, maximumCount: maximumCount)
    }
}
