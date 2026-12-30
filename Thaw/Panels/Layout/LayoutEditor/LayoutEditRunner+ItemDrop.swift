//
//  LayoutEditRunner+ItemDrop.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// One item dropped on a section's bar.
extension LayoutEditRunner {
    /// A drop with what each kind of it reads.
    private struct Drop {
        let edit: LayoutEdit<MenuBarItem>.ItemDrop
        /// The order to save, which has the anchored system items where the section keeps them.
        let orderedItems: [MenuBarItem]
        let controller: any MenuBarSectionControlling
        let experimentalSystemItemHiding: Bool
        /// Whether anchored system items may also change position, not only section.
        let physicalOrderExperimentalSystemItemHiding: Bool

        var item: MenuBarItem {
            edit.item
        }

        var section: MenuBarSection.Name {
            edit.section
        }
    }

    // Concealment is assignment-backed, but the real divider is still the
    // spatial boundary between sections. Cross-section drops first try to
    // move the live item across that divider, then commit the new
    // assignment whether or not the move landed: the assignment, not the
    // position, decides what is hidden.
    func drop(
        _ edit: LayoutEdit<MenuBarItem>.ItemDrop,
        on surface: (any LayoutEditSurface)?,
        finish: @escaping @MainActor () -> Void
    ) -> Outcome {
        if edit.item.tag.matchesVisibleControlItem, edit.section != .visible {
            postThawIconRefusal()
            return .snappedBack
        }
        guard LayoutBarPaddingView.acceptsLayoutDrag(of: edit.item) else { return .refused }

        let experimentalSystemItemHiding = appState.settings.layout.enableExperimentalSystemItemHiding
        let drop = Drop(
            edit: edit,
            orderedItems: LayoutReorderUndo.sectionOrder(edit.order, in: edit.section, appState: appState),
            controller: appState.menuBarManager.sectionController,
            experimentalSystemItemHiding: experimentalSystemItemHiding,
            physicalOrderExperimentalSystemItemHiding: experimentalSystemItemHiding &&
                LayoutBarPaddingView.allowsAnchoredSystemItemReordering(appState: appState)
        )
        guard drop.item.isPhysicallyOrderable(experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding) else {
            return dropAnchoredItem(drop)
        }
        if edit.source != edit.section {
            return dropFromOtherSection(drop, on: surface)
        }
        return dropWithinSection(drop, on: surface, finish: finish)
    }

    private func postThawIconRefusal() {
        appState.layoutFeedback.post(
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

    private func canAssign(_ drop: Drop) -> Bool {
        MenuBarBackendProvider.current.canAssign(drop.item, to: drop.section, experimentalSystemItemHiding: drop.experimentalSystemItemHiding)
    }

    /// Explains a refused drop rather than letting the item snap back in silence.
    private func postAssignmentRefusal(for drop: Drop) {
        MenuBarSearchItemActions.postAssignmentRefusal(
            for: drop.item, to: drop.section, experimentalSystemItemHiding: drop.experimentalSystemItemHiding, appState: appState
        )
    }

    /// Drops a system item that can change section but not position.
    private func dropAnchoredItem(_ drop: Drop) -> Outcome {
        guard canAssign(drop), drop.edit.source != drop.section || drop.section != .visible else {
            Self.diagLog.warning("Ignoring drag for anchored system item \(drop.item.logString)")
            postAssignmentRefusal(for: drop)
            return .snappedBack
        }

        recordIntent(of: drop)
        engine.scheduleOrderApply(drop.section)
        Task { await engine.refresh() }
        noteDropIntoHiddenSection(drop.section, from: drop.edit.source)
        return .accepted
    }

    private func dropFromOtherSection(_ drop: Drop, on surface: (any LayoutEditSurface)?) -> Outcome {
        // A physically-orderable item can still be un-hideable when its
        // owner is on the hiding denylist. Reject a drop into a
        // non-visible section and snap it back, rather than committing a
        // hidden assignment the assertion can't honor.
        guard canAssign(drop) else {
            Self.diagLog.warning("Refusing to assign non-hideable \(drop.item.logString) to \(drop.section.logString)")
            postAssignmentRefusal(for: drop)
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
        let groupMembers = MenuBarSearchItemActions.crossSectionGroupMembers(for: drop.item, in: drop.edit.source, appState: appState)
        // The seat moves an item leaving the visible bar behind the
        // divider before it is concealed, so the assignment commit waits
        // for it. The drop is accepted now; a
        // group refusal is surfaced through the feedback centre as before.
        Task { @MainActor [weak surface] in
            guard surface != nil else { return }
            await engine.seat(groupMembers ?? [drop.item], drop.section, drop.orderedItems) {
                commitAssignment(of: drop, groupMembers: groupMembers)
            }
            await engine.refresh()
        }
        noteDropIntoHiddenSection(drop.section, from: drop.edit.source)
        return .accepted
    }

    private func commitAssignment(of drop: Drop, groupMembers: [MenuBarItem]?) {
        guard let groupMembers else {
            LayoutSectionMoveUndo.setSection(
                drop.section, of: drop.item, from: drop.edit.source, controller: drop.controller, appState: appState, undoManager: appState.layoutUndo
            )
            drop.controller.setLaneOrder(from: drop.orderedItems, for: drop.section)
            engine.scheduleOrderApply(drop.section)
            return
        }
        // Dragging one member moves the whole group, so this must be
        // atomic and must explain itself when it cannot apply.
        guard let refusal = LayoutSectionMoveUndo.assignGroup(groupMembers, to: drop.section, from: drop.edit.source, appState: appState) else { return }
        postGroupRefusal(refusal, of: groupMembers, in: appState.itemManager.itemCache.managedItems(for: drop.edit.source), to: drop.section)
    }

    private func dropWithinSection(
        _ drop: Drop,
        on surface: (any LayoutEditSurface)?,
        finish: @escaping @MainActor () -> Void
    ) -> Outcome {
        guard let place = drop.edit.place else { return .refused }
        let previousOrder = LayoutReorderUndo.orderBeforeDrag(drop.edit.previousOrder, matching: drop.orderedItems)
        if sectionIsPhysicallyLive(drop.section, controller: drop.controller), !LayoutAbsentItems.isStandIn(drop.item) {
            if drop.section == .visible {
                return reorderVisible(drop, at: place, previousOrder: previousOrder, on: surface, finish: finish)
            }
            if let destination = LayoutDropDestination.besideNeighbor(
                ofItemAt: place, in: drop.edit.order, experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
            ) {
                startMove(of: drop, to: destination, planningItems: drop.orderedItems, previousOrder: previousOrder, on: surface, finish: finish)
                return .moving
            }
        }

        // Non-live sections record intent, not a completed move. Visible
        // intent needs an explicit apply; concealed sections wait for reveal.
        recordIntent(of: drop)
        LayoutReorderUndo.register(drop.orderedItems, previous: previousOrder, of: drop.item, section: drop.section, appState: appState)
        engine.scheduleOrderApply(drop.section)
        Task { await engine.refresh() }
        return .accepted
    }

    private func reorderVisible(
        _ drop: Drop,
        at place: Int,
        previousOrder: [MenuBarItem]?,
        on surface: (any LayoutEditSurface)?,
        finish: @escaping @MainActor () -> Void
    ) -> Outcome {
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
        ) ?? thawIconDestination(for: drop, at: place)
        if let destination {
            startMove(of: drop, to: destination, planningItems: liveItems, previousOrder: previousOrder, on: surface, finish: finish)
            return .moving
        }
        commitAchievableOrder(of: drop, desiredIDs: desiredIDs, liveItems: liveItems)
        return .accepted
    }

    /// Where the visible Thaw icon goes when the planner cannot derive a destination from persisted order alone.
    private func thawIconDestination(for drop: Drop, at place: Int) -> MoveDestination? {
        guard drop.item.tag.matchesVisibleControlItem else { return nil }
        return LayoutDropDestination.besideNeighbor(
            ofItemAt: place, in: drop.edit.order, experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
        )
    }

    /// The requested order is either already live or would cross a fixed anchor. Persists only its
    /// achievable projection so reconciliation cannot retry forever.
    private func commitAchievableOrder(of drop: Drop, desiredIDs: [String], liveItems: [MenuBarItem]) {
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
            into: drop.controller.sectionItemOrder[.visible] ?? [],
            candidates: appState.itemManager.managedItems(for: .visible)
        )
        drop.controller.setLaneOrder(from: committed, for: .visible)
        Task { await engine.refresh() }
    }

    private func startMove(
        of drop: Drop,
        to destination: MoveDestination,
        planningItems: [MenuBarItem],
        previousOrder: [MenuBarItem]?,
        on surface: (any LayoutEditSurface)?,
        finish: @escaping @MainActor () -> Void
    ) {
        let move = ItemMove(
            item: drop.item,
            destination: destination,
            fallbacks: LayoutDropDestination.fallbacks(
                for: destination, planningItems: planningItems, experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
            ),
            order: drop.orderedItems,
            previousOrder: previousOrder,
            section: drop.section
        )
        start(move, on: surface, finish: finish)
    }

    private func recordIntent(of drop: Drop) {
        LayoutDropCommit.recordIntent(
            of: drop.item,
            orderedAs: drop.orderedItems,
            from: drop.edit.source,
            to: drop.section,
            controller: drop.controller,
            appState: appState,
            undoManager: appState.layoutUndo
        )
    }
}

extension LayoutEditRunner {
    /// Whether items in the section currently have live AX elements to reorder.
    func sectionIsPhysicallyLive(_ section: MenuBarSection.Name, controller: any MenuBarSectionControlling) -> Bool {
        switch section {
        case .visible: // Under Native Layout editing a drop only records the order, applied on Done.
            !appState.itemManager.overflowArrangingHold.isHeld
        case .hidden:
            controller.revealedSection == .hidden || controller.revealedSection == .alwaysHidden
        case .alwaysHidden:
            controller.revealedSection == .alwaysHidden
        }
    }

    func postGroupRefusal(_ refusal: MenuBarGroupMoveRefusal, of members: [MenuBarItem], in sourceItems: [MenuBarItem], to section: MenuBarSection.Name) {
        appState.layoutFeedback.post(
            LayoutBarFeedbackCenter.blockedGroupMove(
                groupName: MenuBarSearchItemActions.groupDisplayName(for: members, in: sourceItems, appState: appState),
                section: section,
                refusal: refusal
            )
        )
    }

    /// The first hide teaches itself: a drop that carries an item out of the
    /// visible section retires the layout hint and, the first time only,
    /// confirms with the HUD. Called at the moment the drop is accepted, not
    /// when the seat finishes, because the drop is the gesture the user made
    /// and the acknowledgment belongs to it.
    func noteDropIntoHiddenSection(_ section: MenuBarSection.Name, from source: MenuBarSection.Name) {
        guard source != section, section == .hidden || section == .alwaysHidden else { return }
        FirstRunHintStore.shared.dismiss(.hideByDrag)
        FirstRunHintStore.shared.markFirstHide()
    }
}
