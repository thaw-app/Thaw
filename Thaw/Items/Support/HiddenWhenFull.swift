//
//  HiddenWhenFull.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// The Thaw Bar does not list them while they are gone. Kept by app, since Native hiding switches an app off whole.
enum HiddenWhenFull {
    static let key = "HiddenWhenMenuBarIsFull"

    /// Reading the revision has a list on screen drawn again when the choice changes.
    static func apps() -> Set<String> {
        _ = MenuBarItemSwitchRevision.shared.value
        return Set(Defaults.store.stringArray(forKey: key) ?? [])
    }

    nonisolated enum Entry {
        case absent, disabled, enabled
    }

    /// The planner reads the choice only while overflow runs, so without it the entry would do nothing.
    nonisolated static func entry(nativeHiding: Bool, overflowEnabled: Bool) -> Entry {
        guard nativeHiding else { return .absent }
        return overflowEnabled ? .enabled : .disabled
    }

    nonisolated static func app(of identifier: String) -> String {
        FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier(identifier))
    }

    static func set(_ isOn: Bool, apps changed: Set<String>) {
        let next = isOn ? apps().union(changed) : apps().subtracting(changed)
        Defaults.store.set(next.sorted(), forKey: key)
        MenuBarItemSwitchRevision.shared.bump()
    }

    static func reset() {
        Defaults.store.removeObject(forKey: key)
        MenuBarItemSwitchRevision.shared.bump()
    }

    /// None while everything fits, which is what brings them back.
    nonisolated static func firstToGo(lane: [String], apps: Set<String>, planned: [String], groups: MenuBarItemGroupPolicy.GroupSet) -> Set<String> {
        guard !planned.isEmpty, !apps.isEmpty else { return [] }
        var result = Set(lane.filter { apps.contains(app(of: $0)) })
        for uid in result {
            if let index = groups.groupIndex(of: uid) { result.formUnion(groups.members(ofGroup: index)) }
        }
        return result
    }

    nonisolated static func excluding(_ items: [MenuBarItem], apps: Set<String>, isOverflowed: (MenuBarItem) -> Bool) -> [MenuBarItem] {
        guard !apps.isEmpty else { return items }
        return items.filter { !(apps.contains(app(of: $0.uniqueIdentifier)) && isOverflowed($0)) }
    }
}
