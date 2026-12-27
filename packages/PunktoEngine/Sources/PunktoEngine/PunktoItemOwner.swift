//
//  PunktoItemOwner.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Which running copy of an app owns its menu bar item, by Thaw's rule.
public nonisolated enum PunktoItemOwner {
    /// Copies the rule can't tell apart give the first. Off the main actor: it asks each copy over Accessibility, and one can hang.
    @concurrent
    public static func pid(ofBundleID bundleID: String, among copies: [NSRunningApplication]) async -> pid_t? {
        guard copies.count > 1 else { return copies.first?.processIdentifier }
        return ItemOwnerLookup.itemOwnerPIDs(forBundleID: bundleID, copies: { _ in copies }).first
    }
}
