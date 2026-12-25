//
//  PictureComparison.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// How CoveredBar knows that the bar stands still.
nonisolated enum PictureComparison {
    static func isSame(_ one: CGImage, _ other: CGImage) -> Bool {
        guard let first = pixels(of: one), let second = pixels(of: other) else { return false }
        return first == second
    }

    /// Drawn afresh: a cropped image hands out the pixels of the whole one.
    private static func pixels(of image: CGImage) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return isDrawn ? bytes : nil
    }
}
