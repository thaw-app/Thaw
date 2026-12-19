//
//  ThawBarItemSize.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// How large the Thaw Bar draws its items, as a share of their size in the menu bar.
///
/// Only the Thaw Bar reads this; Layout, search and the menu bar overlays keep their sizes.
public nonisolated struct ThawBarItemSize: Equatable, Sendable {
    /// Below this, a capture's glyph drops under about ten points on a notched menu bar.
    public static let minimumScale = 0.6

    /// Twice the menu bar's size, for a large display. App icons are drawn at the larger
    /// size; captures are enlarged, so they are only as sharp as the capture.
    public static let maximumScale = 2.0

    public static let scaleStep = 0.1

    /// Full size, so existing bars look unchanged.
    public static let defaultScale = 1.0

    public static let scaleRange: ClosedRange<Double> = minimumScale ... maximumScale

    /// The Thaw Bar's own gap between items, in points before scaling. macOS's
    /// menu bar spacing reaches the bar through the pictures instead, which keep
    /// the space macOS draws around each item unless they are trimmed.
    public static let itemSpacingRange: ClosedRange<Double> = 0 ... 24

    public static let itemSpacingStep = 1.0

    /// No added gap: untrimmed pictures then sit as their items do in the menu bar.
    public static let defaultItemSpacing = 0.0

    /// The height glyphs are first fitted to: the menu bar's height. Nil draws
    /// them at their intrinsic size.
    public let fittingHeight: CGFloat?

    /// The chosen scale, clamped to scaleRange.
    public let scale: CGFloat

    /// The display's backing scale, so scaled sizes land on whole pixels.
    public let displayScale: CGFloat

    /// Whether pictures are drawn without the transparent columns at their sides,
    /// so the gap between items is the item spacing alone.
    public let trimsCapturePadding: Bool

    public init(fittingHeight: CGFloat?, scale: Double = defaultScale, displayScale: CGFloat = 2, trimsCapturePadding: Bool = false) {
        self.fittingHeight = fittingHeight
        self.scale = CGFloat(Self.clampedScale(scale))
        self.displayScale = displayScale > 0 ? displayScale : 1
        self.trimsCapturePadding = trimsCapturePadding
    }

    /// Clamps to scaleRange; a non-finite value becomes the default.
    public static func clampedScale(_ value: Double) -> Double {
        guard value.isFinite else { return defaultScale }
        return value.clamped(to: scaleRange)
    }

    /// Clamps to itemSpacingRange in whole points; a non-finite value becomes the default.
    public static func clampedItemSpacing(_ value: Double) -> Double {
        guard value.isFinite else { return defaultItemSpacing }
        return value.rounded().clamped(to: itemSpacingRange)
    }

    /// Whether items are drawn at the menu bar's size, unscaled.
    public var isFullSize: Bool {
        scale == 1
    }

    /// Rounds to the nearest device pixel, never below one pixel.
    static func pixelAligned(_ value: CGFloat, displayScale: CGFloat) -> CGFloat {
        let pixels = Swift.max((value * displayScale).rounded(), 1)
        return pixels / displayScale
    }

    /// A fitted glyph's size, scaled. The height lands on whole pixels and the
    /// width follows it to keep the shape. Full size returns fitted untouched.
    public func scaledGlyphSize(_ fitted: CGSize) -> CGSize {
        guard !isFullSize, fitted.width > 0, fitted.height > 0 else { return fitted }
        let height = Self.pixelAligned(fitted.height * scale, displayScale: displayScale)
        let width = Self.pixelAligned(fitted.width * height / fitted.height, displayScale: displayScale)
        return CGSize(width: width, height: height)
    }

    /// The height of one row of items in the vertical and grid arrangements.
    public func rowHeight(fitting contentHeight: CGFloat) -> CGFloat {
        guard !isFullSize, contentHeight > 0 else { return contentHeight }
        return Self.pixelAligned(contentHeight * scale, displayScale: displayScale)
    }

    /// The height of the horizontal bar, and the height the bar's corners are rounded for:
    /// the menu bar's, or one row's when items are drawn larger, so they aren't cut off.
    public func barHeight(fitting contentHeight: CGFloat) -> CGFloat {
        Swift.max(contentHeight, rowHeight(fitting: contentHeight))
    }

    /// The gap between items, scaled with them so the bar keeps its proportions.
    func spacing(_ base: CGFloat) -> CGFloat {
        guard !isFullSize, base > 0 else { return base }
        return (base * scale * displayScale).rounded() / displayScale
    }

    /// The gap the bar puts between items for a saved item spacing, clamped and then scaled.
    public func itemSpacing(points: Double) -> CGFloat {
        spacing(CGFloat(Self.clampedItemSpacing(points)))
    }
}
