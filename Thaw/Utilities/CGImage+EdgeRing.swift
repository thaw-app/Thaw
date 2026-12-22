//
//  CGImage+EdgeRing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

extension CGImage {
    /// The edge-ring reading behind the background knock-out: the
    /// dominant fill colour, how much of the ring backs it, and the four edge
    /// profiles a varying background can be modelled from.
    ///
    /// A high majorityShare means a single fill colour models the background;
    /// a low one means a gradient or pattern.
    nonisolated struct EdgeRingReading {
        let r: Int
        let g: Int
        let b: Int
        /// Share of opaque ring pixels that fell in the winning bucket, 0…1.
        let majorityShare: Double
        /// Other well-supported ring tones near the fill: the second tile of a
        /// checker or tiled wallpaper. Empty on a plain bar.
        let palette: [(r: Int, g: Int, b: Int)]
        /// One un-premultiplied sample per x, nil where the edge is transparent.
        let topRow: [(r: Int, g: Int, b: Int)?]
        let bottomRow: [(r: Int, g: Int, b: Int)?]
        /// One un-premultiplied sample per y, nil where the edge is transparent.
        let leftColumn: [(r: Int, g: Int, b: Int)?]
        let rightColumn: [(r: Int, g: Int, b: Int)?]

        /// Share of opaque ring samples within distance of the fill, 0…1.
        func share(within distance: CGFloat) -> Double {
            let samples = (topRow + bottomRow + leftColumn + rightColumn).compactMap(\.self)
            guard !samples.isEmpty else { return 0 }
            let maxDistSq = Int(distance * distance)
            let near = samples.count { sample in
                let dr = sample.r - r
                let dg = sample.g - g
                let db = sample.b - b
                return dr * dr + dg * dg + db * db <= maxDistSq
            }
            return Double(near) / Double(samples.count)
        }
    }

    static nonisolated func estimateEdgeRing(
        pixels: [UInt8],
        grid: PixelGrid
    ) -> EdgeRingReading? {
        let width = grid.width
        let height = grid.height
        guard width > 2, height > 2 else { return nil }

        // Coarse bucket key: top 5 bits of each un-premultiplied channel,
        // packed into an Int. 8 levels per channel = 512 buckets, enough to
        // separate a bar fill from a glyph while merging AA fringes.

        func bucket(of r: Int, g: Int, b: Int) -> Int {
            (r >> 3) << 10 | (g >> 3) << 5 | (b >> 3)
        }

        func sample(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int)? {
            guard let sample = Self.unPremultipliedColour(pixels, at: grid.offset(x: x, y: y)) else { return nil }
            return (r: sample.r, g: sample.g, b: sample.b)
        }

        let topRow = (0 ..< width).map { sample($0, 0) }
        let bottomRow = (0 ..< width).map { sample($0, height - 1) }
        let leftColumn = (0 ..< height).map { sample(0, $0) }
        let rightColumn = (0 ..< height).map { sample(width - 1, $0) }

        var voteCounts: [Int: Int] = [:]
        var voteSums: [Int: (r: Int, g: Int, b: Int, n: Int)] = [:]
        var totalVotes = 0
        for (x, y) in Self.edgeRingPositions(width: width, height: height) {
            guard let c = sample(x, y) else { continue }
            let key = bucket(of: c.r, g: c.g, b: c.b)
            totalVotes += 1
            voteCounts[key, default: 0] += 1
            var sum = voteSums[key] ?? (r: 0, g: 0, b: 0, n: 0)
            sum.r += c.r
            sum.g += c.g
            sum.b += c.b
            sum.n += 1
            voteSums[key] = sum
        }
        guard totalVotes > 0 else { return nil }

        let winningBucket = voteCounts.max(by: { $0.value < $1.value })?.key ?? 0
        guard let sum = voteSums[winningBucket], sum.n > 0 else { return nil }
        let fill = (r: sum.r / sum.n, g: sum.g / sum.n, b: sum.b / sum.n)

        let otherBuckets = voteSums.filter { $0.key != winningBucket }.map(\.value)
        return EdgeRingReading(
            r: fill.r,
            g: fill.g,
            b: fill.b,
            majorityShare: Double(sum.n) / Double(totalVotes),
            palette: Self.tones(near: fill, among: otherBuckets, totalVotes: totalVotes),
            topRow: topRow,
            bottomRow: bottomRow,
            leftColumn: leftColumn,
            rightColumn: rightColumn
        )
    }

    /// The average colour of each bucket that has enough ring support to be
    /// background and sits near the fill: tiles differ by tens of units, a
    /// glyph from its bar by hundreds.
    private static nonisolated func tones(
        near fill: (r: Int, g: Int, b: Int),
        among buckets: [(r: Int, g: Int, b: Int, n: Int)],
        totalVotes: Int
    ) -> [(r: Int, g: Int, b: Int)] {
        let minimumSupport = max(2, totalVotes / 20)
        let maximumSpread = 72
        return buckets.compactMap { bucket in
            guard bucket.n >= minimumSupport else { return nil }
            let tone = (r: bucket.r / bucket.n, g: bucket.g / bucket.n, b: bucket.b / bucket.n)
            let dr = tone.r - fill.r
            let dg = tone.g - fill.g
            let db = tone.b - fill.b
            guard dr * dr + dg * dg + db * db <= maximumSpread * maximumSpread else { return nil }
            return tone
        }
    }

    /// The 1px perimeter in row-first order, each pixel visited once.
    private static nonisolated func edgeRingPositions(
        width: Int,
        height: Int
    ) -> [(x: Int, y: Int)] {
        var edgePixels: [(x: Int, y: Int)] = []
        edgePixels.reserveCapacity(2 * (width + height) - 4)
        for x in 0 ..< width {
            edgePixels.append((x, 0))
            if height > 1 {
                edgePixels.append((x, height - 1))
            }
        }
        for y in 1 ..< (height - 1) {
            edgePixels.append((0, y))
            if width > 1 {
                edgePixels.append((width - 1, y))
            }
        }
        return edgePixels
    }

    /// Un-premultiplies the pixel at byte offset i, or nil when it is too faint
    /// to read a colour from.
    static nonisolated func unPremultipliedColour(
        _ pixels: [UInt8],
        at i: Int
    ) -> (r: Int, g: Int, b: Int, a: Int)? {
        let a = Int(pixels[i + 3])
        guard a > 8 else { return nil }
        return (
            r: Int(pixels[i]) * 255 / a,
            g: Int(pixels[i + 1]) * 255 / a,
            b: Int(pixels[i + 2]) * 255 / a,
            a: a
        )
    }

    /// The smallest inset, up to a sixth of the shorter side, whose ring
    /// agrees on one fill clearly better than the outer ring does.
    static nonisolated func betterFillInset(
        pixels: [UInt8],
        grid: PixelGrid,
        outerShare: Double
    ) -> Int? {
        let maximumInset = min(8, min(grid.width, grid.height) / 6)
        guard maximumInset >= 1 else { return nil }
        for inset in 1 ... maximumInset {
            let innerWidth = grid.width - 2 * inset
            let innerHeight = grid.height - 2 * inset
            guard innerWidth > 2, innerHeight > 2 else { return nil }
            let innerGrid = PixelGrid(
                width: innerWidth,
                height: innerHeight,
                bytesPerRow: innerWidth * grid.bytesPerPixel,
                bytesPerPixel: grid.bytesPerPixel
            )
            var inner = [UInt8](repeating: 0, count: innerGrid.bytesPerRow * innerHeight)
            for y in 0 ..< innerHeight {
                let source = grid.offset(x: inset, y: y + inset)
                let target = innerGrid.offset(x: 0, y: y)
                inner.replaceSubrange(
                    target ..< target + innerGrid.bytesPerRow,
                    with: pixels[source ..< source + innerGrid.bytesPerRow]
                )
            }
            guard let reading = estimateEdgeRing(pixels: inner, grid: innerGrid) else { continue }
            if reading.majorityShare >= 0.6, reading.majorityShare >= outerShare + 0.2 {
                return inset
            }
        }
        return nil
    }
}
