//
//  LayoutBarArrangedView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa

/// Shared base class for draggable views inside the layout bar editor.
class LayoutBarArrangedView: NSView {
    enum Kind {
        case item(MenuBarItem)
        case opaqueSlot(LayoutOpaqueSlotDescriptor)
        case newItemsBadge
    }

    /// Temporary information retained while dragging between layout containers.
    var oldContainerInfo: (container: LayoutBarContainer, index: Int)?

    /// The section's item order when the drag began, which a same-section undo restores. A view index
    /// can't stand in: badges, collapsed groups and control items make view and item indexes disagree.
    var dragStartSectionOrder: [MenuBarItem]?

    /// Capture the frozen source at drag start: superview disappears mid-drag and oldContainerInfo may never be set.
    private weak var frozenSourceContainer: LayoutBarContainer?

    /// Record block size each updated phase so rejected group drags restore every member, not just self.
    var dragUnitCount = 1

    /// The bar's arrangement when a drag of a grouped item began, which leaving the group puts back.
    var groupDragStart: [LayoutBarArrangedView]?

    /// Set once the pointer has left the group, which then travels whole until the drop.
    var movesGroupWhole = false

    var hasContainer = false

    var isEnabled = true {
        didSet {
            needsDisplay = true
        }
    }

    var isDraggingPlaceholder = false {
        didSet {
            needsDisplay = true
        }
    }

    /// The average color info of the menu bar, used for adaptive coloring.
    var averageColorInfo: MenuBarAverageColorInfo? {
        didSet {
            needsDisplay = true
        }
    }

    var kind: Kind {
        fatalError("Subclasses must override kind")
    }

    var isNewItemsBadge: Bool {
        if case .newItemsBadge = kind {
            return true
        }
        return false
    }

    func draggingImage() -> NSImage? {
        nil
    }

    /// The view as it draws now, for a drag image.
    func bitmapImage() -> NSImage? {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else {
            return nil
        }
        cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(rep)
        return image
    }
}

// MARK: LayoutBarArrangedView: NSDraggingSource

extension LayoutBarArrangedView: NSDraggingSource {
    func draggingSession(_: NSDraggingSession, sourceOperationMaskFor _: NSDraggingContext) -> NSDragOperation {
        .move
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt _: NSPoint) {
        let container = superview as? LayoutBarContainer
        container?.acceptsViewUpdates = false
        frozenSourceContainer = container
        dragStartSectionOrder = container.map { LayoutReorderUndo.sectionOrder(for: $0) }
        LayoutDragHaptics.begin(in: container?.section)

        // A cancelled drag slides back to where it started, as a group's does.
        session.animatesToStartingPositionsOnCancelOrFail = true

        Task { @MainActor in
            isDraggingPlaceholder = true
        }
    }

    func draggingSession(_: NSDraggingSession, endedAt _: NSPoint, operation: NSDragOperation) {
        let sourceContainer = oldContainerInfo?.container
        let frozenContainer = frozenSourceContainer
        let wasGroupDrag = dragUnitCount > 1
        defer {
            oldContainerInfo = nil
            frozenSourceContainer = nil
            dragStartSectionOrder = nil
            dragUnitCount = 1
            groupDragStart = nil
            movesGroupWhole = false
        }

        isDraggingPlaceholder = false

        // Failed drops never reach performDragOperation's thaw path; restore every potentially frozen container here.
        // The captured origin covers missing superview and oldContainerInfo, preventing permanently frozen layout bars.
        if operation == [] {
            (superview as? LayoutBarContainer)?.acceptsViewUpdates = true
            sourceContainer?.acceptsViewUpdates = true
            frozenContainer?.acceptsViewUpdates = true
        }

        if isNewItemsBadge {
            sourceContainer?.acceptsViewUpdates = true
            sourceContainer?.rebuildViews()
        }

        if !hasContainer {
            guard let (container, index) = oldContainerInfo else {
                return
            }
            // The neighbours slide apart to take it back.
            // Only self carries oldContainerInfo; rebuild from the unchanged cache to restore all removed group members.
            if wasGroupDrag, container.appState != nil {
                container.rebuildViews()
                return
            }
            container.arrangedViews.insert(self, at: index)
        }
    }
}

extension LayoutBarArrangedView: @MainActor NSAccessibilityLayoutItem {}
