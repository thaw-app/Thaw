//
//  CGImage+GlyphVerdict.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

extension CGImage {
    /// Sizes of the 4-connected components of kept pixels, in scan order.
    ///
    /// A glyph is one or two coherent shapes, while wallpaper that survives
    /// the colour knock-out is a scatter of patches, because no colour model
    /// follows a photographic background.
    static nonisolated func connectedComponentSizes(
        width: Int,
        height: Int,
        isKept: (Int, Int) -> Bool
    ) -> [Int] {
        var visited = [Bool](repeating: false, count: width * height)
        var sizes = [Int]()
        var stack = [Int]()
        for start in 0 ..< (width * height) where !visited[start] {
            visited[start] = true
            let startX = start % width
            let startY = start / width
            guard isKept(startX, startY) else { continue }
            var size = 0
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            while let index = stack.popLast() {
                size += 1
                let x = index % width
                let y = index / width
                if x > 0, !visited[index - 1], isKept(x - 1, y) {
                    visited[index - 1] = true
                    stack.append(index - 1)
                }
                if x + 1 < width, !visited[index + 1], isKept(x + 1, y) {
                    visited[index + 1] = true
                    stack.append(index + 1)
                }
                if y > 0, !visited[index - width], isKept(x, y - 1) {
                    visited[index - width] = true
                    stack.append(index - width)
                }
                if y + 1 < height, !visited[index + width], isKept(x, y + 1) {
                    visited[index + width] = true
                    stack.append(index + width)
                }
            }
            sizes.append(size)
        }
        return sizes
    }

    /// Runs the knock-out's acceptance gates in order and returns a verdict,
    /// or nil when the crop passes them all.
    ///
    /// The absent case is decided before the indeterminate ones so a caller
    /// can tell an empty slot from an unreadable crop.
    static nonisolated func glyphVerdict(
        pixels: [UInt8],
        grid: PixelGrid,
        tally: KnockoutTally,
        varyingBackground: Bool,
        majorityShare: Double,
        maxColorDistance: CGFloat
    ) -> GlyphPresence? {
        // Nothing, or only speckle, survived: the crop is bar fill.
        guard tally.kept > 0, Double(tally.kept) / Double(tally.kept + tally.cleared) >= 0.02 else {
            return .absent
        }
        // Nothing cleared: the edge ring never agreed on a background.
        guard tally.cleared > 0 else { return .indeterminate }

        // A glyph has a column covering a third of the height or a row
        // covering a fifth of the width; wallpaper noise builds neither.
        let maxColumnKept = tally.perColKept.max() ?? 0
        let maxRowKept = tally.perRowKept.max() ?? 0
        let columnThreshold = max(1, grid.height / 3)
        let rowThreshold = max(1, grid.width / 5)
        guard maxColumnKept >= columnThreshold || maxRowKept >= rowThreshold else {
            return .indeterminate
        }

        // The largest connected component must dominate: a scatter is not a glyph.
        let componentSizes = Self.connectedComponentSizes(width: grid.width, height: grid.height) { x, y in
            pixels[grid.offset(x: x, y: y) + 3] > 8
        }
        // A one-colour ring is a solid bar, not wallpaper, so text and dot
        // grids may be many shapes. Elsewhere the largest shape still has to
        // lead, with room for three even parts such as a play-pause glyph or
        // a row of keys.
        let solidFill = majorityShare >= 0.95
        guard !componentSizes.isEmpty,
              solidFill
              || (componentSizes.count <= 6 && (componentSizes.max() ?? 0) * 10 >= tally.kept * 3)
              || Self.looksLikeInk(
                  componentSizes: componentSizes,
                  kept: tally.kept,
                  keptDistances: tally.keptPixels.map(\.distance),
                  maxColorDistance: maxColorDistance,
                  imageArea: grid.width * grid.height
              )
        else {
            return .indeterminate
        }

        // On a varying background the local model must explain most of the
        // crop; otherwise what survived is background it could not follow.
        if varyingBackground {
            let opaque = tally.kept + tally.cleared
            guard opaque > 0, Double(tally.cleared) / Double(opaque) >= 0.5 else {
                return .indeterminate
            }
        }
        return nil
    }

    /// Whether many surviving shapes are text or a dot grid rather than
    /// wallpaper the colour model could not follow.
    ///
    /// Surviving wallpaper is specks close to the background colour; ink is
    /// shapes of some size, part of which stands far from it. Both must hold.
    static nonisolated func looksLikeInk(
        componentSizes: [Int],
        kept: Int,
        keptDistances: [CGFloat],
        maxColorDistance: CGFloat,
        imageArea: Int
    ) -> Bool {
        guard kept > 0, !keptDistances.isEmpty else { return false }
        // A speck is under a thousandth of the crop, at least a few pixels.
        let speck = max(6, imageArea / 1000)
        let inShapes = componentSizes.filter { $0 > speck }.reduce(0, +)
        guard inShapes * 10 >= kept * 8 else { return false }
        // The upper quartile, not the median: a status glyph can be mostly
        // dimmed marks (inactive dots) around a few at full ink.
        let sorted = keptDistances.sorted()
        let upperQuartile = sorted[sorted.count * 3 / 4]
        return upperQuartile >= maxColorDistance * 2.5
    }
}
