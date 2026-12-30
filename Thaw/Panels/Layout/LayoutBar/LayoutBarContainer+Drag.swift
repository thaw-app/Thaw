//
//  LayoutBarContainer+Drag.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarContainer {
    /// The step of a drag session that a call to handleDrag(_:phase:)
    /// stands for.
    ///
    /// Mirrors the NSDraggingDestination callbacks the padding view replays,
    /// so a drag across sections stays one gesture.
    enum DragPhase {
        case entered, exited, updated, ended
    }

    /// Advances the preview arrangement for one step of an in-flight drag.
    ///
    /// Preview only; nothing is written back to the model until the drop.
    ///
    /// - Parameters:
    ///   - draggingInfo: The live drag. Its source is the view being moved,
    ///     which may stand for a whole cluster.
    ///   - phase: Which of the drag callbacks this call stands for.
    /// - Returns: .move once the block is welcome here, or an empty operation
    ///   to refuse it, which the user sees as the no-drop cursor.
    @discardableResult
    func handleDrag(_ draggingInfo: NSDraggingInfo, phase: DragPhase) -> NSDragOperation {
        guard
            let sourceView = draggingInfo.draggingSource as? LayoutBarArrangedView,
            LayoutFolderDrop(source: sourceView, container: self)?.isAdmitted ?? admitsDrag(of: sourceView)
        else {
            return []
        }
        switch phase {
        case .entered:
            // Arriving from elsewhere, the block has no frame in this container
            // to animate from, so its first placement has to be a hard cut.
            if !arrangedViews.contains(sourceView) {
                animatesNextLayoutPass = false
            }
            setIsDropTarget(true, incoming: sourceView)
            return handleDrag(draggingInfo, phase: .updated)
        case .exited:
            setIsDropTarget(false)
            noteGroupLeft(by: sourceView)
            releaseDraggedBlock(from: sourceView)
            return .move
        case .updated:
            slideDraggedBlock(from: sourceView, toward: draggingInfo.draggingLocation)
            // The marker is drawn here, under the gap the block now holds.
            needsDisplay = true
            return .move
        case .ended:
            setIsDropTarget(false)
            return .move
        }
    }

    private func setIsDropTarget(_ active: Bool, incoming: LayoutBarArrangedView? = nil) {
        guard isDropTarget != active else { return }
        isDropTarget = active
        // Light up the matching gutter title in the enclosing SwiftUI strip
        // (FoldedMenuBar) so the destination reads even before the cursor
        // crosses the strip.
        NotificationCenter.default.post(
            name: .layoutBarDragTargetChanged,
            object: nil,
            userInfo: ["section": section.rawValue, "active": active, "incomingWidth": incomingWidth(of: incoming)]
        )
    }

    /// Whether every item travelling with sourceView could actually be
    /// assigned to this section.
    ///
    /// Answered before any preview movement, so a drop this container would
    /// reject on release never looks acceptable on the way in.
    private func admitsDrag(of sourceView: LayoutBarArrangedView) -> Bool {
        // Only item views carry section eligibility; anything else (the badge,
        // a placeholder slot) is welcome wherever it is dropped.
        guard case let .item(item) = sourceView.kind else {
            return true
        }
        let experimentalSystemItemHiding = appState?.settings.layout.enableExperimentalSystemItemHiding ?? false
        // A denylisted item may reorder but not hide; mirror the rejection in
        // performDragOperation with the no-drop cursor.
        if item.tag.isLayoutAnchoredSystemItem,
           sourceView.oldContainerInfo?.container === self,
           !LayoutBarPaddingView.allowsAnchoredSystemItemReordering(appState: appState)
        {
            return false
        }
        // Every group member must be assignable, or the cursor promises a drop
        // that setSection(_:items:atomically:) refuses.
        let members = dragUnitViews(for: sourceView).compactMap { view -> MenuBarItem? in
            if case let .item(member) = view.kind {
                member
            } else {
                nil
            }
        }
        let assignable = members.isEmpty ? [item] : members
        return assignable.allSatisfy {
            MenuBarBackendProvider.current.canAssign(
                $0,
                to: section,
                experimentalSystemItemHiding: experimentalSystemItemHiding
            )
        }
    }

    /// Takes the travelling block back out of the preview once the cursor has
    /// left this container, so the gap closes behind it.
    private func releaseDraggedBlock(from sourceView: LayoutBarArrangedView) {
        guard arrangedViews.contains(sourceView) else {
            return
        }
        // Pull the whole unit out, or the cluster splits on screen; the rest slide to close the gap.
        let unit = Set(dragUnitViews(for: sourceView).map(ObjectIdentifier.init))
        arrangedViews.removeAll { unit.contains(ObjectIdentifier($0)) }
    }

    /// Moves the travelling block to the slot windowLocation currently points
    /// at, leaving the arrangement untouched when the cursor has not committed
    /// to a slot yet.
    private func slideDraggedBlock(from sourceView: LayoutBarArrangedView, toward windowLocation: NSPoint) {
        // Remember where the block started the first time this container sees
        // it, so a drag that is later cancelled can be undone.
        if
            sourceView.oldContainerInfo == nil,
            let startIndex = arrangedViews.firstIndex(of: sourceView)
        {
            sourceView.oldContainerInfo = (self, startIndex)
        }
        // The badge moves only when it is the thing being dragged.
        let excludeBadge = !sourceView.isNewItemsBadge
        // No enabled neighbour means one possible slot. A badge-only lane
        // counts as empty.
        guard arrangedViews.contains(where: { $0.isEnabled && !(excludeBadge && $0.isNewItemsBadge) }) else {
            if !arrangedViews.contains(sourceView) {
                arrangedViews.insert(sourceView, at: 0)
            }
            return
        }
        let cursorX = sweepX(at: windowLocation)
        // Inside its group an item moves alone; once it has left, the group travels whole until the drop.
        guard let unitViews = groupDragUnit(of: sourceView, at: cursorX) else { return }
        noteDragUnit(unitViews.count, of: sourceView)
        let unitIdentities = Set(unitViews.map(ObjectIdentifier.init))
        guard
            let target = closestView(toX: cursorX, excludingBadge: excludeBadge),
            !unitIdentities.contains(ObjectIdentifier(target)),
            target.isEnabled,
            // A view that is still animating is not where it looks like it is,
            // so measuring against its frame would fight the animation.
            target.layer?.animationKeys() == nil,
            let targetIndex = arrangedViews.firstIndex(of: target)
        else {
            return
        }
        // Swap only inside the target's width, so passing does not displace it.
        // Blocks from another container are exempt: they have no slot here yet.
        let targetFrame = sweepFrame(at: targetIndex)
        let reach = targetFrame.width / 2
        if !((targetFrame.midX - reach) ... (targetFrame.midX + reach)).contains(cursorX),
           sourceView.oldContainerInfo?.container === self
        {
            return
        }
        guard let sourceIndex = arrangedViews.firstIndex(of: sourceView) else {
            // The block belongs to another container, so there is no old
            // position to vacate; it simply takes the target's slot.
            arrangedViews.insert(contentsOf: unitViews, at: targetIndex)
            return
        }
        // Moving within this container: passing the target from the left lands
        // beyond it, so the destination shifts by one in that direction.
        let insertionIndex = targetIndex > sourceIndex ? targetIndex + 1 : targetIndex
        // placeBlock gathers scattered members and reinserts them
        // contiguously at the drop cursor.
        let memberIndices = unitViews.compactMap { arrangedViews.firstIndex(of: $0) }
        arrangedViews = MenuBarItemGroupResolver.placeBlock(
            arrangedViews,
            memberIndices: memberIndices,
            toIndexInOriginal: insertionIndex
        )
    }
}
