//
//  PunktoPuckIcon.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The small cylinder beside the P in Punkto's app icon, drawn as a template for the menu bar:
/// outlined while everything is on the bar, solid while apps are hidden.
enum PunktoPuckIcon {
    private static let size = NSSize(width: 17, height: 17)
    private static let width: CGFloat = 10
    private static let height: CGFloat = 11
    /// The depth of the top and bottom ellipses: the isometric view in the app icon.
    private static let rim: CGFloat = 4.4
    private static let line: CGFloat = 1.1

    static func image(filled: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let body = CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
            let top = CGRect(x: body.minX, y: body.maxY - rim, width: width, height: rim)
            let bottom = CGRect(x: body.minX, y: body.minY, width: width, height: rim)
            context.setFillColor(NSColor.black.cgColor)
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineWidth(line)
            if filled {
                context.fillEllipse(in: top)
                context.fill(CGRect(x: body.minX, y: bottom.midY, width: width, height: top.midY - bottom.midY))
                context.fillEllipse(in: bottom)
                // The top face is told apart from the side by a thin gap along its front edge.
                context.setBlendMode(.destinationOut)
                context.setLineWidth(line * 0.9)
                addFrontArc(of: top, to: context)
                context.strokePath()
            } else {
                context.strokeEllipse(in: top.insetBy(dx: line / 2, dy: line / 2))
                context.move(to: CGPoint(x: body.minX + line / 2, y: top.midY))
                context.addLine(to: CGPoint(x: body.minX + line / 2, y: bottom.midY))
                context.move(to: CGPoint(x: body.maxX - line / 2, y: top.midY))
                context.addLine(to: CGPoint(x: body.maxX - line / 2, y: bottom.midY))
                addFrontArc(of: bottom.insetBy(dx: line / 2, dy: line / 2), to: context)
                context.strokePath()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The lower half of an ellipse, added to the context's path.
    private static func addFrontArc(of rect: CGRect, to context: CGContext) {
        // Starts its own subpath, so no line joins it to the sides.
        context.move(to: CGPoint(x: rect.minX, y: rect.midY))
        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.scaleBy(x: rect.width / 2, y: rect.height / 2)
        context.addArc(center: .zero, radius: 1, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        context.restoreGState()
    }
}
