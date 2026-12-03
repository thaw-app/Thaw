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
    /// MenuBarAgent hosts other apps' items too, so its namespace doesn't name their app.
    nonisolated static func bundleID(of item: MenuBarItem) -> String? {
        let namespace = item.tag.namespace == .menuBarAgent ? nil : item.tag.namespace.bundleIdentifier
        return namespace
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
            let identifier = standInIdentifier(for: bundleID)
            assignment[identifier] = .hidden
            owners[identifier] = bundleID
        }
        return (assignment, owners)
    }

    /// The identifier input(hiding:) conceals an app under. No item on the bar has it.
    nonisolated static func standInIdentifier(for bundleID: String) -> String {
        "punkto:\(bundleID)"
    }

    nonisolated static func isStandIn(_ identifier: String) -> Bool {
        identifier.hasPrefix("punkto:")
    }
}
