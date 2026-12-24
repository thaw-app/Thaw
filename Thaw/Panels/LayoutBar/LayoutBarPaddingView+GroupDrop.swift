//
//  LayoutBarPaddingView+GroupDrop.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarPaddingView {
    /// Whether a group carried by handle may be dropped into this container's
    /// section, so the cursor shows "no drop" while the drag is still in flight
    /// instead of the user finding out on release.
    ///
    /// A same-section drop is a reorder and never changes membership, so it is
    /// always permitted.
    func groupDropOperation(for handle: LayoutBarGroupHandleView, at location: NSPoint) -> NSDragOperation {
        // Only a reorder has a position; a move from another section lands in that section's order.
        guard handle.sourceSection != container.section else {
            container.showGroupDropMarker(at: location)
            return .move
        }
        guard let appState = container.appState else { return .move }

        let sourceItems = MenuBarSearchItemActions.layoutItems(in: handle.sourceSection, appState: appState)
        let members = MenuBarSearchItemActions.handleMembers(
            handle.memberIdentifiers, among: sourceItems, appState: appState
        )
        guard !members.isEmpty else { return [] }

        let canMove = MenuBarBackendProvider.current.canMoveGroup(
            members: members,
            expectedMemberCount: LayoutAbsentItems.expectedCount(of: handle.memberIdentifiers, moving: members),
            to: container.section,
            experimentalSystemItemHiding: appState.settings.layout.enableExperimentalSystemItemHiding,
            isHidingAvailable: appState.menuBarManager.sectionController.isHidingAvailable
        )
        return canMove ? .move : []
    }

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

        let firstIndex = insertionIndex
        let afterBlockIndex = firstIndex + members.count
        if sectionIsPhysicallyLive(container.section, controller: controller), !LayoutAbsentItems.blockTouchesStandIn(reordered, block: firstIndex ..< afterBlockIndex) {
            startGroupMove(
                of: members,
                rightAnchor: afterBlockIndex < reordered.count ? reordered[afterBlockIndex] : nil,
                leftAnchor: firstIndex > 0 ? reordered[firstIndex - 1] : nil,
                sectionOrderToCommit: reordered,
                dragStartOrder: dragStartOrder,
                sourceContainer: handle.sourceContainer
            )
            // The async task calls finishDrag, which restores view updates.
            return true
        }

        appState.groupFolders.save(reordered, of: container.section, to: controller)
        appState.itemManager.scheduleSectionOrderApply(for: container.section)
        LayoutReorderUndo.registerGroupReorder(reordered, dragStart: dragStartOrder, section: container.section, appState: appState)
        Task { await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
        restoreAfterGroupDrop(handle)
        return true
    }

    /// Relocates every member of a group into the drop section.
    private func performGroupHandleCrossSection(_ handle: LayoutBarGroupHandleView) -> Bool {
        guard let appState = container.appState else {
            return false
        }
        let sourceItems = MenuBarSearchItemActions.layoutItems(in: handle.sourceSection, appState: appState)
        let members = MenuBarSearchItemActions.handleMembers(
            handle.memberIdentifiers, among: sourceItems, appState: appState
        )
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
}
