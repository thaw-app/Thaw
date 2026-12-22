//
//  CGImage+BackgroundKnockOut.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

extension CGImage {
    /// What separating an image from its near-uniform background found.
    nonisolated enum GlyphPresence {
        /// A glyph survived the knock-out.
        case present
        /// Everything, or all but a negligible speckle, matched the background:
        /// the crop holds bar fill and nothing else.
        case absent
        /// Glyph and background could not be separated, as on busy or
        /// gradient wallpapers.
        case indeterminate
    }

    /// Makes near-uniform menu-bar fill around a glyph transparent.
    ///
    /// Reads the background from the 1px edge ring and clears pixels within
    /// maxColorDistance (0…441 Euclidean RGB) of it. Returns nil when the image
    /// already looks transparent or nothing would survive.
    ///
    /// - Parameter maxColorDistance: Maximum RGB distance from the sampled
    ///   background treated as fill to clear.
    nonisolated func knockingOutNearUniformBackground(
        maxColorDistance: CGFloat = 36
    ) -> CGImage? {
        let separated = separatedFromNearUniformBackground(maxColorDistance: maxColorDistance)
        guard separated.presence == .present else { return nil }
        return separated.image
    }

    /// Whether a glyph sits on the near-uniform background this crop was cut
    /// from, or nothing does, or it cannot be told.
    ///
    /// Like knockingOutNearUniformBackground(maxColorDistance:), but tells an
    /// empty slot from an unreadable crop, which that method's nil conflates.
    ///
    /// - Parameter maxColorDistance: Maximum RGB distance from the sampled
    ///   background treated as fill to clear.
    nonisolated func glyphPresenceOverNearUniformBackground(
        maxColorDistance: CGFloat = 36
    ) -> GlyphPresence {
        separatedFromNearUniformBackground(maxColorDistance: maxColorDistance).presence
    }

    nonisolated func separatedFromNearUniformBackground(
        maxColorDistance: CGFloat = 36,
        allowsInset: Bool = true
    ) -> (image: CGImage?, presence: GlyphPresence) {
        guard width > 2, height > 2, maxColorDistance > 0 else { return (nil, .indeterminate) }

        guard let (context, initialPixels, bytesPerRow) = Self.editableBitmap(of: self) else {
            return (nil, .indeterminate)
        }
        var pixels = initialPixels
        let grid = PixelGrid(width: width, height: height, bytesPerRow: bytesPerRow, bytesPerPixel: 4)

        // The mode over the whole edge ring, not the corners: a tight glyph
        // touches the corners. 8 levels per channel absorb anti-aliasing.
        guard let ring = Self.estimateEdgeRing(pixels: pixels, grid: grid) else {
            return (nil, .indeterminate)
        }

        // A bar with a slight gradient splits across buckets, so the ring can
        // read as varying when every pixel sits close to the fill. Then a
        // full-bleed icon tile a few pixels in would win the inset and be erased.
        // Half the distance, so soft wallpaper still reads as varying.
        let ringShare = max(ring.majorityShare, ring.share(within: maxColorDistance / 2))

        // A full-height frame reaches past the item pill into the wallpaper.
        // When a ring a few pixels in agrees on one fill, separate inside it.
        if allowsInset, ringShare < 0.6,
           let inset = Self.betterFillInset(pixels: pixels, grid: grid, outerShare: ring.majorityShare),
           let inner = cropping(to: CGRect(x: inset, y: inset, width: width - 2 * inset, height: height - 2 * inset))
        {
            return inner.separatedFromNearUniformBackground(
                maxColorDistance: maxColorDistance,
                allowsInset: false
            )
        }
        // Without one dominant bucket the background varies, and a single
        // colour would leave most of it as glyph, so model it locally.
        let varyingBackground = ringShare < 0.4
        let maxDistSq = maxColorDistance * maxColorDistance

        let background = BackgroundModel(ring: ring, varying: varyingBackground)

        let tally = Self.classify(
            pixels: &pixels,
            grid: grid,
            background: background,
            maxDistSq: maxDistSq
        )

        if let verdict = Self.glyphVerdict(
            pixels: pixels,
            grid: grid,
            tally: tally,
            varyingBackground: varyingBackground,
            majorityShare: ring.majorityShare,
            maxColorDistance: maxColorDistance
        ) {
            return (nil, verdict)
        }

        Self.matteAntialiasedEdges(
            pixels: &pixels,
            keptPixels: tally.keptPixels,
            maxColorDistance: maxColorDistance
        )
        return (Self.image(from: context, pixels: pixels), .present)
    }

    /// The background a crop is knocked out against: the dominant ring colour,
    /// the palette of nearby tiles, and whether the background varies enough to
    /// be modelled locally.
    private nonisolated struct BackgroundModel {
        private let fill: (r: Int, g: Int, b: Int)
        private let palette: [(r: Int, g: Int, b: Int)]
        private let varying: Bool
        private let width: Int
        private let height: Int
        private let topRow: [(r: Int, g: Int, b: Int)?]
        private let bottomRow: [(r: Int, g: Int, b: Int)?]
        private let leftColumn: [(r: Int, g: Int, b: Int)?]
        private let rightColumn: [(r: Int, g: Int, b: Int)?]

        init(ring: EdgeRingReading, varying: Bool) {
            self.fill = (ring.r, ring.g, ring.b)
            self.palette = ring.palette
            self.varying = varying
            self.width = ring.topRow.count
            self.height = ring.leftColumn.count
            self.topRow = ring.topRow
            self.bottomRow = ring.bottomRow
            self.leftColumn = ring.leftColumn
            self.rightColumn = ring.rightColumn
        }

        /// A checker or tiled wallpaper has a second tone near the fill; one
        /// colour alone clears only its own tiles.
        private func nearestPaletteColour(r: Int, g: Int, b: Int) -> (r: Int, g: Int, b: Int) {
            var best = fill
            var bestDistSq = (r - fill.r) * (r - fill.r) + (g - fill.g) * (g - fill.g) + (b - fill.b) * (b - fill.b)
            for tone in palette {
                let distSq = (r - tone.r) * (r - tone.r) + (g - tone.g) * (g - tone.g) + (b - tone.b) * (b - tone.b)
                if distSq < bestDistSq {
                    best = tone
                    bestDistSq = distSq
                }
            }
            return best
        }

        /// The edge ring's colour at this pixel, weighted towards the closest
        /// edge so a gradient is followed. Falls back to the dominant colour.
        private func localBackground(x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
            var rSum = 0.0
            var gSum = 0.0
            var bSum = 0.0
            var weightSum = 0.0
            func add(_ sample: (r: Int, g: Int, b: Int)?, weight: Double) {
                guard let sample else { return }
                rSum += Double(sample.r) * weight
                gSum += Double(sample.g) * weight
                bSum += Double(sample.b) * weight
                weightSum += weight
            }
            add(topRow[x], weight: 1.0 / Double(y + 1))
            add(bottomRow[x], weight: 1.0 / Double(height - y))
            add(leftColumn[y], weight: 1.0 / Double(x + 1))
            add(rightColumn[y], weight: 1.0 / Double(width - x))
            guard weightSum > 0 else { return fill }
            return (
                Int((rSum / weightSum).rounded()),
                Int((gSum / weightSum).rounded()),
                Int((bSum / weightSum).rounded())
            )
        }

        private func distanceSquared(_ r: Int, _ g: Int, _ b: Int, to c: (r: Int, g: Int, b: Int)) -> CGFloat {
            let dr = CGFloat(r - c.r)
            let dg = CGFloat(g - c.g)
            let db = CGFloat(b - c.b)
            return dr * dr + dg * dg + db * db
        }

        /// The reference colour for a pixel and its distance from it. A
        /// gradient is followed locally, tiles by the palette; the closer of
        /// the two is this pixel's background.
        func reference(
            r: Int,
            g: Int,
            b: Int,
            x: Int,
            y: Int
        ) -> (colour: (r: Int, g: Int, b: Int), distanceSquared: CGFloat) {
            var best = nearestPaletteColour(r: r, g: g, b: b)
            var bestDistSq = distanceSquared(r, g, b, to: best)
            if varying {
                let local = localBackground(x: x, y: y)
                let localDistSq = distanceSquared(r, g, b, to: local)
                if localDistSq < bestDistSq {
                    best = local
                    bestDistSq = localDistSq
                }
            }
            return (best, bestDistSq)
        }
    }

    /// What a background knock-out pass cleared and kept.
    nonisolated struct KnockoutTally {
        var cleared = 0
        var kept = 0
        /// Per-row and per-column tallies of kept pixels. A glyph builds a
        /// dense row or column; surviving wallpaper noise spreads evenly.
        var perRowKept: [Int] = []
        var perColKept: [Int] = []
        /// Each kept pixel's background and distance from it, for the matte.
        var keptPixels: [(index: Int, reference: (r: Int, g: Int, b: Int), distance: CGFloat)] = []
    }

    /// Clears every pixel whose colour lies within maxDistSq of the background
    /// model and tallies what survives.
    private static nonisolated func classify(
        pixels: inout [UInt8],
        grid: PixelGrid,
        background: BackgroundModel,
        maxDistSq: CGFloat
    ) -> KnockoutTally {
        var tally = KnockoutTally(
            perRowKept: [Int](repeating: 0, count: grid.height),
            perColKept: [Int](repeating: 0, count: grid.width)
        )
        for y in 0 ..< grid.height {
            for x in 0 ..< grid.width {
                let i = grid.offset(x: x, y: y)
                guard let sample = Self.unPremultipliedColour(pixels, at: i) else {
                    pixels[i] = 0
                    pixels[i + 1] = 0
                    pixels[i + 2] = 0
                    pixels[i + 3] = 0
                    tally.cleared += 1
                    continue
                }
                let reference = background.reference(r: sample.r, g: sample.g, b: sample.b, x: x, y: y)
                if reference.distanceSquared <= maxDistSq {
                    pixels[i] = 0
                    pixels[i + 1] = 0
                    pixels[i + 2] = 0
                    pixels[i + 3] = 0
                    tally.cleared += 1
                } else {
                    tally.kept += 1
                    tally.perRowKept[y] += 1
                    tally.perColKept[x] += 1
                    tally.keptPixels.append((i, reference.colour, reference.distanceSquared.squareRoot()))
                }
            }
        }
        return tally
    }

    /// Turns the glyph's anti-aliased rim from opaque into partly transparent.
    ///
    /// Kept opaque, a rim pixel carries the bar's colour as a halo. Its alpha
    /// is its distance from the background relative to the ink.
    private static nonisolated func matteAntialiasedEdges(
        pixels: inout [UInt8],
        keptPixels: [(index: Int, reference: (r: Int, g: Int, b: Int), distance: CGFloat)],
        maxColorDistance: CGFloat
    ) {
        guard !keptPixels.isEmpty else { return }
        // Full ink is what most of the glyph reaches; a fixed contrast would
        // fade a low-contrast glyph as a whole.
        let distances = keptPixels.map(\.distance).sorted()
        let inkDistance = distances[distances.count * 3 / 4]
        let fadeRange = inkDistance - maxColorDistance
        guard fadeRange > maxColorDistance / 2 else { return }
        for pixel in keptPixels where pixel.distance < inkDistance {
            let coverage = (pixel.distance - maxColorDistance) / fadeRange
            let alpha = min(1, max(1.0 / 255, coverage))
            let i = pixel.index
            let a = CGFloat(pixels[i + 3]) / 255
            let background = [pixel.reference.r, pixel.reference.g, pixel.reference.b]
            for channel in 0 ..< 3 {
                let observed = CGFloat(pixels[i + channel]) / max(a, 1.0 / 255)
                let ink = (observed - (1 - alpha) * CGFloat(background[channel])) / alpha
                let clampedInk = min(255, max(0, ink))
                pixels[i + channel] = UInt8((clampedInk * alpha * a).rounded())
            }
            pixels[i + 3] = UInt8((alpha * a * 255).rounded())
        }
    }

    /// How an RGBA8 pixel buffer is laid out.
    nonisolated struct PixelGrid {
        let width: Int
        let height: Int
        let bytesPerRow: Int
        let bytesPerPixel: Int

        func offset(x: Int, y: Int) -> Int {
            y * bytesPerRow + x * bytesPerPixel
        }
    }

    /// Draws the image into a premultiplied RGBA8 scratch bitmap and hands
    /// back the context, its pixels, and the row stride.
    ///
    /// The context owns its memory, since a &pixels argument is only valid for
    /// the init call. Pixels are copied out, edited, and copied back.
    private static nonisolated func editableBitmap(
        of image: CGImage
    ) -> (context: CGContext, pixels: [UInt8], bytesPerRow: Int)? {
        guard image.width > 0, image.height > 0 else { return nil }
        let bytesPerRow = image.width * 4
        let byteCount = bytesPerRow * image.height
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let contextData = context.data else {
            return nil
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = [UInt8](UnsafeRawBufferPointer(start: contextData, count: byteCount))
        return (context, pixels, bytesPerRow)
    }

    /// Copies edited pixels back into the context's bitmap and returns the
    /// resulting image.
    private static nonisolated func image(from context: CGContext, pixels: [UInt8]) -> CGImage? {
        guard let contextData = context.data else { return nil }
        pixels.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else { return }
            contextData.copyMemory(from: baseAddress, byteCount: pixels.count)
        }
        return context.makeImage()
    }
}
