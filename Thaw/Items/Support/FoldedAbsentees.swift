//
//  FoldedAbsentees.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// An item folded behind the arrow can leave the Accessibility walk, and the planner would charge it nothing.
/// Counts only running third-party apps, on a settled bar with the arrow up, and stays counted while overflow conceals it.
nonisolated enum FoldedAbsentees {
    /// `runningBundleIDs` walks every running app, so it is read only once an identifier passes the other tests.
    static func identifiers(
        recordedVisible: [String],
        inventory: Set<String>,
        runningBundleIDs: @autoclosure () -> Set<String>,
        concealed: Set<String>,
        nativeOverflowActive: Bool,
        settled: Bool
    ) -> [String] {
        let present = Set(inventory.map(MenuBarItemTag.canonicalPersistentIdentifier))
        var seen = Set<String>()
        var running: Set<String>?
        return recordedVisible.filter { identifier in
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
            let owner = namespace(of: canonical)
            guard !present.contains(canonical), seen.insert(canonical).inserted, isMovable(namespace: owner),
                  (nativeOverflowActive && settled) || concealed.contains(canonical)
            else { return false }
            let bundles = running ?? runningBundleIDs()
            running = bundles
            return bundles.contains(owner)
        }
    }

    /// An app that is switched off, or cannot be, has no item behind the arrow.
    static func leavingOut(_ identifiers: [String], apps: Set<String>) -> [String] {
        guard !apps.isEmpty else { return identifiers }
        return identifiers.filter { !apps.contains(namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0))) }
    }

    static func isMovable(namespace: String) -> Bool {
        !namespace.isEmpty && !namespace.hasPrefix("com.apple.") && !namespace.hasPrefix("com.stonerl.Thaw")
    }

    static func namespace(of identifier: String) -> String {
        identifier.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
    }

    /// Each absentee goes before the first item that follows it in the recorded order.
    static func lane(_ lane: [String], inserting absentees: [String], recorded: [String]) -> [String] {
        guard !absentees.isEmpty else { return lane }
        let canonicalRecorded = recorded.map(MenuBarItemTag.canonicalPersistentIdentifier)
        var result = lane
        for absentee in absentees {
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(absentee)
            guard let slot = canonicalRecorded.firstIndex(of: canonical) else { continue }
            let followers = Set(canonicalRecorded[(slot + 1)...])
            let index = result.firstIndex { followers.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
            result.insert(canonical, at: index ?? result.count)
        }
        return result
    }
}
