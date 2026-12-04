//
//  SeamMenuBarArrangementMode.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Seam: Thaw's MenuBarArrangementMode without its SwiftUI strings.
nonisolated enum MenuBarArrangementMode: Int {
    case automatic = 0
    case manual = 1

    var permitsOrderEnforcement: Bool {
        self == .automatic
    }
}
