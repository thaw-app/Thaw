//
//  ThawIconMotion+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension ThawIconMotion {
    /// The motion on the status button, off under the hidden flag or Reduce Motion.
    static func live() -> ThawIconMotion {
        ThawIconMotion(environment: Environment(
            isAllowed: {
                !Defaults.bool(forKey: .disableIconMotion) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            },
            draw: drawFrame,
            now: { Date() },
            sleep: { try await Task.sleep(for: $0) }
        ))
    }

    /// One frame: both images centred at the frame's scale, the old fading out as the new fades in. The new
    /// one is added to the old rather than laid over it, so where the two overlap the icon stays solid.
    nonisolated static func drawFrame(from: NSImage, to: NSImage, frame: ThawIconMotionPlan.Frame) -> NSImage {
        let canvas = to.size
        let image = NSImage(size: canvas, flipped: false) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            context.cgContext.saveGState()
            // Adding starts from a clear layer, so it never brightens whatever the frame is drawn over.
            context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(from, alpha: 1 - frame.blend, mode: .normal, scale: frame.scale, in: canvas, context: context)
            draw(to, alpha: frame.blend, mode: .plusLighter, scale: frame.scale, in: canvas, context: context)
            context.cgContext.endTransparencyLayer()
            context.cgContext.restoreGState()
            return true
        }
        image.isTemplate = to.isTemplate
        image.accessibilityDescription = to.accessibilityDescription
        return image
    }

    private nonisolated static func draw(_ image: NSImage, alpha: Double, mode: CGBlendMode, scale: CGFloat, in canvas: CGSize, context: NSGraphicsContext) {
        let rect = ThawIconMotionPlan.drawRect(for: image.size, in: canvas, scale: scale)
        var proposed = rect
        guard let cgImage = image.cgImage(forProposedRect: &proposed, context: context, hints: nil) else { return }
        context.cgContext.setAlpha(alpha)
        context.cgContext.setBlendMode(mode)
        context.cgContext.draw(cgImage, in: rect)
    }
}
