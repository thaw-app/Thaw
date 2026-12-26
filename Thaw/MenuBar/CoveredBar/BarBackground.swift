//
//  BarBackground.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// macOS paints the items into the bar's window, so each is filled in from the background beside it.
nonisolated enum BarBackground {
    /// Row by row from the top.
    struct Pixels {
        let width: Int
        let height: Int
        var bytes: [UInt8]
        /// The picture's own, so what is drawn back has the same colors.
        var space = CGColorSpaceCreateDeviceRGB()

        init(width: Int, height: Int, bytes: [UInt8]) {
            self.width = width
            self.height = height
            self.bytes = bytes
        }

        init?(_ image: CGImage) {
            self.init(width: image.width, height: image.height, bytes: [UInt8](repeating: 0, count: image.width * image.height * 4))
            if let own = image.colorSpace, own.model == .rgb, own.supportsOutput { space = own }
            let frame = CGRect(x: 0, y: 0, width: width, height: height)
            guard Self.withContext(&bytes, width: width, height: height, space: space, { $0.draw(image, in: frame) }) != nil else { return nil }
        }

        var image: CGImage? {
            var bytes = bytes
            return Self.withContext(&bytes, width: width, height: height, space: space) { $0.makeImage() }
        }

        /// The context draws into `bytes`, so it must not outlive `body`. Nil when there is no context.
        private static func withContext<Result>(
            _ bytes: inout [UInt8], width: Int, height: Int, space: CGColorSpace, _ body: (CGContext) -> Result?
        ) -> Result? {
            bytes.withUnsafeMutableBytes { buffer in
                CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ).flatMap(body)
            }
        }
    }

    /// Nil when no column is clear.
    static func cleared(_ pixels: Pixels, of items: [Range<Int>]) -> Pixels? {
        var isCovered = [Bool](repeating: false, count: pixels.width)
        for item in items {
            for column in item.clamped(to: 0 ..< pixels.width) { isCovered[column] = true }
        }
        guard isCovered.contains(false) else { return nil }
        var result = pixels
        var column = 0
        while column < pixels.width {
            guard isCovered[column] else { column += 1; continue }
            let start = column
            while column < pixels.width, isCovered[column] { column += 1 }
            let left = start > 0 ? start - 1 : column
            let right = column < pixels.width ? column : left
            for row in 0 ..< pixels.height {
                let from = (row * pixels.width + left) * 4
                let to = (row * pixels.width + right) * 4
                for filled in start ..< column {
                    let share = right == left ? 0 : Double(filled - left) / Double(right - left)
                    let at = (row * pixels.width + filled) * 4
                    for channel in 0 ..< 4 {
                        let value = Double(pixels.bytes[from + channel]) * (1 - share) + Double(pixels.bytes[to + channel]) * share
                        result.bytes[at + channel] = UInt8(value.rounded())
                    }
                }
            }
        }
        return result
    }

    /// More than this, and it is no background.
    static let likeness = 48

    /// The desktop picture shows through the bar, so an item pasted as it is would stand in a faint box.
    static func matched(_ live: Pixels, to still: Pixels) -> Pixels {
        guard live.width == still.width, live.height == still.height, live.width > 1 else { return live }
        var result = live
        let last = live.width - 1
        for row in 0 ..< live.height {
            for channel in 0 ..< 3 {
                let left = row * live.width * 4 + channel
                let right = left + last * 4
                let start = Int(still.bytes[left]) - Int(live.bytes[left])
                let end = Int(still.bytes[right]) - Int(live.bytes[right])
                guard abs(start) <= likeness, abs(end) <= likeness else { return live }
                for column in 0 ... last {
                    let at = left + column * 4
                    result.bytes[at] = UInt8(clamping: Int(live.bytes[at]) + (start * (last - column) + end * column) / last)
                }
            }
        }
        return result
    }

    /// For a bar still sliding in, whose top lies above the display's edge.
    static func extended(_ pixels: Pixels, above missing: Int) -> Pixels {
        guard missing > 0 else { return pixels }
        let row = Array(pixels.bytes[0 ..< pixels.width * 4])
        var result = Pixels(width: pixels.width, height: pixels.height + missing, bytes: Array(repeatElement(row, count: missing).joined()) + pixels.bytes)
        result.space = pixels.space
        return result
    }
}
