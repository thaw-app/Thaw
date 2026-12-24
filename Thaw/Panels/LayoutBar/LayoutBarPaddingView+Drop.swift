//
//  LayoutBarPaddingView+Drop.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarPaddingView {
    private enum DropResult {
        case refused
        /// Refused, and the item goes back to the container it came from.
        case snappedBack
        case accepted
        /// Accepted, and the move() task calls finishDrag when it ends.
        case acceptedAwaitingMove
    }

    /// One item dropped on this bar, with what each kind of drop reads.
    struct ItemDrop {
        let item: MenuBarItem
        let sourceContainer: LayoutBarContainer?
        let sourceSection: MenuBarSection.Name
        let orderedItems: [MenuBarItem]
        let controller: (any MenuBarSectionControlling)?
        let experimentalSystemItemHiding: Bool
        /// Whether anchored system items may also change position, not only section.
        let physicalOrderExperimentalSystemItemHiding: Bool
    }

    func performLayoutDrop(_ sender: NSDraggingInfo) -> Bool {
        if let handle = sender.draggingSource as? LayoutBarGroupHandleView {
            return performGroupHandleDrop(handle, sender: sender)
        }

        guard let draggingSource = sender.draggingSource as? LayoutBarArrangedView else {
            container.acceptsViewUpdates = true
            return false
        }

        let sourceContainer = draggingSource.oldContainerInfo?.container
        let result = dropArrangedView(draggingSource, sourceContainer: sourceContainer)
        if result == .snappedBack {
            // Revert the visual state: remove the item from the container it was dropped into
            // and set hasContainer to false so it snaps back to its original container.
            container.handleDrag(sender, phase: .exited)
            draggingSource.hasContainer = false
        }
        if result != .acceptedAwaitingMove {
            finishDrag(draggingSource, sourceContainer: sourceContainer)
        }
        return result == .accepted || result == .acceptedAwaitingMove
    }

    private func dropArrangedView(
        _ view: LayoutBarArrangedView,
        sourceContainer: LayoutBarContainer?
    ) -> DropResult {
        if case let .item(item) = view.kind,
           item.tag.matchesVisibleControlItem,
           container.section != .visible
        {
            postThawIconRefusal()
            return .snappedBack
        }

        // Concealment is assignment-backed, but the real divider is still the
        // spatial boundary between sections. Cross-section drops first try to
        // move the live item across that divider, then commit the new
        // assignment whether or not the move landed: the assignment, not the
        // position, decides what is hidden.
        if view.isNewItemsBadge {
            return dropNewItemsBadge(sourceContainer: sourceContainer)
        }

        guard case let .item(item) = view.kind,
              Self.acceptsLayoutDrag(of: item)
        else {
            return .refused
        }

        let experimentalSystemItemHiding = container.appState?.settings.layout.enableExperimentalSystemItemHiding ?? false
        let drop = ItemDrop(
            item: item,
            sourceContainer: sourceContainer,
            sourceSection: sourceContainer?.section ?? container.section,
            orderedItems: LayoutReorderUndo.sectionOrder(for: container),
            controller: container.appState?.menuBarManager.sectionController,
            experimentalSystemItemHiding: experimentalSystemItemHiding,
            physicalOrderExperimentalSystemItemHiding: experimentalSystemItemHiding &&
                Self.allowsAnchoredSystemItemReordering(appState: container.appState)
        )

        guard item.isPhysicallyOrderable(experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding) else {
            return dropAnchoredItem(drop)
        }
        if drop.sourceSection != container.section {
            return dropFromOtherSection(drop)
        }
        return dropWithinSection(drop, view: view)
    }

    // MARK: Refusals

    private func postThawIconRefusal() {
        container.appState?.layoutFeedback.post(
            LayoutBarFeedbackCenter.Refusal(
                title: String(
                    localized: "“\(Constants.displayName)” couldn’t move to \(MenuBarSection.Name.visible.localizedName)",
                    comment: "Title shown when the Thaw control icon is dropped outside the Visible section"
                ),
                message: String(
                    localized: "The \(Constants.displayName) icon has to stay in Visible.",
                    comment: "Explanation shown when the Thaw control icon is dropped outside the Visible section"
                )
            )
        )
    }

    /// Explains a refused drop into this bar's section rather than letting the item snap back in silence.
    private func postAssignmentRefusal(for item: MenuBarItem, experimentalSystemItemHiding: Bool) {
        guard let appState = container.appState else { return }
        MenuBarSearchItemActions.postAssignmentRefusal(for: item, to: container.section, experimentalSystemItemHiding: experimentalSystemItemHiding, appState: appState)
    }

    // MARK: Kinds of drop

    private func dropNewItemsBadge(sourceContainer: LayoutBarContainer?) -> DropResult {
        container.appState?.itemManager.updateNewItemsPlacement(
            section: container.section,
            arrangedViews: arrangedViews
        )
        sourceContainer?.rebuildViews()
        if sourceContainer !== container {
            container.rebuildViews()
        }
        return .accepted
    }

    /// Drops a system item that can change section but not position.
    private func dropAnchoredItem(_ drop: ItemDrop) -> DropResult {
        guard MenuBarBackendProvider.current.canAssign(drop.item, to: container.section, experimentalSystemItemHiding: drop.experimentalSystemItemHiding),
              drop.sourceSection != container.section || container.section != .visible
        else {
            Self.diagLog.warning("Ignoring drag for anchored system item \(drop.item.logString)")
            postAssignmentRefusal(for: drop.item, experimentalSystemItemHiding: drop.experimentalSystemItemHiding)
            return .snappedBack
        }

        recordIntent(of: drop)
        if let appState = container.appState {
            appState.itemManager.scheduleSectionOrderApply(for: container.section)
            Task { await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
        }
        noteDropIntoHiddenSection(from: drop.sourceSection)
        return .accepted
    }

    private func dropFromOtherSection(_ drop: ItemDrop) -> DropResult {
        // A physically-orderable item can still be un-hideable when its
        // owner is on the hiding denylist. Reject a drop into a
        // non-visible section and snap it back, rather than committing a
        // hidden assignment the assertion can't honor.
        guard MenuBarBackendProvider.current.canAssign(drop.item, to: container.section, experimentalSystemItemHiding: drop.experimentalSystemItemHiding) else {
            Self.diagLog.warning("Refusing to assign non-hideable \(drop.item.logString) to \(container.section.logString)")
            postAssignmentRefusal(for: drop.item, experimentalSystemItemHiding: drop.experimentalSystemItemHiding)
            return .snappedBack
        }

        // Pre-seat, verification, and assignment share one mutation permit;
        // another drop must not re-space the bar during verification.
        //
        // One section per group: an item in a multi-item bundle group moves
        // with its whole group so a bundle never splits across sections.
        // The batch setSection appends every member in group order, so the
        // per-item order commit is skipped then.
        //
        // Seat the weights in the destination band before the assertion
        // flips. MenuBarAgent republishes an item at the weight it already
        // holds, so otherwise the icon reappears on its old side of the
        // divider and the boundary repair drags it back seconds later.
        let groupMembers = container.appState.flatMap {
            MenuBarSearchItemActions.crossSectionGroupMembers(for: drop.item, in: drop.sourceSection, appState: $0)
        }
        // The seat moves an item leaving the visible bar behind the
        // divider before it is concealed, so the assignment commit waits
        // for it. The drop is accepted now; a
        // group refusal is surfaced through the feedback centre as before.
        let members = groupMembers ?? [drop.item]
        let targetSection = container.section
        Task { @MainActor [weak self] in
            guard let self else { return }
            await container.appState?.itemManager.seatItemsForSectionTransition(
                members,
                to: targetSection,
                orderedAs: drop.orderedItems
            ) {
                self.commitAssignment(of: drop, groupMembers: groupMembers, to: targetSection)
            }
            await container.appState?.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
        }
        noteDropIntoHiddenSection(from: drop.sourceSection)
        return .accepted
    }

    private func commitAssignment(of drop: ItemDrop, groupMembers: [MenuBarItem]?, to targetSection: MenuBarSection.Name) {
        guard let groupMembers else {
            LayoutSectionMoveUndo.setSection(targetSection, of: drop.item, from: drop.sourceSection, controller: drop.controller, appState: container.appState, undoManager: container.appState?.layoutUndo)
            drop.controller?.setLaneOrder(from: drop.orderedItems, for: targetSection)
            container.appState?.itemManager.scheduleSectionOrderApply(for: targetSection)
            return
        }
        // Dragging one member moves the whole group, so this must be
        // atomic and must explain itself when it cannot apply.
        guard let refusal = LayoutSectionMoveUndo.assignGroup(groupMembers, to: targetSection, from: drop.sourceSection, appState: container.appState),
              let appState = container.appState
        else { return }
        let sourceItems = appState.itemManager.itemCache.managedItems(for: drop.sourceSection)
        appState.layoutFeedback.post(
            LayoutBarFeedbackCenter.blockedGroupMove(
                groupName: MenuBarSearchItemActions.groupDisplayName(
                    for: groupMembers,
                    in: sourceItems,
                    appState: appState
                ),
                section: targetSection,
                refusal: refusal
            )
        )
    }

    private func dropWithinSection(_ drop: ItemDrop, view: LayoutBarArrangedView) -> DropResult {
        guard let index = arrangedViews.firstIndex(of: view) else { return .refused }
        let previousOrder = LayoutReorderUndo.orderBeforeDrag(view.dragStartSectionOrder, matching: drop.orderedItems)
        if sectionIsPhysicallyLive(container.section, controller: drop.controller), !LayoutAbsentItems.isStandIn(drop.item) {
            if container.section == .visible, let appState = container.appState {
                return reorderVisible(drop, view: view, at: index, previousOrder: previousOrder, appState: appState)
            }
            if let destination = neighborDestination(
                at: index,
                experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
            ) {
                view.oldContainerInfo = nil
                startMove(of: drop, to: destination, planningItems: drop.orderedItems, previousOrder: previousOrder)
                return .acceptedAwaitingMove
            }
        }

        // Non-live sections record intent, not a completed move. Visible
        // intent needs an explicit apply; concealed sections wait for reveal.
        recordIntent(of: drop)

        if let appState = container.appState {
            LayoutReorderUndo.register(drop.orderedItems, previous: previousOrder, of: drop.item, section: container.section, appState: appState)
            appState.itemManager.scheduleSectionOrderApply(for: container.section)
            Task { await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
        }
        return .accepted
    }

    private func reorderVisible(
        _ drop: ItemDrop,
        view: LayoutBarArrangedView,
        at index: Int,
        previousOrder: [MenuBarItem]?,
        appState: AppState
    ) -> DropResult {
        // Concealed occupants of visible slots (parked
        // hiding-unsupported apps) are not draggable anchors;
        // planning against them strands the move.
        // A hidden Thaw icon has no tile, so it is absent from the
        // desired order; the planner refuses a live set it cannot order.
        let desiredIDs = drop.orderedItems.map(\.uniqueIdentifier)
        let liveItems = appState.itemManager.managedItems(for: .visible)
            .filter { $0.isOnScreen && !$0.bounds.isEmpty }
            .filter { !$0.tag.matchesVisibleControlItem || desiredIDs.contains($0.uniqueIdentifier) }

        let destination = MenuBarLayoutPlannerProvider.current.achievableDestination(
            items: liveItems,
            item: drop.item,
            desiredOrder: desiredIDs,
            experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
        ) ?? visibleThawControlNeighborDestination(
            for: drop.item,
            at: index,
            experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
        )
        if let destination {
            view.oldContainerInfo = nil
            startMove(of: drop, to: destination, planningItems: liveItems, previousOrder: previousOrder)
            return .acceptedAwaitingMove
        }

        // The requested order is either already live or would
        // cross a fixed anchor. Persist only its achievable
        // projection so reconciliation cannot retry forever.
        Self.diagLog.info(
            """
            Reorder of \(drop.item.logString) has no achievable destination; \
            desired=\(desiredIDs) live=\(MenuBarLayoutPlannerProvider.current.orderDescription(liveItems))
            """
        )
        let achievableItems = MenuBarLayoutPlannerProvider.current.achievableOrderSegments(
            items: liveItems,
            desiredOrder: desiredIDs,
            experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
        ).flatMap(\.self)
        // An item that is not on the bar has its whole order kept.
        let isLive = liveItems.contains { $0.uniqueIdentifier == drop.item.uniqueIdentifier }
        // Merged into the saved order so live items that are off
        // screen keep their slots instead of dropping out of it.
        let committed = LayoutEditorOrder.itemsMergingAchievableOrder(
            isLive ? achievableItems.map(\.uniqueIdentifier) : desiredIDs,
            into: drop.controller?.sectionItemOrder[.visible] ?? [],
            candidates: appState.itemManager.managedItems(for: .visible)
        )
        drop.controller?.setLaneOrder(from: committed, for: .visible)
        Task { await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
        return .accepted
    }

    // MARK: Shared steps

    private func recordIntent(of drop: ItemDrop) {
        let appState = container.appState
        LayoutDropCommit.recordIntent(of: drop.item, orderedAs: drop.orderedItems, from: drop.sourceSection, to: container.section, controller: drop.controller, appState: appState, undoManager: appState?.layoutUndo)
    }

    /// The first hide teaches itself: a drop that carries an item out of the
    /// visible section retires the layout hint and, the first time only,
    /// confirms with the HUD. Called at the moment the drop is accepted, not
    /// when the seat finishes, because the drop is the gesture the user made
    /// and the acknowledgment belongs to it.
    func noteDropIntoHiddenSection(from sourceSection: MenuBarSection.Name) {
        guard sourceSection != container.section,
              container.section == .hidden || container.section == .alwaysHidden
        else {
            return
        }
        FirstRunHintStore.shared.dismiss(.hideByDrag)
        FirstRunHintStore.shared.markFirstHide()
    }
}
