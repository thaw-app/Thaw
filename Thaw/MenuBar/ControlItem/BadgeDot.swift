//
//  BadgeDot.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The dot on an app's menu bar icon while a hidden app shows a Dock badge. Punkto links this file.
enum BadgeDot {
    /// image, with the badge dot when showsDot.
    static func badged(_ image: NSImage?, showsDot: Bool) -> NSImage? {
        showsDot ? image.map(withBadgeDot) : image
    }

    /// image with a dot in its top-trailing corner and a clear ring cut around it, so the dot reads apart
    /// from the icon. A template icon gets a template dot for the menu bar to ink; a color icon a red one.
    static func withBadgeDot(_ image: NSImage) -> NSImage {
        let size = image.size
        let diameter = (min(size.width, size.height) * 0.4).rounded()
        let dot = CGRect(x: size.width - diameter, y: size.height - diameter, width: diameter, height: diameter)
        let isTemplate = image.isTemplate
        let badged = NSImage(size: size, flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The layer keeps the clear ring inside this image, not the button drawn beneath it.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: bounds)
            context.setBlendMode(.clear)
            context.fillEllipse(in: dot.insetBy(dx: -1.5, dy: -1.5))
            context.setBlendMode(.normal)
            context.setFillColor(isTemplate ? NSColor.black.cgColor : NSColor.systemRed.cgColor)
            context.fillEllipse(in: dot)
            context.endTransparencyLayer()
            return true
        }
        badged.isTemplate = isTemplate
        return badged
    }
}
