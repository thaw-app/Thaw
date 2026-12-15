//
//  MenuBarItemRowImage.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

// MARK: - Item image

/// An item in a list row, as Layout draws it: its menu bar picture, else its app icon.
/// A one-colour picture takes the row's ink, so a white glyph stays readable.
struct MenuBarItemRowImage: View {
    @Environment(AppState.self) private var appState
    /// Grows with the text size. Menu bar pictures don't: scaling them up blurs them.
    @ThawScaledMetric private var iconBox = PanelRow.iconBox

    /// A menu bar glyph's height, so pictures sit in the row as on the bar.
    static let defaultGlyphHeight: CGFloat = 18
    /// The widest a picture is drawn, so a long text item leaves room for its name.
    private static let maxWidth: CGFloat = 120

    let item: MenuBarItem
    /// A fixed column the picture is centred in and scaled down to fit, so names line up.
    var columnWidth: CGFloat?
    var glyphHeight: CGFloat = Self.defaultGlyphHeight
    /// Leaves out a capture's transparent sides, as pictureSize measures it.
    var trimsPadding = false

    /// The glyph's height-fitted size, scaled down whole when it is wider than limit.
    static func drawnSize(of image: MenuBarItemDisplayImage, height: CGFloat, limit: CGFloat, trimsPadding: Bool = false) -> CGSize {
        let size = image.targetSize(fittingHeight: height, trimsCapturePadding: trimsPadding)
        guard size.width > limit else { return size }
        return CGSize(width: limit, height: size.height * limit / size.width)
    }

    private static func image(for item: MenuBarItem, appState: AppState) -> MenuBarItemDisplayImage? {
        OverflowFallbackIcon.resolvedImage(
            for: item,
            section: appState.menuBarManager.sectionController.section(for: item),
            appState: appState,
            capturedImage: appState.imageCache.image(for: item.tag)
        )
    }

    /// The picture's size before any fitting: a capture at the menu bar's size without its transparent sides, an
    /// icon at its own. Nil when the row falls back to the app's icon box.
    static func pictureSize(of item: MenuBarItem, appState: AppState) -> CGSize? {
        image(for: item, appState: appState)?.targetSize(fittingHeight: nil, trimsCapturePadding: true)
    }

    var body: some View {
        let image = Self.image(for: item, appState: appState)
        Group {
            if let image {
                MenuBarItemGlyph(
                    image: image,
                    fittingHeight: glyphHeight,
                    reinksCaptures: true,
                    trimsCapturePadding: trimsPadding,
                    drawnSize: Self.drawnSize(of: image, height: glyphHeight, limit: columnWidth ?? Self.maxWidth, trimsPadding: trimsPadding)
                )
                .foregroundStyle(.primary)
            } else {
                MenuBarItemSourceIcon(item: item, length: iconBox)
            }
        }
        .frame(width: columnWidth)
        .frame(minWidth: iconBox, minHeight: iconBox)
    }
}

// MARK: - Source app icon

/// The icon of the app a menu bar item belongs to.
///
/// The same icon the Thaw Bar and Layout fall back to, so a system module such as
/// Bluetooth shows its own symbol. An unresolved owner gets a placeholder.
struct MenuBarItemSourceIcon: View {
    /// Inset for a symbol, so it doesn't look larger than the app icons beside it.
    private static let symbolInset: CGFloat = 4

    let item: MenuBarItem
    let length: CGFloat

    var body: some View {
        if let sourceAppIcon = OverflowFallbackIcon.itemIcon(for: item) {
            Image(nsImage: sourceAppIcon)
                .resizable()
                .scaledToFit()
                .padding(sourceAppIcon.isTemplate ? Self.symbolInset : 0)
                .frame(width: length, height: length)
        } else {
            MenuBarItemPlaceholderIcon(length: length)
        }
    }
}
