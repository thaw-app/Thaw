//
//  MenuBarOverlayPanel+Level.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension MenuBarOverlayPanel {
    /// AppKit moves a window below the main menu level out from under the menu bar, which this one belongs behind.
    override func constrainFrameRect(_ frameRect: NSRect, to _: NSScreen?) -> NSRect {
        frameRect
    }

    /// Moves the panel behind the menu bar whenever a tint or shape is active
    /// so the menu bar's own blur blends the content and items stay crisp.
    func updateWindowLevel(isFullscreenSpace: Bool) {
        guard let appState else { return }
        let config = appState.appearanceManager.effectiveConfiguration
        let current = config.current
        let surface = appState.appearanceManager.previewConfiguration ?? current
        let usesEdgeGlass = (surface.tintKind == .glass && surface.tintGlassStyle == .edge)
            || (surface.backgroundKind == .glass && surface.backgroundGlassStyle == .edge)
        let newLevel = Self.overlayLevel(
            hasAppearance: usesEdgeGlass || current.tintKind != .noTint
                || config.shapeKind != .noShape || current.backgroundKind != .none,
            isFullscreenSpace: isFullscreenSpace,
            usesEdgeGlass: usesEdgeGlass
        )
        guard level != newLevel else { return }
        level = newLevel
        tintRecovery.follow(self)
    }

    /// Keep the current opacity only when refreshing an existing desktop overlay.
    static nonisolated func shouldStartTransparent(isVisible: Bool, isFullscreenSpace: Bool) -> Bool {
        !isVisible || isFullscreenSpace
    }

    /// Edge refracts whatever is underneath it. Keep it below the app menu
    /// as well as the status items, even on a desktop Space.
    static nonisolated func overlayLevel(
        hasAppearance: Bool,
        isFullscreenSpace: Bool,
        usesEdgeGlass: Bool = false
    ) -> NSWindow.Level {
        guard hasAppearance else { return .statusBar }
        let key: CGWindowLevelKey = isFullscreenSpace || usesEdgeGlass ? .mainMenuWindow : .statusWindow
        return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(key)) - 1)
    }
}
