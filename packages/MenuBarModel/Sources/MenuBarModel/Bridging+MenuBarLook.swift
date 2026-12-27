//
//  Bridging+MenuBarLook.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Darwin

public extension Bridging {
    /// Whether the menu bar on displayID is dark, as macOS picks it from the desktop picture on the display's current
    /// Space, which is what Control Center draws its modules in. Nil when the display has no Space to ask about, or
    /// macOS doesn't answer.
    static func isMenuBarDark(on displayID: CGDirectDisplayID) -> Bool? {
        guard let theme = MenuBarLook.themeOnSpace, let space = getCurrentSpaceID(for: displayID) else { return nil }
        return theme(space) != 0
    }
}

/// SkyLight's SLSGetMenuAppearanceThemeOnSpace, which CoreGraphics doesn't pass on as it does the CGS calls, so it is
/// looked up when first asked for. It gives the menu bar's theme on a Space: 0 while the bar is light.
private enum MenuBarLook {
    typealias ThemeOnSpace = @convention(c) (CGSSpaceID) -> Int32

    static let themeOnSpace: ThemeOnSpace? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "SLSGetMenuAppearanceThemeOnSpace")
        .map { unsafeBitCast($0, to: ThemeOnSpace.self) }
}
