//
//  ThawBarItemSize.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// How large the Thaw Bar draws its items, as a share of their size in the menu bar.
///
/// Only the Thaw Bar reads this; Layout, search and the menu bar overlays keep their sizes.
nonisolated struct ThawBarItemSize: Equatable {
    /// Below this, a capture's glyph drops under about ten points on a notched menu bar.
    static let minimumScale = 0.6

    /// The menu bar's own size. Larger would blur the upscaled captures.
    static let maximumScale = 1.0

    static let scaleStep = 0.1

    /// Full size, so existing bars look unchanged.
    static let defaultScale = maximumScale

    static let scaleRange: ClosedRange<Double> = minimumScale ... maximumScale

    /// The Thaw Bar's own gap between items, in points before scaling. macOS's
    /// menu bar spacing reaches the bar through the pictures instead, which keep
    /// the space macOS draws around each item unless they are trimmed.
    static let itemSpacingRange: ClosedRange<Double> = 0 ... 24

    static let itemSpacingStep = 1.0

    /// No added gap: untrimmed pictures then sit as their items do in the menu bar.
    static let defaultItemSpacing = 0.0

    /// The height glyphs are first fitted to: the menu bar's height. Nil draws
    /// them at their intrinsic size.
    let fittingHeight: CGFloat?

    /// The chosen scale, clamped to scaleRange.
    let scale: CGFloat

    /// The display's backing scale, so scaled sizes land on whole pixels.
    let displayScale: CGFloat

    /// Whether pictures are drawn without the transparent columns at their sides,
    /// so the gap between items is the item spacing alone.
    let trimsCapturePadding: Bool

    init(fittingHeight: CGFloat?, scale: Double = defaultScale, displayScale: CGFloat = 2, trimsCapturePadding: Bool = false) {
        self.fittingHeight = fittingHeight
        self.scale = CGFloat(Self.clampedScale(scale))
        self.displayScale = displayScale > 0 ? displayScale : 1
        self.trimsCapturePadding = trimsCapturePadding
    }

    /// Clamps to scaleRange; a non-finite value becomes the default.
    static func clampedScale(_ value: Double) -> Double {
        guard value.isFinite else { return defaultScale }
        return value.clamped(to: scaleRange)
    }

    /// Clamps to itemSpacingRange in whole points; a non-finite value becomes the default.
    static func clampedItemSpacing(_ value: Double) -> Double {
        guard value.isFinite else { return defaultItemSpacing }
        return value.rounded().clamped(to: itemSpacingRange)
    }

    /// Whether items are drawn at the menu bar's size, unscaled.
    var isFullSize: Bool {
        scale >= 1
    }

    /// Rounds to the nearest device pixel, never below one pixel.
    static func pixelAligned(_ value: CGFloat, displayScale: CGFloat) -> CGFloat {
        let pixels = Swift.max((value * displayScale).rounded(), 1)
        return pixels / displayScale
    }

    /// A fitted glyph's size, scaled. The height lands on whole pixels and the
    /// width follows it to keep the shape. Full size returns fitted untouched.
    func scaledGlyphSize(_ fitted: CGSize) -> CGSize {
        guard !isFullSize, fitted.width > 0, fitted.height > 0 else { return fitted }
        let height = Self.pixelAligned(fitted.height * scale, displayScale: displayScale)
        let width = Self.pixelAligned(fitted.width * height / fitted.height, displayScale: displayScale)
        return CGSize(width: width, height: height)
    }

    /// The height of one row of items in the vertical and grid arrangements.
    func rowHeight(fitting contentHeight: CGFloat) -> CGFloat {
        guard !isFullSize, contentHeight > 0 else { return contentHeight }
        return Self.pixelAligned(contentHeight * scale, displayScale: displayScale)
    }

    /// The gap between items, scaled with them so a smaller bar keeps its proportions.
    func spacing(_ base: CGFloat) -> CGFloat {
        guard !isFullSize, base > 0 else { return base }
        return (base * scale * displayScale).rounded() / displayScale
    }

    /// The gap the bar puts between items for a saved item spacing, clamped and then scaled.
    func itemSpacing(points: Double) -> CGFloat {
        spacing(CGFloat(Self.clampedItemSpacing(points)))
    }
}
