//
//  ThawBarContentView+ItemSize.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI

extension ThawBarItemSize {
    /// A status item's height, which the pictures in the bar are cropped to. An icon standing in
    /// for a picture is fitted to it, so it isn't smaller than the pictures beside it.
    static let appIconHeight: CGFloat = 24

    /// The size the Thaw Bar draws an item's glyph at: fitted to the menu bar's
    /// height, or an icon standing in for a picture to a picture's, then scaled.
    /// A picture is as wide as its trimmed pixels when trimsCapturePadding is on.
    @MainActor
    func glyphSize(for image: MenuBarItemDisplayImage) -> CGSize {
        guard case .icon = image else {
            return scaledGlyphSize(image.targetSize(fittingHeight: fittingHeight, trimsCapturePadding: trimsCapturePadding))
        }
        let intrinsic = image.pointSize
        let limit = min(fittingHeight.flatMap { $0 > 0 ? $0 : nil } ?? Self.appIconHeight, Self.appIconHeight)
        guard intrinsic.height > 0 else { return scaledGlyphSize(intrinsic) }
        // Down only, like every other glyph: a small icon isn't blurred up.
        let fit = min(1, limit / intrinsic.height)
        return scaledGlyphSize(CGSize(width: intrinsic.width * fit, height: intrinsic.height * fit))
    }
}

/// Kept out of ThawBarContentView.swift, which is at its SwiftLint baseline length.
extension ThawBarContentView {
    /// The item size and trimming saved for this bar's display.
    var itemSizing: ThawBarItemSize {
        let arrangement = arrangement
        return ThawBarItemSize(
            fittingHeight: itemMaxHeight,
            scale: arrangement.itemScale,
            displayScale: screen.backingScaleFactor,
            trimsCapturePadding: arrangement.trimsItemMargins
        )
    }

    /// The names under the items, when this bar's display shows them.
    var itemLabel: ThawBarItemLabel? {
        arrangement.showsItemNames && layout != .list ? ThawBarItemLabel(scale: itemSizing.scale) : nil
    }

    /// The height a row keeps for its pictures.
    var glyphRowHeight: CGFloat {
        itemSizing.rowHeight(fitting: contentHeight)
    }

    /// One row's height in the arrangements with several.
    var itemRowHeight: CGFloat {
        if layout == .list { return listMetrics.rowHeight(fitting: glyphRowHeight) }
        return itemLabel?.itemHeight(inRow: glyphRowHeight) ?? glyphRowHeight
    }

    /// The height the bar's corners are rounded for in every arrangement: the menu bar's, so the bar
    /// lines up under it, until items are drawn larger than in the menu bar. Names leave it alone, since
    /// rounder corners would cut into them.
    var cornerHeight: CGFloat {
        itemSizing.barHeight(fitting: contentHeight)
    }

    /// The horizontal bar's height.
    var barHeight: CGFloat {
        max(cornerHeight, itemRowHeight)
    }

    /// The width item takes in the bar: its picture's, or its name's when that is wider.
    func itemWidth(_ item: MenuBarItem, image: MenuBarItemDisplayImage) -> CGFloat {
        max(itemSizing.glyphSize(for: image).width, itemLabel?.width(of: source.name(for: ThawBarEntry(item: item))) ?? 0)
    }
}
