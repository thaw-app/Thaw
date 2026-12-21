//
//  StoredImageData.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Image data from a picked file, checked and kept small enough to store in preferences.
nonisolated enum StoredImageData {
    /// Data up to this size is stored as picked, so a small vector image stays sharp.
    static let maximumByteCount = 64 * 1024

    /// The longest side, in pixels, of an image redrawn because its data was too large.
    /// The menu bar draws these images at most 25 points wide, so this covers a 3x display.
    static let maximumPixelLength = 128

    enum Failure: LocalizedError {
        case unreadable

        var errorDescription: String? {
            String(localized: "\(Constants.displayName) can’t read this file as an image.")
        }
    }

    /// The data to store for a picked image: the data itself when it is small, or a
    /// smaller PNG of the image when it is not. Throws when the data isn't an image.
    static func prepared(_ data: Data) throws -> Data {
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else {
            throw Failure.unreadable
        }
        guard data.count > maximumByteCount else {
            return data
        }
        return try png(of: image, longestSide: maximumPixelLength)
    }

    /// The image as a PNG whose longest side is at most maximumPixelLength pixels. A PNG that
    /// already fits is returned as is; a vector image is drawn at the full length.
    static func normalizedPNG(_ data: Data) throws -> Data {
        if let pixels = pngPixelSize(of: data), max(pixels.width, pixels.height) <= maximumPixelLength {
            return data
        }
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else {
            throw Failure.unreadable
        }
        let longestPixels = image.representations
            .compactMap { $0 as? NSBitmapImageRep }
            .map { max($0.pixelsWide, $0.pixelsHigh) }
            .max() ?? 0
        let longest = longestPixels > 0 ? min(longestPixels, maximumPixelLength) : maximumPixelLength
        return try png(of: image, longestSide: longest)
    }

    /// The pixel size of PNG data, read from its header, or nil when the data isn't a PNG.
    static func pngPixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }

    private static func png(of image: NSImage, longestSide: Int) throws -> Data {
        let scale = Double(longestSide) / max(image.size.width, image.size.height)
        let width = max(1, Int((image.size.width * scale).rounded()))
        let height = max(1, Int((image.size.height * scale).rounded()))
        guard let png = image.pngData(pixelsWide: width, pixelsHigh: height) else {
            throw Failure.unreadable
        }
        return png
    }
}
