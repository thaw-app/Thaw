//
//  PunktoHider.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// What Punkto asks the kit to hide. The calls into the kit are in PunktoHider+Live.swift.
extension PunktoHider {
    /// The bundle an item belongs to: the one that created it, else the one that owns its window.
    nonisolated static func bundleID(of item: MenuBarItem) -> String? {
        item.tag.namespace.bundleIdentifier
            ?? item.sourceApplication?.bundleIdentifier
            ?? item.owningApplication?.bundleIdentifier
    }

    /// Every item of a chosen app goes to the hidden section, and every other item stays visible.
    /// macOS hides by app, so the items of one app always travel together.
    nonisolated static func assignment(
        hiding bundleIDs: Set<String>,
        items: [MenuBarItem],
        bundleID: (MenuBarItem) -> String? = bundleID(of:)
    ) -> [String: MenuBarSectionName] {
        var assignment = [String: MenuBarSectionName]()
        for item in items where item.canBeHidden {
            let hidden = bundleID(item).map(bundleIDs.contains) ?? false
            assignment[item.uniqueIdentifier] = hidden ? .hidden : .visible
        }
        return assignment
    }

    /// The same, for when the menu bar can't be read: the kit conceals identifiers, each owned
    /// by a bundle, so every app gets one stand-in identifier.
    nonisolated static func input(
        hiding bundleIDs: Set<String>
    ) -> (assignment: [String: MenuBarSectionName], owners: [String: String]) {
        var assignment = [String: MenuBarSectionName]()
        var owners = [String: String]()
        for bundleID in bundleIDs {
            let identifier = "punkto:\(bundleID)"
            assignment[identifier] = .hidden
            owners[identifier] = bundleID
        }
        return (assignment, owners)
    }
}
