//
//  CGImage+ImageProcessing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension CGImage {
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

    /// Slow path for isTransparent using AlphaMask.
    private nonisolated func isTransparentSlow(alphaThreshold: CGFloat) -> Bool {
        AlphaMask(of: self, alphaThreshold: alphaThreshold)?.isTransparent() ?? false
    }
}
