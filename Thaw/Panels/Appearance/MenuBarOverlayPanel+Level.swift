//
//  MenuBarOverlayPanel+Level.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension MenuBarOverlayPanel {
    /// Keep the current opacity only when refreshing an existing desktop overlay.
    static nonisolated func shouldStartTransparent(isVisible: Bool, isFullscreenSpace: Bool) -> Bool {
        !isVisible || isFullscreenSpace
    }

    /// The level that keeps an appearance under the menu bar's items.
    /// A fullscreen Space draws its bar at the main-menu level, where an equal-level panel ordered front covers the items.
    static nonisolated func overlayLevel(hasAppearance: Bool, isFullscreenSpace: Bool) -> NSWindow.Level {
        guard hasAppearance else { return .statusBar }
        let key: CGWindowLevelKey = isFullscreenSpace ? .mainMenuWindow : .statusWindow
        return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(key)) - 1)
    }
}
