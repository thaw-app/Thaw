//
//  LayoutBarPaddingView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AsyncAlgorithms
import Cocoa
import Combine
import MenuBarModel

/// A Cocoa view that manages the menu bar layout interface.
final class LayoutBarPaddingView: NSView {
    static let diagLog = DiagLog(category: "LayoutBarPaddingView")

    let container: LayoutBarContainer
    private var isStabilizing = false
    /// Whether the bar wraps its items onto rows as wide as this view, rather than scrolling one row.
    let wrapsRows: Bool

    private var notchView: NotchIndicatorView?
    private var notchWidthConstraint: NSLayoutConstraint?
    private var notchTrailingConstraint: NSLayoutConstraint?
    private var minWidthConstraint: NSLayoutConstraint?
    private var containerLeadingAfterNotchConstraint: NSLayoutConstraint?
    private var containerLeadingInsetConstraint: NSLayoutConstraint?
    private var notchObservers = Set<AnyCancellable>()

    private static func anchoredSystemItemsTrail(in items: [MenuBarItem]) -> [MenuBarItem] {
        MenuBarBackendProvider.current.anchoredSystemItemsTrail(in: items)
    }

    private func layoutWatchdogDuration() -> Duration {
        MenuBarItemManager.layoutWatchdogTimeout
    }

    /// The layout view's arranged views.
    var arrangedViews: [LayoutBarArrangedView] {
        get { container.arrangedViews }
        set { container.arrangedViews = newValue }
    }

    /// Creates a layout bar view with the given app state, section, and spacing.
    ///
    /// - Parameters:
    ///   - appState: The shared app state instance.
    ///   - section: The section whose items are represented.
    ///   - wrapsRows: Whether items wrap onto rows as wide as this view.
    init(appState: AppState, section: MenuBarSection.Name, wrapsRows: Bool = false) {
        self.container = LayoutBarContainer(appState: appState, section: section)
        self.wrapsRows = wrapsRows

        super.init(frame: .zero)

        addSubview(container)
        self.translatesAutoresizingMaskIntoConstraints = false

        let leadingInsetConstraint = leadingAnchor.constraint(lessThanOrEqualTo: container.leadingAnchor, constant: -7.5)
        self.containerLeadingInsetConstraint = leadingInsetConstraint

        NSLayoutConstraint.activate([
            container.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 7.5),
            leadingInsetConstraint,
        ])

        registerForDraggedTypes([.layoutBarItem, .layoutBarGroupHandle])

        configureNotchObservers(appState: appState)
        updateNotchPresentation()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isStabilizing else { return container.noteDragEntered([]) }
        if let handle = sender.draggingSource as? LayoutBarGroupHandleView {
            // The whole-group drop mutates order/assignment on drop rather than
            // reordering arranged views mid-drag, so there is nothing to
            // preview, but the drop can still be refused, and discovering that
            // only on release means the drag just springs back with no cue.
            return container.noteDragEntered(groupDropOperation(for: handle, at: sender.draggingLocation))
        }
        // Freeze the destination's arrangedViews so that the cache refresh
        // triggered while the system move is in flight cannot overwrite the
        // mid-drag visual state. updateNewItemsPlacement at the end of move()
        // depends on that state to capture the badge's new neighbors; without
        // this guard the dropped item bounces to the wrong side of the badge.
        container.acceptsViewUpdates = false
        return container.handleDragEntered(sender)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        container.groupDropMarkerX = nil
        guard !isStabilizing else { return }
        if let sender {
            container.handleDrag(sender, phase: .exited)
        }
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isStabilizing else { return [] }
        if let handle = sender.draggingSource as? LayoutBarGroupHandleView {
            return groupDropOperation(for: handle, at: sender.draggingLocation)
        }
        return container.handleDrag(sender, phase: .updated)
    }

    /// Whether a group carried by handle may be dropped into this container's
    /// section, so the cursor shows "no drop" while the drag is still in flight
    /// instead of the user finding out on release.
    ///
    /// A same-section drop is a reorder and never changes membership, so it is
    /// always permitted.
    private func groupDropOperation(for handle: LayoutBarGroupHandleView, at location: NSPoint) -> NSDragOperation {
        // Only a reorder has a position; a move from another section lands in that section's order.
        guard handle.sourceSection != container.section else {
            container.showGroupDropMarker(at: location)
            return .move
        }
        guard let appState = container.appState else { return .move }

        let sourceItems = appState.itemManager.managedItems(for: handle.sourceSection)
        let members = handle.memberIdentifiers.compactMap { identifier in
            sourceItems.first { $0.uniqueIdentifier == identifier }
        }
        guard !members.isEmpty else { return [] }

        let canMove = MenuBarBackendProvider.current.canMoveGroup(
            members: members,
            expectedMemberCount: handle.memberIdentifiers.count,
            to: container.section,
            experimentalSystemItemHiding: appState.settings.layout.enableExperimentalSystemItemHiding,
            isHidingAvailable: appState.menuBarManager.sectionController.isHidingAvailable
        )
        return canMove ? .move : []
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        container.groupDropMarkerX = nil
        guard !isStabilizing else { return }
        container.handleDrag(sender, phase: .ended)
        restoreArrangedViewsAfterDrag(from: sender)
    }

    /// Re-enables cache-driven layout updates when a drag ends without a
    /// successful drop (cancelled or rejected). performDragOperation (or the
    /// async move() task it spawns) resets the flag on success; without
    /// this, a cancelled drag leaves every container frozen and the bars stop
    /// accepting moves. Also runs after successful drops (draggingEnded
    /// fires unconditionally), so finishDrag must stay idempotent.
    private func restoreArrangedViewsAfterDrag(from draggingInfo: NSDraggingInfo) {
        guard let draggingSource = draggingInfo.draggingSource as? LayoutBarArrangedView else {
            container.acceptsViewUpdates = true
            return
        }
        finishDrag(draggingSource, sourceContainer: draggingSource.oldContainerInfo?.container)
    }

    /// Restores drag-cleanup state on the destination container and, if
    /// different, the source container, and clears the dragged view's stale
    /// container info. Every performDragOperation and move() exit path must
    /// call this; a path that skips a piece leaves a container permanently
    /// frozen.
    ///
    /// source is optional so this can be called from contexts (like the
    /// async move() task) that only know the source container, not the
    /// dragged view itself.
    func finishDrag(
        _ source: LayoutBarArrangedView?,
        sourceContainer: LayoutBarContainer?
    ) {
        source?.oldContainerInfo = nil
        container.acceptsViewUpdates = true
        if sourceContainer !== container {
            sourceContainer?.acceptsViewUpdates = true
        }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        // A drop is the user arranging in Layout, the one move Manual allows.
        LayoutDragHaptics.dropping(ExplicitLayoutEdit.perform { performLayoutDrop(sender) })
    }

    func startMove(
        of drop: ItemDrop,
        to destination: MenuBarItemManager.MoveDestination,
        planningItems: [MenuBarItem],
        previousOrder: [MenuBarItem]?
    ) {
        move(
            item: drop.item,
            to: destination,
            sourceContainer: drop.sourceContainer,
            sectionOrderToCommit: drop.orderedItems,
            previousOrder: previousOrder,
            anchorFallbacks: anchorFallbackChain(
                for: destination,
                planningItems: planningItems,
                experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
            )
        )
    }

    private func move(
        item: MenuBarItem,
        to destination: MenuBarItemManager.MoveDestination,
        sourceContainer: LayoutBarContainer? = nil,
        sectionOrderToCommit: [MenuBarItem]? = nil,
        previousOrder: [MenuBarItem]? = nil,
        anchorFallbacks: [MenuBarItemManager.MoveDestination] = []
    ) {
        guard let appState = container.appState else {
            return
        }
        Task { [weak self, weak appState] in
            guard let self, let appState else { return }
            guard !isStabilizing else {
                await MainActor.run {
                    self.finishDrag(nil, sourceContainer: sourceContainer)
                }
                return
            }
            isStabilizing = true
            await MainActor.run { self.setDimmed(true) }
            // Increased delay to allow macOS to settle after operations like Reset Layout.
            // Prevents transient errors when dragging items immediately after reset.
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                await MainActor.run {
                    self.isStabilizing = false
                    self.setDimmed(false)
                    self.finishDrag(nil, sourceContainer: sourceContainer)
                }
                return
            }

            let watchdogTask = Task { [weak self, weak appState] in
                guard let self else { return }
                try? await Task.sleep(for: self.layoutWatchdogDuration() + .seconds(1))
                guard !Task.isCancelled else { return }
                await self.resetStabilizingStateIfNeeded()
                guard let appState else { return }
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
            }
            do {
                let recoveringStrandedVisibleControl = MenuBarItemGeometry.isStrandedVisibleControl(
                    item, screens: BarAxis.liveDisplayBounds()
                )
                let attemptMove = { () async throws -> Bool in
                    // A divider-anchored destination is a deliberate section transition;
                    // without the opt-in, move() refuses control item targets on macOS 27.
                    // A layout-pane drop is the user's direct action: it must preempt
                    // an in-flight background reconcile on the serial gate.
                    try await appState.itemManager.move(
                        item: item,
                        to: destination,
                        options: ItemMoveOptions(allowSectionBoundaryTarget: destination.targetItem.isControlItem, allowParkedOffMenuBarSource: recoveringStrandedVisibleControl, anchorFallbacks: anchorFallbacks, isUserInitiated: true)
                    )
                }

                // The first attempt can fail while the bar is still settling after
                // a reset or a fresh reveal, by throwing or by answering false;
                // retry once either way, with refreshed bounds.
                var didMove = false
                var lastError: Error?
                for attempt in 1 ... 2 {
                    do {
                        didMove = try await attemptMove()
                        lastError = nil
                        if didMove {
                            break
                        }
                    } catch {
                        lastError = error
                    }
                    if attempt < 2 {
                        do {
                            try await Task.sleep(for: .milliseconds(150))
                        } catch {
                            break
                        }
                        await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                    }
                }
                if let lastError {
                    throw lastError
                }
                // false means unfulfilled, not success. Never turn it into
                // a saved full-section request that moves other items instead.
                guard didMove else { throw MenuBarItemManager.EventError.cannotComplete }
                if let sectionOrderToCommit {
                    guard let liveItems = await MenuBarItem.getFreshMenuBarItemsForMove(priorityPIDs: Set([
                        item.ownerPID, item.sourcePID,
                        destination.targetItem.ownerPID, destination.targetItem.sourcePID,
                    ].compactMap(\.self))) else {
                        throw MenuBarItemManager.EventError.cannotComplete
                    }
                    try Task.checkCancellation()
                    guard let completedOrder = OrderRecording.sectionOrderAfterCompletedMove(
                        of: item,
                        proposedOrder: sectionOrderToCommit,
                        liveItems: liveItems
                    ) else { throw MenuBarItemManager.EventError.cannotComplete }
                    appState.menuBarManager.sectionController.setSectionOrder(from: completedOrder, for: container.section)
                }
                await stabilizePlacement(
                    of: item,
                    to: destination,
                    expectedSection: container.section,
                    appState: appState,
                    anchorFallbacks: anchorFallbacks
                )
                // Only now: a refused or failed move leaves nothing to undo.
                LayoutReorderUndo.register(sectionOrderToCommit, previous: previousOrder, of: item, section: container.section, appState: appState)
            } catch {
                Self.diagLog.error("Error moving menu bar item: \(error)")
                // The system event-driven move sometimes throws cannotComplete
                // after macOS has already settled the item into the requested
                // slot: the click sequence bounces the item past the target
                // and back during verification, but a subsequent reconciliation
                // lands it where the user asked. Resample the cache after a
                // short settle window and only show the alert when the item
                // is NOT in the position the user actually dragged it to;
                // showing it for a move that visibly worked is a false alarm.
                try? await Task.sleep(for: .milliseconds(250))
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                // Verification must come from fresh AX order inside
                // MenuBarItemManager. The layout cache may still contain the
                // user's visual drop intent, so do not treat it as proof.
                await ReorderDropOutcome.reportFailure(of: item, to: destination, appState: appState, log: Self.diagLog)
            }
            watchdogTask.cancel()
            await MainActor.run {
                self.isStabilizing = false
                self.setDimmed(false)
            }
            if let appState = container.appState {
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            }
            await MainActor.run {
                if let appState = self.container.appState,
                   self.container.arrangedViews.contains(where: \.isNewItemsBadge)
                {
                    appState.itemManager.updateNewItemsPlacement(
                        section: self.container.section,
                        arrangedViews: self.container.arrangedViews
                    )
                }
                // Re-enable view updates on both the destination (frozen by
                // draggingEntered) and the source (frozen by willBeginAt on
                // the dragging session). Without resetting the source, its
                // arrangedViews would stay frozen at the mid-drag snapshot
                // until the next drag originated from that container.
                self.finishDrag(nil, sourceContainer: sourceContainer)
            }
        }
    }

    @MainActor
    private func resetStabilizingStateIfNeeded() async {
        if isStabilizing {
            isStabilizing = false
            setDimmed(false)
            container.acceptsViewUpdates = true
        }
    }

    private func setDimmed(_ visible: Bool) {
        LayoutBarMotion.fade(container, to: visible ? 0.6 : 1.0)
    }

    /// Whether items in the section currently have live AX elements to reorder.
    func sectionIsPhysicallyLive(
        _ section: MenuBarSection.Name,
        controller: (any MenuBarSectionControlling)?
    ) -> Bool {
        switch section {
        case .visible:
            return true
        case .hidden:
            guard let revealed = controller?.revealedSection else {
                return false
            }
            return revealed == .hidden || revealed == .alwaysHidden
        case .alwaysHidden:
            return controller?.revealedSection == .alwaysHidden
        }
    }

    /// Builds the ordered item list from the layout bar's current visual
    /// arrangement. The visible Thaw control (Thaw.ControlItem.Visible) is
    /// included so a layout-bar drag can commit the icon's new slot; hidden
    /// section dividers stay structural and are omitted.
    static func layoutItemsForPersistence(from arrangedViews: [LayoutBarArrangedView]) -> [MenuBarItem] {
        persistableItems(from: arrangedViews.map(\.kind))
    }

    /// The pure kind-list form, so the expansion rule can be tested without a
    /// view tree, LayoutBarArrangedView.kind is get-only and the concrete
    /// views need an AppState.
    static func persistableItems(from kinds: [LayoutBarArrangedView.Kind]) -> [MenuBarItem] {
        kinds.flatMap { kind -> [MenuBarItem] in
            switch kind {
            case let .item(item):
                if item.isControlItem {
                    return item.tag.matchesVisibleControlItem ? [item] : []
                }
                return [item]
            case .opaqueSlot, .newItemsBadge:
                return []
            }
        }
    }

    private func orderedLayoutItems() -> [MenuBarItem] {
        Self.layoutItemsForPersistence(from: arrangedViews)
    }

    // MARK: Group handle drops

    /// Commits a whole-group drag started from a cluster's drag handle.
    ///
    /// Within the same section it reorders the group as one contiguous block
    /// (via persisted order + reconciliation, the same path a single reorder
    /// uses). Across sections it relocates every member, honoring "one section
    /// per group". Either way the group stays intact, individual items never
    /// fall out of a handle drag.
    func performGroupHandleDrop(_ handle: LayoutBarGroupHandleView, sender: NSDraggingInfo) -> Bool {
        if handle.sourceSection == container.section {
            let dropX = container.sweepX(at: sender.draggingLocation)
            // The reorder path restores view updates itself (immediately for a
            // concealed section, or after its async move task for a live one).
            return performGroupHandleReorder(handle, dropX: dropX)
        }
        defer { restoreAfterGroupDrop(handle) }
        return performGroupHandleCrossSection(handle)
    }

    /// Re-enables view updates on both the drop and source containers after a
    /// synchronous (no async move) group drop.
    private func restoreAfterGroupDrop(_ handle: LayoutBarGroupHandleView) {
        container.acceptsViewUpdates = true
        handle.sourceContainer?.acceptsViewUpdates = true
    }

    /// Reorders a group as one contiguous block within its current section,
    /// gathering its members even if they start scattered.
    ///
    /// In a concealed section the items are snapshots, so persisting the new
    /// order is enough. In a physically-live section (Visible, or a revealed
    /// hidden section) persistence alone does not move anything, the block is
    /// realized with real AX moves, one member at a time, then the final order
    /// is committed.
    private func performGroupHandleReorder(_ handle: LayoutBarGroupHandleView, dropX: CGFloat) -> Bool {
        guard let appState = container.appState else {
            restoreAfterGroupDrop(handle)
            return false
        }
        let controller = appState.menuBarManager.sectionController
        let orderedItems = orderedLayoutItems()
        let dragStartOrder = handle.dragStartSectionOrder
        let identifiers = orderedItems.map(\.uniqueIdentifier)

        // Members in their current left-to-right order, the sequence the
        // gathered block must end in. Membership is by identifier, so a bundle
        // whose items are not adjacent still contributes every member.
        let memberIDSet = Set(handle.memberIdentifiers)
        let members = orderedItems.filter { memberIDSet.contains($0.uniqueIdentifier) }
        guard members.count == handle.memberIdentifiers.count, members.count >= 2 else {
            // Some members are no longer present in this section (e.g. one was
            // pulled into another section); nothing to move as one block here.
            restoreAfterGroupDrop(handle)
            return false
        }

        // Drop cursor position in the original array's index space.
        let destination = container.groupDropDestination(atX: dropX).itemIndex

        // Gather: remove every member, then insert the block so it begins at the
        // drop cursor. Members sitting before the cursor shift the insertion left.
        var reordered = orderedItems.filter { !memberIDSet.contains($0.uniqueIdentifier) }
        let membersBefore = orderedItems.prefix(min(destination, orderedItems.count))
            .filter { memberIDSet.contains($0.uniqueIdentifier) }
            .count
        // The clamp is not a rendering detail to absorb quietly: firing at all
        // means the drag state disagrees with the section it dropped into, and
        // that disagreement is the defect worth logging.
        let rawInsertionIndex = destination - membersBefore
        let insertionIndex = rawInsertionIndex.clamped(to: 0 ... reordered.count)
        if rawInsertionIndex != insertionIndex {
            Self.diagLog.warning(
                "Group drop insertion index \(rawInsertionIndex) outside this section's 0...\(reordered.count); clamped to \(insertionIndex)"
            )
        }
        reordered.insert(contentsOf: members, at: insertionIndex)

        // Dropped where the block already sits, nothing to do.
        guard reordered.map(\.uniqueIdentifier) != identifiers else {
            restoreAfterGroupDrop(handle)
            return true
        }

        if sectionIsPhysicallyLive(container.section, controller: controller) {
            let firstIndex = insertionIndex
            let afterBlockIndex = firstIndex + members.count
            moveGroupSequentially(
                members: members,
                rightAnchor: afterBlockIndex < reordered.count ? reordered[afterBlockIndex] : nil,
                leftAnchor: firstIndex > 0 ? reordered[firstIndex - 1] : nil,
                sectionOrderToCommit: reordered,
                dragStartOrder: dragStartOrder,
                sourceContainer: handle.sourceContainer
            )
            // The async task calls finishDrag, which restores view updates.
            return true
        }

        controller.setSectionOrder(from: reordered, for: container.section)
        appState.itemManager.scheduleSectionOrderApply(for: container.section)
        LayoutReorderUndo.registerGroupReorder(reordered, dragStart: dragStartOrder, section: container.section, appState: appState)
        Task { await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
        restoreAfterGroupDrop(handle)
        return true
    }

    /// Realizes a block move in a physically-live section with sequential AX
    /// moves.
    ///
    /// The members are anchored to a fixed external neighbor, the item that
    /// borders the block's destination and is not itself a group member, never
    /// to a just-moved member (whose cached AX element is momentarily stale, the
    /// cause of members landing apart). Inserting each member adjacent to that
    /// stable anchor in the right order keeps the block contiguous: against a
    /// right neighbor, members go in front-to-back, each to its left; against
    /// a left neighbor, back-to-front, each to its right.
    private func moveGroupSequentially(
        members: [MenuBarItem],
        rightAnchor: MenuBarItem?,
        leftAnchor: MenuBarItem?,
        sectionOrderToCommit: [MenuBarItem],
        dragStartOrder: [MenuBarItem]?,
        sourceContainer: LayoutBarContainer?
    ) {
        guard let appState = container.appState, !members.isEmpty else {
            finishDrag(nil, sourceContainer: sourceContainer)
            return
        }
        let section = container.section
        // Members in left-to-right order, the sequence the block must end in.
        let memberOrder = members.map(\.tag)

        // Insert every member against a stable external anchor (never a
        // just-moved member). Front-to-back to the anchor's left, or, when the
        // block goes to the very end, back-to-front to a left anchor's right.
        let anchorTag: MenuBarItemTag
        let orderedMemberTags: [MenuBarItemTag]
        let insertToLeftOfAnchor: Bool
        if let rightAnchor {
            anchorTag = rightAnchor.tag
            orderedMemberTags = memberOrder
            insertToLeftOfAnchor = true
        } else if let leftAnchor {
            anchorTag = leftAnchor.tag
            orderedMemberTags = memberOrder.reversed()
            insertToLeftOfAnchor = false
        } else {
            finishDrag(nil, sourceContainer: sourceContainer)
            return
        }

        Task { @MainActor [weak self, weak appState] in
            guard let self, let appState else { return }
            guard !self.isStabilizing else {
                self.finishDrag(nil, sourceContainer: sourceContainer)
                return
            }
            self.isStabilizing = true
            self.setDimmed(true)
            try? await Task.sleep(for: .milliseconds(150))

            let liveOrder: @MainActor () -> [MenuBarItem] = {
                appState.itemManager.managedItems(for: section)
            }
            @MainActor func liveItem(_ tag: MenuBarItemTag) -> MenuBarItem? { liveOrder().first { $0.tag == tag } }
            let block = GroupBlockPlacement(members: memberOrder, anchor: anchorTag, insertsLeftOfAnchor: insertToLeftOfAnchor)
            let isPlaced: @MainActor () -> Bool = {
                let live = liveOrder().map(\.tag)
                if let slot = block.slot(in: live), slot.raw != slot.clamped {
                    Self.diagLog.warning(
                        "Group block slot \(slot.raw) outside the live section's 0...\(max(live.count - memberOrder.count, 0)); clamped to \(slot.clamped)"
                    )
                }
                return block.isPlaced(in: live)
            }

            // Repeat the placement pass until the whole block is contiguous; a
            // single AX move can transiently fail or lag the cache, which would
            // otherwise leave one member stranded outside the group.
            var pass = 0
            var runAnotherPass = true
            while runAnotherPass, !isPlaced() {
                pass += 1
                var membersMoved = 0
                for tag in orderedMemberTags {
                    // Re-fetch both the member and the (stable) anchor so each
                    // move targets a current AX element.
                    guard let member = liveItem(tag), let anchor = liveItem(anchorTag) else {
                        continue
                    }
                    let destination: MenuBarItemManager.MoveDestination =
                        insertToLeftOfAnchor ? .leftOfItem(anchor) : .rightOfItem(anchor)
                    var moved = false
                    do {
                        // User-driven group reorder: preempt background reconcile.
                        moved = try await appState.itemManager.move(
                            item: member,
                            to: destination,
                            options: ItemMoveOptions(isUserInitiated: true)
                        )
                    } catch {
                        Self.diagLog.error("Group reorder move failed for \(member.logString): \(error)")
                    }
                    // A member macOS left in place changed nothing worth reading again.
                    guard moved else { continue }
                    membersMoved += 1
                    await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                    // Let the AX order settle before the next member reads it.
                    try? await Task.sleep(for: .milliseconds(80))
                }
                runAnotherPass = GroupBlockPlacement.shouldRunAnotherPass(after: pass, membersMoved: membersMoved)
            }
            if !isPlaced() {
                Self.diagLog.warning("Group reorder did not converge after \(pass) of \(GroupBlockPlacement.maxPasses) passes")
                // The persisted order below is still canonical; what failed is
                // the physical AX placement. Say so rather than leaving a
                // half-regrouped cluster with no explanation.
                let sourceItems = appState.itemManager.managedItems(for: section)
                appState.layoutFeedback.post(
                    LayoutBarFeedbackCenter.groupRegatherIncomplete(
                        groupName: MenuBarSearchItemActions.groupDisplayName(for: members, in: sourceItems, appState: appState),
                        section: section
                    )
                )
            }

            let sectionController = appState.menuBarManager.sectionController
            sectionController.setSectionOrder(
                from: sectionOrderToCommit,
                for: section
            )
            if !isPlaced() {
                // An explicitly requested group order still needs convergence.
                appState.itemManager.scheduleSectionOrderApply(for: section)
            }
            LayoutReorderUndo.registerGroupReorder(sectionOrderToCommit, dragStart: dragStartOrder, section: section, appState: appState)
            await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            self.isStabilizing = false
            self.setDimmed(false)
            self.finishDrag(nil, sourceContainer: sourceContainer)
        }
    }

    /// Relocates every member of a group into the drop section.
    private func performGroupHandleCrossSection(_ handle: LayoutBarGroupHandleView) -> Bool {
        guard let appState = container.appState else {
            return false
        }
        let sourceItems = appState.itemManager.managedItems(for: handle.sourceSection)
        let members = handle.memberIdentifiers.compactMap { identifier in
            sourceItems.first { $0.uniqueIdentifier == identifier }
        }
        guard !members.isEmpty else {
            return false
        }

        // Seat the members in the destination band first; see
        // MenuBarItemManager.seatItemsForSectionTransition(_:to:commit:). The
        // seat may move items, so the commit waits for it and the drop is
        // accepted now.
        let targetSection = container.section
        Task { @MainActor [weak self] in
            guard let self else { return }
            await appState.itemManager.seatItemsForSectionTransition(members, to: targetSection) {
                // Atomic: a group is indivisible, so a member that cannot move refuses
                // the whole batch rather than being quietly skipped. The refusal is
                // surfaced instead of only logged, otherwise the drag just snaps back
                // and reads as the app ignoring it.
                if let refusal = appState.menuBarManager.setSection(
                    targetSection,
                    items: members,
                    atomically: true
                ) {
                    appState.layoutFeedback.post(
                        LayoutBarFeedbackCenter.blockedGroupMove(
                            groupName: MenuBarSearchItemActions.groupDisplayName(for: members, in: sourceItems, appState: appState),
                            section: targetSection,
                            refusal: refusal
                        )
                    )
                } else {
                    LayoutSectionMoveUndo.registerGroupUndo(of: members, from: handle.sourceSection, to: targetSection, appState: appState)
                }
            }

            await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
        }
        noteDropIntoHiddenSection(from: handle.sourceSection)
        return true
    }

    /// Ensures the dragged item remains in the intended section and its icon appears.
    private func stabilizePlacement(
        of item: MenuBarItem,
        to destination: MenuBarItemManager.MoveDestination,
        expectedSection: MenuBarSection.Name,
        appState: AppState,
        anchorFallbacks: [MenuBarItemManager.MoveDestination] = []
    ) async {
        await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)

        func isInExpectedSection() -> Bool {
            appState.itemManager.itemCache[expectedSection].contains { $0.tag == item.tag }
        }

        if !isInExpectedSection() {
            // Allow macOS a brief moment to settle, then retry once.
            try? await Task.sleep(for: .milliseconds(120))
            do {
                let recoveringStrandedVisibleControl = MenuBarItemGeometry.isStrandedVisibleControl(
                    item, screens: BarAxis.liveDisplayBounds()
                )
                // A divider-anchored destination is a deliberate section
                // transition; without the opt-in, move() refuses control
                // item targets on macOS 27.
                // User-driven placement recovery: preempt background reconcile.
                try await appState.itemManager.move(
                    item: item,
                    to: destination,
                    options: ItemMoveOptions(allowSectionBoundaryTarget: destination.targetItem.isControlItem, allowParkedOffMenuBarSource: recoveringStrandedVisibleControl, anchorFallbacks: anchorFallbacks, isUserInitiated: true)
                )
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            } catch {
                Self.diagLog.error("Stabilize move failed: \(error)")
            }
        }

        // Refresh images so icons show immediately in the UI without clearing to avoid temporary gaps.
        await MainActor.run {
            appState.imageCache.performCacheCleanup()
        }
        // No concealed-glyph prewarm here: the dropped item's glyph is already
        // cached, and gap-filling the concealed sections after every drop
        // flashes the whole hidden set on the live bar. The pane's gap-fill
        // runs when it opens and from the stabilize watchdog instead.
        await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            updateNotchPresentation()
        }
    }

    private func configureNotchObservers(appState: AppState) {
        guard container.section == .visible else {
            return
        }

        // The notch is read from the settled displays.
        appState.displayEnvironment.settlements
            .sink { [weak self] _ in
                self?.updateNotchPresentation()
            }
            .store(in: &notchObservers)

        NotificationCenter.default
            .publisher(for: NSWindow.didChangeScreenNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self,
                      let notifyingWindow = notification.object as? NSWindow,
                      notifyingWindow === self.window
                else { return }
                self.updateNotchPresentation()
            }
            .store(in: &notchObservers)

        // The tint is part of the background the indicator is read against,
        // as it is for the items beside it.
        let colorTask = Task { @MainActor [weak self, menuBarManager = appState.menuBarManager, appearanceManager = appState.appearanceManager] in
            let changes = Observations {
                MenuBarStyleTint.background(
                    menuBarManager.averageColorInfo,
                    tintedBy: appearanceManager.configuration.current
                )
            }.removeDuplicates()
            for await colorInfo in changes {
                guard let self else { return }
                notchView?.averageColorInfo = colorInfo
            }
        }
        AnyCancellable { colorTask.cancel() }
            .store(in: &notchObservers)
    }

    private func updateNotchPresentation() {
        // Rows that wrap are not the menu bar's shape, so the notch has no place among them.
        guard
            !wrapsRows,
            container.section == .visible,
            let screen = NSScreen.activeMenuBarScreenOrMain,
            screen.hasNotch,
            let notch = screen.frameOfNotch
        else {
            tearDownNotchPresentation()
            return
        }

        let notchIndicatorWidth = notch.width + MenuBarSection.notchGap
        // Distance from the bar's trailing edge to the notch indicator's
        // trailing edge, equals the real-world items area (everything
        // right of notch.maxX + notchGap in the menu bar) plus the 7.5pt
        // cosmetic inset that sits between items and the rounded edge.
        let notchTrailingOffset = max(0, screen.frame.maxX - notch.maxX - MenuBarSection.notchGap) + 7.5
        // Bar must always be wide enough to represent the real-world span
        // from notch.minX to screen.maxX, with no inset on the left
        // (the notch itself sits flush) and 7.5pt cosmetic inset on the
        // right. When the Settings pane is wider, the bar grows past this
        // and the empty area is shown to the LEFT of the notch.
        let barMinWidth = max(0, screen.frame.maxX - notch.minX) + 7.5
        let colorInfo = container.appState.flatMap { MenuBarStyleTint.currentBackground(appState: $0) }

        if let notchView {
            notchView.isHidden = false
            notchView.averageColorInfo = colorInfo
            notchWidthConstraint?.constant = notchIndicatorWidth
            notchTrailingConstraint?.constant = -notchTrailingOffset
            minWidthConstraint?.constant = barMinWidth
            containerLeadingInsetConstraint?.constant = 0
            return
        }

        let view = NotchIndicatorView(averageColorInfo: colorInfo)
        addSubview(view, positioned: .below, relativeTo: container)
        self.notchView = view

        let widthConstraint = view.widthAnchor.constraint(equalToConstant: notchIndicatorWidth)
        let trailingConstraint = view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -notchTrailingOffset)
        // .defaultHigh, not .required: a required pin at notchView.trailing
        // fixes the container's width, so overflowing items are clipped and
        // no horizontal scroller appears. At .defaultHigh the notch stays the
        // preferred boundary but AutoLayout can break it, the documentView
        // grows past the visible area and the scroller shows. The container
        // is z-above notchView, so items over the notch indicator stay
        // draggable.
        let containerLeading = container.leadingAnchor.constraint(greaterThanOrEqualTo: view.trailingAnchor)
        containerLeading.priority = .defaultHigh
        let minWidth = widthAnchor.constraint(greaterThanOrEqualToConstant: barMinWidth)

        NSLayoutConstraint.activate([
            trailingConstraint,
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthConstraint,
            containerLeading,
            minWidth,
        ])

        notchWidthConstraint = widthConstraint
        notchTrailingConstraint = trailingConstraint
        containerLeadingAfterNotchConstraint = containerLeading
        minWidthConstraint = minWidth
        containerLeadingInsetConstraint?.constant = 0
    }

    private func tearDownNotchPresentation() {
        notchWidthConstraint?.isActive = false
        notchTrailingConstraint?.isActive = false
        containerLeadingAfterNotchConstraint?.isActive = false
        minWidthConstraint?.isActive = false
        notchWidthConstraint = nil
        notchTrailingConstraint = nil
        containerLeadingAfterNotchConstraint = nil
        minWidthConstraint = nil
        containerLeadingInsetConstraint?.constant = -7.5
        notchView?.removeFromSuperview()
        notchView = nil
    }
}
