//
//  RunningApplicationOwnerName.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

public extension NSRunningApplication {
    /// The name the app's menu bar items are listed under: its bundle ID, or its process name when it
    /// has none, as an executable run outside an app bundle does.
    var itemOwnerName: String? {
        bundleIdentifier ?? localizedName
    }
}

public extension Sequence<NSRunningApplication> {
    /// The names these apps' menu bar items are listed under.
    var itemOwnerNames: Set<String> {
        Set(compactMap(\.itemOwnerName))
    }
}
