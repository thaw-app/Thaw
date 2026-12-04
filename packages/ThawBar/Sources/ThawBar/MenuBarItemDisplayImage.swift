//
//  MenuBarItemDisplayImage.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

// MARK: - MenuBarItemDisplayImage

/// A captured glyph the bar can draw. Thaw's MenuBarItemGlyphCapture conforms; another host can bring its own.
public protocol MenuBarItemGlyphCapturing {
    /// The raw crop, sized in device pixels.
    var cgImage: CGImage { get }
    /// The backing scale the crop was taken at.
    var scale: CGFloat { get }
    /// cgImage measured in points rather than device pixels.
    var pointSize: CGSize { get }
    /// The crop without its leading and trailing transparency; nil when it is all transparent.
    var horizontallyTrimmedCGImage: CGImage? { get }
    /// Whether the crop is one ink on transparency, so it can be re-inked.
    var isSingleInkGlyph: Bool { get }
}

/// Keep engine captures CoreGraphics-only; the view layer can substitute an NSImage icon:
/// an app icon, a system module's symbol, a stand-in's glyph or a generic placeholder.
public enum MenuBarItemDisplayImage {
    case capture(any MenuBarItemGlyphCapturing)
    case icon(NSImage)

    /// Intrinsic point size: capture pixels divided by scale, or the AppKit image size.
    public var pointSize: CGSize {
        switch self {
        case let .capture(capture): capture.pointSize
        case let .icon(image): image.size
        }
    }

    /// Icons may be template images; pixel captures never are.
    public var isTemplate: Bool {
        switch self {
        case .capture: false
        case let .icon(image): image.isTemplate
        }
    }

    /// Template icons and single-ink transparent captures can use another surface's ink.
    @MainActor
    public var isReinkable: Bool {
        switch self {
        case let .capture(capture): capture.isSingleInkGlyph
        case let .icon(image): image.isTemplate
        }
    }

    public func swiftUIImage(trimsCapturePadding: Bool) -> Image {
        switch self {
        case let .capture(capture): Image(decorative: captureBitmap(capture, trimsPadding: trimsCapturePadding), scale: capture.scale)
        case let .icon(image): Image(nsImage: image)
        }
    }

    private func captureBitmap(_ capture: any MenuBarItemGlyphCapturing, trimsPadding: Bool) -> CGImage {
        (trimsPadding ? capture.horizontallyTrimmedCGImage : nil) ?? capture.cgImage
    }

    /// The tallest an icon standing in for a capture is drawn, about a menu bar glyph's height,
    /// so it doesn't tower over captures in a row as tall as a notched menu bar.
    public static let appIconHeight: CGFloat = 18

    /// Fit downward only; upscaling native raster glyphs blurs them in taller rows.
    /// Nil or non-positive row/image heights leave intrinsic size unchanged, except that an icon
    /// is never drawn taller than appIconHeight.
    public func targetSize(fittingHeight rowHeight: CGFloat?, trimsCapturePadding: Bool = false) -> CGSize {
        var intrinsic = pointSize
        if trimsCapturePadding, case let .capture(capture) = self {
            intrinsic.width = CGFloat(captureBitmap(capture, trimsPadding: true).width) / capture.scale
        }
        var limit = rowHeight.flatMap { $0 > 0 ? $0 : nil }
        if case .icon = self {
            limit = min(limit ?? Self.appIconHeight, Self.appIconHeight)
        }
        guard intrinsic.height > 0, let limit else {
            return intrinsic
        }
        let scale = min(1, limit / intrinsic.height)
        return CGSize(width: intrinsic.width * scale, height: intrinsic.height * scale)
    }
}

// MARK: - MenuBarItemGlyph

/// Share fitted sizing, source templating, and high-quality raster downscaling across bar and overlay cells.
/// Hover and click treatments stay with each cell.
public struct MenuBarItemGlyph: View {
    let image: MenuBarItemDisplayImage

    /// Nil draws at intrinsic size; otherwise fit to the row height.
    let fittingHeight: CGFloat?

    /// Reink single-ink captures on the Thaw Bar, whose background may have opposite brightness.
    /// Keep original ink over the menu bar, where it already matches.
    var reinksCaptures = false

    /// Let the Thaw Bar set the space between neighboring captures.
    var trimsCapturePadding = false

    /// Overrides the fitted size, for a surface that scales its glyphs like the Thaw Bar.
    var drawnSize: CGSize?

    public init(
        image: MenuBarItemDisplayImage,
        fittingHeight: CGFloat?,
        reinksCaptures: Bool = false,
        trimsCapturePadding: Bool = false,
        drawnSize: CGSize? = nil
    ) {
        self.image = image
        self.fittingHeight = fittingHeight
        self.reinksCaptures = reinksCaptures
        self.trimsCapturePadding = trimsCapturePadding
        self.drawnSize = drawnSize
    }

    public var body: some View {
        let size = drawnSize ?? image.targetSize(fittingHeight: fittingHeight, trimsCapturePadding: trimsCapturePadding)
        // Templating opaque app icons makes blank blocks; preserve their colors.
        image.swiftUIImage(trimsCapturePadding: trimsCapturePadding)
            .renderingMode(image.isTemplate || (reinksCaptures && image.isReinkable) ? .template : .original)
            .interpolation(.high)
            .antialiased(true)
            .resizable()
            .frame(width: size.width, height: size.height)
    }
}
