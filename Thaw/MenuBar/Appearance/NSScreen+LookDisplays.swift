//
//  NSScreen+LookDisplays.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension NSScreen {
    /// The managed screens whose menu bar shows Thaw's look: every one, or only
    /// the built-in display when builtInOnly is set, which leaves none with the lid closed.
    static func screensShowingLook(builtInOnly: Bool) -> [NSScreen] {
        displaysShowingLook(managedScreens, builtInOnly: builtInOnly) { CGDisplayIsBuiltin($0.displayID) != 0 }
    }

    /// The rule behind screensShowingLook(builtInOnly:), for any kind of display.
    static nonisolated func displaysShowingLook<Display>(_ displays: [Display], builtInOnly: Bool, isBuiltIn: (Display) -> Bool) -> [Display] {
        builtInOnly ? displays.filter(isBuiltIn) : displays
    }
}
