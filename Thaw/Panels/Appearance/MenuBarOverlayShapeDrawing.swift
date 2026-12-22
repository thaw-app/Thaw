//
//  MenuBarOverlayShapeDrawing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

enum MenuBarOverlayShapeDrawing {
    /// Draw the shadow outside the shape, then clip the fill and border to its interior.
    static func draw(
        path: NSBezierPath,
        in bounds: CGRect,
        context: NSGraphicsContext,
        configuration: MenuBarAppearancePartialConfiguration,
        fill: () -> Void
    ) {
        if configuration.hasShadow {
            context.saveGraphicsState()
            defer { context.restoreGraphicsState() }
            let shadowClipPath = NSBezierPath(rect: bounds)
            shadowClipPath.append(path.reversed)
            shadowClipPath.setClip()
            path.drawShadow(color: .black.withAlphaComponent(0.5), radius: 5)
        }

        do {
            context.saveGraphicsState()
            defer { context.restoreGraphicsState() }
            path.setClip()
            fill()
        }

        guard configuration.hasBorder, configuration.tintKind != .glass,
              let borderColor = NSColor(cgColor: configuration.borderColor)
        else {
            return
        }
        context.saveGraphicsState()
        defer { context.restoreGraphicsState() }
        path.lineWidth = configuration.borderWidth * 2
        if let pattern = configuration.borderStyle.dashPattern(width: configuration.borderWidth) {
            path.setLineDash(pattern, count: pattern.count, phase: 0)
        }
        path.setClip()
        borderColor.setStroke()
        path.stroke()
    }

    /// Draws the background shadow at the top edge of the given rectangle.
    static func drawBackgroundShadow(in rect: CGRect, configuration: MenuBarAppearancePartialConfiguration) {
        guard configuration.backgroundHasShadow else { return }
        guard let gradient = NSGradient(
            colors: [
                NSColor(white: 0.0, alpha: 0.0),
                NSColor(white: 0.0, alpha: 0.2),
            ]
        ) else { return }
        let shadowBounds = CGRect(
            x: rect.minX,
            y: rect.minY - 5,
            width: rect.width,
            height: 5
        )
        gradient.draw(in: shadowBounds, angle: 90)
    }

    /// Draws the background border at the top edge of the given rectangle.
    static func drawBackgroundBorder(in rect: CGRect, configuration: MenuBarAppearancePartialConfiguration) {
        guard configuration.backgroundHasBorder else { return }
        guard let color = NSColor(cgColor: configuration.backgroundBorderColor) else { return }
        let borderBounds = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: configuration.backgroundBorderWidth
        )
        color.setFill()
        NSBezierPath(rect: borderBounds).fill()
    }
}
