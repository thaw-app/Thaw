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
        let result = performGroupHandleCrossSection(handle)
        if result != .moving {
            restoreAfterGroupDrop(handle)
        }
        return result != .refused
    }

    /// Re-enables view updates on both the drop and source containers after a
    /// synchronous (no async move) group drop.
    private func restoreAfterGroupDrop(_ handle: LayoutBarGroupHandleView) {
        container.acceptsViewUpdates = true
        handle.sourceContainer?.acceptsViewUpdates = true
    }

    /// Reorders a group as one contiguous block within its current section.
    private func performGroupHandleReorder(_ handle: LayoutBarGroupHandleView, dropX: CGFloat) -> Bool {
        guard let appState = container.appState else {
            restoreAfterGroupDrop(handle)
            return false
        }
        let edit = LayoutEdit<MenuBarItem>.GroupReorder(
            members: handle.memberIdentifiers,
            order: orderedLayoutItems(),
            destination: container.groupDropDestination(atX: dropX).itemIndex,
            previousOrder: handle.dragStartSectionOrder,
            section: container.section
        )
        let sourceContainer = handle.sourceContainer
        let result = LayoutEditRunner(appState: appState).run(.groupReorder(edit), on: self) { [weak self] in
            self?.finishDrag(nil, sourceContainer: sourceContainer)
        }
        // A move calls finishDrag when it ends, which restores view updates.
        if result != .moving {
            restoreAfterGroupDrop(handle)
        }
        return result != .refused
    }

    /// Relocates every member of a group into the drop section.
    private func performGroupHandleCrossSection(_ handle: LayoutBarGroupHandleView) -> LayoutEditRunner.Outcome {
        guard let appState = container.appState else {
            return .refused
        }
        let edit = LayoutEdit<MenuBarItem>.GroupMove(members: handle.memberIdentifiers, source: handle.sourceSection, target: container.section)
        return LayoutEditRunner(appState: appState).run(.groupMove(edit), on: self) { [weak self] in
            self?.restoreAfterGroupDrop(handle)
        }
    }
}
