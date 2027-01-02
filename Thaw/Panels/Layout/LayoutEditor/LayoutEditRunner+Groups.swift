//
//  LayoutEditRunner+Groups.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// A group dropped by its handle. The group stays intact, individual items never fall out of a handle drag.
extension LayoutEditRunner {
    /// A group on its way to its place in a section that is live on the menu bar.
    private struct GroupPlacement {
        let members: [MenuBarItem]
        let block: GroupBlockPlacement
        let order: [MenuBarItem]
        let previousOrder: [MenuBarItem]?
        let section: MenuBarSection.Name

        /// Inserts every member against a stable external anchor (never a
        /// just-moved member). Front-to-back to the anchor's left, or, when the
        /// block goes to the very end, back-to-front to a left anchor's right.
        var insertionOrder: [MenuBarItemTag] {
            block.insertsLeftOfAnchor ? block.members : block.members.reversed()
        }
    }

    /// Reorders a group as one contiguous block within its current section,
    /// gathering its members even if they start scattered.
    ///
    /// In a concealed section the items are snapshots, so persisting the new
    /// order is enough. In a physically-live section (Visible, or a revealed
    /// hidden section) persistence alone does not move anything, the block is
    /// realized with real AX moves, one member at a time, then the final order
    /// is committed.
    func reorderGroup(
        _ edit: LayoutEdit<MenuBarItem>.GroupReorder,
        on surface: (any LayoutEditSurface)?,
        finish: @escaping @MainActor () -> Void
    ) -> Outcome {
        // Members in their current left-to-right order, the sequence the
        // gathered block must end in. Membership is by identifier, so a bundle
        // whose items are not adjacent still contributes every member.
        let memberIDs = Set(edit.members)
        let members = edit.order.filter { memberIDs.contains($0.uniqueIdentifier) }
        guard members.count == edit.members.count, members.count >= 2 else {
            // Some members are no longer present in this section (e.g. one was
            // pulled into another section); nothing to move as one block here.
            return .refused
        }

        let (reordered, block) = Self.gathering(members, memberIDs: memberIDs, in: edit.order, at: edit.destination)
        // Dropped where the block already sits, nothing to do.
        guard reordered.map(\.uniqueIdentifier) != edit.order.map(\.uniqueIdentifier) else { return .accepted }

        let controller = appState.menuBarManager.sectionController
        if sectionIsPhysicallyLive(edit.section, controller: controller), !LayoutAbsentItems.blockTouchesStandIn(reordered, block: block) {
            let right = block.upperBound < reordered.count ? reordered[block.upperBound] : nil
            guard let anchor = right ?? (block.lowerBound > 0 ? reordered[block.lowerBound - 1] : nil) else {
                finish()
                return .moving
            }
            let placement = GroupPlacement(
                members: members,
                block: GroupBlockPlacement(members: members.map(\.tag), anchor: anchor.tag, insertsLeftOfAnchor: right != nil),
                order: reordered,
                previousOrder: edit.previousOrder,
                section: edit.section
            )
            start(placement, on: surface, finish: finish)
            return .moving
        }

        appState.groupFolders.save(reordered, of: edit.section, to: controller)
        engine.scheduleOrderApply(edit.section)
        LayoutReorderUndo.registerGroupReorder(reordered, dragStart: edit.previousOrder, section: edit.section, appState: appState)
        Task { await engine.refresh() }
        return .accepted
    }

    /// Removes every member, then inserts the block so it begins at the
    /// drop cursor. Members sitting before the cursor shift the insertion left.
    private static func gathering(
        _ members: [MenuBarItem],
        memberIDs: Set<String>,
        in order: [MenuBarItem],
        at destination: Int
    ) -> (order: [MenuBarItem], block: Range<Int>) {
        var reordered = order.filter { !memberIDs.contains($0.uniqueIdentifier) }
        let membersBefore = order.prefix(min(destination, order.count)).count { memberIDs.contains($0.uniqueIdentifier) }
        // The clamp is not a rendering detail to absorb quietly: firing at all
        // means the drag state disagrees with the section it dropped into, and
        // that disagreement is the defect worth logging.
        let rawIndex = destination - membersBefore
        let index = rawIndex.clamped(to: 0 ... reordered.count)
        if rawIndex != index {
            diagLog.warning("Group drop insertion index \(rawIndex) outside this section's 0...\(reordered.count); clamped to \(index)")
        }
        reordered.insert(contentsOf: members, at: index)
        return (reordered, index ..< index + members.count)
    }

    /// Relocates every member of a group into the drop section.
    func moveGroup(_ edit: LayoutEdit<MenuBarItem>.GroupMove, on surface: (any LayoutEditSurface)?) -> Outcome {
        let sourceItems = LayoutItemMoves.layoutItems(in: edit.source, appState: appState)
        let members = LayoutItemMoves.handleMembers(edit.members, among: sourceItems, appState: appState)
        guard !members.isEmpty else { return .refused }

        // Seat the members in the destination band first; see
        // MenuBarItemManager.seatItemsForSectionTransition(_:to:commit:). The
        // seat may move items, so the commit waits for it and the drop is
        // accepted now.
        Task { @MainActor [weak surface] in
            guard surface != nil else { return }
            await engine.seat(members, edit.target, nil) {
                // Atomic: a group is indivisible, so a member that cannot move refuses
                // the whole batch rather than being quietly skipped. The refusal is
                // surfaced instead of only logged, otherwise the drag just snaps back
                // and reads as the app ignoring it.
                if let refusal = appState.menuBarManager.setSection(edit.target, items: members, atomically: true) {
                    LayoutItemMoves.postGroupRefusal(refusal, of: members, in: sourceItems, to: edit.target, appState: appState)
                } else {
                    LayoutSectionMoveUndo.registerGroupUndo(of: members, from: edit.source, to: edit.target, appState: appState)
                }
            }
            await engine.refresh()
        }
        noteDropIntoHiddenSection(edit.target, from: edit.source)
        return .accepted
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
    private func start(_ placement: GroupPlacement, on surface: (any LayoutEditSurface)?, finish: @escaping @MainActor () -> Void) {
        Task { @MainActor [weak surface] in
            guard let surface else { return }
            guard !surface.isStabilizing else {
                finish()
                return
            }
            surface.isStabilizing = true
            surface.setDimmed(true)
            try? await engine.sleep(.milliseconds(150))
            await place(placement)

            appState.groupFolders.save(placement.order, of: placement.section, to: appState.menuBarManager.sectionController)
            if !isPlaced(placement) {
                // An explicitly requested group order still needs convergence.
                engine.scheduleOrderApply(placement.section)
            }
            LayoutReorderUndo.registerGroupReorder(placement.order, dragStart: placement.previousOrder, section: placement.section, appState: appState)
            await engine.refresh()
            surface.isStabilizing = false
            surface.setDimmed(false)
            finish()
        }
    }

    /// Repeats the placement pass until the whole block is contiguous; a
    /// single AX move can transiently fail or lag the cache, which would
    /// otherwise leave one member stranded outside the group.
    private func place(_ placement: GroupPlacement) async {
        var pass = 0
        var runAnotherPass = true
        while runAnotherPass, !isPlaced(placement) {
            pass += 1
            let membersMoved = await moveMembers(of: placement)
            runAnotherPass = GroupBlockPlacement.shouldRunAnotherPass(after: pass, membersMoved: membersMoved)
        }
        guard !isPlaced(placement) else { return }
        Self.diagLog.warning("Group reorder did not converge after \(pass) of \(GroupBlockPlacement.maxPasses) passes")
        // The persisted order is still canonical; what failed is
        // the physical AX placement. Say so rather than leaving a
        // half-regrouped cluster with no explanation.
        let sourceItems = appState.itemInventory.managedItems(for: placement.section)
        appState.layoutFeedback.post(
            LayoutBarFeedbackCenter.groupRegatherIncomplete(
                groupName: LayoutItemMoves.groupDisplayName(for: placement.members, in: sourceItems, appState: appState),
                section: placement.section
            )
        )
    }

    /// One pass over the members. Returns how many of them macOS moved.
    private func moveMembers(of placement: GroupPlacement) async -> Int {
        var membersMoved = 0
        for tag in placement.insertionOrder {
            // Re-fetch both the member and the (stable) anchor so each
            // move targets a current AX element.
            let live = appState.itemInventory.managedItems(for: placement.section)
            guard let member = live.first(where: { $0.tag == tag }),
                  let anchor = live.first(where: { $0.tag == placement.block.anchor })
            else { continue }
            var moved = false
            do {
                // User-driven group reorder: preempt background reconcile.
                moved = try await engine.move(
                    member,
                    placement.block.insertsLeftOfAnchor ? .leftOfItem(anchor) : .rightOfItem(anchor),
                    ItemMoveOptions(isUserInitiated: true)
                )
            } catch {
                Self.diagLog.error("Group reorder move failed for \(member.logString): \(error)")
            }
            // A member macOS left in place changed nothing worth reading again.
            guard moved else { continue }
            membersMoved += 1
            await engine.refresh()
            // Let the AX order settle before the next member reads it.
            try? await engine.sleep(.milliseconds(80))
        }
        return membersMoved
    }

    private func isPlaced(_ placement: GroupPlacement) -> Bool {
        let live = appState.itemInventory.managedItems(for: placement.section).map(\.tag)
        if let slot = placement.block.slot(in: live), slot.raw != slot.clamped {
            Self.diagLog.warning(
                "Group block slot \(slot.raw) outside the live section's 0...\(max(live.count - placement.block.members.count, 0)); clamped to \(slot.clamped)"
            )
        }
        return placement.block.isPlaced(in: live)
    }
}
