//
//  CGImage+AverageColor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension CGImage {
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
