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

extension MenuBarItemGroupPolicy.GroupSet {
    /// Native hiding switches an app off whole, so concealing its drawn items without the folded ones frees nothing.
    func adding(foldedAbsentees absentees: [String], lane: [String]) -> Self {
        guard !absentees.isEmpty else { return self }
        var members = groups
        for absentee in absentees.sorted() {
            let owner = FoldedAbsentees.namespace(of: absentee)
            let isOwned = { (identifier: String) in FoldedAbsentees.namespace(of: identifier) == owner }
            if let index = members.firstIndex(where: { $0.contains(where: isOwned) }) {
                members[index].append(absentee)
                continue
            }
            let siblings = lane.filter { isOwned($0) && $0 != absentee && !members.joined().contains($0) }
            guard !siblings.isEmpty else { continue }
            members.append(siblings + [absentee])
        }
        return Self(groups: members)
    }
}

@MainActor
final class FoldedAbsenteeStore: OverflowPassPart {
    var widths = [String: CGFloat]()
    var order = [String]()
    var recorded = [String]()
}

extension MenuBarItemManager {
    private var foldedAbsenteeStore: FoldedAbsenteeStore {
        overflowPassState.part()
    }

    func foldedAbsenteeWidths() -> [String: CGFloat] {
        foldedAbsenteeStore.widths
    }

    func laneWithFoldedAbsentees(_ lane: [String]) -> [String] {
        FoldedAbsentees.lane(lane, inserting: foldedAbsenteeStore.order, recorded: foldedAbsenteeStore.recorded)
    }

    /// Asked only about missing items overflow does not conceal, since it reads the system's list.
    private func appsWithNothingFolded(among identifiers: [String], concealed: Set<String>) -> Set<String> {
        guard !identifiers.isEmpty, host.isNativeHidingActive() else { return [] }
        let owners = Set(identifiers.map(MenuBarItemTag.canonicalPersistentIdentifier).filter { !concealed.contains($0) }.map(FoldedAbsentees.namespace))
        let switchedOff = appState?.menuBarManager.nativeAppHidingExperiment.userSwitchedOff(among: owners) ?? []
        return switchedOff.union(overflowUnhideableApps())
    }

    /// `arrowUp` has to be a fresh read: the engine reports the arrow gone late.
    /// `running` is read only when a recorded item is a candidate.
    func withFoldedAbsentees(
        _ lane: [String],
        recorded: [String],
        items: [MenuBarItem],
        controller: any MenuBarSectionControlling,
        arrowUp: Bool,
        allowsNewAbsentees: Bool = true,
        running: @autoclosure () -> Set<String> = NSWorkspace.shared.runningApplications.itemOwnerNames
    ) -> [String] {
        let missing = !host.isNativeHidingActive() ? [] : FoldedAbsentees.identifiers(
            recordedVisible: recorded,
            inventory: Set(items.map(\.uniqueIdentifier)).union(retiredItemNames),
            runningBundleIDs: running(),
            concealed: controller.overflowHiddenIdentifiers,
            nativeOverflowActive: arrowUp,
            settled: allowsNewAbsentees && controller.revealedSection == nil && !barSettling.isRevealTransitionActive && !barSettling.isSettling
        )
        let absentees = FoldedAbsentees.leavingOut(missing, apps: appsWithNothingFolded(among: missing, concealed: controller.overflowHiddenIdentifiers))
        foldedAbsenteeStore.widths = Dictionary(
            absentees.map { identifier in
                let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
                return (canonical, overflowWidths.rememberedWidth(for: canonical))
            },
            uniquingKeysWith: { first, _ in first }
        )
        foldedAbsenteeStore.order = absentees
        foldedAbsenteeStore.recorded = recorded
        return laneWithFoldedAbsentees(lane)
    }

    /// Absentees have no item to hand over, so they go by identifier.
    /// Items whose rows are still being seated stay concealed until the next pass.
    func concealOverflow(
        _ items: [MenuBarItem],
        planned: Set<String>,
        reason: LayoutChangeReason? = nil,
        controller: any MenuBarSectionControlling,
        permit: borrowing StoreWritePermit
    ) -> Bool {
        // Edit can begin while the pass reads the arrow.
        if let reason, overflowHoldBlocks(reason) { return false }
        let held = overflowReturnsHeldForSeating(planned: planned, controller: controller, permit: permit)
        noteOverflowReturns(planned: planned.union(held), controller: controller)
        photographAppsKeptDrawn()
        let absent = Set(foldedAbsenteeWidths().keys).intersection(planned).union(held).union(overflowRevealRoom.added)
        guard !absent.isEmpty else {
            return rememberingHandBack(controller) { controller.setOverflowHiddenItems(items) }
        }
        let identifiers = Set(items.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        return setOverflowHidden(identifiers.union(absent), controller: controller)
    }
}

/// The planner fits units from Control Center's end, so what it conceals is always a run from the left.
nonisolated enum OverflowLaneUnits {
    /// A group's members join the unit of its first member in the lane.
    static func units(lane: [String], groups: [[String]]) -> [[String]] {
        var seen = Set<String>()
        var result = [[String]]()
        for uid in lane where !seen.contains(uid) {
            let unit = groups.first { $0.contains(uid) } ?? [uid]
            seen.formUnion(unit)
            result.append(unit)
        }
        return result
    }

    /// What a larger budget hands back first.
    static func rightmostConcealedUnit(_ units: [[String]], isConcealed: (String) -> Bool) -> [String]? {
        units.last { $0.contains(where: isConcealed) }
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
        let absentees = Array(foldedAbsenteeWidths().keys)
        let lane = visibleLive.map(\.uniqueIdentifier)
        return groups.adding(foldedAbsentees: absentees, lane: lane).bindingApps(in: lane + absentees, switches: sharedSwitches(among: visibleLive))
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

    /// Includes folded absentees, or an app whose only item is absent would never come back.
    func overflowLaneUnits(_ visibleLive: [MenuBarItem]) -> [[String]] {
        OverflowLaneUnits.units(lane: laneWithFoldedAbsentees(visibleLive.map(\.uniqueIdentifier)), groups: overflowGroups(visibleLive).groups)
    }

    func overflowChargedWidth(_ uid: String) -> CGFloat {
        foldedAbsenteeWidths()[uid] ?? overflowWidths.rememberedWidth(for: uid)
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
