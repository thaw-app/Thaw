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
}
