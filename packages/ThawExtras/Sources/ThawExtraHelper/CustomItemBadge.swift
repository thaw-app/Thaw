//
//  CustomItemBadge.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// An app's Dock badge in the top-trailing corner of an item's icon, like the dot on the Thaw icon: a template
/// icon gets a template badge for the menu bar to ink, with the label cut out; a color icon a red one.
enum CustomItemBadge {
    /// A longer label, such as a word, draws as a dot so the item keeps its width.
    static let longestLabel = 3
    static let height: CGFloat = 10

    /// image with label in its corner; image itself when there is no label.
    static func badged(_ image: NSImage, label: String?) -> NSImage {
        guard let label = label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else { return image }
        let text = label.count <= longestLabel ? label : ""
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: NSColor.white]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let width = max(height, (textSize.width + 4).rounded(.up))
        let size = NSSize(width: max(image.size.width, width), height: max(image.size.height, height))
        let capsule = CGRect(x: size.width - width, y: size.height - height, width: width, height: height)
        let isTemplate = image.isTemplate
        let badged = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The layer keeps the cut-outs inside this image, not the button drawn beneath it.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: CGRect(origin: .zero, size: image.size))
            context.setBlendMode(.clear)
            NSBezierPath(roundedRect: capsule.insetBy(dx: -1.5, dy: -1.5), xRadius: height / 2 + 1.5, yRadius: height / 2 + 1.5).fill()
            context.setBlendMode(.normal)
            (isTemplate ? NSColor.black : NSColor.systemRed).setFill()
            NSBezierPath(roundedRect: capsule, xRadius: height / 2, yRadius: height / 2).fill()
            if isTemplate {
                context.setBlendMode(.clear)
            }
            let origin = CGPoint(x: capsule.midX - textSize.width / 2, y: capsule.midY - textSize.height / 2)
            (text as NSString).draw(at: origin, withAttributes: attributes)
            context.endTransparencyLayer()
            return true
        }
        badged.isTemplate = isTemplate
        badged.accessibilityDescription = image.accessibilityDescription
        return badged
    }
}
