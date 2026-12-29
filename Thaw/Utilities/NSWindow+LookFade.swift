//
//  NSWindow+LookFade.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension NSWindow {
    private static let lookFadeDuration: TimeInterval = 0.2

    /// Shows or hides the window through its opacity, fading when asked to and Reduce Motion is off.
    /// Setting it at once also ends a fade under way.
    /// - Parameter completion: Runs when the opacity is reached, or before this returns when it doesn't fade.
    ///   A later call can have changed the opacity by then.
    func setLookShown(
        _ shown: Bool,
        fading: Bool,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
        completion: (@MainActor () -> Void)? = nil
    ) {
        let alpha: CGFloat = shown ? 1 : 0
        guard fading, !reduceMotion, alphaValue != alpha else {
            alphaValue = alpha
            completion?()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.lookFadeDuration
            animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { completion?() }
        }
    }
}
