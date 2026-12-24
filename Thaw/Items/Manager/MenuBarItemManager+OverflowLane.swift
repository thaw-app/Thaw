//
//  MenuBarItemManager+OverflowLane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import MenuBarModel

/// While an item is concealed macOS can move it in the recorded order, and the next pass would then conceal a different set.
/// Items not concealed follow the recorded order, so a drag still counts.
nonisolated struct OverflowSlotMemory {
    private(set) var reference = [String]()

    /// Concealed items go after the one they followed at the last pass.
    mutating func plannerOrder(recorded: [String], concealed: Set<String>) -> [String] {
        let known = Set(reference)
        let hidden = recorded.filter { known.contains($0) && ItemConcealment.isConcealed($0, in: concealed) }
        guard !hidden.isEmpty else {
            reference = recorded
            return recorded
        }
        let hiddenSet = Set(hidden)
        let order = AuthoredLayout.reinsertingConcealed(
            reference.filter(hiddenSet.contains),
            into: recorded.filter { !hiddenSet.contains($0) },
            reference: reference
        )
        reference = order
        return order
    }

    mutating func adopt(edited order: [String]) {
        reference = order
    }
}

@MainActor
final class OverflowSlotStore: OverflowPassPart {
    var memory = OverflowSlotMemory()
}

extension MenuBarItemManager {
    private var overflowSlotStore: OverflowSlotStore {
        overflowPassState.part()
    }

    /// Published to OverflowSlotReference, so the saved order and the overflow area agree with the planner.
    func overflowPlannerOrder(recorded: [String]) -> [String] {
        // Layout's edits write the reference in both modes, so Standard hiding clears it instead of keeping an old one.
        guard host.isNativeHidingActive() else {
            overflowSlotStore.memory = OverflowSlotMemory()
            OverflowSlotReference.reset()
            return recorded
        }
        let concealed = sectionController?.overflowHiddenIdentifiers ?? []
        if let edited = OverflowSlotReference.takeEdit() {
            overflowSlotStore.memory.adopt(edited: edited)
        }
        let order = overflowSlotStore.memory.plannerOrder(recorded: recorded, concealed: concealed)
        OverflowSlotReference.notePlanned(overflowSlotStore.memory.reference)
        return order
    }
}

extension MenuBarItemManager {
    /// Apps Native hiding cannot switch off, or leaves alone, stay drawn whatever the plan says.
    func overflowUnhideableApps() -> Set<String> {
        guard host.isNativeHidingActive(), let menuBarManager = appState?.menuBarManager else { return [] }
        return menuBarManager.nativeUntrackedBundleIDs.union(menuBarManager.nativeLeftAloneBundleIDs)
    }

    /// By the owning app's bundle identifier, as Layout decides its limits.
    nonisolated static func isUnhideable(bundleID: String?, namespace: String, apps: Set<String>) -> Bool {
        apps.contains(bundleID ?? namespace)
    }

    func isUnhideable(_ item: MenuBarItem, among apps: Set<String>) -> Bool {
        !apps.isEmpty && Self.isUnhideable(bundleID: item.sourceApplication?.bundleIdentifier, namespace: item.tag.namespace.description, apps: apps)
    }

    /// Under Native hiding every app is one unit, grouped or not, since macOS switches it on and off whole.
    func overflowGroups(_ visibleLive: [MenuBarItem]) -> MenuBarItemGroupPolicy.GroupSet {
        let groups = Self.groupPolicySet(for: visibleLive, groupSet: host.groupSet())
        guard host.isNativeHidingActive() else { return groups }
        return groups.bindingApps(in: visibleLive.map(\.uniqueIdentifier), switches: sharedSwitches(among: visibleLive))
    }

    /// For each app that shares its switch in Control Center with others, such as a helper inside it, one name for all of them.
    private func sharedSwitches(among items: [MenuBarItem]) -> [String: String] {
        let owners = Dictionary(items.map { (FoldedAbsentees.namespace(of: $0.uniqueIdentifier), $0) }, uniquingKeysWith: { first, _ in first })
            .filter { FoldedAbsentees.isMovable(namespace: $0.key) }
        guard owners.count > 1 else { return [:] }
        var names = [String: String]()
        return owners.sorted { $0.key < $1.key }.reduce(into: [:]) { result, owner in
            guard let path = host.appPath(owner.value) else { return }
            names[path] = names[path] ?? owner.key
            result[owner.key] = names[path]
        }
    }
}

extension MenuBarItemGroupPolicy.GroupSet {
    /// Merges into groups that already hold any of the app's items.
    nonisolated func bindingApps(in lane: [String], switches: [String: String] = [:]) -> Self {
        var members = groups
        let byApp = Dictionary(grouping: lane) { identifier in
            let app = FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier(identifier))
            return switches[app] ?? app
        }
        for (app, items) in byApp.sorted(by: { $0.key < $1.key }) where items.count > 1 && FoldedAbsentees.isMovable(namespace: app) {
            let owned = Set(items)
            let holding = members.indices.filter { !owned.isDisjoint(with: members[$0]) }
            guard let first = holding.first else {
                members.append(items)
                continue
            }
            var merged = holding.flatMap { members[$0] }
            merged += items.filter { !merged.contains($0) }
            for index in holding.reversed() {
                members.remove(at: index)
            }
            members.insert(merged, at: first)
        }
        return Self(groups: members)
    }
}
