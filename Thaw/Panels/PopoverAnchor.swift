//
//  PopoverAnchor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

extension PopoverAnchor {
    /// The screen a summoned surface hangs from when the caller names none.
    ///
    /// The pointer's screen wins over .main: the user expects the surface
    /// where they made the gesture.
    static var defaultScreen: NSScreen? {
        NSScreen.screenWithMouseOrMain
    }
}
