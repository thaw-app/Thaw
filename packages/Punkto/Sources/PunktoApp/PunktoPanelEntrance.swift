//
//  PunktoPanelEntrance.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The panel drops a few points from the bar as it fades in, as the Punkto Bar does. Its process ends
/// when it closes, so there's no exit to animate.
@MainActor
enum PunktoPanelEntrance {
    private static let animationKey = "punktoPanelEntrance"
    private static let drop: CGFloat = 6
    private static let startScale: CGFloat = 0.97
    private static let timing = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)

    static func duration(reduceMotion: Bool) -> TimeInterval {
        reduceMotion ? 0.1 : 0.16
    }

    /// Scaled about the top center and lifted toward the menu bar; AppKit's layer y runs up.
    static func startTransform(size: CGSize) -> CATransform3D {
        let toOrigin = CATransform3DMakeTranslation(-size.width / 2, -size.height, 0)
        let scaled = CATransform3DConcat(toOrigin, CATransform3DMakeScale(startScale, startScale, 1))
        return CATransform3DConcat(scaled, CATransform3DMakeTranslation(size.width / 2, size.height + drop, 0))
    }

    static func present(
        _ panel: NSWindow,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        if !reduceMotion, let content = panel.contentView {
            let animation = CABasicAnimation(keyPath: "transform")
            animation.fromValue = NSValue(caTransform3D: startTransform(size: content.bounds.size))
            animation.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            animation.duration = duration(reduceMotion: false)
            animation.timingFunction = timing
            content.wantsLayer = true
            content.layer?.add(animation, forKey: animationKey)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration(reduceMotion: reduceMotion)
            context.timingFunction = timing
            panel.animator().alphaValue = 1
        }
    }
}
