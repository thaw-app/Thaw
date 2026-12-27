//
//  LayoutBarItemView+Placeholder.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension LayoutBarItemView {
    /// The picture for a tile with no capture, such as an app Native hiding keeps off the bar:
    /// Thaw's chosen icon for its own item, else the app's icon, else the generic menu bar glyph.
    static func makePlaceholderImage(for item: MenuBarItem, appState: AppState) -> NSImage? {
        OverflowFallbackIcon.selectedThawIcon(for: item, appState: appState) ?? OverflowFallbackIcon.image(for: item)
    }

    /// Draws the grey box Layout shows for a tile with no picture, and returns the
    /// square its icon goes in, or nil when the box is too small to hold one.
    static func drawPlaceholderBox(in bounds: CGRect) -> CGRect? {
        let placeholderRect = bounds.insetBy(
            dx: Metrics.placeholderHorizontalInset,
            dy: Metrics.placeholderVerticalInset
        )
        let backgroundPath = NSBezierPath(
            roundedRect: placeholderRect,
            xRadius: Metrics.placeholderCornerRadius,
            yRadius: Metrics.placeholderCornerRadius
        )
        NSColor.quaternaryLabelColor.withAlphaComponent(MenuBarItemPlaceholderStyle.fillOpacity).setFill()
        backgroundPath.fill()

        NSColor.separatorColor.withAlphaComponent(MenuBarItemPlaceholderStyle.borderOpacity).setStroke()
        backgroundPath.lineWidth = 1
        backgroundPath.stroke()

        let iconBounds = placeholderRect.insetBy(
            dx: Metrics.iconInset,
            dy: Metrics.iconInset
        )
        let iconSide = min(iconBounds.width, iconBounds.height)
        guard iconSide > 0 else {
            return nil
        }

        return CGRect(
            x: placeholderRect.midX - (iconSide / 2),
            y: placeholderRect.midY - (iconSide / 2),
            width: iconSide,
            height: iconSide
        )
    }
}
