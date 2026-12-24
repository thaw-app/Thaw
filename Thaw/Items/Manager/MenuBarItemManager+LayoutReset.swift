//
//  MenuBarItemManager+LayoutReset.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit
import ThawLayout

// MARK: Layout Reset

extension MenuBarItemManager {
    enum LayoutResetError: LocalizedError {
        case missingAppState
        case missingControlItems
        /// No assignments were read or written; callers must not report this as a reset with zero failures.
        case engineNotRunning

        var errorDescription: String? {
            switch self {
            case .missingAppState:
                "Unable to access app state"
            case .missingControlItems:
                "Couldn't find section dividers in the menu bar"
            case .engineNotRunning:
                "The menu bar engine is not running, so nothing was moved"
            }
        }

        var recoverySuggestion: String? {
            "Make sure \(Constants.displayName) is running and try again."
        }
    }

    static nonisolated func overflowControlUIDs(
        in items: [MenuBarItem]
    ) -> ControlUIDs {
        // ControlItemPair removes Hidden before caching; use its stable tag when the managed cache lacks it.
        let hiddenUID = items.first(where: { $0.tag == .hiddenControlItem })?.uniqueIdentifier
            ?? MenuBarItemTag.hiddenControlItem.tagIdentifier
        return ControlUIDs(
            visible: items.first(where: { $0.tag == .visibleControlItem })?.uniqueIdentifier,
            hidden: hiddenUID,
            alwaysHidden: items.first(where: { $0.tag == .alwaysHiddenControlItem })?.uniqueIdentifier
        )
    }

    /// Indivisible groups resolved against the budgeted items so member IDs match desiredFiltered.
    static func groupPolicySet(
        for items: [MenuBarItem],
        groupSet: MenuBarItemGroupSet
    ) -> MenuBarItemGroupPolicy.GroupSet {
        guard !items.isEmpty else {
            return .empty
        }
        let resolved = MenuBarItemGroupResolver.resolve(
            tags: items.map(\.tag),
            groupSet: groupSet
        )
        return MenuBarItemGroupPolicy.GroupSet(
            groups: resolved.map { group in
                group.memberIndices.compactMap { index in
                    items.indices.contains(index) ? items[index].uniqueIdentifier : nil
                }
            }
        )
    }

    /// Log oversized groups and missing widths, which otherwise silently change the pure planner's outcome.
    private static func logOverflowDiagnostics(_ result: LayoutSolver.NotchOverflowResult) {
        if !result.groupsOverflowedWhole.isEmpty {
            diagLog.info(
                "macOS 27 overflow: moved \(result.groupsOverflowedWhole.count) group(s) to hidden as one unit"
            )
        }
        for group in result.oversizedGroups {
            diagLog.warning(
                "macOS 27 overflow: group \(group.joined(separator: ", ")) is wider than the whole " +
                    "budget and can never fit; moved to hidden without ejecting the rest of the bar"
            )
        }
        if !result.missingWidthUIDs.isEmpty {
            diagLog.warning(
                "macOS 27 overflow: \(result.missingWidthUIDs.count) item(s) had no measured width " +
                    "and were budgeted as zero: \(result.missingWidthUIDs.joined(separator: ", "))"
            )
        }
    }

    /// Assignment backends bypass legacy overflow; conceal visible items exceeding the app-menu-to-Control-Center budget here.
    /// Only explicit requests reorder; observations only conceal and are rate-limited unless a probe needs an immediate pass.
    @MainActor
    @discardableResult
    func rebalanceOverflowIfNeeded(
        items liveItems: [MenuBarItem]? = nil,
        reason: LayoutChangeReason,
        immediate: Bool = false,
        insists: Bool = false,
        aftermath: RepairTurn.Aftermath? = nil,
        permit: borrowing StoreWritePermit
    ) async -> Bool {
        guard isStarted, !overflowHoldBlocks(reason), !overflowRevealRoom.blocks(reason), !overflowWaitsForArranging(reason, immediate: immediate, insists: insists), let controller = sectionController else { return false }

        guard configuration.enableMenuBarItemOverflow else {
            resetOverflowState()
            lastOverflowRebalance = nil
            return await releaseOverflow(controller: controller, permit: permit)
        }

        // Explicit requests and dependent probe transitions bypass the observation rate limit.
        if !immediate, !reason.permitsOrderEnforcement,
           !overflowDeficits.hasPendingConfirmation,
           let last = lastOverflowRebalance,
           last.duration(to: .now) < .seconds(2)
        {
            return deferOverflowPass(by: .seconds(2) - last.duration(to: .now), reason: reason, insists: insists)
        }

        let usesCacheInventory = liveItems == nil && !itemCache.managedItems.isEmpty
        if !insists, Self.shouldDeferStaleOverflowRebalance(usesCacheInventory: usesCacheInventory, permitsOrderEnforcement: reason.permitsOrderEnforcement, read: cacheCycleState.lastRead, hasPendingConfirmation: overflowDeficits.hasPendingConfirmation) {
            cacheCycleState.pendingDeferredOverflowRebalance = true
            aftermath?.needsCachePass = true // The rebalance waits for a fresh publication, so the turn asks for the read that can bring one.
            return false
        }
        let items: [MenuBarItem] = if let liveItems {
            liveItems.filter { !$0.isSystemClone && !$0.isNativeOverflowControl }
        } else if !itemCache.managedItems.isEmpty {
            itemCache.managedItems.filter { !$0.isSystemClone && !$0.isNativeOverflowControl }
        } else {
            await (MenuBarItem.getMenuBarItems())
                .filter { !$0.isSystemClone && !$0.isNativeOverflowControl }
        }
        guard let screen = NSScreen.activeMenuBarScreenOrMain else {
            return false
        }

        let (experimentalSystemItemHiding, unhideable) = (configuration.enableExperimentalSystemItemHiding, overflowUnhideableApps())
        /// Control Center modules hide via System Settings toggles, so overflow cannot reclaim their width.
        func isProfileItem(_ item: MenuBarItem) -> Bool {
            !item.isControlItem && !isUnhideable(item, among: unhideable)
                && !RuntimeModuleController.isGovernable(itemIdentifier: item.uniqueIdentifier)
                && MenuBarBackendProvider.current.canAssign(
                    item,
                    to: .hidden,
                    experimentalSystemItemHiding: experimentalSystemItemHiding
                )
        }

        let reservations = overflowReservations(items, on: screen.displayID, isProfileItem: isProfileItem)

        let overflowControlBounds = controller.nativeOverflowControlBounds(on: screen.displayID)
        let referenceBudget = MenuBarCapacitySnapshot
            .capture(on: screen, items: items, overflowControlBounds: [])
            .availableWidth(applicationMenus: .visible, reserving: reservations.bounds)
        let capacity = MenuBarCapacitySnapshot.capture(
            on: screen,
            items: items,
            overflowControlBounds: overflowControlBounds
        )
        let availableWidth = capacity.availableWidth(
            applicationMenus: .visible,
            reserving: reservations.bounds
        ).map { $0 - reservations.pillShortfall }

        let controlUIDs = Self.overflowControlUIDs(in: items)
        let visibleCtrl = items.first(where: { $0.tag == .visibleControlItem })
        let ahCtrl = items.first(where: { $0.tag == .alwaysHiddenControlItem })

        let authoredVisibleByGeometry = items
            .filter { item in
                !item.isControlItem
                    && controller.authoredSection(for: item.uniqueIdentifier) == .visible
                    && isProfileItem(item)
            }
            .sorted { lhs, rhs in
                if lhs.bounds.midX == rhs.bounds.midX {
                    return lhs.uniqueIdentifier < rhs.uniqueIdentifier
                }
                return lhs.bounds.midX < rhs.bounds.midX
            }
        let recordedVisibleOrder = overflowPlannerOrder(
            recorded: controller.sectionItemOrder[.visible] ?? savedSectionOrder[MenuBarSection.Name.visible.rawValue] ?? []
        )
        let visibleLive = MenuBarBackendProvider.current.overflowOrderedVisibleItems(
            authoredVisibleByGeometry,
            using: recordedVisibleOrder
        )

        let hiddenLive = items.filter {
            controller.authoredSection(for: $0.uniqueIdentifier) == .hidden && !$0.isControlItem
        }
        let alwaysHiddenLive = items.filter {
            controller.authoredSection(for: $0.uniqueIdentifier) == .alwaysHidden && !$0.isControlItem
        }

        let visibleSegment: [MenuBarItem] = if let visibleCtrl {
            ControlOrderRules.structuralVisibleSegment(
                ordinaryVisibleItems: visibleLive,
                visibleControl: visibleCtrl,
                savedOrder: recordedVisibleOrder
            )
        } else {
            visibleLive
        }
        let isNativeOverflowActive = await nativeOverflowUpOnBar(controller, on: screen.displayID)
        var desiredFiltered = withFoldedAbsentees(visibleSegment.map(\.uniqueIdentifier), recorded: recordedVisibleOrder, items: items, controller: controller, arrowUp: isNativeOverflowActive, allowsNewAbsentees: usesCacheInventory && cacheCycleState.lastRead.provesFolds(arrowUp: isNativeOverflowActive))
        desiredFiltered.append(controlUIDs.hidden)
        desiredFiltered.append(contentsOf: hiddenLive.map(\.uniqueIdentifier))
        if let ahCtrlUID = ahCtrl?.uniqueIdentifier {
            desiredFiltered.append(ahCtrlUID)
            desiredFiltered.append(contentsOf: alwaysHiddenLive.map(\.uniqueIdentifier))
        }

        var sectionMap = [String: String]()
        for item in visibleSegment {
            sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.visible.rawValue
        }
        for identifier in foldedAbsenteeWidths().keys { sectionMap[identifier] = MenuBarSection.Name.visible.rawValue }
        for item in hiddenLive {
            sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.hidden.rawValue
        }
        for item in alwaysHiddenLive {
            sectionMap[item.uniqueIdentifier] = MenuBarSection.Name.alwaysHidden.rawValue
        }

        let savedVisible = Set(
            MenuBarItemTag.canonicalPersistentIdentifiers(recordedVisibleOrder)
        )
        let unmanagedUIDs = visibleLive
            .map(\.uniqueIdentifier)
            .filter { !savedVisible.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }

        // A zero/negative/non-finite budget means screen geometry is unsettled,
        // not that every automatically overflowed item suddenly fits.
        guard let availableWidth, availableWidth.isFinite, availableWidth > 0 else {
            overflowDeficits.clearPendingObservation()
            return false
        }

        let display = OverflowDeficits.Display(id: screen.displayID, width: capacity.displayBounds.width)
        let competingUIDs = Set(visibleLive.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }).union(foldedAbsenteeWidths().keys)
        let reassignedOutOfVisible = OverflowDeficits.reassignedOutOfVisibleUIDs(from: controller.sectionAssignment, competingUIDs: competingUIDs)
        overflowDeficits.pruneParkedLane(for: display, competingUIDs: competingUIDs, isCompleteRead: usesCacheInventory && cacheCycleState.lastRead.isComplete, reassignedOutOfVisibleUIDs: reassignedOutOfVisible)
        let allowPendingTrustedWidth = usesCacheInventory && cacheCycleState.lastRead.hasFreshKnownInventory
        let readGeneration: UInt64? = usesCacheInventory ? cacheCycleState.lastRead.generation : nil

        // macOS 27 collapses hidden/overflow AX widths to about 2 pt; floor them to avoid underbudgeting.
        // visibleLive excludes controls, which retain their true thin widths.
        var uidWidths = foldedAbsenteeWidths()
        var collapsedWidthCount = 0
        for item in visibleLive {
            let measured = item.bounds.width
            if MenuBarItemImageCache.isCollapsedWidth(measured) {
                collapsedWidthCount += 1
            }
            let (rememberedWidth, canonicalUID): (CGFloat?, String) = (host.isNativeHidingActive() ? overflowWidths.budgetWidth(for: item.uniqueIdentifier, measured: measured) : nil, MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier))
            let trustedWidth = overflowDeficits.trustedWidth(
                forCanonicalUID: canonicalUID,
                on: screen.displayID,
                readGeneration: readGeneration,
                allowPending: allowPendingTrustedWidth
            )
            uidWidths[item.uniqueIdentifier] = OverflowDeficits.budgetWidth(
                forMeasuredWidth: measured,
                trustedWidth: trustedWidth ?? rememberedWidth
            )
        }
        if let visibleCtrl {
            uidWidths[visibleCtrl.uniqueIdentifier] = visibleCtrl.bounds.width
        }
        let trailingLaneItemWidth = uidWidths.values.reduce(0, +)

        let stableReferenceBudget = if let referenceBudget, referenceBudget.isFinite, referenceBudget > 0 {
            referenceBudget
        } else {
            availableWidth
        }

        // capacity.availableWidth already reserves measured overflowControlBounds once; only fall back
        // to a nominal width when native overflow is active without a measured indicator frame.
        let geometricAvailableWidth = (isNativeOverflowActive && overflowControlBounds.isEmpty)
            ? max(1, availableWidth - OverflowDeficits.nominalStatusItemWidth)
            : availableWidth
        let overflowResult = planMacOS27Overflow(
            context: .init(
                display: display,
                capacity: capacity,
                referenceBudget: stableReferenceBudget,
                availableWidth: availableWidth,
                geometricAvailableWidth: geometricAvailableWidth,
                overflowControlBounds: overflowControlBounds,
                isNativeOverflowActive: isNativeOverflowActive,
                usesCacheInventory: usesCacheInventory,
                items: items,
                visibleLive: visibleLive,
                visibleControlWidth: visibleCtrl?.bounds.width ?? 0,
                desiredFiltered: desiredFiltered,
                unmanagedUIDs: unmanagedUIDs,
                controlUIDs: controlUIDs,
                sectionMap: sectionMap,
                uidWidths: uidWidths,
                trailingLaneItemWidth: trailingLaneItemWidth,
                collapsedWidthCount: collapsedWidthCount
            ),
            controller: controller,
            pillShortfall: reservations.pillShortfall
        )
        Self.logOverflowDiagnostics(overflowResult)

        lastOverflowRebalance = .now
        let overflowSet = Set(overflowResult.overflowUIDs)
        let overflowItems = visibleLive.filter { overflowSet.contains($0.uniqueIdentifier) }
        // Concealment needs no cursor or synthetic drag and is the only action permitted for observed changes.
        let didChange = followingUpOverflowPass(changed: concealOverflow(overflowItems, planned: overflowSet, reason: reason, controller: controller, permit: permit), nativeOverflowActive: isNativeOverflowActive)
        if didChange {
            MenuBarItemManager.diagLog.info(
                "macOS 27 overflow: temporarily concealing \(overflowSet.count) authored-visible item(s)"
            )
        }

        // Only explicit requests restore authored order; oscillating overflow sets would repeatedly drag the boundary item.
        if reason.permitsOrderEnforcement, !overflowHoldBlocks(reason) {
            await applySectionItemOrder(
                sections: [.visible],
                controller: controller,
                visibleOrderOverride: freshestRecordedVisibleOrder(controller: controller),
                reason: reason,
                preferredMoveUIDs: Set(unmanagedUIDs),
                permit: permit
            )
            await RepairTurn.Aftermath.closingRead(owedTo: aftermath) { await cacheItemsRegardless(skipRecentMoveCheck: true) }
        }
        return didChange
    }

    /// Writes membership and order through RuntimeSectionController rather than legacy bulk moves.
    /// - Returns: false if the controller is unavailable and nothing was written, not a successful apply.
    private func applyProfileLayoutToController(
        itemSectionMap: [String: String],
        itemOrder: [String: [String]],
        source: ApplySource,
        permit: borrowing StoreWritePermit
    ) async -> Bool {
        guard let controller = sectionController, controller.isOperational else {
            MenuBarItemManager.diagLog.error("applyProfileLayout (macOS 27): missing RuntimeSectionController")
            return false
        }

        // Controller assignments drive the assertion and persist via Thaw.simpleSectionAssignment; only profiles overwrite them.
        // Mirror savedSectionOrder from the controller, since restoring its lagging copy on windowID changes undoes user drags.
        if source == .profile {
            commitProfileLayout(
                itemSectionMap: itemSectionMap,
                itemOrder: itemOrder,
                to: controller
            )
            profileOrderHold = ProfileOrderHold(startedAt: .now)
            // Visible items have live AX elements, but only profiles reconcile synthetically; assignment mirroring owns membership.
            await applySectionItemOrder(
                sections: [.visible],
                controller: controller,
                reason: .profileApply,
                permit: permit
            )
        }

        let items = await MenuBarItem.getMenuBarItems()
        // Assignment backends bypass legacy overflow; rebalance here to populate Hidden and Thaw Bar.
        _ = await rebalanceOverflowIfNeeded(items: items, reason: .profileApply, permit: permit)

        MenuBarItemManager.diagLog.info(
            "applyProfileLayout (macOS 27): applied \(controller.sectionAssignment.count) assignment(s)"
        )

        persistProfileStateOnSuccess(source: source, controller: controller)
        clearProfileState(source: source)
        scheduleDeferredCacheRefresh(rebalanceOverflowAfterwards: true)
        return true
    }

    /// Reassigns movable, hideable items except Thaw's control; protected system items require experimental hiding.
    /// - Returns: Always 0, since there are no physical moves; an unavailable engine throws LayoutResetError.engineNotRunning.
    private func resetAssignments(to target: MenuBarSection.Name = .hidden) async throws -> Int {
        guard let appState else { throw LayoutResetError.missingAppState }
        try await whileResettingLayout { try await sweepAssignments(to: target) }
        await MainActor.run { appState.imageCache.performCacheCleanup() }
        if itemCache.displayID == nil {
            try? await Task.sleep(for: .milliseconds(350))
        }
        await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
        return 0
    }

    /// Holds `isResettingLayout` for `body` only, then voids captures admitted before it ended, so only the recapture publishes.
    func whileResettingLayout<T>(_ body: () async throws -> T) async rethrows -> T {
        isResettingLayout = true
        defer { isResettingLayout = false; layoutPublication.invalidate() }
        return try await body()
    }

    private func sweepAssignments(to target: MenuBarSection.Name) async throws {
        guard let controller = sectionController, controller.isOperational else {
            MenuBarItemManager.diagLog.warning("macOS 27 reset: no RuntimeSectionController; nothing to do")
            throw LayoutResetError.engineNotRunning
        }

        // Refresh inventory to include layout-anchored system items for experimental hiding.
        await cacheItemsRegardless(skipRecentMoveCheck: true)

        // Use the cached inventory so the reset covers the same items as the layout bars.
        var assignment = [String: MenuBarSection.Name]()
        var skippedProtectedItems = [String]()
        let experimentalSystemItemHiding = configuration.enableExperimentalSystemItemHiding
        for item in itemCache.managedItems
            where MenuBarBackendProvider.current.canAssign(
                item,
                to: target,
                experimentalSystemItemHiding: experimentalSystemItemHiding
            )
        {
            guard !MenuBarBackendProvider.current.isProtectedAssignmentItem(
                item,
                experimentalSystemItemHiding: experimentalSystemItemHiding
            ) else {
                skippedProtectedItems.append(item.uniqueIdentifier)
                continue
            }
            assignment[item.uniqueIdentifier] = target
        }

        resetControllerAssignment(to: assignment, controller: controller)
        if !skippedProtectedItems.isEmpty {
            MenuBarItemManager.diagLog.info("macOS 27 reset: skipped \(skippedProtectedItems.count) protected item(s): \(skippedProtectedItems)")
        }
        MenuBarItemManager.diagLog.info("macOS 27 reset: swept \(assignment.count) item(s) to \(target.rawValue)")

        await cacheItemsRegardless(skipRecentMoveCheck: true)

        // Clock, Control Center, and Siri need an assertion teardown/reactivation to leave the bar after assignment.
        if experimentalSystemItemHiding,
           assignment.contains(where: { identifier, _ in
               itemCache.managedItems.contains {
                   $0.uniqueIdentifier == identifier && $0.tag.needsRestrictionAssertionToHide
               }
                   || controller.snapshot(for: identifier)?.tag.needsRestrictionAssertionToHide == true
           })
        {
            MenuBarItemManager.diagLog.info("macOS 27 reset: pulsing restriction for Clock, Control Center and Siri")
            controller.refresh(forceRestrictionPulse: true)
            await cacheItemsRegardless(skipRecentMoveCheck: true)
        }
    }

    /// Resets layout data and moves movable, hideable items except Thaw's icon to Hidden.
    /// - Returns: The number of items that failed to move.
    /// - Throws: LayoutResetError.engineNotRunning if nothing ran; do not treat that as zero failures.
    func resetLayoutToFreshState() async throws -> Int {
        MenuBarItemManager.diagLog.info("Resetting menu bar layout to fresh state")
        return try await executeReset(for: .freshInstallHidden)
    }

    private func executeReset(for target: SectionResetTarget) async throws -> Int {
        appState?.menuBarManager.clearSwapState() // Reassigning every item invalidates the swap state and the overflow width memo.
        forgetOverflowMemory()
        switch target {
        case .freshInstallHidden:
            return try await resetAssignments(to: .hidden)
        case .allVisible:
            return try await clearAssignmentsToVisible()
        case .allAlwaysHidden:
            return try await resetAssignments(to: .alwaysHidden)
        @unknown default:
            return try await clearAssignmentsToVisible()
        }
    }

    /// Clears assignments to return hideable items to Visible through RuntimeSectionController.
    /// - Returns: Always 0, since there are no physical moves; an unavailable engine throws LayoutResetError.engineNotRunning.
    private func clearAssignmentsToVisible() async throws -> Int {
        guard let appState else { throw LayoutResetError.missingAppState }
        try await whileResettingLayout { try await clearAllAssignments() }

        await MainActor.run { appState.imageCache.clearAll(); appState.imageCache.performCacheCleanup() }
        await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
        return 0
    }

    private func clearAllAssignments() async throws {
        guard let controller = sectionController, controller.isOperational else {
            MenuBarItemManager.diagLog.warning("macOS 27 reset-to-visible: no RuntimeSectionController; nothing to do")
            throw LayoutResetError.engineNotRunning
        }

        pinnedHiddenBundleIDs.removeAll()
        pinnedAlwaysHiddenBundleIDs.removeAll()
        persistPinnedBundleIDs()

        resetControllerAssignment(to: [:], controller: controller)
        MenuBarItemManager.diagLog.info("macOS 27 reset-to-visible: cleared all section assignments")

        await cacheItemsRegardless(skipRecentMoveCheck: true)
    }

    /// Moves every movable, hideable item to the always-hidden section.
    /// - Returns: The number of items that failed to move.
    /// - Throws: LayoutResetError.engineNotRunning if nothing ran; do not treat that as zero failures.
    func resetLayoutToAlwaysHidden() async throws -> Int {
        MenuBarItemManager.diagLog.info("Resetting menu bar layout to always-hidden")
        return try await executeReset(for: .allAlwaysHidden)
    }

    /// Moves every movable, hideable item to the visible section.
    /// - Returns: The number of items that failed to move.
    /// - Throws: LayoutResetError.engineNotRunning if nothing ran; do not treat that as zero failures.
    func resetLayoutToVisible() async throws -> Int {
        MenuBarItemManager.diagLog.info("Resetting menu bar layout to visible")
        return try await executeReset(for: .allVisible)
    }

    func clearActiveProfileLayout() {
        activeProfileLayout = nil
        isApplyingProfileLayout = false
    }

    /// Selects entry/exit state handling; the rest of the apply path is shared.
    enum ApplySource {
        /// A profile spec overwrites savedSectionOrder, the pinning sets and
        /// activeProfileLayout; isApplyingProfileLayout gates concurrent restores.
        case profile
        /// Re-applies the saved layout as is. Only isRestoringItemOrder is armed.
        case savedOrder
    }

    /// Centralizes profile state and gates; savedOrder leaves them untouched.
    /// Persist only after success so crashes or cancellations leave the previous profile on disk.
    func armProfileState(
        source: ApplySource,
        pinnedHidden: Set<String>,
        pinnedAlwaysHidden: Set<String>,
        sectionOrder: [String: [String]],
        itemSectionMap: [String: String],
        itemOrder: [String: [String]]
    ) {
        guard case .profile = source else { return }
        pinnedHiddenBundleIDs = pinnedHidden
        pinnedAlwaysHiddenBundleIDs = pinnedAlwaysHidden
        savedSectionOrder = sectionOrder

        isApplyingProfileLayout = true
        activeProfileLayout = (
            pinnedHidden: pinnedHidden,
            pinnedAlwaysHidden: pinnedAlwaysHidden,
            sectionOrder: sectionOrder,
            itemSectionMap: itemSectionMap,
            itemOrder: itemOrder
        )
    }

    /// Refreshes the New Items placement spec after an active-profile update without moving items.
    /// Leaves saved order, live pinning sets, and the apply gate unchanged; the bar already matches the snapshot.
    func rearmActiveProfileLayout(
        pinnedHidden: Set<String>,
        pinnedAlwaysHidden: Set<String>,
        sectionOrder: [String: [String]],
        itemSectionMap: [String: String],
        itemOrder: [String: [String]]
    ) {
        activeProfileLayout = (
            pinnedHidden: pinnedHidden,
            pinnedAlwaysHidden: pinnedAlwaysHidden,
            sectionOrder: sectionOrder,
            itemSectionMap: itemSectionMap,
            itemOrder: itemOrder
        )
        MenuBarItemManager.diagLog.debug(
            "rearmActiveProfileLayout: refreshed cached profile spec after active-profile update"
        )
    }

    /// Commits profile pins and order only after the bar reflects them; savedOrder leaves both stores unchanged.
    /// The order written is the controller's as it stands now, so Thaw's copy agrees with it
    /// when the apply is reported done.
    func persistProfileStateOnSuccess(source: ApplySource, controller: any MenuBarSectionControlling) {
        guard case .profile = source else { return }
        persistPinnedBundleIDs()
        adoptControllerOrder(from: controller)
    }

    /// Clears the profile gate only for profile applies.
    private func clearProfileState(source: ApplySource) {
        guard case .profile = source else { return }
        isApplyingProfileLayout = false
    }

    /// Defer cache refresh, relocation, persistence, image cleanup, and notification until the outer cacheGate is released.
    /// Inline recursion is rejected and leaves stale items; uiSettleDelay lets WindowServer settle moves and windowID churn.
    private func scheduleDeferredCacheRefresh(rebalanceOverflowAfterwards: Bool = false) {
        let startingLayoutGeneration = layoutPublication.generation
        Task { [weak self] in
            try? await Task.sleep(for: MenuBarItemManager.uiSettleDelay)
            guard let self else { return }
            if rebalanceOverflowAfterwards,
               self.layoutPublication.generation == startingLayoutGeneration,
               self.configuration.enableMenuBarItemOverflow == true
            {
                self.cacheCycleState.pendingDeferredOverflowRebalance = true
            }
            // Skip reapplying to avoid a windowID-churn dispatch loop; uncheckedCacheItems still updates and saves.
            await self.cacheItemsRegardless(
                skipRecentMoveCheck: true,
                skipSavedLayoutApply: true
            )
            guard let appState = self.appState else { return }
            appState.imageCache.performCacheCleanup()
            await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
        }
    }

    /// Keys sections and order per item because multiple Control Center items share a bundle ID.
    /// - Returns: false for missing app state or engine; true for cancellation by a newer apply or an empty order.
    func applyProfileLayout(
        pinnedHidden: Set<String>,
        pinnedAlwaysHidden: Set<String>,
        sectionOrder: [String: [String]],
        itemSectionMap: [String: String],
        itemOrder: [String: [String]],
        source: ApplySource = .profile
    ) async -> Bool {
        // MARK: Phase 0: gate on startup settling

        // cacheItemsRegardless skips restore during settling, which would silently shadow these moves.
        // performSetup re-entry can replace the settling task, so the wait follows the replacement.
        if barSettling.isSettling {
            MenuBarItemManager.diagLog.debug("applyProfileLayout: waiting for startup settling to end")
        }
        await barSettling.settled()

        // A newer apply may cancel us during settling; do not arm the superseded profile's state.
        if Task.isCancelled {
            return true
        }

        // Taken before any state is armed, so a superseded profile leaves nothing
        // behind, and held so repairs write neither mid-assignment nor mid-order.
        repairs.request(.profileLayoutApply, cause: .profileApplied)
        guard let hold = await repairs.enter(.profileLayoutApply, priority: .user) else {
            return true
        }
        defer { repairs.leave(hold) }

        // MARK: Phase 1: persist state and arm in-flight flags

        // savedOrder keeps its source order and skips profile state; relocateNewLeftmostItems handles its late arrivals.
        armProfileState(
            source: source,
            pinnedHidden: pinnedHidden,
            pinnedAlwaysHidden: pinnedAlwaysHidden,
            sectionOrder: sectionOrder,
            itemSectionMap: itemSectionMap,
            itemOrder: itemOrder
        )
        // Every way out clears the gate. The early returns used to leave it set,
        // keeping saved-layout apply, normalization and the order mirror off.
        defer { clearProfileState(source: source) }

        // Both apply sources must prevent the cache from saving intermediate positions.
        isRestoringItemOrder = true
        isRestoringItemOrderTimestamp = .now
        defer {
            isRestoringItemOrder = false
            isRestoringItemOrderTimestamp = nil
        }

        guard let appState else {
            MenuBarItemManager.diagLog.error("applyProfileLayout: missing appState")
            return false
        }
        // Edits recorded before the switch could write the old layout back.
        appState.layoutUndo.removeAllActions()
        guard !itemOrder.isEmpty else {
            MenuBarItemManager.diagLog.debug("applyProfileLayout: no item order, skipping")
            return true
        }

        // MenuBarAgent hosts every item, so membership uses RuntimeSectionController assignments, not window moves.
        return await applyProfileLayoutToController(
            itemSectionMap: itemSectionMap,
            itemOrder: itemOrder,
            source: source,
            permit: StoreWritePermit(hold)
        )
    }

    /// Restores saved order without profile-specific state; on assignment backends only the Visible control is restored.
    /// Returns true when dispatched, with its own follow-up cache cycle (end the caller's cycle); false if guarded out.
    func applySavedLayout(items: [MenuBarItem]) async -> Bool {
        guard !isNotificationCenterLayoutSuspended else {
            MenuBarItemManager.diagLog.debug("applySavedLayout: deferred during Notification Center assertion suspension")
            return false
        }
        guard !moveCircuitBreaker.isOpen else {
            MenuBarItemManager.diagLog.debug("Move circuit breaker open; skipping applySavedLayout")
            return false
        }
        // Log distinct guard reasons and check cheap state before building windowID/tag sets.
        // Manual arrangement forbids engine restores, repairs, and reorders because the user owns the order.
        guard !arrangementIsManual else {
            MenuBarItemManager.diagLog.debug("applySavedLayout: skipping, manual arrangement is on")
            return false
        }
        guard !savedSectionOrder.isEmpty else {
            MenuBarItemManager.diagLog.debug("applySavedLayout: skipping, savedSectionOrder is empty")
            return false
        }
        guard !suppressNextNewLeftmostItemRelocation else {
            MenuBarItemManager.diagLog.debug("applySavedLayout: skipping, suppressNextNewLeftmostItemRelocation armed")
            scheduleDeferredLayoutReconcile(after: .seconds(2), reason: "leftmost relocation suppressed")
            return false
        }
        // A savedOrder apply would fight the in-flight profile layout.
        guard !isApplyingProfileLayout else {
            MenuBarItemManager.diagLog.debug("applySavedLayout: skipping, profile apply in flight")
            scheduleDeferredLayoutReconcile(after: .seconds(2), reason: "profile apply in flight")
            return false
        }
        // A 5 s move cooldown prevents cascading applies during rapid app relaunches.
        guard !lastMoveOperationOccurred(within: .seconds(5)) else {
            MenuBarItemManager.diagLog.debug("applySavedLayout: skipping, within 5s move cooldown")
            scheduleDeferredLayoutReconcile(after: .seconds(5), reason: "move cooldown")
            return false
        }
        // Events Thaw posts during a user ⌘-drag can duplicate icons or crash Finder.
        // The drop republishes itemCache and starts the move cooldown before applying.
        if appState?.isDraggingMenuBarItem ?? false {
            MenuBarItemManager.diagLog.debug("applySavedLayout: skipping, user ⌘-drag in progress")
            scheduleDeferredLayoutReconcile(after: .seconds(1), reason: "user drag in progress")
            return false
        }
        if barSettling.hold(for: .layoutReorder) != nil {
            MenuBarItemManager.diagLog.debug(
                "applySavedLayout: skipping, within restriction-reflow settle window"
            )
            scheduleDeferredLayoutReconcile(
                after: BarSettling.restrictionReflowWindow,
                reason: "restriction-reflow settle"
            )
            return false
        }
        // Reset the deferral budget once reconciliation passes all transient guards.
        noteLayoutReconcileRan()
        // Mirror savedSectionOrder from assignments; items left of Hidden can still be Visible after assertion reflow.
        // Spatial-divergence reorders collide with volatile neighbors and can strand them off-bar.
        return await restoreVisibleControlOrder(items: items)
    }

    private func restoreVisibleControlOrder(items: [MenuBarItem]) async -> Bool {
        let desiredOrder = savedSectionOrder[sectionKey(for: .visible)] ?? []
        guard let plannedMove = MenuBarLayoutPlannerProvider.current.visibleControlRestoreMove(
            items: items,
            desiredOrder: desiredOrder,
            experimentalSystemItemHiding: configuration.enableExperimentalSystemItemHiding
        ) else {
            // Distinguish unresolved saved entries from an actual match; both produce a nil plan.
            let liveIdentifiers = Set(items.map(\.uniqueIdentifier))
            let unresolved = desiredOrder.filter { !liveIdentifiers.contains($0) }
            let listsControl = items.contains {
                $0.tag.matchesVisibleControlItem && desiredOrder.contains($0.uniqueIdentifier)
            }
            if !desiredOrder.isEmpty, !listsControl {
                MenuBarItemManager.diagLog.debug(
                    "applySavedLayout: skipping, saved visible order (\(desiredOrder.count) entries, \(unresolved.count) unresolved) does not list the visible control"
                )
            } else if !unresolved.isEmpty {
                MenuBarItemManager.diagLog.debug(
                    "applySavedLayout: skipping, macOS 27 visible control order matches the saved entries that resolve; \(unresolved.count) of \(desiredOrder.count) resolve to no live item"
                )
            } else {
                MenuBarItemManager.diagLog.debug(
                    "applySavedLayout: skipping, macOS 27 visible control order already matches saved layout"
                )
            }
            return false
        }

        // Rate-limit by control, not destination: changing neighbors bypass destination-scoped failure backoff.
        // Count every outcome to cap futile nudges, including placements MenuBarAgent reverts.
        if let lastAttempt = lastVisibleControlRestoreAttempt,
           ContinuousClock.now - lastAttempt < Self.visibleControlRestoreCooldown
        {
            MenuBarItemManager.diagLog.debug(
                "applySavedLayout: skipping macOS 27 visible control restore; within attempt cooldown"
            )
            return false
        }

        lastVisibleControlRestoreAttempt = .now
        recordVisibleControlHostState(reason: "before-restore")
        do {
            let fulfilled = try await move(
                item: plannedMove.item,
                to: plannedMove.destination,
                options: ItemMoveOptions(allowParkedOffMenuBarSource: true)
            )
            guard fulfilled else {
                // MenuBarAgent can store a position without resorting; the control has no synthetic-drag fallback.
                // Retry once after a width nudge for fresh invalidation, except when the lock screen blocked the write.
                if !screenLockTransitions.isLocked,
                   appState?.menuBarManager.requestMenuBarAgentPositionRefresh() == true
                {
                    MenuBarItemManager.diagLog.info(
                        "applySavedLayout: re-nudging MenuBarAgent and retrying visible control restore for \(plannedMove.item.logString)"
                    )
                    let retried = try await move(
                        item: plannedMove.item,
                        to: plannedMove.destination,
                        options: ItemMoveOptions(allowParkedOffMenuBarSource: true)
                    )
                    guard retried else {
                        recordVisibleControlHostState(reason: "restore-unfulfilled")
                        MenuBarItemManager.diagLog.debug(
                            "applySavedLayout: could not fulfill macOS 27 visible control restore via preferred positions " +
                                "\(plannedMove.item.logString) \(plannedMove.destination.logString)"
                        )
                        return false
                    }
                    MenuBarItemManager.diagLog.info(
                        "applySavedLayout: restored macOS 27 visible control order for \(plannedMove.item.logString) after re-nudge"
                    )
                    recordVisibleControlHostState(reason: "restore-fulfilled")
                    scheduleDeferredCacheRefresh()
                    return true
                }
                recordVisibleControlHostState(reason: "restore-unfulfilled")
                MenuBarItemManager.diagLog.debug(
                    "applySavedLayout: could not fulfill macOS 27 visible control restore via preferred positions " +
                        "\(plannedMove.item.logString) \(plannedMove.destination.logString)"
                )
                return false
            }
            MenuBarItemManager.diagLog.info(
                "applySavedLayout: restored macOS 27 visible control order for \(plannedMove.item.logString)"
            )
            recordVisibleControlHostState(reason: "restore-fulfilled")
            scheduleDeferredCacheRefresh()
            return true
        } catch {
            recordVisibleControlHostState(reason: "restore-error")
            MenuBarItemManager.diagLog.error(
                "applySavedLayout: failed macOS 27 visible control restore \(plannedMove.item.logString): \(error)"
            )
            return false
        }
    }
}
