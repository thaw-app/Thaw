//
//  ThawMenuBarIdentity.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Identifies menu bar items owned by Thaw across the app and the runtime kit.
public enum ThawMenuBarIdentity {
    public static let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.stonerl.Thaw"
    public static let displayName = Bundle.main.displayName

    public static var ownedBundleIdentifiers: Set<String> {
        [bundleIdentifier]
    }

    public static func owns(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return ownedBundleIdentifiers.contains(bundleIdentifier)
    }

    /// Whether bundleID is the app `thaw` or one of its helpers and modules, which take its ID
    /// plus a suffix such as ".extra.space" or ".module.widgets". Thaw and Punkto both ask.
    public static func isFamily(_ bundleID: String, of thaw: String) -> Bool {
        bundleID == thaw || bundleID.hasPrefix(thaw + ".")
    }
}
