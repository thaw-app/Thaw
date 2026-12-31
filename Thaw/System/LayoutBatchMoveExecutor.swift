//
//  LayoutBatchMoveExecutor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Carries out a move of one or more items as one Layout drop; thaw://move-item and the pane's selection share it.
///
/// Every item is checked before anything is written, and the whole batch goes to the
/// move path in a single call, so the bar is re-laid once rather than once per item.
@MainActor
struct LayoutBatchMoveExecutor {
    /// The Layout pane's sections as the request is checked against them.
    var snapshot: () -> LayoutBatchMoveSnapshot
    /// Tells the repair lane that the user is arranging the bar.
    var noteUserInput: (RepairOrchestrator.Cause) -> Void
    /// Hands a checked plan to the Layout pane's drop path; false when that path declined it.
    var commit: (LayoutBatchMovePlan) async -> Bool
    /// Waits to see whether the bar took a committed Visible plan; nil skips the wait.
    var barFollows: ((LayoutBatchMovePlan) async -> Bool)?
    /// The part of a plan the bar is to follow: all of it but a folder's items, which stay behind the folder's icon.
    var barPlan: (LayoutBatchMovePlan) -> LayoutBatchMovePlan = { $0 }

    func run(_ command: LayoutBatchMove) async -> LayoutBatchMoveOutcome {
        let plan: LayoutBatchMovePlan
        switch command.plan(in: snapshot()) {
        case let .success(checked): plan = checked
        case let .failure(error): return .refused(error)
        }
        guard !plan.changesNothing else {
            // A retry after notApplied matches the saved order, so only the bar can say it worked.
            if plan.target == .visible, let barFollows, await !barFollows(plan) {
                return .notApplied(plan)
            }
            return .unchanged(plan)
        }
        // A user edit, so automatic passes queued before it yield and the write budget resets.
        noteUserInput(.userEdit)
        let expected = barPlan(plan)
        guard await commit(plan) else { return .refused(.moveRefused) }
        if plan.target == .visible, let barFollows, await !barFollows(expected) {
            return .notApplied(plan)
        }
        return .moved(plan)
    }
}

extension LayoutBatchMoveExecutor {
    /// With verifiesBar, run waits for the Visible order to reach the bar; the Layout pane leaves it off so it never waits.
    init(appState: AppState, verifiesBar: Bool = false) {
        self.init(
            snapshot: { Self.snapshot(appState: appState) },
            noteUserInput: { appState.itemManager.repairs.interruptAutomaticWork(by: $0) },
            commit: { plan in
                let move = Self.split(plan, appState: appState)
                if !move.rest.changesNothing {
                    guard let drop = Self.drop(for: move.rest, appState: appState),
                          await LayoutDropCommit.perform(drop, appState: appState)
                    else { return false }
                }
                appState.groupFolders.setPlaces(move.places)
                appState.groupFolders.notePlaces(inHiddenOrder: plan.target == .hidden ? plan.targetOrder : [])
                return true
            },
            barFollows: verifiesBar ? { plan in await Self.visibleOrderReachesBar(plan, appState: appState) } : nil,
            barPlan: { Self.split($0, appState: appState).rest }
        )
    }

    private static func split(_ plan: LayoutBatchMovePlan, appState: AppState) -> GroupFolders.BatchMove {
        // Read only when a folder moves, which most batches don't have.
        lazy var sections = snapshot(appState: appState)
        return appState.groupFolders.split(plan, groups: appState.itemGroupManager.groupSet.groups, sectionOf: { sections.section(of: $0) })
    }

    /// The manager debounces 400 ms, then runs a few passes of a few seconds each, so wait slightly longer than that.
    static var barApplyBudget: Duration {
        .milliseconds(400) + .milliseconds(2500) * MenuBarItemManager.authoredVisibleOrderApplyAttempts
    }

    private static func visibleOrderReachesBar(_ plan: LayoutBatchMovePlan, appState: AppState) async -> Bool {
        let controller = appState.menuBarManager.sectionController
        return await pollBarFollows(
            budget: barApplyBudget,
            checkImmediately: !appState.itemManager.authoredVisibleOrderPendingPhysicalApply,
            sleep: { try? await Task.sleep(for: $0) },
            matches: {
                let items = await MenuBarItem.getMenuBarItems()
                guard Set(plan.itemIDs).isSubset(of: items.map(\.uniqueIdentifier)) else { return false }
                return appState.itemManager.liveOrderConfirmed(
                    plan.targetOrder,
                    section: .visible,
                    controller: controller,
                    items: items
                )
            }
        )
    }

    /// Only pending edits need the debounce. Check completed moves immediately.
    /// Include the time spent reading the bar and leave one final check at the deadline.
    static func pollBarFollows(
        budget: Duration,
        checkImmediately: Bool = false,
        initialDelay: Duration = .milliseconds(400),
        interval: Duration = .seconds(1),
        now: () -> ContinuousClock.Instant = { .now },
        sleep: (Duration) async -> Void,
        matches: () async -> Bool
    ) async -> Bool {
        let start = now()
        let deadline = start.advanced(by: budget)
        var delay = min(initialDelay, budget)
        // A speculative read must not push the first scheduled check back by a full interval.
        if checkImmediately {
            guard !Task.isCancelled else { return false }
            if await matches() { return true }
            let elapsed = start.duration(to: now())
            guard elapsed < budget else { return false }
            delay -= elapsed
        }
        while !Task.isCancelled {
            if delay > .zero { await sleep(delay) }
            guard !Task.isCancelled else { return false }
            if await matches() { return true }
            let remaining = now().duration(to: deadline)
            guard remaining > .zero, interval > .zero else { return false }
            delay = min(interval, remaining)
        }
        return false
    }

    /// Each enabled section's items as the Layout pane lists them, from one read of the bar.
    static func editorItems(appState: AppState) -> [MenuBarSectionName: [MenuBarItem]] {
        let running = RunningApplications.shared.applications
        let inventory = DisplayedItemInventory.cache(appState: appState, runningApplications: running)
        let enabled = MenuBarSectionName.allCases.filter {
            appState.menuBarManager.section(withName: $0)?.isEnabled == true
        }
        return Dictionary(uniqueKeysWithValues: enabled.map {
            ($0, LayoutDisplayedItems.editorItems(in: $0, from: inventory, appState: appState))
        })
    }

    static func snapshot(appState: AppState) -> LayoutBatchMoveSnapshot {
        snapshot(of: editorItems(appState: appState), appState: appState)
    }

    /// The snapshot of sections read already, for a caller that needs the items too.
    static func snapshot(of sections: [MenuBarSectionName: [MenuBarItem]], appState: AppState) -> LayoutBatchMoveSnapshot {
        let systemItemHiding = appState.settings.layout.enableExperimentalSystemItemHiding
        let reorderable = systemItemHiding && LayoutBarPaddingView.allowsAnchoredSystemItemReordering(appState: appState)
        let groups = appState.itemGroupManager.groupSet.groups
        return LayoutBatchMoveSnapshot(sections: Dictionary(uniqueKeysWithValues: sections.map { section, items in
            var groupAtIndex = [Int: String]()
            for group in appState.itemGroupManager.resolvedGroups(for: items) where group.memberIndices.count > 1 {
                for index in group.memberIndices {
                    groupAtIndex[index] = "\(section.rawValue):\(group.origin)"
                }
            }
            return (section, items.enumerated().map { index, item in
                LayoutBatchMoveSnapshot.Entry(
                    id: item.uniqueIdentifier,
                    isControlItem: item.isControlItem,
                    groupID: groupAtIndex[index],
                    assignableSections: appState.groupFolders.sections(
                        for: item, groups: groups, assignable: assignableSections(for: item, experimentalSystemItemHiding: systemItemHiding)
                    ),
                    reordersInVisible: item.isPhysicallyOrderable(experimentalSystemItemHiding: reorderable)
                )
            })
        }))
    }

    private static func assignableSections(for item: MenuBarItem, experimentalSystemItemHiding: Bool) -> Set<MenuBarSectionName> {
        Set(MenuBarSectionName.allCases.filter {
            MenuBarBackendProvider.current.canAssign(item, to: $0, experimentalSystemItemHiding: experimentalSystemItemHiding)
        })
    }

    /// The plan as a Layout pane drop, read again so it acts on the items as they are now.
    /// Nil when an item has gone since the plan was made.
    static func drop(for plan: LayoutBatchMovePlan, appState: AppState) -> LayoutDropCommit.Drop? {
        let byID = Dictionary(
            editorItems(appState: appState).values.flatMap(\.self).map { ($0.uniqueIdentifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let items = plan.itemIDs.compactMap { byID[$0] }
        let targetOrder = plan.targetOrder.compactMap { byID[$0] }
        guard items.count == plan.itemIDs.count, targetOrder.count == plan.targetOrder.count else {
            return nil
        }
        return LayoutDropCommit.Drop(
            items: items,
            source: plan.source,
            target: plan.target,
            previousTargetOrder: plan.previousTargetOrder.compactMap { byID[$0] },
            targetOrder: targetOrder,
            isBatch: items.count > 1
        )
    }
}
