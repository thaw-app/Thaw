//
//  LayoutBarPaddingView+Dragging.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa

extension LayoutBarPaddingView {
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isStabilizing, container.isEditable else { return container.noteDragEntered([]) }
        if let handle = sender.draggingSource as? LayoutBarGroupHandleView {
            // The whole-group drop mutates order/assignment on drop rather than
            // reordering arranged views mid-drag, so there is nothing to
            // preview, but the drop can still be refused, and discovering that
            // only on release means the drag just springs back with no cue.
            return container.noteDragEntered(folderDropOperation(for: handle) ?? groupDropOperation(for: handle, at: sender.draggingLocation))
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
        guard !isStabilizing, container.isEditable else { return [] }
        if let handle = sender.draggingSource as? LayoutBarGroupHandleView {
            return folderDropOperation(for: handle) ?? groupDropOperation(for: handle, at: sender.draggingLocation)
        }
        return container.handleDrag(sender, phase: .updated)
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
        LayoutDragHaptics.dropping(container.isEditable && ExplicitLayoutEdit.perform { performFolderDrop(sender) ?? notingFolderPlaces { performLayoutDrop(sender) } })
    }
}
